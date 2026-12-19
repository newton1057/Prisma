import Foundation
import Combine
import CryptoKit

/// Stage reported while Prisma prepares the local Python environment and the
/// Piper model used by Edge Neural and Piper voices.
enum VoiceSetupStage: Equatable {
    case findingPython
    case downloadingPython
    case creatingEnvironment
    case installingPackages
    case downloadingVoice
    case verifying

    var title: String {
        switch self {
        case .findingPython: return "Buscando Python 3…"
        case .downloadingPython: return "Descargando Python 3.13 compatible…"
        case .creatingEnvironment: return "Creando el entorno de voz…"
        case .installingPackages: return "Instalando Edge Neural y Piper…"
        case .downloadingVoice: return "Descargando la voz local (60 MB)…"
        case .verifying: return "Comprobando la instalación…"
        }
    }
}

enum VoiceSetupError: LocalizedError {
    case environmentFailed(String)
    case packageInstallFailed(String)
    case portablePythonFailed(String)
    case downloadFailed(String)
    case verificationFailed(String)

    var errorDescription: String? {
        switch self {
        case .environmentFailed(let detail):
            return "No se pudo crear el entorno de voz. \(detail)"
        case .packageInstallFailed(let detail):
            return "No se pudieron instalar Edge Neural y Piper. Revisa la conexión a Internet e inténtalo de nuevo. \(detail)"
        case .portablePythonFailed(let detail):
            return "No se pudo preparar Python 3.13 para la voz. Revisa la conexión a Internet e inténtalo de nuevo. \(detail)"
        case .downloadFailed(let detail):
            return "No se pudo descargar la voz local. Revisa la conexión a Internet e inténtalo de nuevo. \(detail)"
        case .verificationFailed(let detail):
            return "La instalación de la voz no quedó completa. \(detail)"
        }
    }
}

struct VoiceSetupResult: Equatable {
    let python: String
    let model: String
}

struct VoiceEnvironmentPaths: Equatable {
    let support: URL

    init(support: URL = AppPaths.appSupport) {
        self.support = support
    }

    var venv: URL { support.appendingPathComponent("venv", isDirectory: true) }
    var python: URL { venv.appendingPathComponent("bin/python3") }
    var voices: URL { support.appendingPathComponent("voices", isDirectory: true) }
    var model: URL { voices.appendingPathComponent("es_MX-claude-high.onnx") }
    var modelConfig: URL { voices.appendingPathComponent("es_MX-claude-high.onnx.json") }
    var modelDownload: URL { voices.appendingPathComponent("es_MX-claude-high.onnx.download") }
    var modelConfigDownload: URL { voices.appendingPathComponent("es_MX-claude-high.onnx.json.download") }
    var portableHome: URL { support.appendingPathComponent("python", isDirectory: true) }
    var portablePython: URL { portableHome.appendingPathComponent("bin/python3") }
    var portableArchive: URL { support.appendingPathComponent("python-portable.tar.gz") }
    var portableStaging: URL { support.appendingPathComponent("python-portable-staging", isDirectory: true) }
}

/// Prepares the environment required by Edge Neural and Piper. The installer
/// is built from closures so tests can simulate every process and download.
struct VoiceInstaller {
    typealias Runner = (_ executable: String, _ arguments: [String], _ timeout: TimeInterval) throws -> String
    typealias Downloader = (_ source: URL, _ destination: URL) throws -> Void

    static let modelSource = URL(string: "https://huggingface.co/rhasspy/piper-voices/resolve/main/es/es_MX/claude/high/es_MX-claude-high.onnx")!
    static let modelConfigSource = URL(string: "https://huggingface.co/rhasspy/piper-voices/resolve/main/es/es_MX/claude/high/es_MX-claude-high.onnx.json")!

    /// A relocatable CPython used only when no installed Python can install
    /// Piper's onnxruntime dependency (for example Python 3.15 or Intel 3.14).
    struct PortablePythonSpec: Equatable {
        let version: String
        let url: URL
        let sha256: String
    }

    static var portablePythonSpec: PortablePythonSpec {
#if arch(arm64)
        PortablePythonSpec(
            version: "3.13.18",
            url: URL(string: "https://github.com/astral-sh/python-build-standalone/releases/download/20261215/cpython-3.13.18%2B20261215-aarch64-apple-darwin-install_only_stripped.tar.gz")!,
            sha256: "d48c41b0e03bb060c3a87e18b00e4b1947671fb0286fa6c9066e1637f40c82c8"
        )
#else
        PortablePythonSpec(
            version: "3.13.18",
            url: URL(string: "https://github.com/astral-sh/python-build-standalone/releases/download/20261215/cpython-3.13.18%2B20261215-x86_64-apple-darwin-install_only_stripped.tar.gz")!,
            sha256: "f42a1c210e73a27dcbecb5bafc0ef6733b5d9f2606c73fc714ecef3e3428cfc0"
        )
#endif
    }

