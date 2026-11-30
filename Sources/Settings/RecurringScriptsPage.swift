import AppKit

final class RecurringScriptsPageController: SettingsPageController, NSTableViewDataSource, NSTableViewDelegate {
    let scriptsTable = NSTableView(), historyTable = NSTableView()
    private(set) var editor: RequestEditorWindowController!
    private var selectedID: UUID?, selectedRunID: UUID?, draft: ScriptDefinition?
    private var updating = false, switching = false
    private let moduleToggle = ActionButton("Enable Recurring Scripts") {}
    private let rowToggle = ActionButton("Enable scheduled runs") {}
    private let timeoutToggle = ActionButton("Limit execution time") {}
    private let status = UI.caption(""), validation = UI.caption(""), actionError = UI.caption("")
    private let nameField = CommitField(), programField = CommitField(), argumentsField = CommitField()
    private let directoryField = CommitField(), shellField = CommitField(), fileField = CommitField()
    private let minutesField = CommitField(value: "60"), timeField = CommitField(value: "09:00"), timeoutField = CommitField(value: "3600")
    private let outputView = NSTextView()
    private var shellPopup: ActionPopup!, outputPopup: ActionPopup!, schedulePopup: ActionPopup!
    private var customShellRow: NSStackView!, fileRow: NSStackView!, minutesRow: NSStackView!, timeRow: NSStackView!
    private static let shells = ["/bin/zsh", "/bin/bash", "/bin/sh"]
    private static let intervals = [5, 30, 60, 360, 1440]
    private static let schedules = ["Manual Only", "Every 5 minutes", "Every 30 minutes", "Every 1 hour", "Every 6 hours", "Every day", "Custom interval", "Daily at time"]
    private var model: ScriptController { context.scripts }
    deinit { editor?.close() }

