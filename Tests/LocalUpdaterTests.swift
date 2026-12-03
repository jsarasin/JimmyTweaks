import Foundation
import Darwin

@main struct LocalUpdaterTests {
    static func main() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("Jimmy updater tests ' \(UUID().uuidString)")
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        var checks = 0
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            checks += 1
            precondition(condition(), message)
        }
        final class Probe {
            var events: [String] = []
            var verification = 0, quits = 0, launches = 0
            var failVerification = 0, failQuit = 0, failLaunch = 0
            var failReset = false, removeCandidateOnQuit = false
            var candidate: URL?
            func services() -> LocalUpdateServices {
                LocalUpdateServices(verify: { url, id in
                    precondition(id == "local.jimmytweaks.app")
                    self.verification += 1; self.events.append("verify")
                    if url.lastPathComponent == "New.app" { self.candidate = url }
                    if self.verification == self.failVerification { throw LocalUpdateError("Invalid signature") }
                }, quit: { _ in
                    self.quits += 1; self.events.append("quit")
                    if self.quits == self.failQuit { throw LocalUpdateError("Shutdown timed out") }
                    if self.removeCandidateOnQuit, let candidate = self.candidate {
                        try FileManager.default.removeItem(at: candidate)
                        self.removeCandidateOnQuit = false
                    }
                }, launch: { _ in
                    self.launches += 1; self.events.append("launch")
                    if self.launches == self.failLaunch { throw LocalUpdateError("Launch failed") }
                }, reset: { id in
                    precondition(id == "local.jimmytweaks.app")
                    self.events.append("reset")
                    if self.failReset { throw LocalUpdateError("Reset failed") }
                }, report: { _ in })
            }
        }
        func marker(_ url: URL) -> String? { try? String(contentsOf: url.appendingPathComponent("marker"), encoding: .utf8) }
        func fixture(_ name: String, installed: Bool = true) throws -> (URL, URL, Probe) {
            let directory = root.appendingPathComponent(name)
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            let source = directory.appendingPathComponent("Build.app"), destination = directory.appendingPathComponent("JTweakz.app")
            try files.createDirectory(at: source, withIntermediateDirectories: true)
            try "new".write(to: source.appendingPathComponent("marker"), atomically: true, encoding: .utf8)
            if installed {
                try files.createDirectory(at: destination, withIntermediateDirectories: true)
                try "old".write(to: destination.appendingPathComponent("marker"), atomically: true, encoding: .utf8)
            }
            return (source, destination, Probe())
        }
        func install(_ source: URL, _ destination: URL, _ probe: Probe, reset: Bool = false) throws {
            try LocalUpdater(services: probe.services()).install(source: source, destination: destination,
                                                               bundleID: "local.jimmytweaks.app", resetPermissions: reset)
        }
        func fails(_ action: () throws -> Void) -> String {
            do { try action(); preconditionFailure("Expected failure") }
            catch { return error.localizedDescription }
        }
        do {
            let (source, destination, probe) = try fixture("success")
            let settings = destination.deletingLastPathComponent().appendingPathComponent("preferences.json")
            try "keep".write(to: settings, atomically: true, encoding: .utf8)
            try install(source, destination, probe)
            expect(marker(destination) == "new" && marker(source) == "new", "Install replaces the bundle without consuming the build")
            expect(probe.events == ["verify", "verify", "quit", "verify", "launch"], "Verify before shutdown; never reset normally")
            expect(try! String(contentsOf: settings, encoding: .utf8) == "keep", "User data survives an update")
            expect(try! files.contentsOfDirectory(atPath: destination.deletingLastPathComponent().path).filter { $0.hasPrefix(".JimmyTweaks-update-") }.isEmpty,
                   "Successful updates remove staging and backup")
        }
        do {
            let (source, destination, probe) = try fixture("fresh", installed: false)
            try install(source, destination, probe)
            expect(marker(destination) == "new", "First install works without a previous bundle")
        }
        for verification in [1, 2] {
            let (source, destination, probe) = try fixture("invalid-\(verification)")
            probe.failVerification = verification
            _ = fails { try install(source, destination, probe) }
            expect(marker(destination) == "old" && probe.quits == 0, "Invalid source or staged signature leaves running installation alone")
        }
        do {
            let (source, destination, probe) = try fixture("shutdown")
            probe.failQuit = 1
            _ = fails { try install(source, destination, probe) }
            expect(marker(destination) == "old" && probe.launches == 0, "Shutdown timeout never replaces or relaunches the current app")
        }
        do {
            let (source, destination, probe) = try fixture("replace-failure")
            probe.removeCandidateOnQuit = true
            _ = fails { try install(source, destination, probe) }
            expect(marker(destination) == "old" && probe.launches == 1, "Failed replacement restores and reopens the backup")
        }
        do {
            let (source, destination, probe) = try fixture("installed-signature")
            probe.failVerification = 3
            _ = fails { try install(source, destination, probe) }
            expect(marker(destination) == "old" && probe.quits == 2, "Installed verification failure rolls back safely")
        }
        do {
            let (source, destination, probe) = try fixture("launch")
            probe.failLaunch = 1
            _ = fails { try install(source, destination, probe) }
            expect(marker(destination) == "old" && probe.launches == 2, "Launch failure restores and reopens the previous app")
        }
        do {
            let (source, destination, probe) = try fixture("reset")
            try install(source, destination, probe, reset: true)
            expect(probe.events == ["verify", "verify", "quit", "verify", "reset", "launch"], "Explicit scoped reset runs after installation verification, before launch")
        }
        do {
            let (source, destination, probe) = try fixture("reset-failure")
            probe.failReset = true
            _ = fails { try install(source, destination, probe, reset: true) }
            expect(marker(destination) == "old", "Reset failure preserves the previous app")
        }
        do {
            let (source, destination, probe) = try fixture("recovery-failure")
            probe.failLaunch = 1; probe.failQuit = 2
            let message = fails { try install(source, destination, probe) }
            let stage = try files.contentsOfDirectory(at: destination.deletingLastPathComponent(), includingPropertiesForKeys: nil)
                .first { $0.lastPathComponent.hasPrefix(".JimmyTweaks-update-") }
            expect(stage != nil && marker(stage!.appendingPathComponent("Previous.app")) == "old", "Failed recovery retains backup")
            expect(message.contains(stage!.lastPathComponent) && message.contains("Previous.app"), "Failed recovery reports the retained backup directory and bundle")
            expect(marker(destination) == "new", "A candidate that cannot quit is not overwritten")
        }
        do {
            let (source, destination, probe) = try fixture("fresh-failure", installed: false)
            probe.failLaunch = 1
            _ = fails { try install(source, destination, probe) }
            expect(!files.fileExists(atPath: destination.path), "Failed first install removes the failed candidate")
        }
        do {
            let (source, destination, probe) = try fixture("bad-id")
            _ = fails { try LocalUpdater(services: probe.services()).install(source: source, destination: destination, bundleID: "", resetPermissions: true) }
            expect(probe.events.isEmpty && marker(destination) == "old", "Missing bundle identity fails before any reset or process action")
        }
        do {
            let (source, destination, probe) = try fixture("symlink", installed: false)
            try files.createSymbolicLink(at: destination, withDestinationURL: source)
            _ = fails { try install(source, destination, probe) }
            expect(probe.events.isEmpty && marker(source) == "new", "Installer refuses symlink destinations")
        }
        do {
            let (source, destination, probe) = try fixture("locked")
            let lockURL = destination.deletingLastPathComponent().appendingPathComponent(".JTweakz.app.update.lock")
            let descriptor = open(lockURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
            precondition(descriptor >= 0 && flock(descriptor, LOCK_EX | LOCK_NB) == 0)
            defer { flock(descriptor, LOCK_UN); close(descriptor) }
            _ = fails { try install(source, destination, probe) }
            expect(probe.quits == 0 && marker(destination) == "old", "Concurrent update cannot stop or replace the app")
        }
        print("\(checks) local updater checks passed.")
    }
}
