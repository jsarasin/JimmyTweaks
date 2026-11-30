import AppKit

private final class StubScriptOperation: ScriptOperation {
    var cancelled = false
    func cancel() { cancelled = true }
}
private final class StubScriptRunner: ScriptRunning {
    struct Invocation { var definition: ScriptDefinition; var operation: StubScriptOperation; var completion: (ScriptResult) -> Void }
    var invocations: [Invocation] = []
    func start(_ definition: ScriptDefinition, completion: @escaping (ScriptResult) -> Void) -> ScriptOperation {
        let operation = StubScriptOperation(); invocations.append(Invocation(definition: definition, operation: operation, completion: completion)); return operation
    }
}

enum ScriptTests {
    private static func settle(until condition: () -> Bool = { false }, timeout: TimeInterval = 0.05) {
        let end = Date().addingTimeInterval(timeout)
        while !condition() && Date() < end { _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.005)) }
    }
    private static func definition(root: URL) -> ScriptDefinition {
        var row = ScriptDefinition(); row.program = "/usr/bin/printf"; row.arguments = "'%s' hello"; row.workingDirectory = root.path; return row
    }
    static func run(root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try persistence(root: root); try controller(root: root); try execution(root: root); try editor(root: root)
        print("Recurring Scripts passed: persistence, schedules, pause/disable semantics, shells/PATH/PWD, output, process groups, timeout, shutdown, and editor.")
    }
    private static func persistence(root: URL) throws {
        let directory = root.appendingPathComponent("state"), row = definition(root: root)
        let store = ScriptStore(directory: directory)
        try store.update {
            $0.scripts = [row]; $0.enabled = true
            $0.history = [ScriptRun(scriptID: row.id, name: row.name, started: Date())]
        }
        let loaded = ScriptStore(directory: directory)
        assert(loaded.state.scripts == [row] && loaded.state.enabled && loaded.state.history.first?.outcome == "Interrupted")
        for (url, mode) in [(directory, 0o700), (directory.appendingPathComponent("state.json"), 0o600)] {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            assert((attributes[.posixPermissions] as? NSNumber)?.intValue == mode)
        }
        try store.update { $0.history = (0..<105).map { _ in ScriptRun(scriptID: row.id, name: row.name, started: Date(), outcome: "Success") } }
        assert(store.state.history.count == 100)
        let file = directory.appendingPathComponent("state.json")
        try Data("broken".utf8).write(to: file)
        let broken = ScriptStore(directory: directory)
        assert(broken.loadError != nil && !broken.state.enabled)
        do { try broken.update { $0.enabled = true }; assertionFailure("Unreadable data was overwritten") } catch {}
        let preserved = try String(contentsOf: file, encoding: .utf8); assert(preserved == "broken")
        try broken.update(replacingUnreadableData: true) { $0 = ScriptState() }
        assert(broken.loadError == nil)
        var invalid = row; invalid.timeout = -1; assert(invalid.validationError != nil)
        invalid = row; invalid.workingDirectory = "/missing-jimmy-scripts-directory"; assert(invalid.validationError != nil)
        invalid = row; invalid.arguments = "a\0b"; assert(invalid.validationError != nil)
        invalid = row; invalid.shell = "/missing-shell"; assert(invalid.validationError != nil)
        invalid = row; invalid.output = .appendFile(path: "relative.log"); assert(invalid.validationError != nil)
        let directories = try FreshInstallCleanup.directories(home: root, bundleIdentifier: "local.script.tests")
        assert(directories.contains { $0.lastPathComponent == "RecurringScripts" })
    }
    private static func controller(root: URL) throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults()), runner = StubScriptRunner()
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        let controller = ScriptController(preferences: preferences, store: ScriptStore(), runner: runner, clock: { now }, uptime: { now.timeIntervalSince1970 }, automaticScheduling: false, observeWorkspace: false)
        let id = try controller.add(); var row = definition(root: root); row.id = id; try controller.update(row)
        assert(!controller.state.enabled && row.schedule == .manual && row.timeout == nil)
        do { try controller.runNow(id); assertionFailure("Disabled activity started a run") } catch {}
        try controller.setEnabled(true); try controller.runNow(id)
        do { try controller.runNow(id); assertionFailure("Overlap admitted") } catch {}
        assert(controller.state.history.first?.outcome == "Running")
        preferences.set(true, for: .suspended); controller.setSleeping(true); controller.setSessionActive(false); try controller.setEnabled(false)
        assert(controller.isRunning(id) && !runner.invocations[0].operation.cancelled && !controller.available)
        runner.invocations[0].completion(ScriptResult(exitCode: 0, output: Data("done".utf8)))
        settle(until: { !controller.isRunning(id) })
        assert(controller.state.history.first?.outcome == "Success")
        preferences.set(false, for: .suspended); controller.setSleeping(false); controller.setSessionActive(true); try controller.setEnabled(true)
        row.schedule = .interval(minutes: 1); row.enabled = true; try controller.update(row)
        let due = controller.nextRun(id)!; now = due; controller.tick()
        assert(runner.invocations.count == 2)
        now = now.addingTimeInterval(60); controller.tick(); assert(runner.invocations.count == 2)
        row.enabled = false; row.arguments = "changed"; try controller.update(row)
        assert(!runner.invocations[1].operation.cancelled && runner.invocations[1].definition.arguments != "changed")
        controller.cancel(id); assert(controller.isRunning(id), "Cancellation owns the run until cleanup completes")
        runner.invocations[1].completion(ScriptResult(exitCode: 0)); settle(until: { !controller.isRunning(id) })
        assert(controller.state.history.first?.outcome == "Cancelled")
        let count = controller.state.history.count
        runner.invocations[1].completion(ScriptResult(exitCode: 0)); settle()
        assert(controller.state.history.count == count, "Stale completion changed history")
        row.enabled = true; try controller.update(row)
        now = controller.nextRun(id)!.addingTimeInterval(30); controller.tick(); assert(runner.invocations.count == 2, "Missed runs must be skipped")
        now = controller.nextRun(id)!; try controller.runNow(id)
        let scheduled = controller.nextRun(id); controller.tick()
        assert(runner.invocations.count == 3 && controller.nextRun(id) != scheduled)
        let copy = try controller.duplicate(id); assert(controller.state.scripts.first { $0.id == copy }?.enabled == false)
        try controller.remove(id); assert(runner.invocations[2].operation.cancelled)
        runner.invocations[2].completion(ScriptResult(failure: "Cancelled")); settle(until: { !controller.isRunning(id) })
        try controller.runNow(copy); try controller.clearHistory(); assert(controller.state.history.isEmpty)
        var stopped = false; controller.shutdown { stopped = true }
        assert(!stopped && runner.invocations[3].operation.cancelled)
        runner.invocations[3].completion(ScriptResult(failure: "Cancelled")); settle(until: { stopped })
        assert(stopped && controller.state.history.first?.outcome == "Cancelled" && !controller.hasTimerForTesting)

        let resetRunner = StubScriptRunner(), resetStore = ScriptStore()
        let reset = ScriptController(preferences: preferences, store: resetStore, runner: resetRunner, automaticScheduling: false, observeWorkspace: false)
        let resetID = try reset.add(); row.id = resetID; row.schedule = .manual; row.enabled = false
        try reset.update(row); try reset.setEnabled(true); try reset.runNow(resetID); try reset.reset()
        assert(reset.isRunning(resetID) && !reset.available)
        resetRunner.invocations[0].completion(ScriptResult(exitCode: 0)); settle(until: { !reset.isRunning(resetID) })
        assert(reset.state.scripts.isEmpty && reset.state.history.isEmpty && !reset.state.enabled)
        reset.shutdown()
    }
    private static func run(_ row: ScriptDefinition, runner: ShellScriptRunner = ShellScriptRunner(pathProvider: { "/usr/bin:/bin" })) -> ScriptResult {
        let result = Locked<ScriptResult?>(nil)
        let operation = runner.start(row) { value in result.withValue { $0 = value } }
        settle(until: { result.snapshot != nil }, timeout: 8)
        if result.snapshot == nil { operation.cancel(); assertionFailure("Script did not finish") }
        return result.snapshot!
    }
    private static func execution(root: URL) throws {
        var row = definition(root: root)
        let tool = root.appendingPathComponent("quoted ' program.sh")
        try Data("#!/bin/sh\nprintf '%s|%s|%s' \"$1\" \"$PWD\" \"$(pwd)\"\nprintf stderr >&2\n".utf8).write(to: tool)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tool.path)
        row.program = tool.lastPathComponent; row.arguments = "'hello world'"
        let result = run(row, runner: ShellScriptRunner(pathProvider: { root.path + ":/usr/bin:/bin" }))
        assert(result.exitCode == 0 && result.failure == nil)
        assert(String(decoding: result.output, as: UTF8.self) == "hello world|\(root.path)|\(root.path)stderr")
        row.program = "./" + tool.lastPathComponent
        assert(run(row).exitCode == 0, "Relative executables resolve against PWD")
        row.program = tool.path; assert(run(row).exitCode == 0)
        row = definition(root: root); row.program = "printf"; row.arguments = "'%s' \"$PWD\" | /usr/bin/tr 'a-z' 'A-Z'"
        assert(String(decoding: run(row).output, as: UTF8.self) == root.path.uppercased())
        row.program = "/bin/cat"; row.arguments = ""; assert(run(row).exitCode == 0, "stdin must be EOF")
        let customShell = root.appendingPathComponent("custom-shell")
        try Data("#!/bin/sh\nexec /bin/sh \"$@\"\n".utf8).write(to: customShell)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: customShell.path)
        for shell in ["/bin/zsh", "/bin/bash", "/bin/sh", customShell.path] {
            row = definition(root: root); row.shell = shell
            let value = run(row); assert(value.exitCode == 0 && value.failure == nil)
        }
        row = definition(root: root); row.arguments = "'%s' *.sh"
        assert(String(decoding: run(row).output, as: UTF8.self) == tool.lastPathComponent, "Globs are interpreted by the shell")
        row.program = "jimmy-tweaks-missing-program"; assert(run(row).failure != nil)
        let loginShell = root.appendingPathComponent("test-login-shell")
        try Data("#!/bin/sh\nprintf 'startup noise\\n'\nPATH=/usr/bin:/bin\nexport PATH\nexec /bin/sh \"$@\"\n".utf8).write(to: loginShell)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: loginShell.path)
        row = definition(root: root); row.program = "printf"
        assert(run(row, runner: ShellScriptRunner(loginShell: loginShell.path)).exitCode == 0, "Login shell PATH is extracted despite startup output")
        assert(run(row, runner: ShellScriptRunner(loginShell: "/missing-login-shell")).failure != nil)
        row = definition(root: root); row.arguments = "'unterminated"; assert(run(row).exitCode != 0)
        let nonExecutable = root.appendingPathComponent("not-executable")
        try Data("text".utf8).write(to: nonExecutable); row.program = nonExecutable.path; assert(row.validationError != nil)
        row = definition(root: root); row.program = "/usr/bin/head"; row.arguments = "-c 200000 /dev/zero"
        let big = run(row); assert(big.exitCode == 0 && big.output.count == 65_536 && big.truncated)
        let file = root.appendingPathComponent("output.log")
        try Data("existing\n".utf8).write(to: file)
        row.output = .appendFile(path: file.path)
        let appended = run(row)
        assert(appended.exitCode == 0 && appended.output.isEmpty)
        let fileData = try Data(contentsOf: file); assert(fileData.count == 200_009)
        row = definition(root: root); row.output = .appendFile(path: root.appendingPathComponent("new.log").path)
        assert(run(row).exitCode == 0)
        row.output = .appendFile(path: root.appendingPathComponent("missing/output.log").path)
        assert(run(row).failure != nil)
        row.output = .appendFile(path: root.path); assert(run(row).failure != nil)
        row = definition(root: root); row.program = "/bin/sh"; row.arguments = "-c 'exit 7'"
        assert(run(row).exitCode == 7)
        row.arguments = "-c 'kill -TERM $$'"; assert(run(row).signal == SIGTERM)
        row.program = "/bin/sleep"; row.arguments = "60"; row.timeout = 0.05
        assert(run(row).failure == "Timed out")

        // The leader ignores TERM and starts a child. Cancellation must kill both and wait for cleanup.
        let pidFile = root.appendingPathComponent("child.pid")
        row = definition(root: root); row.program = "/bin/sh"
        row.arguments = "-c 'trap \"\" TERM; /bin/sleep 60 & echo $! > \"$1\"; wait' test \"\(pidFile.path)\""
        let completed = Locked<ScriptResult?>(nil), runner = ShellScriptRunner(pathProvider: { "/usr/bin:/bin" })
        let operation = runner.start(row) { result in completed.withValue { $0 = result } }
        settle(until: { FileManager.default.fileExists(atPath: pidFile.path) }, timeout: 2)
        let child = Int32(try String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))!
        operation.cancel(); settle(until: { completed.snapshot != nil }, timeout: 5)
        assert(completed.snapshot?.failure == "Cancelled")
        settle(until: { kill(child, 0) != 0 }, timeout: 2)
        assert(kill(child, 0) != 0, "Child process survived cancellation")
    }
    private static func editor(root: URL) throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults())
        let logger = FileLogger(directory: root.appendingPathComponent("logs"))
        let permissions = PermissionCoordinator(), runtime = RuntimeCoordinator(preferences: preferences, permissions: permissions, logger: logger)
        let context = SettingsContext(preferences: preferences, permissions: permissions, runtime: runtime, logger: logger, login: LoginService(preferences: preferences))
        let page = RecurringScriptsPageController(.recurringScripts, context: context); _ = page.view
        let id = try context.scripts.add(); var row = definition(root: root); row.id = id; try context.scripts.update(row)
        page.selectScript(id)
        assert(page.editor.window?.isVisible == true && page.editor.window?.title == "Script Editor")
        assert(page.controls["recurringScripts.arguments"] is CommitField)
        for id in ["program.browse", "directory.browse", "file.browse", "customShell.browse"] { assert(page.controls["recurringScripts." + id] is ActionButton) }
        assert(page.controls["recurringScripts.arguments"]!.isDescendant(of: page.editor.content))
        assert(!page.controls["recurringScripts.arguments"]!.isDescendant(of: page.view))
        let arguments = page.controls["recurringScripts.arguments"] as! CommitField
        arguments.stringValue = "'draft value'"; page.editor.close(); page.selectScript(id)
        assert(arguments.stringValue == "'draft value'", "Closing editor retains draft")
        (page.controls["recurringScripts.save"] as! ActionButton).handler?()
        assert(context.scripts.state.scripts.first?.arguments == "'draft value'")
        let shell = page.controls["recurringScripts.shell"] as! ActionPopup
        shell.selectItem(at: 3); shell.handler?(3)
        (page.controls["recurringScripts.customShell"] as! CommitField).stringValue = "/bin/sh"
        (page.controls["recurringScripts.save"] as! ActionButton).handler?()
        assert(context.scripts.state.scripts.first?.shell == "/bin/sh")
        assert(context.catalog.search("draft value").isEmpty)
        page.editor.close()
        let settings = SettingsWindowController(context: context); settings.showWindow(nil)
        context.navigate?(SearchDestination(page: .recurringScripts, controlID: "recurringScripts.arguments", scriptID: id))
        settle(timeout: 0.1)
        let visible = settings.window!.contentViewController!.children.flatMap(\.children).compactMap { $0 as? RecurringScriptsPageController }.first!
        assert(visible.editor.window?.isVisible == true && visible.editor.window !== settings.window)
        for width in [720.0, 560.0] {
            let window = visible.editor.window!
            window.setContentSize(NSSize(width: width, height: 700)); settle(timeout: 0.1); window.layoutIfNeeded()
            let document = visible.editor.scroll.documentView!
            for key in ["name", "program", "arguments", "directory", "schedule", "timeout"] {
                let control = visible.controls["recurringScripts." + key]!
                let rect = document.convert(control.bounds, from: control)
                assert(rect.minX >= 0 && rect.maxX <= document.bounds.width + 1, "Editor fields fit the minimum width: \(key)")
            }
            let content = window.contentView!, bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("script-editor-\(Int(width)).png"))
        }
        for width in [960.0, 780.0] {
            let window = settings.window!; window.setContentSize(NSSize(width: width, height: 700)); settle(timeout: 0.1); window.layoutIfNeeded()
            for table in [visible.scriptsTable, visible.historyTable] {
                assert(table.rect(ofColumn: table.numberOfColumns - 1).maxX <= table.enclosingScrollView!.contentSize.width + 1, "All history/list columns fit the minimum Settings width")
            }
            let content = window.contentView!, bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("script-activity-\(Int(width)).png"))
        }
        visible.focus("recurringScripts.save"); settle()
        let save = visible.controls["recurringScripts.save"]!, document = visible.editor.scroll.documentView!
        assert(visible.editor.scroll.documentVisibleRect.intersects(document.convert(save.bounds, from: save)))
        visible.editor.close(); settings.close()
        context.scripts.shutdown(); context.requests.shutdown()
    }
}
