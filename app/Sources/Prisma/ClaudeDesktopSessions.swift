import Foundation

/// Reads the session records the Claude desktop app keeps for its Code tab:
/// `~/Library/Application Support/Claude/claude-code-sessions/<account>/<org>/local_<id>.json`.
/// Each record ties the app's own session id to the Claude Code session id its
/// hooks and transcript use, and carries the title the app shows. Nothing is
/// written: Prisma only reads these files.
enum ClaudeDesktopSessions {
    struct Session: Equatable {
        /// The app's own id (`local_…`), used by its deep links.
        let id: String
        /// The Claude Code session id reported by hooks and transcripts.
        let cliSessionId: String?
        let title: String?
        let cwd: String?
        let isArchived: Bool
    }

    static func root(home: URL) -> URL {
        home.appendingPathComponent("Library/Application Support/Claude/claude-code-sessions", isDirectory: true)
    }

    /// The record in `file`, or nil when it cannot be read as a session.
    static func session(at file: URL) -> Session? {
        guard let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = (object["sessionId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !id.isEmpty else { return nil }
        return Session(
            id: id,
            cliSessionId: nonempty(object["cliSessionId"]),
            title: nonempty(object["title"]),
            cwd: nonempty(object["cwd"]),
            isArchived: object["isArchived"] as? Bool ?? false
        )
    }

    /// Files of every session record under `root`, in no particular order.
    static func files(root: URL) -> [URL] {
        let fm = FileManager.default
        guard let accounts = try? fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) else { return [] }
        return accounts.flatMap { account -> [URL] in
            guard let orgs = try? fm.contentsOfDirectory(
                at: account, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ) else { return [] }
            return orgs.flatMap { org -> [URL] in
                guard let files = try? fm.contentsOfDirectory(
                    at: org, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
                ) else { return [] }
                return files.filter { $0.lastPathComponent.hasPrefix("local_") && $0.pathExtension == "json" }
            }
        }
    }

    /// Every readable session record under `root`.
    static func sessions(root: URL) -> [Session] {
        files(root: root).compactMap(session(at:))
    }

    /// The record of the session whose Claude Code id is `id`.
    static func session(forCLI id: String, root: URL) -> Session? {
        let wanted = id.lowercased()
        return files(root: root).lazy.compactMap(session(at:)).first {
            $0.cliSessionId?.lowercased() == wanted
        }
    }

    private static func nonempty(_ value: Any?) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }
        return text
    }
}
