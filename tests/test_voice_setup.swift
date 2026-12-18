import Foundation

/// Checks the voice environment installer used from Ajustes: Python probing,
/// fresh and existing environments, model validation and failure cleanup.
@main
struct TestVoiceSetup {
    static let fm = FileManager.default

    static func main() throws {
        testProbeParsing()
        try testCandidates()
        try testModelValidation()
        try testFreshInstall()
        try testExistingEnvironment()
        try testMissingPython()
        try testClearBrokenEnvironment()
        try testDownloadFailure()
        print("Voice setup passed")
    }

    static func testProbeParsing() {
        let host = VoiceInstaller.hostArchitecture
        precondition(
            VoiceInstaller.parsePythonProbe("3.13 \(host)")
                == .init(major: 3, minor: 13, machine: host)
        )
        precondition(
            VoiceInstaller.parsePythonProbe("aviso\n3.9 \(host)\n")
                == .init(major: 3, minor: 9, machine: host)
        )
        precondition(VoiceInstaller.parsePythonProbe("sin versión") == nil)
        precondition(VoiceInstaller.isCompatible(.init(major: 3, minor: 9, machine: host)))
        precondition(!VoiceInstaller.isCompatible(.init(major: 3, minor: 8, machine: host)))
        let other = host == "arm64" ? "x86_64" : "arm64"
        precondition(!VoiceInstaller.isCompatible(.init(major: 3, minor: 13, machine: other)))
    }

    static func testCandidates() throws {
        let root = try makeRoot("candidates")
        defer { try? fm.removeItem(at: root) }
        let configured = root.appendingPathComponent("python3")
        try makeExecutable(configured)
        let missing = root.appendingPathComponent("missing/python3").path
        let found = VoiceInstaller.discoverPythonCandidates(
            configured: [configured.path, "  ", configured.path, missing]
        )
        precondition(found.first == configured.path, "configured Python must be preferred")
        precondition(found.filter { $0 == configured.path }.count == 1, "no duplicate candidates")
        precondition(!found.contains(missing), "non-executable paths are skipped")
    }

    static func testModelValidation() throws {
        let root = try makeRoot("model-validation")
        defer { try? fm.removeItem(at: root) }
        let model = root.appendingPathComponent("voice.onnx")
        let config = root.appendingPathComponent("voice.onnx.json")

        try Data(count: 10).write(to: model)
        try Data("{\"audio\":{}}".utf8).write(to: config)
        precondition(!VoiceInstaller.isModelValid(at: model, config: config), "small model is invalid")

        try Data(count: 1_100_000).write(to: model)
        try Data("nota".utf8).write(to: config)
        precondition(!VoiceInstaller.isModelValid(at: model, config: config), "non-JSON config is invalid")

        try Data("{\"audio\":{}}".utf8).write(to: config)
        precondition(VoiceInstaller.isModelValid(at: model, config: config))
    }

    static func testFreshInstall() throws {
        let root = try makeRoot("fresh")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let base = root.appendingPathComponent("base/python3")
        try makeExecutable(base)
        let host = VoiceInstaller.hostArchitecture

        var installed = false
        var calls: [[String]] = []
        var downloads: [String] = []
        var stages: [VoiceSetupStage] = []

        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [base.path] },
            run: { executable, arguments, _ in
                calls.append([executable] + arguments)
                if arguments == ["-c", VoiceInstaller.baseProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments == ["-m", "venv", paths.venv.path] {
                    try makeExecutable(paths.python)
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments == ["-c", VoiceInstaller.importScript] {
                    if installed { return "" }
                    throw FakeError(message: "sin paquetes")
                }
                if arguments.first == "-m" && arguments.contains("pip") {
                    precondition(arguments.contains("edge-tts"))
                    precondition(arguments.contains("piper-tts"))
                    installed = true
                    return ""
                }
                throw FakeError(message: "comando inesperado: \(arguments)")
            },
            download: { source, destination in
                downloads.append(source.absoluteString)
                try fm.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if source == VoiceInstaller.modelSource {
                    try Data(count: 1_100_000).write(to: destination)
                } else if source == VoiceInstaller.modelConfigSource {
                    try Data("{\"audio\":{}}".utf8).write(to: destination)
                } else {
                    throw FakeError(message: "URL inesperada")
                }
            },
            progress: { stages.append($0) }
        )

        let result = try installer.prepare()
        precondition(result == VoiceSetupResult(python: paths.python.path, model: paths.model.path))
        precondition(stages == [.findingPython, .creatingEnvironment, .installingPackages, .downloadingVoice, .verifying])
        precondition(downloads == [VoiceInstaller.modelSource.absoluteString, VoiceInstaller.modelConfigSource.absoluteString])
        precondition(calls.contains { $0.first == base.path && $0.contains("venv") })
        precondition(calls.contains { $0.first == paths.python.path && $0.contains("edge-tts") })
        precondition(fm.isExecutableFile(atPath: paths.python.path))
        precondition(VoiceInstaller.isModelValid(at: paths.model, config: paths.modelConfig))
        precondition(!fm.fileExists(atPath: paths.modelDownload.path))
        precondition(!fm.fileExists(atPath: paths.modelConfigDownload.path))
    }

