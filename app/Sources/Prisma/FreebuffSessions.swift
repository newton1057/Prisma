import Foundation

/// Freebuff, the free build of Codebuff, ships no lifecycle hooks. Prisma reads
/// the files the CLI already keeps under its config directory instead: one
/// folder per chat with `log.jsonl` (turn markers and the CLI's own process id)
/// and `chat-messages.json` (the conversation). Nothing there is ever written.
enum FreebuffSessions {
    struct Chat: Equatable {
        /// Chat folder, unique per conversation.
        let id: String
        /// Project folder the conversation belongs to.
        let project: String
        let directory: URL
        /// Process of the CLI window that owns the conversation.
        let pid: Int32
        /// A turn is running: the orb keeps thinking until the chat finishes.
        let working: Bool
        /// Newest finish marker, used to speak each completed turn exactly once.
        let finishMarker: String?
        let modified: Date
    }

    /// File in Prisma's support folder that switches Freebuff detection off.
    static let disabledFile = "freebuff.disabled"

    struct LogState: Equatable {
        var pid: Int32?
        var working = false
        var finishMarker: String?
        var lastTimestamp: String?
    }

    /// `FREEBUFF_CONFIG_DIR` when it is absolute, as the CLI requires;
    /// `~/.config/manicode` otherwise.
    static func configRoot(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        if let custom = environment["FREEBUFF_CONFIG_DIR"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           custom.hasPrefix("/") {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return home.appendingPathComponent(".config/manicode", isDirectory: true)
    }

    /// Lines the CLI writes when a turn begins, including the subagent steps of
    /// a running turn.
    static func isTurnStart(_ message: String) -> Bool {
        message.hasPrefix("[send-message]")
            || message.hasPrefix("[message-queue] Processing next message")
            || message.hasPrefix("Start agent ")
    }

    /// Lines that end a turn: a normal answer, an Escape and a closed session.
    static func isTurnFinish(_ message: String) -> Bool {
        message.hasPrefix("Main prompt finished")
            || message.contains("[response interrupted]")
            || message.contains("Freebuff session over")
    }

    /// The newest pid and whether the turn is still running. Markers are
    /// compared by position, so a subagent step after the finish line does not
    /// bring a finished turn back to life.
    static func parseLog(_ text: String) -> LogState {
        var state = LogState()
        var lastStart = -1
        var lastFinish = -1
        var index = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            index += 1
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let pid = object["pid"] as? Int, pid > 1 {
                state.pid = Int32(clamping: pid)
            } else if let raw = object["pid"] as? String, let pid = Int32(raw), pid > 1 {
                state.pid = pid
            }
            if let timestamp = object["timestamp"] as? String { state.lastTimestamp = timestamp }
            guard let message = object["msg"] as? String else { continue }
            if isTurnStart(message) { lastStart = index }
            if isTurnFinish(message) {
                lastFinish = index
                let stamp = object["timestamp"] as? String ?? ""
                state.finishMarker = "\(stamp)|\(message)"
            }
        }
        state.working = lastStart > lastFinish
        // The last finish belongs to a turn that a newer start has already left.
        if state.working { state.finishMarker = nil }
        return state
    }

    /// Every live conversation under `<config>/projects/<project>/chats/<id>`.
    /// Folders untouched for `maxAge` are skipped so history stays history.
    static func chats(
        root: URL,
        now: Date = Date(),
        maxAge: TimeInterval = 12 * 3600,
        alive: (Int32) -> Bool = processIsAlive
    ) -> [Chat] {
        let fm = FileManager.default
        let projects = root.appendingPathComponent("projects", isDirectory: true)
        guard let projectDirs = try? fm.contentsOfDirectory(
            at: projects,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var result: [Chat] = []
        for project in projectDirs {
            let chats = project.appendingPathComponent("chats", isDirectory: true)
            guard let chatDirs = try? fm.contentsOfDirectory(
                at: chats,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for directory in chatDirs {
                guard let modified = (try? fm.attributesOfItem(atPath: directory.path))?[.modificationDate] as? Date,
                      now.timeIntervalSince(modified) < maxAge,
                      fm.fileExists(atPath: directory.appendingPathComponent("chat-messages.json").path),
                      let log = tail(of: directory.appendingPathComponent("log.jsonl")) else { continue }
                let state = parseLog(log)
                guard let pid = state.pid, alive(pid) else { continue }
                result.append(Chat(
                    id: directory.lastPathComponent,
                    project: project.lastPathComponent,
                    directory: directory,
                    pid: pid,
                    working: state.working,
                    finishMarker: state.finishMarker,
                    modified: modified
                ))
            }
        }
        return result
    }

    /// Last `bytes` of a file, the only part that changes as a turn runs.
    static func tail(of url: URL, bytes: UInt64 = 16_384) -> String? {
        guard let handle = FileHandle(forReadingAtPath: url.path) else { return nil }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: end > bytes ? end - bytes : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        // A line cut by the tail fails to parse as JSON and is skipped.
        return String(decoding: data, as: UTF8.self)
    }

    static func replyText(in directory: URL) -> String? {
        let file = directory.appendingPathComponent("chat-messages.json")
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        return replyText(fromMessages: data)
    }

    /// The last assistant message of the conversation, reduced to what is worth
    /// hearing: its `<ForPrisma>` block, which Freebuff is not asked for, or its
    /// opening sentences. Reading a whole answer aloud would take minutes.
    static func replyText(fromMessages data: Data) -> String? {
        guard let messages = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        for message in messages.reversed() {
            let variant = message["variant"] as? String ?? ""
            guard variant == "ai" || variant == "assistant" || variant == "agent" else { continue }
            guard let text = text(from: message["content"]),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            return spokenText(forMessage: text)
        }
        return nil
    }

    static func spokenText(forMessage text: String) -> String {
        if let block = forPrismaBlock(in: text) { return block }
        return openingSentences(text)
    }

    /// The first sentences of a message, capped at a word boundary so a long
    /// paragraph still makes a short notice.
    static func openingSentences(_ text: String, count: Int = 2, maxChars: Int = 320) -> String {
        let pattern = #"(?<=[.!?…])\s+"#
        let sentences: [String]
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(text.startIndex..., in: text)
            let breaks = regex.matches(in: text, range: range).compactMap { Range($0.range, in: text) }
            var pieces: [String] = []
            var start = text.startIndex
            for gap in breaks {
                pieces.append(String(text[start..<gap.lowerBound]))
                start = gap.upperBound
            }
            pieces.append(String(text[start...]))
            sentences = pieces
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        } else {
            sentences = [text.trimmingCharacters(in: .whitespacesAndNewlines)]
        }
        var result = sentences.prefix(max(1, count)).joined(separator: " ")
        if result.count > maxChars {
            let cut = result.prefix(maxChars)
            if let space = cut.lastIndex(of: " ") {
                result = String(cut[..<space])
            } else {
                result = String(cut)
            }
            result = result.trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return result
    }

    /// A message carries its text either as a string or as text blocks.
    private static func text(from content: Any?) -> String? {
        if let text = content as? String { return text }
        if let blocks = content as? [[String: Any]] {
            let joined = blocks.compactMap { block -> String? in
                guard block["type"] as? String == "text" else { return nil }
                return block["text"] as? String
            }.joined(separator: "\n")
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    static func forPrismaBlock(in text: String) -> String? {
        let pattern = #"<\s*ForPri(?:s)?ma\s*>([\s\S]*?)(?:<\s*/\s*ForPri(?:s)?ma\s*>|$)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let block = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
        return block.isEmpty ? nil : block
    }

    static func processIsAlive(_ pid: Int32) -> Bool {
        guard pid > 1 else { return false }
        return kill(pid, 0) == 0 || errno == EPERM
    }
}