    static let baseProbeScript = "import platform, sys, venv, ensurepip; print('%d.%d %s' % (sys.version_info[0], sys.version_info[1], platform.machine()))"
    static let environmentProbeScript = "import platform, sys; print('%d.%d %s' % (sys.version_info[0], sys.version_info[1], platform.machine()))"
    static let importScript = "import edge_tts, piper"

    let paths: VoiceEnvironmentPaths
    var basePythons: () -> [String]
    var portablePython: PortablePythonSpec
    var run: Runner
    var download: Downloader
    var progress: (VoiceSetupStage) -> Void

    init(
        paths: VoiceEnvironmentPaths,
        basePythons: @escaping () -> [String],
        portablePython: PortablePythonSpec = VoiceInstaller.portablePythonSpec,
        run: @escaping Runner,
        download: @escaping Downloader,
        progress: @escaping (VoiceSetupStage) -> Void = { _ in }
    ) {
        self.paths = paths
        self.basePythons = basePythons
        self.portablePython = portablePython
        self.run = run
        self.download = download
        self.progress = progress
    }

    static func live(
        paths: VoiceEnvironmentPaths = VoiceEnvironmentPaths(),
        configuredPythons: [String] = []
    ) -> VoiceInstaller {
        VoiceInstaller(
            paths: paths,
            basePythons: { discoverPythonCandidates(configured: configuredPythons) },
            run: { executable, arguments, timeout in
                try runProcess(executable: executable, arguments: arguments, timeout: timeout)
            },
            download: { source, destination in
                _ = try runProcess(
                    executable: "/usr/bin/curl",
                    arguments: [
                        "--location", "--fail", "--silent", "--show-error",
                        "--connect-timeout", "20", "--retry", "2",
                        "--output", destination.path, source.absoluteString
                    ],
                    timeout: 600
                )
            }
        )
    }

    struct PythonProbe: Equatable {
        let major: Int
        let minor: Int
        let machine: String
    }

    static var hostArchitecture: String {
#if arch(arm64)
        return "arm64"
#elseif arch(x86_64)
        return "x86_64"
#else
        return "arm64"
#endif
    }

    static func parsePythonProbe(_ output: String) -> PythonProbe? {
        for rawLine in output.split(whereSeparator: { $0.isNewline }).reversed() {
            let parts = rawLine.trimmingCharacters(in: .whitespaces).split(separator: " ")
            guard parts.count == 2 else { continue }
            let version = parts[0].split(separator: ".")
            guard version.count == 2,
                  let major = Int(version[0]),
                  let minor = Int(version[1]) else { continue }
            return PythonProbe(major: major, minor: minor, machine: String(parts[1]))
        }
        return nil
    }

    static func isCompatible(_ probe: PythonProbe) -> Bool {
        probe.major == 3 && probe.minor >= 9 && probe.machine == hostArchitecture
    }

    /// Python installations the app can use to create the voice environment.
    /// Executable paths only, in preference order, without duplicates.
    static func discoverPythonCandidates(
        configured: [String] = [],
        fileManager: FileManager = .default
    ) -> [String] {
        var candidates = configured
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        candidates += [
            "/opt/homebrew/bin/python3",
            "/usr/local/bin/python3",
            "/Library/Frameworks/Python.framework/Versions/Current/bin/python3"
        ]

        let versionsDirectory = URL(
            fileURLWithPath: "/Library/Frameworks/Python.framework/Versions",
            isDirectory: true
        )
        if let versions = try? fileManager.contentsOfDirectory(atPath: versionsDirectory.path) {
            let sorted = versions
                .filter { $0 != "Current" }
                .sorted { versionIsNewer($0, $1) }
            candidates += sorted.map {
                versionsDirectory.appendingPathComponent($0)
                    .appendingPathComponent("bin/python3").path
            }
        }

        // The shim at /usr/bin/python3 only works when the command line tools
        // exist; checking their own Python avoids triggering an install dialog.
        candidates.append("/Library/Developer/CommandLineTools/usr/bin/python3")

        var seen = Set<String>()
        return candidates.filter { path in
            guard fileManager.isExecutableFile(atPath: path) else { return false }
            // Avoid the /usr/bin/python3 shim when invoking it would trigger
            // the system's developer tools installation dialog.
            if skipPythonShim(path, fileManager: fileManager) { return false }
            let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
            return seen.insert(standardized).inserted
        }
    }