    static func testExistingEnvironment() throws {
        let root = try makeRoot("existing")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let host = VoiceInstaller.hostArchitecture
        try makeExecutable(paths.python)
        try installValidModel(paths)

        var stages: [VoiceSetupStage] = []
        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { preconditionFailure("no debe buscar Python base") },
            run: { _, arguments, _ in
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments == ["-c", VoiceInstaller.importScript] {
                    return ""
                }
                throw FakeError(message: "comando inesperado: \(arguments)")
            },
            download: { _, _ in throw FakeError(message: "no debe descargar") },
            progress: { stages.append($0) }
        )

        let result = try installer.prepare()
        precondition(result == VoiceSetupResult(python: paths.python.path, model: paths.model.path))
        precondition(stages == [.installingPackages, .verifying])
    }

    static func testMissingPython() throws {
        let root = try makeRoot("missing-python")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root)
        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [] },
            run: { _, _, _ in throw FakeError(message: "no debe ejecutar") },
            download: { _, _ in throw FakeError(message: "no debe descargar") }
        )
        do {
            _ = try installer.prepare()
            preconditionFailure("installation must fail without Python")
        } catch {
            let message = error.localizedDescription
            precondition(message.contains("Python 3.9"))
            precondition(message.contains("xcode-select"))
        }
    }

    static func testClearBrokenEnvironment() throws {
        let root = try makeRoot("clear")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        try makeDirectory(paths.venv)
        try installValidModel(paths)
        let base = root.appendingPathComponent("base/python3")
        try makeExecutable(base)
        let host = VoiceInstaller.hostArchitecture
        var sawClear = false

        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [base.path] },
            run: { _, arguments, _ in
                if arguments == ["-c", VoiceInstaller.baseProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments == ["-m", "venv", "--clear", paths.venv.path] {
                    sawClear = true
                    try makeExecutable(paths.python)
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.environmentProbeScript]
                    || arguments == ["-c", VoiceInstaller.importScript] {
                    return "3.13 \(host)\n"
                }
                throw FakeError(message: "comando inesperado: \(arguments)")
            },
            download: { _, _ in throw FakeError(message: "no debe descargar") }
        )
        _ = try installer.prepare()
        precondition(sawClear, "an existing broken venv must be cleared")
    }

    static func testDownloadFailure() throws {
        let root = try makeRoot("download-failure")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let host = VoiceInstaller.hostArchitecture
        try makeExecutable(paths.python)

        var downloaded = 0
        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [] },
            run: { _, arguments, _ in
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments == ["-c", VoiceInstaller.importScript] {
                    return ""
                }
                throw FakeError(message: "comando inesperado: \(arguments)")
            },
            download: { source, destination in
                downloaded += 1
                if source == VoiceInstaller.modelSource {
                    try Data(count: 1_100_000).write(to: destination)
                } else {
                    throw FakeError(message: "Sin conexión")
                }
            }
        )
        do {
            _ = try installer.prepare()
            preconditionFailure("download must fail")
        } catch {
            let message = error.localizedDescription
            precondition(message.contains("No se pudo descargar la voz local"))
            precondition(message.contains("Sin conexión"))
        }
        precondition(downloaded == 2)
        precondition(!fm.fileExists(atPath: paths.modelDownload.path))
        precondition(!fm.fileExists(atPath: paths.modelConfigDownload.path))
        precondition(!fm.fileExists(atPath: paths.model.path))
    }

    // MARK: Helpers

    struct FakeError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func makeRoot(_ name: String) throws -> URL {
        let root = fm.temporaryDirectory
            .appendingPathComponent("prisma-voz-\(name)-\(UUID().uuidString)", isDirectory: true)
        try makeDirectory(root)
        return root
    }

    static func makeDirectory(_ url: URL) throws {
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
    }

    static func makeExecutable(_ url: URL) throws {
        try makeDirectory(url.deletingLastPathComponent())
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: url)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    static func installValidModel(_ paths: VoiceEnvironmentPaths) throws {
        try makeDirectory(paths.voices)
        try Data(count: 1_100_000).write(to: paths.model)
        try Data("{\"audio\":{}}".utf8).write(to: paths.modelConfig)
    }
}
