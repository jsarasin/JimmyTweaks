import AppKit

/// One entry point; each feature suite has exactly one owner and runs only when selected.
@main struct NativeTests {
    static let groups = ["engine", "permissions", "awake", "timely", "shortcuts", "scripts", "requests", "settings", "icons", "snow", "christmas", "fireplace", "desktop"]

    @MainActor static func main() throws {
        setbuf(stdout, nil)
        if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--shutdown-child" {
            signal(SIGTERM, SIG_IGN)
            try Data().write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
            Thread.sleep(forTimeInterval: 30)
            return
        }
        let requested = Array(CommandLine.arguments.dropFirst(2))
        guard let path = CommandLine.arguments.dropFirst().first, !requested.isEmpty,
              requested.allSatisfy({ groups.contains($0) }) else { fatalError("Select a test group using Scripts/test.sh --list") }
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.finishLaunching()
        let root = URL(fileURLWithPath: path)
        for group in requested {
            let directory = root.appendingPathComponent(group)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let logger = FileLogger(directory: directory.appendingPathComponent("logs"), maintenance: false)
            print("Running test group: \(group)")
            switch group {
            case "engine": EngineTests.run(logger: logger)
            case "permissions": PermissionTests.run()
            case "awake":
                AwakeSleepTests.run(logger: logger)
                try runAsync {
                    try await WorkerLifecycleTests.run(root: directory)
                    try await AwakeSleepSettingsTests.run(root: directory, logger: logger)
                }
            case "timely": try TimelyHelperTests.run(logger: logger, root: directory)
            case "shortcuts": ShortcutTests.run(logger: logger)
            case "scripts": try ScriptTests.run(root: directory)
            case "requests": try RequestTests.run(root: directory)
            case "settings":
                SettingsRegressionTests.run(logger: logger)
                try SettingsSmokeTests.run(root: directory)
            case "icons": IconAbsorberPreviewTests.run(logger: logger)
            case "snow": try SnowStormTests.run(root: directory)
            case "christmas": try ChristmasTests.run(root: directory)
            case "fireplace":
                try FireplaceTests.run(root: directory)
                try FireplaceSettingsTests.run(root: directory)
            case "desktop": try DesktopFeatureCheck.run(root: directory, logger: logger)
            default: fatalError("Unknown test group: \(group)")
            }
        }
        print("Selected native tests passed: \(requested.joined(separator: ", "))")
    }

    /// Keep AppKit callbacks on the native main run loop even after an async worker check.
    @MainActor private static func runAsync(_ work: @escaping @MainActor () async throws -> Void) throws {
        var result: Result<Void, Error>?
        let task = Task { @MainActor in
            do { try await work(); result = .success(()) }
            catch { result = .failure(error) }
        }
        let deadline = Date().addingTimeInterval(30)
        while result == nil && Date() < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.005))
        }
        guard let result else { task.cancel(); throw TimelyError("Async test group timed out") }
        try result.get()
    }
}