    static let commandLineToolsPython = "/Library/Developer/CommandLineTools/usr/bin/python3"

    static func skipPythonShim(_ path: String, fileManager: FileManager = .default) -> Bool {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        return standardized == "/usr/bin/python3"
            && !fileManager.isExecutableFile(atPath: commandLineToolsPython)
    }

    private static func versionIsNewer(_ lhs: String, _ rhs: String) -> Bool {
        let left = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let right = rhs.split(separator: ".").map { Int($0) ?? 0 }
        for (a, b) in zip(left, right) where a != b { return a > b }
        if left.count != right.count { return left.count > right.count }
        return lhs > rhs
    }

    var isModelInstalled: Bool {
        Self.isModelValid(at: paths.model, config: paths.modelConfig)
    }

    static func isModelValid(
        at model: URL,
        config: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard let attributes = try? fileManager.attributesOfItem(atPath: model.path),
              let size = attributes[.size] as? NSNumber,
              size.int64Value > 1_000_000,
              let data = try? Data(contentsOf: config),
              !data.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: data),
              object is [String: Any] else { return false }
        return true
    }

    func prepare() throws -> VoiceSetupResult {
        let fm = FileManager.default
        try fm.createDirectory(at: paths.support, withIntermediateDirectories: true)

        var environmentReady = false
        if compatiblePython(paths.python.path, script: Self.environmentProbeScript),
           packagesAvailable() {
            progress(.installingPackages)
            environmentReady = true
        }
        if !environmentReady {
            try prepareEnvironment()
        }

        if !isModelInstalled {
            progress(.downloadingVoice)
            try installModel()
        }

        progress(.verifying)
        guard isModelInstalled, packagesAvailable() else {
            throw VoiceSetupError.verificationFailed("El entorno o la voz local no responden.")
        }
        return VoiceSetupResult(python: paths.python.path, model: paths.model.path)
    }

    private struct BaseCandidate {
        let path: String
        let probe: PythonProbe
    }

    /// Tries each compatible local Python in preference order. New Python
    /// releases can lack an onnxruntime wheel for Piper; in that case another
    /// installed Python may work, and otherwise a private portable Python 3.13
    /// is downloaded so the user does not have to install one manually.
    private func prepareEnvironment() throws {
        progress(.findingPython)
        for candidate in compatibleBasePythons() {
            do {
                try installEnvironment(with: candidate.path)
                return
            } catch {
                if Self.isNetworkFailure(error) { throw error }
                try? FileManager.default.removeItem(at: paths.venv)
            }
        }

        let portable = try installPortablePython()
        do {
            try installEnvironment(with: portable.path)
        } catch {
            try? FileManager.default.removeItem(at: paths.venv)
            throw error
        }
    }

    private func installEnvironment(with basePython: String) throws {
        try createEnvironment(with: basePython)
        progress(.installingPackages)
        try installPackages()
        guard packagesAvailable() else {
            throw VoiceSetupError.packageInstallFailed("Edge Neural y Piper no quedaron instalados.")
        }
    }

    private func compatibleBasePythons() -> [BaseCandidate] {
        let fm = FileManager.default
        let venvPath = paths.venv.standardizedFileURL.path
        var found: [BaseCandidate] = []
        for path in basePythons() {
            let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, fm.isExecutableFile(atPath: trimmed) else { continue }
            let standardized = URL(fileURLWithPath: trimmed).standardizedFileURL.path
            if standardized == venvPath || standardized.hasPrefix(venvPath + "/") { continue }
            if Self.skipPythonShim(trimmed, fileManager: fm) { continue }
            guard let output = try? run(trimmed, ["-c", Self.baseProbeScript], 15),
                  let probe = Self.parsePythonProbe(output),
                  Self.isCompatible(probe) else { continue }
            found.append(BaseCandidate(path: trimmed, probe: probe))
        }
        return Self.preferredBaseOrder(found)
    }

    private static func isPreferredPython(_ probe: PythonProbe) -> Bool {
        guard probe.major == 3 else { return false }
        if (9...13).contains(probe.minor) { return true }
        return probe.minor == 14 && probe.machine == "arm64"
    }

    private static func preferredBaseOrder(_ candidates: [BaseCandidate]) -> [BaseCandidate] {
        let preferred = candidates.filter { isPreferredPython($0.probe) }
        let remaining = candidates.filter { !isPreferredPython($0.probe) }
        return preferred + remaining
    }

    private func createEnvironment(with basePython: String) throws {
        let fm = FileManager.default
        progress(.creatingEnvironment)
        var arguments = ["-m", "venv"]
        if fm.fileExists(atPath: paths.venv.path) {
            arguments.append("--clear")
        }
        arguments.append(paths.venv.path)
        do {
            _ = try run(basePython, arguments, 180)
        } catch {
            throw VoiceSetupError.environmentFailed(Self.detail(error))
        }
        guard compatiblePython(paths.python.path, script: Self.environmentProbeScript) else {
            throw VoiceSetupError.environmentFailed("El entorno se creó, pero Python no responde como la versión 3.9 o posterior.")
        }
    }

    private func installPackages() throws {
        do {
            _ = try run(
                paths.python.path,
                [
                    "-m", "pip", "install",
                    "--disable-pip-version-check",
                    "--no-cache-dir",
                    "--quiet",
                    "--retries", "1",
                    "--timeout", "30",
                    "edge-tts>=7,<8",
                    "piper-tts>=1.3,<2"
                ],
                600
            )
        } catch {
            throw VoiceSetupError.packageInstallFailed(Self.detail(error))
        }
    }

    private func installPortablePython() throws -> URL {
        let fm = FileManager.default
        if compatiblePython(paths.portablePython.path, script: Self.environmentProbeScript) {
            return paths.portablePython
        }
        progress(.downloadingPython)
        let spec = portablePython
        let archive = paths.portableArchive
        let staging = paths.portableStaging
        try? fm.removeItem(at: archive)
        try? fm.removeItem(at: staging)
        defer {
            try? fm.removeItem(at: archive)
            try? fm.removeItem(at: staging)
        }

        do {
            try download(spec.url, archive)
        } catch {
            throw VoiceSetupError.portablePythonFailed(Self.detail(error))
        }

        do {
            guard try Self.sha256Hex(of: archive) == spec.sha256.lowercased() else {
                throw VoiceSetupError.portablePythonFailed("El archivo descargado no coincide con la versión esperada.")
            }
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            _ = try run("/usr/bin/tar", ["-xzf", archive.path, "-C", staging.path], 180)
        } catch let error as VoiceSetupError {
            throw error
        } catch {
            throw VoiceSetupError.portablePythonFailed(Self.detail(error))
        }

        let extracted = staging.appendingPathComponent("python", isDirectory: true)
        let extractedPython = extracted.appendingPathComponent("bin/python3")
        guard compatiblePython(extractedPython.path, script: Self.environmentProbeScript) else {
            throw VoiceSetupError.portablePythonFailed("El Python descargado no responde como la versión \(spec.version).")
        }
        do {
            try? fm.removeItem(at: paths.portableHome)
            try fm.createDirectory(at: paths.support, withIntermediateDirectories: true)
            try fm.moveItem(at: extracted, to: paths.portableHome)
        } catch {
            throw VoiceSetupError.portablePythonFailed("No se pudo guardar Python en Application Support. \(Self.detail(error))")
        }
        guard compatiblePython(paths.portablePython.path, script: Self.environmentProbeScript) else {
            throw VoiceSetupError.portablePythonFailed("El Python descargado no se pudo ejecutar desde Application Support.")
        }
        return paths.portablePython
    }

    private static func isNetworkFailure(_ error: Error) -> Bool {
        let message = error.localizedDescription.lowercased()
        let markers = [
            "failed to establish a new connection",
            "temporary failure in name resolution",
            "read timed out",
            "newconnectionerror",
            "connecttimeouterror",
            "proxyerror",
            "could not resolve host",
            "nodename nor servname provided",
            "network is unreachable",
            "connection refused",
            "connection timed out",
            "certificate verify failed",
            "sslerror",
            "max retries exceeded"
        ]
        return markers.contains { message.contains($0) }
    }

    static func sha256Hex(of file: URL) throws -> String {
        let data = try Data(contentsOf: file)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func compatiblePython(_ path: String, script: String) -> Bool {
        guard FileManager.default.isExecutableFile(atPath: path),
              let output = try? run(path, ["-c", script], 15),
              let probe = Self.parsePythonProbe(output) else { return false }
        return Self.isCompatible(probe)
    }

    private func packagesAvailable() -> Bool {
        (try? run(paths.python.path, ["-c", Self.importScript], 30)) != nil
    }

    private func installModel() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: paths.voices, withIntermediateDirectories: true)
        try? fm.removeItem(at: paths.modelDownload)
        try? fm.removeItem(at: paths.modelConfigDownload)
        do {
            try download(Self.modelSource, paths.modelDownload)
            try download(Self.modelConfigSource, paths.modelConfigDownload)
        } catch {
            try? fm.removeItem(at: paths.modelDownload)
            try? fm.removeItem(at: paths.modelConfigDownload)
            throw VoiceSetupError.downloadFailed(Self.detail(error))
        }
        guard Self.isModelValid(at: paths.modelDownload, config: paths.modelConfigDownload) else {
            try? fm.removeItem(at: paths.modelDownload)
            try? fm.removeItem(at: paths.modelConfigDownload)
            throw VoiceSetupError.downloadFailed("Los archivos descargados no son una voz válida.")
        }
        do {
            try? fm.removeItem(at: paths.model)
            try? fm.removeItem(at: paths.modelConfig)
            try fm.moveItem(at: paths.modelDownload, to: paths.model)
            try fm.moveItem(at: paths.modelConfigDownload, to: paths.modelConfig)
        } catch {
            try? fm.removeItem(at: paths.modelDownload)
            try? fm.removeItem(at: paths.modelConfigDownload)
            throw VoiceSetupError.downloadFailed(Self.detail(error))
        }
    }

    private enum ProcessFailure: LocalizedError {
        case failed(String, String)

        var errorDescription: String? {
            switch self {
            case .failed(let executable, let detail):
                return "El comando \(URL(fileURLWithPath: executable).lastPathComponent) falló: \(detail)"
            }
        }
    }

    private static func runProcess(
        executable: String,
        arguments: [String],
        timeout: TimeInterval
    ) throws -> String {
        let fm = FileManager.default
        let log = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("prisma-voz-\(UUID().uuidString).log")
        guard fm.createFile(atPath: log.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: log) else {
            throw ProcessFailure.failed(executable, "No se pudo guardar la salida del comando.")
        }
        defer { try? fm.removeItem(at: log) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = handle
        process.standardError = handle
        var environment = ProcessInfo.processInfo.environment
        environment["PIP_DISABLE_PIP_VERSION_CHECK"] = "1"
        process.environment = environment

        do {
            try process.run()
        } catch {
            try? handle.close()
            throw ProcessFailure.failed(executable, error.localizedDescription)
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            usleep(50_000)
        }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            try? handle.close()
            throw ProcessFailure.failed(executable, "agotó el tiempo de espera.")
        }
        process.waitUntilExit()
        try? handle.close()

        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        guard process.terminationStatus == 0 else {
            throw ProcessFailure.failed(
                executable,
                "código \(process.terminationStatus). \(output)"
            )
        }
        return output
    }

    private static func detail(_ error: Error) -> String {
        detail(error.localizedDescription)
    }

    private static func detail(_ text: String) -> String {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "Sin más detalles." }
        let limit = 600
        if cleaned.count > limit {
            return "…" + String(cleaned.suffix(limit))
        }
        return cleaned
    }
}

