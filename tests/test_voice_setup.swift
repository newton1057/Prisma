import Foundation
import CryptoKit

/// Checks the voice environment installer used from Ajustes: Python probing,
/// fresh and existing environments, model validation, fallback across Python
/// versions and the private portable Python download.
@main
struct TestVoiceSetup {
    static let fm = FileManager.default

    static func main() throws {
        testProbeParsing()
        try testCandidates()
        try testModelValidation()
        try testFreshInstall()
        try testExistingEnvironment()
        try testFallbackBetweenPythons()
        try testPreferredPythonOrder()
        try testPortablePythonFallback()
        try testLocalFailureFallsBackToPortable()
        try testPortableDownloadFailure()
        try testPortableHashMismatch()
        try testNetworkFailureStopsFallback()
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
                    precondition(arguments.contains { $0.hasPrefix("edge-tts") })
                    precondition(arguments.contains { $0.hasPrefix("piper-tts") })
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
        precondition(calls.contains { $0.first == paths.python.path && $0.contains { $0.hasPrefix("edge-tts") } })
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

    static func testFallbackBetweenPythons() throws {
        let root = try makeRoot("fallback")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let badBase = root.appendingPathComponent("bad/python3")
        let goodBase = root.appendingPathComponent("good/python3")
        try makeExecutable(badBase)
        try makeExecutable(goodBase)
        let host = VoiceInstaller.hostArchitecture

        var currentBase: String?
        var installed = false
        var venvBases: [String] = []
        var pipBases: [String] = []
        let spec = portableSpec(Data("no debe usarse".utf8))

        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [badBase.path, goodBase.path] },
            portablePython: spec,
            run: { executable, arguments, _ in
                if arguments == ["-c", VoiceInstaller.baseProbeScript] {
                    if executable == badBase.path { return "3.13 \(host)\n" }
                    if executable == goodBase.path { return "3.12 \(host)\n" }
                    throw FakeError(message: "base inesperada: \(executable)")
                }
                if arguments.first == "-m", arguments.contains("venv") {
                    currentBase = executable
                    venvBases.append(executable)
                    try makeExecutable(paths.python)
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    return "3.12 \(host)\n"
                }
                if arguments == ["-c", VoiceInstaller.importScript] {
                    if installed { return "" }
                    throw FakeError(message: "sin paquetes")
                }
                if arguments.contains("pip") {
                    pipBases.append(currentBase ?? "?")
                    if currentBase == goodBase.path {
                        installed = true
                        return ""
                    }
                    throw FakeError(message: "ERROR: Cannot install piper-tts because these package versions have conflicting dependencies. ERROR: ResolutionImpossible")
                }
                throw FakeError(message: "comando inesperado: \(arguments)")
            },
            download: { source, destination in
                try writeModelFile(source: source, destination: destination, portableURL: spec.url, portableData: Data())
            }
        )

