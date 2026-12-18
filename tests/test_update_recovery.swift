import Foundation

/// Where the updater can recover the running app and how it builds the actions.
@main
struct TestUpdateRecovery {
    static func main() throws {
        try testDiagnosis()
        try testScripts()
        try testRepairCommand()
        try testRelocate()
        print("Update recovery diagnosis, admin script and relocation passed")
    }

    static func testDiagnosis() throws {
        let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)
        let homeApps = "/Users/example/Applications"
        let bundle = URL(fileURLWithPath: "/Users/example/Applications/Prisma.app")

        // A writable Applications folder needs no recovery.
        precondition(UpdateLocation.recovery(bundle: bundle, home: home, writable: { _ in true }) == .none)

        // The app is in Aplicaciones but the user cannot write next to it.
        precondition(UpdateLocation.recovery(bundle: bundle, home: home, writable: { _ in false })
            == .repair(bundle: bundle.standardizedFileURL, directory: URL(fileURLWithPath: homeApps, isDirectory: true)))
        let systemBundle = URL(fileURLWithPath: "/Applications/Prisma.app")
        precondition(UpdateLocation.recovery(bundle: systemBundle, home: home, writable: { _ in false })
            == .repair(bundle: systemBundle.standardizedFileURL, directory: URL(fileURLWithPath: "/Applications", isDirectory: true)))

        // Running translocated (DMG, Descargas) always moves, even if the
        // translocated folder happens to be writable.
        let translocated = URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/ABC/d/Prisma.app")
        precondition(UpdateLocation.recovery(bundle: translocated, home: home, writable: { _ in true })
            == .move(source: translocated.standardizedFileURL,
                     destination: URL(fileURLWithPath: "/Applications/Prisma.app")))
        precondition(UpdateLocation.recovery(
            bundle: translocated, home: home,
            writable: { $0.path != "/Applications" }
        ) == .move(source: translocated.standardizedFileURL,
                   destination: URL(fileURLWithPath: "\(homeApps)/Prisma.app")))
        precondition(UpdateLocation.recovery(bundle: translocated, home: home, writable: { _ in false })
            == .move(source: translocated.standardizedFileURL,
                     destination: URL(fileURLWithPath: "\(homeApps)/Prisma.app")))

        // A read-only volume such as a mounted DMG moves too; a writable one
        // can be updated in place.
        let volume = URL(fileURLWithPath: "/Volumes/Prisma/Prisma.app")
        precondition(UpdateLocation.recovery(
            bundle: volume, home: home,
            writable: { $0.path == "/Applications" }
        ) == .move(source: volume.standardizedFileURL,
                   destination: URL(fileURLWithPath: "/Applications/Prisma.app")))
        precondition(UpdateLocation.recovery(bundle: volume, home: home, writable: { _ in true }) == .none)