/// Runs VoiceInstaller away from the main thread and publishes its progress
/// for Ajustes.
final class VoiceSetupController: ObservableObject {
    enum State: Equatable {
        case idle
        case running(VoiceSetupStage)
        case failed(String)

        var isRunning: Bool {
            if case .running = self { return true }
            return false
        }
    }

    @Published private(set) var state: State = .idle
    var onReady: ((String, String) -> Void)?

    private let paths: VoiceEnvironmentPaths
    private let configuredPythons: () -> [String]
    private let queue = DispatchQueue(label: "com.newton.prisma.voz", qos: .userInitiated)

    init(
        paths: VoiceEnvironmentPaths = VoiceEnvironmentPaths(),
        configuredPythons: @escaping () -> [String] = { [] }
    ) {
        self.paths = paths
        self.configuredPythons = configuredPythons
    }

    func prepare() {
        guard !state.isRunning else { return }
        let configured = configuredPythons()
        state = .running(.findingPython)
        queue.async { [weak self] in
            guard let self else { return }
            var installer = VoiceInstaller.live(paths: self.paths, configuredPythons: configured)
            installer.progress = { [weak self] stage in
                DispatchQueue.main.async {
                    guard let self, self.state.isRunning else { return }
                    self.state = .running(stage)
                }
            }
            do {
                let result = try installer.prepare()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.onReady?(result.python, result.model)
                    self.state = .idle
                }
            } catch {
                let message = error.localizedDescription
                DispatchQueue.main.async { [weak self] in
                    self?.state = .failed(message)
                }
            }
        }
    }
}
