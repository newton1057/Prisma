import Foundation

/// Reads the session records of the Claude desktop app's Code tab.
@main
struct TestClaudeDesktopSessions {
    static func main() throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("prisma-desktop-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: home) }
        let root = ClaudeDesktopSessions.root(home: home)
        let org = root.appendingPathComponent("account/org", isDirectory: true)
        try fm.createDirectory(at: org, withIntermediateDirectories: true)

        try #"{"sessionId":"local_59921638-b2f7-4cf7-a772-67fe47544e55","cliSessionId":"376A2D12-1A82-475F-9DA9-40AFD1161953","cwd":"/work/project","isArchived":false,"title":"Hola","titleSource":"auto","remoteMcpServersConfig":[{"tools":[1,2,3]}]}"#
            .write(to: org.appendingPathComponent("local_59921638-b2f7-4cf7-a772-67fe47544e55.json"),
                   atomically: true, encoding: .utf8)
        try #"{"sessionId":"local_b03c14b1-db3a-4c9c-adb4-7acbeb307ed5","cliSessionId":"9d488f1b-d3b6-4ca6-8fb3-abd59816cdf9","title":"  ","isArchived":true}"#
            .write(to: org.appendingPathComponent("local_b03c14b1-db3a-4c9c-adb4-7acbeb307ed5.json"),
                   atomically: true, encoding: .utf8)
        try #"{"sessionId":"local_untitled"}"#
            .write(to: org.appendingPathComponent("local_untitled.json"), atomically: true, encoding: .utf8)
        try "not json".write(to: org.appendingPathComponent("local_broken.json"), atomically: true, encoding: .utf8)
        try "{}".write(to: org.appendingPathComponent("other.json"), atomically: true, encoding: .utf8)

        let first = ClaudeDesktopSessions.session(at: org.appendingPathComponent("local_59921638-b2f7-4cf7-a772-67fe47544e55.json"))
        precondition(first?.id == "local_59921638-b2f7-4cf7-a772-67fe47544e55")
        precondition(first?.cliSessionId == "376A2D12-1A82-475F-9DA9-40AFD1161953")
        precondition(first?.title == "Hola" && first?.cwd == "/work/project" && first?.isArchived == false)
        precondition(ClaudeDesktopSessions.session(at: org.appendingPathComponent("local_broken.json")) == nil)

        // Only `local_*.json` records count, and unreadable ones are skipped.
        let sessions = ClaudeDesktopSessions.sessions(root: root)
        precondition(sessions.count == 3, "Unexpected sessions: \(sessions.count)")
        precondition(sessions.contains { $0.id == "local_untitled" && $0.title == nil && $0.cliSessionId == nil })
        precondition(sessions.contains { $0.id == "local_b03c14b1-db3a-4c9c-adb4-7acbeb307ed5" && $0.isArchived && $0.title == nil })

        // The lookup by Claude Code id ignores case and the id's own case.
        let found = ClaudeDesktopSessions.session(forCLI: "376a2d12-1a82-475f-9da9-40afd1161953", root: root)
        precondition(found?.id == "local_59921638-b2f7-4cf7-a772-67fe47544e55")
        precondition(ClaudeDesktopSessions.session(forCLI: "00000000-0000-0000-0000-000000000000", root: root) == nil)
        precondition(ClaudeDesktopSessions.sessions(root: home.appendingPathComponent("missing")) == [])
        print("Claude Desktop session records passed")
    }
}