        // A writable folder outside Aplicaciones can be replaced in place.
        let downloads = URL(fileURLWithPath: "/Users/example/Downloads/Prisma.app")
        precondition(UpdateLocation.recovery(bundle: downloads, home: home, writable: { _ in true }) == .none)
        precondition(UpdateLocation.recovery(bundle: downloads, home: home, writable: { $0.path == "/Applications" })
            == .move(source: downloads.standardizedFileURL,
                     destination: URL(fileURLWithPath: "/Applications/Prisma.app")))
        precondition(UpdateLocation.recovery(bundle: downloads, home: home, writable: { _ in false })
            == .move(source: downloads.standardizedFileURL,
                     destination: URL(fileURLWithPath: "\(homeApps)/Prisma.app")))
    }

    static func testScripts() throws {
        precondition(UpdateLocation.quote("a b'c") == "'a b'\\''c'")
        precondition(UpdateLocation.appleScriptString("a\"b\\c") == "\"a\\\"b\\\\c\"")

        let bundle = URL(fileURLWithPath: "/Applications/Prisma 'x'.app")
        let directory = URL(fileURLWithPath: "/Applications", isDirectory: true)
        let command = UpdateLocation.repairCommand(bundle: bundle, directory: directory, user: "newton1057")
        precondition(command.contains("/usr/sbin/chown -R 'newton1057' '/Applications/Prisma '\\''x'\\''.app'"))
        precondition(command.contains("/bin/chmod -R u+rwX '/Applications/Prisma '\\''x'\\''.app'"))
        precondition(command.contains("/bin/chmod +a 'newton1057 allow add_file,add_subdirectory,delete_child,list,search' '/Applications'"))

        let script = UpdateLocation.repairScript(bundle: bundle, directory: directory, user: "newton1057")
        precondition(script.hasPrefix("do shell script \""), "script must call do shell script")
        precondition(script.hasSuffix("\" with administrator privileges"), "script must request administrator rights")
        precondition(!script.contains("\n"), "script must be a single AppleScript line")
        // The command is escaped into the AppleScript string literal.
        precondition(script.contains("\\\"") == false, "no raw quotes inside the script literal")
        precondition(script.contains("'/Applications/Prisma '\\\\''x'\\\\''.app'"))
    }

    /// Runs the repair command without elevation on folders the test user owns
    /// to prove the shell quoting, ownership and ACL steps work on macOS.
    static func testRepairCommand() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("prisma-repair-\(UUID().uuidString)")
        let bundle = root.appendingPathComponent("Prisma 'test'.app")
        try fm.createDirectory(at: bundle.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        try Data("hola".utf8).write(to: bundle.appendingPathComponent("Contents/Info.plist"))
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: root.path)
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: bundle.path)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bundle.path)
            try? fm.removeItem(at: root)
        }
        let command = UpdateLocation.repairCommand(bundle: bundle, directory: root, user: NSUserName())
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0, "repair command failed with \(process.terminationStatus)")
        precondition(fm.isWritableFile(atPath: root.path), "the folder must be writable after repair")
        try Data("ok".utf8).write(to: root.appendingPathComponent("nuevo"))
        try Data("ok".utf8).write(to: bundle.appendingPathComponent("Contents/extra"))
    }

    static func testRelocate() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("prisma-relocate-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let sourceFolder = root.appendingPathComponent("origen", isDirectory: true)
        let destFolder = root.appendingPathComponent("Aplicaciones", isDirectory: true)
        let source = sourceFolder.appendingPathComponent("Prisma.app")
        let destination = destFolder.appendingPathComponent("Prisma.app")

        try makeApp(at: source, build: "11")
        let moved = try UpdateLocation.relocate(source: source, destination: destination)
        precondition(moved.standardizedFileURL == destination.standardizedFileURL)
        precondition(bundleBuild(at: destination) == "11", "the copy must arrive complete")
        precondition(fm.isExecutableFile(atPath: destination.appendingPathComponent("Contents/MacOS/Prisma").path))
        precondition(fm.fileExists(atPath: source.appendingPathComponent("Contents/Info.plist").path),
                     "the original copy is left untouched")
        let firstLeftovers = try leftovers(in: destFolder)
        precondition(firstLeftovers.isEmpty, "no staging copies may remain")

        // Replacing an older copy works and removes its backup.
        let older = root.appendingPathComponent("vieja/Prisma.app")
        try makeApp(at: older, build: "10")
        try fm.createDirectory(at: destFolder, withIntermediateDirectories: true)
        try fm.removeItem(at: destination)
        try fm.copyItem(at: older, to: destination)
        try codesign(destination)
        _ = try UpdateLocation.relocate(source: source, destination: destination)
        precondition(bundleBuild(at: destination) == "11", "an older copy must be replaced")
        let backupLeftovers = try leftovers(in: destFolder)
        precondition(backupLeftovers.isEmpty, "the backup of the old copy must be removed")

        // A valid copy already there at the same or a newer build is kept.
        let newer = root.appendingPathComponent("nueva/Prisma.app")
        try makeApp(at: newer, build: "12")
        try fm.removeItem(at: destination)
        try fm.copyItem(at: newer, to: destination)
        try codesign(destination)
        _ = try UpdateLocation.relocate(source: source, destination: destination)
        precondition(bundleBuild(at: destination) == "12", "a newer installed copy must not be overwritten")
        let keptLeftovers = try leftovers(in: destFolder)
        precondition(keptLeftovers.isEmpty, "no staging copies may remain")
        precondition(fm.fileExists(atPath: source.appendingPathComponent("Contents/Info.plist").path))
    }

    static func makeApp(at bundle: URL, build: String) throws {
        let fm = FileManager.default
        let macos = bundle.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try fm.createDirectory(at: macos, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>com.newton.prisma.test</string>
        <key>CFBundleExecutable</key><string>Prisma</string>
        <key>CFBundlePackageType</key><string>APPL</string>
        <key>CFBundleShortVersionString</key><string>1.0.\(build)</string>
        <key>CFBundleVersion</key><string>\(build)</string>
        </dict></plist>
        """
        try Data(plist.utf8).write(to: bundle.appendingPathComponent("Contents/Info.plist"))
        let executable = macos.appendingPathComponent("Prisma")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        try codesign(bundle)
    }

    static func codesign(_ bundle: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--force", "--sign", "-", bundle.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0, "ad-hoc signing the test bundle failed")
    }

    static func bundleBuild(at bundle: URL) -> String? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
              let object = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return object["CFBundleVersion"] as? String
    }

    static func leftovers(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix(".Prisma-") }
    }
}
