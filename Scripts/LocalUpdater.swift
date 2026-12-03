import AppKit
import Security
import Darwin

struct LocalUpdateError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    init(_ message: String) { self.message = message }
}

struct LocalUpdateServices {
    var verify: (URL, String) throws -> Void
    var quit: (String) throws -> Void
    var launch: (URL) throws -> Void
    var reset: (String) throws -> Void
    var report: (String) -> Void = { print($0) }
}

/// File replacement is exercised with real temporary directories in the tests;
/// only signing, process control, and TCC are injected.
struct LocalUpdater {
    let services: LocalUpdateServices
    func install(source: URL, destination: URL, bundleID: String, resetPermissions: Bool) throws {
        guard bundleID.range(of: "^[A-Za-z0-9][A-Za-z0-9-]*(\\.[A-Za-z0-9][A-Za-z0-9-]*)+$", options: .regularExpression) != nil else {
            throw LocalUpdateError("Invalid app bundle identifier; refusing an unscoped permission reset.")
        }
        let files = FileManager.default
        guard source.standardizedFileURL != destination.standardizedFileURL else {
            throw LocalUpdateError("Build into a separate directory before installing.")
        }
        if (try? destination.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
            throw LocalUpdateError("The installation path is a symbolic link. Use a regular app bundle.")
        }
        try services.verify(source, bundleID)
        let parent = destination.deletingLastPathComponent()
        // A per-destination advisory lock also covers updates from other checkouts.
        let lockURL = parent.appendingPathComponent(".\(destination.lastPathComponent).update.lock")
        let descriptor = open(lockURL.path, O_CREAT | O_RDWR | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw LocalUpdateError("Cannot create the update lock in \(parent.path): \(String(cString: strerror(errno)))") }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw LocalUpdateError("Another update is already using this installation.") }
        defer { flock(descriptor, LOCK_UN) }
        let staging = parent.appendingPathComponent(".JimmyTweaks-update-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        let candidate = staging.appendingPathComponent("New.app", isDirectory: true)
        let backup = staging.appendingPathComponent("Previous.app", isDirectory: true)
        var preserveRecovery = false
        defer { if !preserveRecovery { try? files.removeItem(at: staging) } }
        try files.copyItem(at: source, to: candidate)
        try services.verify(candidate, bundleID)
        var didQuit = false, backedUp = false, installed = false
        do {
            services.report("Build verified. Asking JTweakz to quit normally…")
            try services.quit(bundleID)
            didQuit = true
            if files.fileExists(atPath: destination.path) {
                try files.moveItem(at: destination, to: backup)
                backedUp = true
            }
            try files.moveItem(at: candidate, to: destination)
            installed = true
            try services.verify(destination, bundleID)
            if resetPermissions {
                services.report("Resetting this app's Input Monitoring and Screen Recording approvals once…")
                try services.reset(bundleID)
            }
            try services.launch(destination)
            services.report("Updated and opened \(destination.path).")
        } catch {
            let original = error
            do {
                // A failed launch can still leave a process running. Never move
                // its bundle until it has completed normal termination.
                if installed {
                    try services.quit(bundleID)
                    try files.removeItem(at: destination)
                }
                if backedUp { try files.moveItem(at: backup, to: destination) }
            } catch {
                preserveRecovery = true
                throw LocalUpdateError("Update failed: \(original.localizedDescription) Recovery also failed: \(error.localizedDescription) Keep \(staging.path); the previous app, if present, is at \(backup.path).")
            }
            if didQuit && files.fileExists(atPath: destination.path) {
                do { try services.launch(destination) }
                catch { services.report("The previous app is restored but could not reopen: \(error.localizedDescription)") }
            }
            throw original
        }
    }
}

enum LiveLocalUpdate {
    static func run(_ executable: String, _ arguments: [String]) throws {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe; process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw LocalUpdateError("\(executable) failed (\(process.terminationStatus)): \(String(decoding: output, as: UTF8.self))")
        }
    }

    static func verify(_ app: URL, _ bundleID: String) throws {
        let plist = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        guard info?["CFBundleIdentifier"] as? String == bundleID,
              info?["CFBundleExecutable"] as? String == "JimmyTweaks" else {
            throw LocalUpdateError("The staged app does not have the expected JTweakz identity.")
        }
        let paths = [app, app.appendingPathComponent("Contents/Helpers/IconAbsorberAgent"),
                     app.appendingPathComponent("Contents/Library/HelperTools/AwakeSleepHelper")]
        for path in paths {
            try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", path.path])
            var code: SecStaticCode?, signing: CFDictionary?
            guard SecStaticCodeCreateWithPath(path as CFURL, [], &code) == errSecSuccess, let code,
                  SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &signing) == errSecSuccess,
                  let values = signing as? [String: Any],
                  let certificates = values[kSecCodeInfoCertificates as String] as? [SecCertificate], !certificates.isEmpty else {
                throw LocalUpdateError("\(path.lastPathComponent) has no certificate-backed signature. The updater refuses ad-hoc builds.")
            }
        }
    }

    static func quit(_ bundleID: String) throws {
        let applications = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        for application in applications where !application.isTerminated { _ = application.terminate() }
        let deadline = Date().addingTimeInterval(30)
        while !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
            guard Date() < deadline else {
                throw LocalUpdateError("JTweakz did not finish quitting within 30 seconds. The update was stopped without force-quitting it.")
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    static func launch(_ app: URL) throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let lock = NSLock()
        var result: Result<NSRunningApplication, Error>?
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { application, error in
            lock.lock(); defer { lock.unlock() }
            if let error { result = .failure(error) }
            else if let application { result = .success(application) }
            else { result = .failure(LocalUpdateError("LaunchServices returned no application.")) }
        }
        let deadline = Date().addingTimeInterval(20)
        while true {
            lock.lock(); let observed = result; lock.unlock()
            if let observed {
                let running = try observed.get()
                guard !running.isTerminated,
                      running.bundleURL?.resolvingSymlinksInPath() == app.resolvingSymlinksInPath() else {
                    throw LocalUpdateError("LaunchServices did not open the installed app at \(app.path).")
                }
                return
            }
            guard Date() < deadline else { throw LocalUpdateError("Timed out opening the installed app.") }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    static let services = LocalUpdateServices(verify: verify, quit: quit, launch: launch, reset: { bundleID in
        for service in ["ListenEvent", "ScreenCapture"] {
            try run("/usr/bin/tccutil", ["reset", service, bundleID])
        }
    })
}

#if !TESTING
@main struct LocalUpdaterCommand {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.count == 3 && arguments[0] == "--verify" {
            do { try LiveLocalUpdate.verify(URL(fileURLWithPath: arguments[1]), arguments[2]) }
            catch { fputs("Verification failed: \(error.localizedDescription)\n", stderr); exit(1) }
            return
        }
        guard arguments.count == 3 || (arguments.count == 4 && arguments[3] == "--reset-permissions") else {
            fputs("Usage: LocalUpdater SOURCE_APP DESTINATION_APP BUNDLE_ID [--reset-permissions]\n", stderr)
            exit(2)
        }
        do {
            try LocalUpdater(services: LiveLocalUpdate.services).install(
                source: URL(fileURLWithPath: arguments[0]), destination: URL(fileURLWithPath: arguments[1]),
                bundleID: arguments[2], resetPermissions: arguments.count == 4)
        } catch {
            fputs("Local update failed: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
#endif