    override func build() {
        let module = card("Recurring Scripts")
        add(UI.caption("Run local programs manually or on a schedule. Pausing or disabling prevents new runs and lets active commands finish. Quit stops all commands. Missed runs are skipped."), to: module)
        moduleToggle.setButtonType(.switch); add(moduleToggle, to: module); add(status, to: module)
        metadata(moduleToggle, id: "recurringScripts.enabled", label: "Enable Recurring Scripts", description: "Enable manual runs and script schedules.", keywords: ["shell", "executable", "recurring", "reoccurring"])
        metadata(status, id: "recurringScripts.status", label: "Script Status", description: "Running commands, schedules, and storage errors.")
        moduleToggle.handler = { [weak self] in guard let self else { return }; self.perform { try self.model.setEnabled(self.moduleToggle.state == .on) } }
        let list = card("Saved Scripts")
        setupTable(scriptsTable, columns: [("name", "Name", 120), ("program", "Program", 130), ("state", "State", 90), ("next", "Next Run", 125), ("result", "Last Result", 110)])
        add(UI.scrollTable(scriptsTable, height: 150), to: list)
        scriptsTable.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        metadata(scriptsTable, id: "recurringScripts.list", label: "Saved Scripts", description: "Select a program to edit in a separate window.")
        action("Add Script", id: "recurringScripts.add", description: "Create a manual-only script in a separate editor.", to: list) { [weak self] in
            self?.resolveDraft { [weak self] in guard let self else { return }; self.perform { self.open(try self.model.add()) } }
        }
        action("Edit…", id: "recurringScripts.edit", description: "Open the selected script in its own window.", to: list, enabled: { [weak self] in self?.selectedID != nil }) { [weak self] in
            guard let self, let id = self.selectedID else { return }; self.selectScript(id)
        }
        action("Duplicate", id: "recurringScripts.duplicate", description: "Copy a script with scheduled execution disabled.", to: list, enabled: { [weak self] in self?.selectedID != nil }) { [weak self] in
            self?.resolveDraft { [weak self] in guard let self, let id = self.selectedID else { return }; self.perform { self.open(try self.model.duplicate(id)) } }
        }
        action("Remove", id: "recurringScripts.remove", description: "Remove the script and cancel its run. History and external output files remain.", to: list, enabled: { [weak self] in self?.selectedID != nil }) { [weak self] in
            guard let self, let id = self.selectedID else { return }; self.perform { try self.model.remove(id) }
        }
        actionError.textColor = .systemRed; actionError.isHidden = true; add(actionError, to: list)
        buildEditor()
        let history = card("Run History")
        add(UI.caption("Latest 100 runs. Internal logs retain up to 64 KiB per run. File output keeps status and a file link here. Select a run to inspect it."), to: history)
        setupTable(historyTable, columns: [("time", "Started", 135), ("name", "Script", 120), ("exit", "Exit / Signal", 80), ("result", "Result", 130), ("duration", "Duration", 70)])
        add(UI.scrollTable(historyTable, height: 150), to: history)
        historyTable.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        metadata(historyTable, id: "recurringScripts.history", label: "Script Run History", description: "Inspect exit status, errors, duration, and saved output.")
        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.borderType = .lineBorder
        scroll.heightAnchor.constraint(equalToConstant: 210).isActive = true
        outputView.isRichText = false; outputView.isEditable = false; outputView.isSelectable = true
        outputView.font = .monospacedSystemFont(ofSize: 12, weight: .regular); outputView.textContainerInset = NSSize(width: 8, height: 8)
        outputView.isVerticallyResizable = true; outputView.isHorizontallyResizable = false
        outputView.autoresizingMask = [.width]; outputView.textContainer?.widthTracksTextView = true
        scroll.documentView = outputView; add(scroll, to: history)
        metadata(outputView, id: "recurringScripts.output", label: "Script Output", description: "Selectable plain-text output and run details.")
        action("Open Output File", id: "recurringScripts.openFile", description: "Open the selected run's appended output file.", to: history, enabled: { [weak self] in self?.selectedRun?.filePath != nil }) { [weak self] in
            guard let self, let path = self.selectedRun?.filePath else { return }
            self.context.openScriptOutput(path)
        }
        action("Clear History", id: "recurringScripts.clearHistory", description: "Clear saved run records and internal logs. External output files remain.", to: history) { [weak self] in
            guard let self else { return }; self.perform { try self.model.clearHistory() }
        }
        action("Reset Recurring Scripts…", id: "recurringScripts.reset", description: "Stop scripts, clear definitions and history, and disable the activity.", to: history) { [weak self] in
            self?.context.confirm?("Reset Recurring Scripts?", "All scripts will stop and saved definitions and history will be removed. External output files will remain.") { [weak self] in
                guard let self else { return }; self.perform { try self.model.reset() }
            }
        }
        selectedID = model.state.scripts.first?.id; loadSelection(); refreshValues()
    }
    private func buildEditor() {
        editor = RequestEditorWindowController(title: "Script Editor")
        let content = editor.content
        add(UI.label("Script Configuration", size: 18, weight: .semibold), to: content)
        field("Name", nameField, key: "name", description: "Name for this saved script.", to: content)
        pathField("Program / Script", programField, key: "program", directory: false, description: "Executable file path or a program name in the login shell PATH.", to: content)
        programField.placeholderString = "Program name or executable path"
        field("Arguments", argumentsField, key: "arguments", description: "One text field interpreted by the selected shell. Supports quotes, variables, wildcards, pipelines, and redirection.", to: content)
        argumentsField.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        add(UI.caption("Arguments use shell syntax. Redirection can send output elsewhere. Programs run without terminal input; scripts need an executable bit and a shebang."), to: content)
        pathField("Working Directory (PWD)", directoryField, key: "directory", directory: true, description: "Existing working directory. Relative executable paths are resolved here.", to: content)
        shellPopup = ActionPopup(items: Self.shells + ["Custom…"]) { [weak self] _ in self?.refreshEditor() }
        add(UI.horizontal([UI.label("Shell"), NSView(), shellPopup]), to: content)
        metadata(shellPopup, id: "recurringScripts.shell", label: "Execution Shell", description: "Choose zsh, bash, sh, or a custom shell supporting -c. PATH comes from the account's login shell.")
        customShellRow = pathField("Custom Shell", shellField, key: "customShell", directory: false, description: "Absolute path to an executable shell supporting -c.", to: content)
        outputPopup = ActionPopup(items: ["Internal Log", "Append to File"]) { [weak self] _ in self?.refreshEditor() }
        add(UI.horizontal([UI.label("Output"), NSView(), outputPopup]), to: content)
        metadata(outputPopup, id: "recurringScripts.destination", label: "Output Destination", description: "Capture stdout and stderr in internal history, or append them to a file.")
        fileRow = pathField("Output File", fileField, key: "file", directory: false, save: true, description: "Absolute path to an output file. Existing content is preserved.", to: content)
        schedulePopup = ActionPopup(items: Self.schedules) { [weak self] _ in self?.refreshEditor() }
        add(UI.horizontal([UI.label("Schedule"), NSView(), schedulePopup]), to: content)
        metadata(schedulePopup, id: "recurringScripts.schedule", label: "Script Schedule", description: "Manual Only, preset/custom minute interval, or daily local time.")
        minutesRow = UI.horizontal([UI.label("Interval in minutes"), minutesField]); add(minutesRow, to: content)
        timeRow = UI.horizontal([UI.label("Daily local time (HH:mm)"), timeField]); add(timeRow, to: content)
        metadata(minutesField, id: "recurringScripts.minutes", label: "Interval Minutes", description: "Whole number from 1 to 525,600.")
        metadata(timeField, id: "recurringScripts.time", label: "Daily Script Time", description: "Local 24-hour time, for example 09:30.")
        rowToggle.setButtonType(.switch); add(rowToggle, to: content)
        metadata(rowToggle, id: "recurringScripts.rowEnabled", label: "Enable Scheduled Script", description: "Allow this script's scheduled runs when the activity is enabled.")
        timeoutToggle.setButtonType(.switch); timeoutToggle.handler = { [weak self] in self?.refreshEditor() }
        add(UI.horizontal([timeoutToggle, timeoutField, UI.label("seconds")]), to: content)
        timeoutField.widthAnchor.constraint(equalToConstant: 100).isActive = true
        metadata(timeoutToggle, id: "recurringScripts.timeoutEnabled", label: "Limit Execution Time", description: "Optionally cancel a run after its timeout. Off by default.")
        metadata(timeoutField, id: "recurringScripts.timeout", label: "Execution Timeout", description: "Positive number of seconds after program launch.")
        validation.textColor = .systemRed; validation.isHidden = true; add(validation, to: content)
        action("Save", id: "recurringScripts.save", description: "Validate and save this configuration.", to: content, enabled: { [weak self] in self?.draft != nil }) { [weak self] in
            guard let self else { return }; self.perform { try self.saveDraft() }
        }
        action("Run Once", id: "recurringScripts.run", description: "Save and run once without changing the next scheduled time.", to: content, enabled: { [weak self] in
            guard let self, let id = self.selectedID else { return false }; return self.model.available && !self.model.isRunning(id)
        }) { [weak self] in
            guard let self, let id = self.selectedID else { return }; self.perform { try self.saveDraft(); try self.model.runNow(id) }
        }
        action("Cancel Run", id: "recurringScripts.cancel", description: "Stop the active command and its process group.", to: content, enabled: { [weak self] in
            guard let self, let id = self.selectedID else { return false }; return self.model.isRunning(id)
        }) { [weak self] in guard let self, let id = self.selectedID else { return }; self.model.cancel(id) }
    }
    private func field(_ title: String, _ field: CommitField, key: String, description: String, to content: NSStackView) {
        add(UI.label(title), to: content); add(field, to: content)
        metadata(field, id: "recurringScripts.\(key)", label: title, description: description)
    }
    @discardableResult private func pathField(_ title: String, _ field: CommitField, key: String, directory: Bool, save: Bool = false, description: String, to content: NSStackView) -> NSStackView {
        let button = ActionButton("Browse…") { [weak self, weak field] in
            guard let self, let window = self.editor.window, let field else { return }
            if save {
                let panel = NSSavePanel(); panel.canCreateDirectories = true; panel.nameFieldStringValue = "script-output.log"
                panel.title = "Append Output to File"; panel.prompt = "Choose"
                panel.message = "Existing content is preserved. Script output will be appended."
                panel.beginSheetModal(for: window) { response in if response == .OK, let url = panel.url { field.stringValue = url.path } }
            } else {
                let panel = NSOpenPanel(); panel.canChooseDirectories = directory; panel.canChooseFiles = !directory; panel.allowsMultipleSelection = false
                panel.beginSheetModal(for: window) { response in if response == .OK, let url = panel.url { field.stringValue = url.path } }
            }
        }
        let group = UI.vertical([UI.label(title), UI.horizontal([field, button])], spacing: 5); add(group, to: content)
        group.arrangedSubviews.forEach { $0.widthAnchor.constraint(equalTo: group.widthAnchor).isActive = true }
        metadata(field, id: "recurringScripts.\(key)", label: title, description: description)
        metadata(button, id: "recurringScripts.\(key).browse", label: "Browse \(title)", description: "Choose \(title.lowercased()) using the native file browser.")
        return group
    }
    private func loadSelection() {
        draft = model.state.scripts.first { $0.id == selectedID }
        let definition = draft ?? ScriptDefinition()
        nameField.stringValue = definition.name; programField.stringValue = definition.program; argumentsField.stringValue = definition.arguments
        directoryField.stringValue = definition.workingDirectory; shellField.stringValue = definition.shell
        shellPopup.selectItem(at: Self.shells.firstIndex(of: definition.shell) ?? 3)
        outputPopup.selectItem(at: definition.output.filePath == nil ? 0 : 1); fileField.stringValue = definition.output.filePath ?? ""
        rowToggle.state = definition.enabled ? .on : .off
        timeoutToggle.state = definition.timeout == nil ? .off : .on; timeoutField.stringValue = String(definition.timeout ?? 3600)
        switch definition.schedule {
        case .manual: schedulePopup.selectItem(at: 0)
        case .interval(let minutes): schedulePopup.selectItem(at: Self.intervals.firstIndex(of: minutes).map { $0 + 1 } ?? 6); minutesField.stringValue = String(minutes)
        case .daily(let hour, let minute): schedulePopup.selectItem(at: 7); timeField.stringValue = String(format: "%02d:%02d", hour, minute)
        }
        validation.isHidden = true; refreshEditor()
    }
    private func refreshEditor() {
        let selected = draft != nil
        [nameField, programField, argumentsField, directoryField, shellField, fileField, minutesField, timeField].forEach { $0.isEnabled = selected }
        [shellPopup, outputPopup, schedulePopup].forEach { $0?.isEnabled = selected }
        rowToggle.isEnabled = selected && schedulePopup.indexOfSelectedItem != 0
        if schedulePopup.indexOfSelectedItem == 0 { rowToggle.state = .off }
        timeoutToggle.isEnabled = selected; timeoutField.isEnabled = selected && timeoutToggle.state == .on
        customShellRow.isHidden = shellPopup.indexOfSelectedItem != 3; fileRow.isHidden = outputPopup.indexOfSelectedItem != 1
        minutesRow.isHidden = schedulePopup.indexOfSelectedItem != 6; timeRow.isHidden = schedulePopup.indexOfSelectedItem != 7
    }
    private func readDraft() throws -> ScriptDefinition {
        guard var definition = draft else { throw ScriptError("Select a script first.") }
        definition.name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        definition.program = programField.stringValue; definition.arguments = argumentsField.stringValue
        definition.workingDirectory = directoryField.stringValue
        definition.shell = shellPopup.indexOfSelectedItem == 3 ? shellField.stringValue : Self.shells[shellPopup.indexOfSelectedItem]
        definition.output = outputPopup.indexOfSelectedItem == 0 ? .internalLog : .appendFile(path: fileField.stringValue)
        definition.enabled = rowToggle.state == .on
        if timeoutToggle.state == .on {
            guard let seconds = Double(timeoutField.stringValue), seconds.isFinite, seconds > 0 else { throw ScriptError("Enter a positive timeout in seconds.") }
            definition.timeout = seconds
        } else { definition.timeout = nil }
        switch schedulePopup.indexOfSelectedItem {
        case 0: definition.schedule = .manual; definition.enabled = false
        case 6:
            guard let minutes = Int(minutesField.stringValue) else { throw ScriptError("Enter a whole number of minutes.") }
            definition.schedule = .interval(minutes: minutes)
        case 7:
            let parts = timeField.stringValue.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { throw ScriptError("Enter a local time such as 09:30.") }
            definition.schedule = .daily(hour: hour, minute: minute)
        default: definition.schedule = .interval(minutes: Self.intervals[schedulePopup.indexOfSelectedItem - 1])
        }
        return definition
    }
    private func saveDraft() throws {
        editor.window?.makeFirstResponder(nil)
        let definition = try readDraft(); try model.update(definition); draft = definition
    }
    private func resolveDraft(_ continuation: @escaping () -> Void) {
        guard !switching else { return }
        editor.window?.makeFirstResponder(nil)
        guard draft != nil, (try? readDraft()) != draft, let window = editor.window else { continuation(); return }
        if !window.isVisible { editor.present() }
        switching = true
        let alert = NSAlert(); alert.messageText = "Save changes to this script?"; alert.informativeText = "Save or discard your changes before switching scripts."
        alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Discard"); alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }; self.switching = false
            if response == .alertFirstButtonReturn {
                do { try self.saveDraft(); continuation() } catch { self.perform { throw error } }
            } else if response == .alertSecondButtonReturn { self.loadSelection(); continuation() }
            self.refreshValues()
        }
    }
    func selectScript(_ id: UUID) {
        guard model.state.scripts.contains(where: { $0.id == id }) else { return }
        if selectedID == id { editor.present(); return }
        resolveDraft { [weak self] in self?.open(id) }
    }
    private func open(_ id: UUID) {
        selectedID = id; loadSelection(); refreshValues(); editor.present()
    }
    private func perform(_ work: () throws -> Void) {
        do { try work(); validation.isHidden = true; actionError.isHidden = true }
        catch {
            let label = editor?.window?.isVisible == true ? validation : actionError
            label.stringValue = error.localizedDescription; label.isHidden = false
        }
        refreshValues()
    }
    override func focus(_ id: String) {
        guard let control = controls[id], control.isDescendant(of: editor.content) else { super.focus(id); return }
        guard selectedID != nil else { super.focus("recurringScripts.add"); return }
        editor.present(); focusControl(id, in: editor.scroll, window: editor.window)
    }
    override func refreshValues() {
        guard editor != nil else { return }
        if !model.state.scripts.contains(where: { $0.id == selectedID }) {
            editor.close(); selectedID = model.state.scripts.first?.id; loadSelection()
        }
        super.refreshValues(); refreshEditor()
        moduleToggle.state = model.state.enabled ? .on : .off; status.stringValue = model.status
        context.catalog.remove { $0.id.hasPrefix("recurringScripts.script.") }
        for definition in model.state.scripts {
            context.catalog.register(ControlMetadata(id: "recurringScripts.script.\(definition.id)", label: "Configured Script", description: "Open a saved script configuration. Content is excluded from search.", keywords: ["shell", "program", "schedule"], section: "Scripts", destination: SearchDestination(page: .recurringScripts, controlID: "recurringScripts.program", scriptID: definition.id)))
        }
        updating = true; scriptsTable.reloadData(); historyTable.reloadData()
        if let index = model.state.scripts.firstIndex(where: { $0.id == selectedID }) { scriptsTable.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false) } else { scriptsTable.deselectAll(nil) }
        if let index = model.state.history.firstIndex(where: { $0.id == selectedRunID }) { historyTable.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false) } else { selectedRunID = nil; historyTable.deselectAll(nil) }
        updating = false; showOutput()
    }
    private var selectedRun: ScriptRun? { model.state.history.first { $0.id == selectedRunID } }
    private func showOutput() {
        guard let run = selectedRun else { outputView.string = "Select a run to inspect its output."; return }
        let status = run.signal.map { "signal \($0)" } ?? run.exitCode.map { "exit \($0)" } ?? "—"
        let content = run.filePath.map { "Output appended to:\n\($0)" } ?? String(decoding: run.output, as: UTF8.self)
        outputView.string = "\(run.outcome) · \(status) · \(String(format: "%.2f", run.duration)) seconds\n\n" + content + (run.truncated ? "\n\n[Output truncated at 64 KiB]" : "")
    }
    private func setupTable(_ table: NSTableView, columns: [(String, String, CGFloat)]) {
        table.delegate = self; table.dataSource = self; table.rowHeight = 30; table.allowsEmptySelection = true; table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        for (id, title, width) in columns {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); column.title = title; column.width = width; column.minWidth = 45; table.addTableColumn(column)
        }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { tableView === scriptsTable ? model.state.scripts.count : model.state.history.count }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let table = notification.object as? NSTableView else { return }
        if table === scriptsTable, model.state.scripts.indices.contains(table.selectedRow) { selectScript(model.state.scripts[table.selectedRow].id) }
        else if table === historyTable {
            selectedRunID = model.state.history.indices.contains(table.selectedRow) ? model.state.history[table.selectedRow].id : nil
            super.refreshValues(); showOutput()
        }
    }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let column = tableColumn else { return nil }
        let text: String
        if tableView === scriptsTable {
            guard model.state.scripts.indices.contains(row) else { return nil }; let definition = model.state.scripts[row]
            switch column.identifier.rawValue {
            case "name": text = definition.name
            case "program": text = definition.program
            case "state": text = model.isRunning(definition.id) ? "Running" : definition.validationError != nil ? "Needs setup" : definition.schedule == .manual ? "Manual" : !definition.enabled ? "Disabled" : !model.available ? "Paused" : "Scheduled"
            case "next": text = model.nextRun(definition.id).map { DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short) } ?? "—"
            default: text = model.state.history.first { $0.scriptID == definition.id }?.outcome ?? "—"
            }
        } else {
            guard model.state.history.indices.contains(row) else { return nil }; let run = model.state.history[row]
            switch column.identifier.rawValue {
            case "time": text = DateFormatter.localizedString(from: run.started, dateStyle: .short, timeStyle: .medium)
            case "name": text = run.name
            case "exit": text = run.signal.map { "Signal \($0)" } ?? run.exitCode.map(String.init) ?? "—"
            case "result": text = run.outcome
            default: text = String(format: "%.2f s", run.duration)
            }
        }
        let cell = UI.cell(text, identifier: column.identifier, table: tableView); cell.toolTip = text; return cell
    }
}