        let result = try installer.prepare()
        precondition(result == VoiceSetupResult(python: paths.python.path, model: paths.model.path))
        precondition(venvBases == [badBase.path, goodBase.path])
        precondition(pipBases == [badBase.path, goodBase.path])
        precondition(VoiceInstaller.isModelValid(at: paths.model, config: paths.modelConfig))
    }

    static func testPreferredPythonOrder() throws {
        let root = try makeRoot("preferred")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let newBase = root.appendingPathComponent("new/python3")
        let supportedBase = root.appendingPathComponent("supported/python3")
        try makeExecutable(newBase)
        try makeExecutable(supportedBase)
        try installValidModel(paths)
        let host = VoiceInstaller.hostArchitecture

        var venvCalls: [String] = []
        var pipCalls = 0
        let spec = portableSpec(Data("no debe usarse".utf8))
        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [newBase.path, supportedBase.path] },
            portablePython: spec,
            run: { executable, arguments, _ in
                if arguments == ["-c", VoiceInstaller.baseProbeScript] {
                    if executable == newBase.path { return "3.15 \(host)\n" }
                    if executable == supportedBase.path { return "3.13 \(host)\n" }
                    throw FakeError(message: "base inesperada: \(executable)")
                }
                if arguments.first == "-m", arguments.contains("venv") {
                    venvCalls.append(executable)
                    try makeExecutable(paths.python)
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments == ["-c", VoiceInstaller.importScript] {
                    return ""
                }
                if arguments.contains("pip") {
                    pipCalls += 1
                    return ""
                }
                throw FakeError(message: "comando inesperado: \(arguments)")
            },
            download: { _, _ in throw FakeError(message: "no debe descargar") }
        )

        let result = try installer.prepare()
        precondition(result == VoiceSetupResult(python: paths.python.path, model: paths.model.path))
        precondition(venvCalls == [supportedBase.path], "a known-supported Python must be tried before 3.15")
        precondition(pipCalls == 1)
    }

    static func testPortablePythonFallback() throws {
        let root = try makeRoot("portable")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let archiveData = Data("fake-portable-python-archive".utf8)
        let spec = portableSpec(archiveData)
        let host = VoiceInstaller.hostArchitecture

        var installed = false
        var sawTar = false
        var currentBase: String?
        var stages: [VoiceSetupStage] = []

        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [] },
            portablePython: spec,
            run: { executable, arguments, _ in
                if executable == "/usr/bin/tar" {
                    precondition(arguments[0] == "-xzf")
                    precondition(arguments[1] == paths.portableArchive.path)
                    precondition(arguments[2] == "-C")
                    let staging = URL(fileURLWithPath: arguments[3], isDirectory: true)
                    try makeExecutable(staging.appendingPathComponent("python/bin/python3"))
                    sawTar = true
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    if executable == paths.python.path {
                        return "3.13 \(host)\n"
                    }
                    if executable == paths.portableStaging.appendingPathComponent("python/bin/python3").path
                        || executable == paths.portablePython.path {
                        return "3.13 \(host)\n"
                    }
                }
                if arguments.first == "-m", arguments.contains("venv") {
                    precondition(executable == paths.portablePython.path)
                    currentBase = executable
                    try makeExecutable(paths.python)
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.importScript] {
                    if installed { return "" }
                    throw FakeError(message: "sin paquetes")
                }
                if arguments.contains("pip") {
                    precondition(arguments.contains { $0.hasPrefix("edge-tts") })
                    precondition(arguments.contains { $0.hasPrefix("piper-tts") })
                    installed = true
                    return ""
                }
                throw FakeError(message: "comando inesperado: \(executable) \(arguments)")
            },
            download: { source, destination in
                try writeModelFile(
                    source: source,
                    destination: destination,
                    portableURL: spec.url,
                    portableData: archiveData
                )
            },
            progress: { stages.append($0) }
        )

        let result = try installer.prepare()
        precondition(result == VoiceSetupResult(python: paths.python.path, model: paths.model.path))
        precondition(sawTar)
        precondition(currentBase == paths.portablePython.path)
        precondition(stages == [
            .findingPython, .downloadingPython, .creatingEnvironment,
            .installingPackages, .downloadingVoice, .verifying
        ])
        precondition(fm.isExecutableFile(atPath: paths.portablePython.path))
        precondition(!fm.fileExists(atPath: paths.portableArchive.path))
        precondition(!fm.fileExists(atPath: paths.portableStaging.path))
        precondition(VoiceInstaller.isModelValid(at: paths.model, config: paths.modelConfig))
    }

    static func testLocalFailureFallsBackToPortable() throws {
        let root = try makeRoot("local-to-portable")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let badBase = root.appendingPathComponent("bad/python3")
        try makeExecutable(badBase)
        try installValidModel(paths)
        let archiveData = Data("fake-portable-python-archive".utf8)
        let spec = portableSpec(archiveData)
        let host = VoiceInstaller.hostArchitecture

        var currentBase: String?
        var installed = false
        var venvBases: [String] = []
        var downloads: [String] = []

        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [badBase.path] },
            portablePython: spec,
            run: { executable, arguments, _ in
                if executable == "/usr/bin/tar" {
                    let staging = URL(fileURLWithPath: arguments[3], isDirectory: true)
                    try makeExecutable(staging.appendingPathComponent("python/bin/python3"))
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.baseProbeScript] {
                    if executable == badBase.path { return "3.15 \(host)\n" }
                    throw FakeError(message: "base inesperada: \(executable)")
                }
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    if executable == paths.python.path
                        || executable == paths.portablePython.path
                        || executable == paths.portableStaging.appendingPathComponent("python/bin/python3").path {
                        return "3.13 \(host)\n"
                    }
                    throw FakeError(message: "Python inesperado: \(executable)")
                }
                if arguments.first == "-m", arguments.contains("venv") {
                    precondition(executable == badBase.path || executable == paths.portablePython.path)
                    currentBase = executable
                    venvBases.append(executable)
                    try makeExecutable(paths.python)
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.importScript] {
                    if installed { return "" }
                    throw FakeError(message: "sin paquetes")
                }
                if arguments.contains("pip") {
                    if currentBase == badBase.path {
                        throw FakeError(message: "ERROR: Cannot install piper-tts because these package versions have conflicting dependencies. ERROR: ResolutionImpossible")
                    }
                    installed = true
                    return ""
                }
                throw FakeError(message: "comando inesperado: \(executable) \(arguments)")
            },
            download: { source, destination in
                guard source == spec.url else {
                    throw FakeError(message: "descarga inesperada")
                }
                downloads.append(source.absoluteString)
                try archiveData.write(to: destination)
            }
        )

        let result = try installer.prepare()
        precondition(result == VoiceSetupResult(python: paths.python.path, model: paths.model.path))
        precondition(venvBases == [badBase.path, paths.portablePython.path])
        precondition(downloads == [spec.url.absoluteString])
        precondition(fm.isExecutableFile(atPath: paths.portablePython.path))
        precondition(VoiceInstaller.isModelValid(at: paths.model, config: paths.modelConfig))
    }

    static func testPortableDownloadFailure() throws {
        let root = try makeRoot("portable-failure")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let spec = portableSpec(Data("fake-portable-python-archive".utf8))
        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [] },
            portablePython: spec,
            run: { _, _, _ in throw FakeError(message: "no debe ejecutar") },
            download: { _, _ in throw FakeError(message: "Sin conexión") }
        )
        do {
            _ = try installer.prepare()
            preconditionFailure("installation must fail without a downloadable Python")
        } catch {
            let message = error.localizedDescription
            precondition(message.contains("Python 3.13"))
            precondition(message.contains("Sin conexión"))
        }
        precondition(!fm.fileExists(atPath: paths.portableArchive.path))
        precondition(!fm.fileExists(atPath: paths.portableStaging.path))
        precondition(!fm.fileExists(atPath: paths.venv.path))
    }

    static func testPortableHashMismatch() throws {
        let root = try makeRoot("portable-hash")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let spec = portableSpec(Data("archivo esperado".utf8))
        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [] },
            portablePython: spec,
            run: { _, _, _ in throw FakeError(message: "no debe ejecutar") },
            download: { _, destination in
                try Data("archivo alterado".utf8).write(to: destination)
            }
        )
        do {
            _ = try installer.prepare()
            preconditionFailure("a modified portable Python must be rejected")
        } catch {
            let message = error.localizedDescription
            precondition(message.contains("Python 3.13"))
            precondition(message.contains("no coincide"))
        }
        precondition(!fm.fileExists(atPath: paths.portableArchive.path))
        precondition(!fm.fileExists(atPath: paths.portableStaging.path))
        precondition(!fm.fileExists(atPath: paths.venv.path))
    }

    static func testNetworkFailureStopsFallback() throws {
        let root = try makeRoot("network")
        defer { try? fm.removeItem(at: root) }
        let paths = VoiceEnvironmentPaths(support: root.appendingPathComponent("support", isDirectory: true))
        let firstBase = root.appendingPathComponent("first/python3")
        let secondBase = root.appendingPathComponent("second/python3")
        try makeExecutable(firstBase)
        try makeExecutable(secondBase)
        try installValidModel(paths)
        let host = VoiceInstaller.hostArchitecture
        let spec = portableSpec(Data("no debe usarse".utf8))

        var venvBases: [String] = []
        var downloads = 0
        let installer = VoiceInstaller(
            paths: paths,
            basePythons: { [firstBase.path, secondBase.path] },
            portablePython: spec,
            run: { executable, arguments, _ in
                if arguments == ["-c", VoiceInstaller.baseProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments.first == "-m", arguments.contains("venv") {
                    venvBases.append(executable)
                    try makeExecutable(paths.python)
                    return ""
                }
                if arguments == ["-c", VoiceInstaller.environmentProbeScript] {
                    return "3.13 \(host)\n"
                }
                if arguments.contains("pip") {
                    throw FakeError(message: "ERROR: Could not install packages: Failed to establish a new connection: [Errno 8] nodename nor servname provided")
                }
                throw FakeError(message: "comando inesperado: \(arguments)")
            },
            download: { _, _ in
                downloads += 1
                throw FakeError(message: "no debe descargar")
            }
        )

        do {
            _ = try installer.prepare()
            preconditionFailure("installation must fail when the network is down")
        } catch {
            let message = error.localizedDescription
            precondition(message.contains("No se pudieron instalar Edge Neural y Piper"))
            precondition(message.contains("Failed to establish a new connection"))
        }
        precondition(venvBases == [firstBase.path], "a network failure must not retry another Python")
        precondition(downloads == 0, "a network failure must not download the portable Python")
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
                if arguments.contains("pip") {
                    return ""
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

    static func portableSpec(_ archiveData: Data) -> VoiceInstaller.PortablePythonSpec {
        VoiceInstaller.PortablePythonSpec(
            version: "3.13.18",
            url: URL(string: "https://example.test/python-portable.tar.gz")!,
            sha256: SHA256.hash(data: archiveData).map { String(format: "%02x", $0) }.joined()
        )
    }

    static func writeModelFile(
        source: URL,
        destination: URL,
        portableURL: URL,
        portableData: Data
    ) throws {
        try fm.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if source == portableURL {
            try portableData.write(to: destination)
        } else if source == VoiceInstaller.modelSource {
            try Data(count: 1_100_000).write(to: destination)
        } else if source == VoiceInstaller.modelConfigSource {
            try Data("{\"audio\":{}}".utf8).write(to: destination)
        } else {
            throw FakeError(message: "URL inesperada")
        }
    }
}
