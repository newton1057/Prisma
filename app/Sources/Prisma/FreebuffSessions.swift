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
        /// Newest finish of a turn, used to speak each completed turn once.
        let finish: Finish?
        /// When the newest turn began, to tell its reply from an older one.
        let turnStartedAt: Date?
        let modified: Date
    }

    /// The end of a turn as the log records it.
    struct Finish: Equatable {
        /// Timestamp and message of the finish line: unique per turn.
        let marker: String
        let date: Date?
        /// A normal answer is spoken; an Escape, failure or closed session is not.
        let completed: Bool
    }

    /// File in Prisma's support folder that switches Freebuff detection off.
    static let disabledFile = "freebuff.disabled"

    /// What the log says so far. Built line by line, so a log can be read
    /// incrementally as the CLI appends to it.
    struct LogState: Equatable {
        var pid: Int32?
        var working = false
        var finish: Finish?
        var turnStartedAt: Date?
        var lastTimestamp: String?

        mutating func apply(line: Substring) {
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            if let pid = object["pid"] as? Int, pid > 1 {
                self.pid = Int32(clamping: pid)
            } else if let raw = object["pid"] as? String, let pid = Int32(raw), pid > 1 {
                self.pid = pid
            }
            let stamp = object["timestamp"] as? String
            if let stamp { lastTimestamp = stamp }
            guard let message = object["msg"] as? String else { return }
            if FreebuffSessions.isTurnFailure(message) {
                guard working else { return }
                working = false
                finish = Finish(
                    marker: "\(stamp ?? "")|\(message)",
                    date: stamp.flatMap(FreebuffSessions.date(from:)),
                    completed: false
                )
            } else if FreebuffSessions.isTurnStart(message) {
                // Subagent steps keep the same turn going; only the first start
                // of a turn dates it.
                if !working { turnStartedAt = stamp.flatMap(FreebuffSessions.date(from:)) }
                working = true
                finish = nil
            } else if FreebuffSessions.isTurnFinish(message) {
                // The CLI also logs a closed free session when it starts or
                // sits idle; it only ends a turn that is actually running.
                let completed = message.hasPrefix("Main prompt finished")
                guard working || completed else { return }
                working = false
                finish = Finish(
                    marker: "\(stamp ?? "")|\(message)",
                    date: stamp.flatMap(FreebuffSessions.date(from:)),
                    completed: completed
                )
            }
        }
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

    /// Error or abort lines emitted under `[send-message]` or by the SDK run
    /// loop; they end an active turn silently instead of starting one.
    static func isTurnFailure(_ message: String) -> Bool {
        message.hasPrefix("[send-message] prepareUserMessage failed")
            || message.hasPrefix("[send-message] Validation")
            || message.hasPrefix("[send-message] Failed to create Codebuff client")
            || message.hasPrefix("[send-message] No Codebuff client available")
            || message.hasPrefix("[send-message] Ignoring error after abort")
            || message.hasPrefix("[send-message] Chain still in progress")
            || message.hasPrefix("SDK client.run() failed")
    }

    /// Lines the CLI writes when a turn begins, including the subagent steps of
    /// a running turn.
    static func isTurnStart(_ message: String) -> Bool {
        guard !isTurnFailure(message) else { return false }
        return message.hasPrefix("[send-message]")
            || message.hasPrefix("[message-queue] Processing next message")
            || message.hasPrefix("Start agent ")
    }

    /// Lines that end a turn: a normal answer, an Escape and a closed session.
    static func isTurnFinish(_ message: String) -> Bool {
        message.hasPrefix("Main prompt finished")
            || message.contains("[response interrupted]")
            || message.contains("Freebuff session over")
    }

    /// The whole log at once. Lines that are not JSON (a line cut by a partial
    /// read) are skipped.
    static func parseLog(_ text: String) -> LogState {
        var state = LogState()
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            state.apply(line: line)
        }
        return state
    }

    private static let isoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let isoPlain = ISO8601DateFormatter()

    static func date(from stamp: String) -> Date? {
        isoFractional.date(from: stamp) ?? isoPlain.date(from: stamp)
    }

    /// Reads each `log.jsonl` incrementally. Freebuff logs whole prompts and
    /// tool results on one line (often tens of kilobytes), so a fixed tail can
    /// hold no complete line at all; this keeps the parsed state per file and
    /// only parses what was appended since the previous scan.
    final class LogReader {
        private struct Entry {
            var offset: UInt64
            var remainder: Data
            var state: LogState
            var lastAccess: UInt64
        }

        /// Largest stretch read when a log is first seen. Older lines only
        /// matter for turns that ended long ago.
        private let initialWindow: UInt64
        private var entries: [String: Entry] = [:]
        private var accessClock: UInt64 = 0
        private let lock = NSLock()

        init(initialWindow: UInt64 = 4 << 20) {
            self.initialWindow = initialWindow
        }

        func state(of url: URL) -> LogState? {
            lock.lock()
            defer { lock.unlock() }
            guard let handle = FileHandle(forReadingAtPath: url.path) else {
                entries[url.path] = nil
                return nil
            }
            defer { try? handle.close() }
            guard let size = try? handle.seekToEnd() else { return nil }

            accessClock &+= 1
            var entry = entries[url.path]
            if let current = entry, current.offset > size { entry = nil }  // Rewritten or truncated.
            if entry == nil {
                let start = size > initialWindow ? size - initialWindow : 0
                entry = Entry(offset: start, remainder: Data(), state: LogState(), lastAccess: accessClock)
            }
            guard var entry else { return nil }
            entry.lastAccess = accessClock
            if entry.offset < size {
                try? handle.seek(toOffset: entry.offset)
                let data = (try? handle.readToEnd()) ?? Data()
                entry.offset += UInt64(data.count)
                var pending = entry.remainder
                pending.append(data)
                if let lastNewline = pending.lastIndex(of: 0x0A) {
                    let complete = pending[pending.startIndex..<lastNewline]
                    entry.remainder = Data(pending[pending.index(after: lastNewline)...])
                    for line in String(decoding: complete, as: UTF8.self)
                        .split(separator: "\n", omittingEmptySubsequences: true) {
                        entry.state.apply(line: line)
                    }
                } else {
                    entry.remainder = pending
                }
                // A runaway line without an end is dropped rather than kept.
                if entry.remainder.count > 8 << 20 { entry.remainder = Data() }
            }
            entries[url.path] = entry
            if entries.count > 256 {
                entries = entries.filter { FileManager.default.fileExists(atPath: $0.key) }
                if entries.count > 256 {
                    let keep = entries.sorted { $0.value.lastAccess > $1.value.lastAccess }.prefix(128)
                    entries = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
                }
            }
            return entry.state
        }
    }

    static let sharedReader = LogReader()

    /// Every live conversation under `<config>/projects/<project>/chats/<id>`.
    /// A window that has not sent a message yet has a log but no transcript;
    /// it still gets its waiting orb. Chats untouched for `maxAge` are skipped
    /// so history stays history.
    static func chats(
        root: URL,
        now: Date = Date(),
        maxAge: TimeInterval = 12 * 3600,
        reader: LogReader = sharedReader,
        alive: (Int32) -> Bool = processIsAlive
    ) -> [Chat] {
        let fm = FileManager.default
        let projects = root.appendingPathComponent("projects", isDirectory: true)
        guard let projectDirs = try? fm.contentsOfDirectory(
            at: projects,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        func modification(_ url: URL) -> Date? {
            (try? fm.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }

        var result: [Chat] = []
        for project in projectDirs {
            let chats = project.appendingPathComponent("chats", isDirectory: true)
            guard let chatDirs = try? fm.contentsOfDirectory(
                at: chats,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for directory in chatDirs {
                let log = directory.appendingPathComponent("log.jsonl")
                // Appending to the log does not touch the folder's own date.
                guard let logDate = modification(log) else { continue }
                let modified = [logDate,
                                modification(directory.appendingPathComponent("chat-messages.json")),
                                modification(directory)]
                    .compactMap { $0 }.max() ?? logDate
                guard now.timeIntervalSince(modified) < maxAge,
                      let state = reader.state(of: log),
                      let pid = state.pid, alive(pid) else { continue }
                result.append(Chat(
                    id: directory.lastPathComponent,
                    project: project.lastPathComponent,
                    directory: directory,
                    pid: pid,
                    working: state.working,
                    finish: state.finish,
                    turnStartedAt: state.turnStartedAt,
                    modified: modified
                ))
            }
        }
        return result
    }

    /// The reply of the newest turn, once the CLI has saved it.
    enum Reply: Equatable {
        /// The transcript does not hold this turn's finished answer yet.
        case pending
        /// The turn finished without anything worth saying.
        case silent
        case text(String)
    }

    static func reply(in directory: URL, turnStartedAt: Date? = nil) -> Reply {
        let file = directory.appendingPathComponent("chat-messages.json")
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return .pending }
        return reply(fromMessages: data, turnStartedAt: turnStartedAt)
    }

    /// The answer to the last user message, reduced to what is worth hearing:
    /// its `<ForPrisma>` block, or the opening sentences of its final text.
    /// Reading a whole answer aloud would take minutes.
    ///
    /// Freebuff keeps an answer's text in `blocks` (reasoning, text and tool
    /// calls in order) and leaves `content` empty; older builds and other
    /// shapes put the text in `content`.
    static func reply(fromMessages data: Data, turnStartedAt: Date? = nil) -> Reply {
        guard let messages = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return .pending
        }
        let lastUser = messages.lastIndex { ($0["variant"] as? String) == "user" } ?? -1
        guard let answer = messages.indices.reversed().first(where: { index in
            index > lastUser && isAssistant(messages[index])
        }).map({ messages[$0] }) else { return .pending }
        if (answer["isComplete"] as? Bool) == false { return .pending }
        // Answer ids carry the epoch milliseconds of their turn (created a few
        // milliseconds before `[send-message]`); an older answer means the new
        // turn has not been flushed to disk yet.
        if let started = turnStartedAt, let created = creationDate(of: answer),
           created < started.addingTimeInterval(-5) {
            return .pending
        }
        let runs = segments(of: answer)
        if let lastText = runs.last?.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines),
           lastText.hasSuffix("[response interrupted]") {
            return .silent
        }
        guard let text = spokenText(forSegments: runs) else { return .silent }
        return .text(text)
    }

    /// Convenience used by tests and callers that only need the words.
    static func replyText(fromMessages data: Data) -> String? {
        if case .text(let text) = reply(fromMessages: data) { return text }
        return nil
    }

    static func replyText(in directory: URL) -> String? {
        if case .text(let text) = reply(in: directory) { return text }
        return nil
    }

    private static func isAssistant(_ message: [String: Any]) -> Bool {
        let variant = message["variant"] as? String ?? ""
        guard variant == "ai" || variant == "assistant" || variant == "agent" else { return false }
        // System notices and mode dividers carry `variant: "ai"` with `sys-` /
        // `divider-` ids; they are never spoken replies.
        if let id = message["id"] as? String,
           id.hasPrefix("sys-") || id.hasPrefix("divider-") {
            return false
        }
        return true
    }

    private static func creationDate(of message: [String: Any]) -> Date? {
        guard let id = message["id"] as? String else { return nil }
        let parts = id.split(separator: "-")
        guard parts.count >= 2, let millis = Double(parts[1]), millis > 1_000_000_000_000 else { return nil }
        return Date(timeIntervalSince1970: millis / 1000)
    }

    /// The visible text of an answer in runs: a tool call or question between
    /// two texts starts a new run, so the last run is the final answer.
    /// Reasoning blocks are never spoken.
    static func segments(of message: [String: Any]) -> [[String]] {
        var runs: [[String]] = [[]]
        if let blocks = message["blocks"] as? [[String: Any]], !blocks.isEmpty {
            for block in blocks {
                if block["type"] as? String == "text" {
                    guard (block["textType"] as? String) != "reasoning" else { continue }
                    let text = (block["content"] as? String) ?? (block["text"] as? String) ?? ""
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        runs[runs.count - 1].append(text)
                    }
                } else if !(runs.last?.isEmpty ?? true) {
                    runs.append([])
                }
            }
        }
        if runs.allSatisfy({ $0.isEmpty }), let text = text(from: message["content"]),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            runs = [[text]]
        }
        return runs.filter { !$0.isEmpty }
    }

    static func spokenText(forSegments runs: [[String]]) -> String? {
        guard let lastRun = runs.last?.joined(separator: "\n") else { return nil }
        if let block = forPrismaBlock(in: lastRun) {
            let cleaned = cleanForVoice(block)
            return cleaned.isEmpty ? nil : cleaned
        }
        let lead = cleanForVoice(leadParagraph(lastRun))
        let final = openingSentences(lead)
        return final.isEmpty ? nil : final
    }

    static func spokenText(forMessage text: String) -> String {
        if let block = forPrismaBlock(in: text) {
            let cleaned = cleanForVoice(block)
            if !cleaned.isEmpty { return cleaned }
        }
        return openingSentences(cleanForVoice(leadParagraph(text)))
    }

    /// The first prose paragraph of a Markdown answer: headings, rules,
    /// tables and code fences before it are skipped, and a list or a blank
    /// line ends it.
    static func leadParagraph(_ text: String) -> String {
        func isStructure(_ line: String) -> Bool {
            line.hasPrefix("#") || line.hasPrefix("```") || line.hasPrefix("|")
                || line.hasPrefix("---") || line.hasPrefix("***") || line.hasPrefix(">")
        }
        func isListItem(_ line: String) -> Bool {
            line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ")
                || line.range(of: #"^\d+[.)]\s"#, options: .regularExpression) != nil
        }
        var paragraph: [String] = []
        var inFence = false
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") { inFence.toggle(); if !paragraph.isEmpty { break }; continue }
            if inFence { continue }
            if line.isEmpty || isStructure(line) {
                if paragraph.isEmpty { continue } else { break }
            }
            if isListItem(line) {
                if paragraph.isEmpty { paragraph.append(line); break } else { break }
            }
            paragraph.append(line)
        }
        let lead = paragraph.joined(separator: " ")
        return lead.isEmpty ? text : lead
    }

    /// Strips URLs, local paths and Markdown formatting while keeping inline
    /// code names intact (unlike `TextPreparer.clean`, which drops backticks).
    static func cleanForVoice(_ text: String) -> String {
        var value = text.replacingOccurrences(of: "\r\n", with: "\n")
        let patterns: [(String, String)] = [
            (#"```[\s\S]*?```"#, " "),
            (#"~~~[\s\S]*?~~~"#, " "),
            (#"!\[([^\]]*)\]\([^)]*\)"#, "$1"),
            (#"\[([^\]]+)\]\([^)]*\)"#, "$1"),
            (#"<?https?://[^\s)>]+>?"#, " "),
            (#"\bwww\.[^\s)>]+"#, " "),
            (#"(?m)(?:^|\s)(?:~/|/(?:Users|Applications|Library|System|private|tmp|var)/)[^\s,;)]*"#, " "),
            (#"`([^`]*)`"#, "$1"),
            (#"(?m)^\s{0,3}#{1,6}\s+"#, ""),
            (#"(?m)^\s{0,3}>\s?"#, ""),
            (#"(?m)^\s*[-*+]\s+"#, ""),
            (#"(?m)^\s*\d+[.)]\s+"#, ""),
            (#"(\*\*|__)(.*?)\1"#, "$2"),
            (#"(\*|_)(.*?)\1"#, "$2"),
            (#"~~(.*?)~~"#, "$1"),
            (#"</?\s*ForPri(?:s)?ma\s*>"#, " "),
            (#"[ \t]+"#, " "),
            (#"\n{3,}"#, "\n\n")
        ]
        for (pattern, replacement) in patterns {
            value = value.replacingOccurrences(
                of: pattern,
                with: replacement,
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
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

    /// Removes fenced code blocks and inline code spans carrying angle-bracket
    /// tags so documentation snippets are never mistaken for live voice blocks.
    private static func strippingCodeExamples(_ text: String) -> String {
        var stripped = text
        for pattern in [#"```[\s\S]*?```"#, #"~~~[\s\S]*?~~~"#, #"`[^`\n]*<[^`\n]*`"#] {
            stripped = stripped.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        return stripped
    }

    /// The last `<ForPrisma>` block of a text. Tags inside code examples are
    /// ignored, and a block never spans another opening tag. An unclosed block
    /// counts only when nothing closed exists.
    static func forPrismaBlock(in text: String) -> String? {
        let searchable = strippingCodeExamples(text)
        let open = #"<\s*ForPri(?:s)?ma\s*>"#
        let body = #"((?:(?!"# + open + #")[\s\S])*?)"#
        let closed = open + body + #"<\s*/\s*ForPri(?:s)?ma\s*>"#
        let unclosed = open + body + #"\z"#
        for pattern in [closed, unclosed] {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let matches = regex.matches(in: searchable, range: NSRange(searchable.startIndex..., in: searchable))
            for match in matches.reversed() where match.numberOfRanges > 1 {
                guard let range = Range(match.range(at: 1), in: searchable) else { continue }
                let block = searchable[range].trimmingCharacters(in: .whitespacesAndNewlines)
                if !block.isEmpty { return block }
            }
        }
        return nil
    }

    static func processIsAlive(_ pid: Int32) -> Bool {
        guard pid > 1 else { return false }
        return kill(pid, 0) == 0 || errno == EPERM
    }
}
