import Foundation
import FoundationModels

/// Rewrites a transcript with a language model and checks the result. When no
/// model can be trusted with it, the speaker's own words are returned without
/// fillers: a message is never lost or replaced by an invention.
struct TalkRefiner {
    struct Result: Equatable {
        var text: String
        var source: Source
    }

    enum Source: String, Equatable {
        case apple
        case claude
        /// Rules only: no model was available or its rewrite was rejected.
        case rules
    }

    /// Whether Apple's on-device model can be used, for Ajustes.
    enum AppleStatus: Equatable {
        case ready
        case unsupported
        case disabled
        case downloading

        var warning: String? {
            switch self {
            case .ready:
                return nil
            case .unsupported:
                return "Este Mac no admite Apple Intelligence. Prisma solo quitará muletillas y repeticiones, salvo que elijas Claude."
            case .disabled:
                return "Apple Intelligence está desactivado. Actívalo en Ajustes del Sistema; mientras tanto Prisma solo quitará muletillas y repeticiones."
            case .downloading:
                return "El modelo de Apple Intelligence todavía se está descargando. Mientras tanto Prisma solo quitará muletillas y repeticiones."
            }
        }
    }

    static var appleStatus: AppleStatus {
        guard #available(macOS 26.0, *) else { return .unsupported }
        switch SystemLanguageModel.default.availability {
        case .available: return .ready
        case .unavailable(.appleIntelligenceNotEnabled): return .disabled
        case .unavailable(.modelNotReady): return .downloading
        case .unavailable: return .unsupported
        }
    }

    /// Loads the model while the user is still talking.
    static func warmUp(spanish: Bool) {
        guard #available(macOS 26.0, *), appleStatus == .ready else { return }
        AppleRewriter.session(spanish: spanish).prewarm()
    }

    var claude: ClaudeRewriter?
    /// Replaceable so the fallback order can be tested without models.
    var apple: (_ transcript: String, _ spanish: Bool) async -> String? = { transcript, spanish in
        guard #available(macOS 26.0, *), TalkRefiner.appleStatus == .ready else { return nil }
        return await AppleRewriter.rewrite(transcript, spanish: spanish)
    }

    func refine(_ raw: String, spanish: Bool) async -> Result {
        let transcript = TalkText.withTechnicalTerms(raw, spanish: spanish)
        let plain = TalkText.withoutFillers(transcript)
        // One or two words have nothing to condense.
        guard TalkText.words(plain).count > 2 else { return Result(text: plain, source: .rules) }

        if let claude, let text = await claude.rewrite(transcript, spanish: spanish) {
            return Result(text: text, source: .claude)
        }
        if let text = await apple(transcript, spanish) {
            return Result(text: text, source: .apple)
        }
        return Result(text: plain, source: .rules)
    }
}

/// Apple's on-device model: private, free and about a second.
@available(macOS 26.0, *)
private enum AppleRewriter {
    static func session(spanish: Bool) -> LanguageModelSession {
        // Rewriting what the user said is a content transformation: the
        // default guardrails would refuse ordinary phrases ("mata el proceso").
        LanguageModelSession(
            model: SystemLanguageModel(guardrails: .permissiveContentTransformations),
            instructions: TalkText.instructions(spanish: spanish)
        )
    }

    static func rewrite(_ transcript: String, spanish: Bool) async -> String? {
        let session = session(spanish: spanish)
        let options = GenerationOptions(sampling: .greedy)
        do {
            var prompt = TalkText.prompt(for: transcript, spanish: spanish)
            for _ in 0 ..< 2 {
                let text = TalkText.sanitized(try await session.respond(to: prompt, options: options).content)
                switch TalkText.review(text, of: transcript) {
                case .faithful:
                    return text
                case .missing(let part):
                    prompt = TalkText.repairPrompt(missing: part, transcript: transcript, spanish: spanish)
                case .unrelated:
                    return nil
                }
            }
        } catch {
            return nil
        }
        return nil
    }
}

/// Claude through the Claude Code CLI and the user's own session. It runs
/// without tools, settings, hooks or saved sessions, so a dictation cannot do
/// anything and never shows up as an agent session in Prisma.
struct ClaudeRewriter {
    /// Resolved on a background thread: finding the CLI may start a shell.
    var executable: () -> String?
    var timeout: TimeInterval = 12

    static let arguments = [
        "-p", "--model", "haiku", "--tools", "", "--setting-sources", "", "--strict-mcp-config",
        "--no-session-persistence", "--disable-slash-commands"
    ]

    func rewrite(_ transcript: String, spanish: Bool) async -> String? {
        let output = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: run(
                    TalkText.prompt(for: transcript, spanish: spanish),
                    instructions: TalkText.instructions(spanish: spanish)
                ))
            }
        }
        guard let output else { return nil }
        let text = TalkText.sanitized(output)
        return TalkText.review(text, of: transcript) == .faithful ? text : nil
    }

    private func run(_ prompt: String, instructions: String) -> String? {
        guard let executable = executable() else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = Self.arguments + ["--system-prompt", instructions]
        // An empty folder: no project instructions reach the model.
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("prisma-talk-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        process.currentDirectoryURL = folder

        // The dictation goes through stdin, not through arguments that any
        // process on the Mac could list.
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }

        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        try? input.fileHandleForWriting.write(contentsOf: Data(prompt.utf8))
        try? input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
