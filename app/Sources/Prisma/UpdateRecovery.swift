import Foundation

/// What Prisma can do when it cannot replace itself where it is running.
enum UpdateRecovery: Equatable {
    case none
    /// The app runs translocated, from a read-only volume or outside an
    /// Applications folder without write access: copy it to Applications.
    case move(source: URL, destination: URL)
    /// The app already lives in an Applications folder but the user cannot
    /// write next to it: repair ownership and permissions with admin rights.
    case repair(bundle: URL, directory: URL)
}

/// Diagnoses the running app's location and builds the actions that solve it.
enum UpdateLocation {
    static let systemApplications = URL(fileURLWithPath: "/Applications", isDirectory: true)

    /// Decides how to recover when `bundle` cannot be replaced in place.
    /// `writable` and `home` are injectable so tests do not touch real folders.
    static func recovery(
        bundle: URL,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        writable: (URL) -> Bool = { FileManager.default.isWritableFile(atPath: $0.path) }
    ) -> UpdateRecovery {
        let source = bundle.standardizedFileURL
        let path = source.path
        let parent = source.deletingLastPathComponent()
        let homeApplications = home.appendingPathComponent("Applications", isDirectory: true).standardizedFileURL
        let applications = systemApplications.standardizedFileURL
        let translocated = path.contains("/AppTranslocation/")
        if !translocated, writable(parent) { return .none }
        let inApplications = parent.path == applications.path || parent.path == homeApplications.path
        if !translocated, inApplications {
            return .repair(bundle: source, directory: parent)
        }
        let folder = writable(applications) ? applications : homeApplications
        return .move(source: source, destination: folder.appendingPathComponent(source.lastPathComponent))
    }

    /// Single-quotes text for /bin/sh.
    static func quote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Escapes text as an AppleScript string literal.
    static func appleScriptString(_ text: String) -> String {
        "\"" + text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            + "\""
    }

    /// Shell commands run as root by `osascript` to make the bundle and its
    /// folder writable by the user, so the updater can swap the bundle.
    static func repairCommand(bundle: URL, directory: URL, user: String) -> String {
        [
            "/usr/sbin/chown -R \(quote(user)) \(quote(bundle.path))",
            "/bin/chmod -R u+rwX \(quote(bundle.path))",
            // Renaming the bundle needs write access on its folder even when
            // that folder belongs to root. An ACL grants it without taking
            // ownership of a shared folder such as /Applications.
            "/bin/chmod +a \(quote("\(user) allow add_file,add_subdirectory,delete_child,list,search")) \(quote(directory.path))",
        ].joined(separator: " && ")
    }

    static func repairScript(bundle: URL, directory: URL, user: String) -> String {
        "do shell script \(appleScriptString(repairCommand(bundle: bundle, directory: directory, user: user))) with administrator privileges"
    }

    /// Copies the running app to `destination` (which already has write access),
    /// verifies the copy's signature and swaps it in, keeping any previous copy
    /// until the new one is in place. A valid copy already there at the same or
    /// a newer build is kept and returned.
    static func relocate(source: URL, destination: URL) throws -> URL {
        let fm = FileManager.default
        let src = source.standardizedFileURL
        let dst = destination.standardizedFileURL
        guard src.path != dst.path else { return dst }
        let folder = dst.deletingLastPathComponent()
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if let existing = bundleBuild(at: dst), let moving = bundleBuild(at: src),
           bundleIdentifier(at: dst) == bundleIdentifier(at: src), existing >= moving,
           (try? run("/usr/bin/codesign", ["--verify", "--deep", "--strict", dst.path],
                     "La copia existente no pasó la comprobación de código.")) != nil {
            return dst
        }
        let staging = folder.appendingPathComponent(".Prisma-mudanza-\(UUID().uuidString).app")
        defer { try? fm.removeItem(at: staging) }
        try run("/usr/bin/ditto", [src.path, staging.path], "No se pudo copiar la app a Aplicaciones.")
        try? run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", staging.path], "")
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staging.path],
                "La copia movida no pasó la comprobación de código.")
        let backup = folder.appendingPathComponent(".Prisma-anterior-\(UUID().uuidString).app")
        let hadPrevious = fm.fileExists(atPath: dst.path)
        if hadPrevious { try fm.moveItem(at: dst, to: backup) }
        do {
            try fm.moveItem(at: staging, to: dst)
        } catch {
            if hadPrevious { try? fm.moveItem(at: backup, to: dst) }
            throw error
        }
        if hadPrevious { try? fm.removeItem(at: backup) }
        return dst
    }

    private static func bundleBuild(at bundle: URL) -> Int? {
        guard let text = bundleInfo(at: bundle)?["CFBundleVersion"] as? String else { return nil }
        return Int(text)
    }

    private static func bundleIdentifier(at bundle: URL) -> String? {
        bundleInfo(at: bundle)?["CFBundleIdentifier"] as? String
    }

    private static func bundleInfo(at bundle: URL) -> [String: Any]? {
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let object = try? PropertyListSerialization.propertyList(from: data, format: nil) else { return nil }
        return object as? [String: Any]
    }

    private static func run(_ tool: String, _ arguments: [String], _ failure: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw Failure(errorDescription: failure)
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(errorDescription: failure) }
    }

    private struct Failure: LocalizedError {
        let errorDescription: String?
    }
}
