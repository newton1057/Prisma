import Darwin
import Foundation

/// Finds the Claude Code sessions of the Claude desktop app (its Code tab).
/// The app runs its own Claude Code binary under its application support
/// folder, one process per open session. Its probes and warm-up runs carry no
/// session, so they are ignored and never get an orb.
enum ClaudeDesktopWindows {
    /// Path fragment of the binaries the desktop app ships and updates
    /// (`claude-code/<version>/<hash>` and `claude-code-fixed`).
    static let pathMarker = "/Application Support/Claude/claude-code"

    static func isDesktop(_ command: String?) -> Bool {
        guard let command else { return false }
        return command.contains(pathMarker)
    }

    static func isDesktop(_ process: AgentProcess) -> Bool {
        isDesktop(process.command)
    }

    /// True when the running process is the desktop app's Claude Code binary.
    static func isDesktop(pid: Int32) -> Bool {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return false }
        return String(cString: buffer).contains(pathMarker)
    }

    /// Open desktop sessions: process → session id. Only processes that name
    /// their session count (`--session-id` for a new one, `--resume` for a
    /// reopened one); the id is the one its hooks and transcript use.
    static func windows(in processes: [AgentProcess]) -> [Int32: String] {
        var windows: [Int32: String] = [:]
        for process in processes where process.executable == "claude" && isDesktop(process) {
            guard let id = ClaudeCodeWindows.resumedSession(in: process.arguments) else { continue }
            windows[process.pid] = id
        }
        return windows
    }
}
