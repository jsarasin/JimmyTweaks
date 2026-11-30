import AppKit

private final class TimelyPickerDocument: NSView { override var isFlipped: Bool { true } }

private final class TimelyLiveField: NSTextField, NSTextFieldDelegate {
    var changed: ((String) -> Void)?
    init(_ text: String) {
        super.init(frame: .zero); stringValue = text; delegate = self
        usesSingleLineMode = true; cell?.isScrollable = true
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    func controlTextDidChange(_ obj: Notification) { changed?(stringValue) }
}

private final class TimelyIconPicker: NSViewController, NSSearchFieldDelegate {
    let search = NSSearchField()
    private let grid = NSStackView()
    private let results = UI.caption("")
    var select: ((String?) -> Void)?
    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 418, height: 410))
        preferredContentSize = NSSize(width: 418, height: 410)
        view.widthAnchor.constraint(equalToConstant: 418).isActive = true
        view.heightAnchor.constraint(equalToConstant: 410).isActive = true
        search.placeholderString = "Search icons: study, laundry, code…"; search.delegate = self
        search.setAccessibilityLabel("Search activity icons")
        let automatic = ActionButton("Match icon to activity title") { [weak self] in self?.select?(nil) }
        automatic.controlSize = .small; automatic.isBordered = false; automatic.alignment = .left
        automatic.attributedTitle = NSAttributedString(string: automatic.title, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.linkColor])
        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.drawsBackground = false
        let document = TimelyPickerDocument(); document.translatesAutoresizingMaskIntoConstraints = false; scroll.documentView = document
        grid.orientation = .vertical; grid.alignment = .leading; grid.spacing = 8
        UI.pin(grid, in: document, inset: 4); document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: 275).isActive = true
        let content = UI.vertical([search, automatic, results, scroll], spacing: 10)
        UI.pin(content, in: view, inset: 14)
        content.arrangedSubviews.forEach { $0.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true }
        reload()
    }
    func controlTextDidChange(_ obj: Notification) { reload() }
    private func reload() {
        grid.arrangedSubviews.forEach { grid.removeArrangedSubview($0); $0.removeFromSuperview() }
        let icons = TimelyIcons.search(search.stringValue)
        results.stringValue = icons.isEmpty ? "No matching icons. Try another word." : "\(icons.count) activity icons"
        for start in stride(from: 0, to: icons.count, by: 5) {
            let items = icons[start..<min(start + 5, icons.count)].map { icon -> NSView in
                let button = ActionButton("") { [weak self] in self?.select?(icon.id) }
                button.image = TimelyIconArt.image(icon.id); button.imageScaling = .scaleProportionallyDown
                button.isBordered = false; button.setAccessibilityLabel(icon.title); button.toolTip = ([icon.title] + icon.aliases).joined(separator: ", ")
                button.widthAnchor.constraint(equalToConstant: 52).isActive = true; button.heightAnchor.constraint(equalToConstant: 48).isActive = true
                let label = UI.caption(icon.title); label.alignment = .center; label.maximumNumberOfLines = 2
                let cell = UI.vertical([button, label], spacing: 2); cell.alignment = .centerX
                cell.widthAnchor.constraint(equalToConstant: 68).isActive = true
                label.widthAnchor.constraint(equalTo: cell.widthAnchor).isActive = true
                return cell
            }
            grid.addArrangedSubview(UI.horizontal(items, spacing: 6))
        }
    }
}

final class TimelyHelperPageController: SettingsPageController, NSTableViewDataSource, NSTableViewDelegate {
    private var model: TimelyHelperController { context.timelyHelper }
    private(set) var draft = TimelySchedule()
    private var original: TimelySchedule?
    private let table = NSTableView()
    private var tableHeight: NSLayoutConstraint!
    private var soundPicker: ActionPopup!
    private let soundVolume = NSSlider()
    private let soundVolumeLabel = UI.label("100%")
    private let soundError = UI.caption("")
    private let status = UI.label("", size: 15, weight: .medium)
    private let total = UI.caption("")
    private let draftTitle = UI.label("New schedule", size: 15, weight: .semibold)
    private let errorLabel = UI.caption("")
    private var savedPicker: ActionPopup!
    private var pickerIDs: [UUID] = []
    private var savedSnapshot: [TimelySchedule] = []
    private var iconPopover: NSPopover?
    private var tickObserver: NSObjectProtocol?
    private var pauseButton: ActionButton!

    override func build() {
        buildLibrary()
        add(UI.caption("Make a little time for each activity. Enter durations in hours, minutes, and seconds, then press Play. No schedule name is needed."))
        let playback = card("Now Playing")
        add(status, to: playback)
        let play = ActionButton("Play") { [weak self] in
            guard let self else { return }; self.perform { try self.model.play(self.validatedDraft()) }
        }
        play.image = NSImage(systemSymbolName: "play.fill", accessibilityDescription: "Play"); play.imagePosition = .imageLeading
        pauseButton = ActionButton("Pause") { [weak self] in self?.model.togglePause() }
        let skip = ActionButton("Skip") { [weak self] in self?.model.skip() }
        let stop = ActionButton("Stop") { [weak self] in self?.model.stop() }
        add(UI.horizontal([play, pauseButton, skip, stop, NSView()]), to: playback)
        for (button, id, label, description) in [
            (play, "play", "Play Schedule", "Start this sequence immediately without saving or naming it."),
            (pauseButton!, "pause", "Pause or Resume", "Pause the current activity or resume its remaining duration."),
            (skip, "skip", "Skip Activity", "Immediately advance to the next activity."),
            (stop, "stop", "Stop Schedule", "End playback. The schedule stays available in the editor.")
        ] { metadata(button, id: "timelyHelper.\(id)", label: label, description: description, keywords: ["timer", "countdown", "focus", "schedule"], section: "Playback") }
        refreshers.append { [weak self, weak play, weak skip, weak stop] in
            guard let self else { return }
            play?.isEnabled = self.model.available && self.model.run == nil
            self.pauseButton.isEnabled = self.model.available && self.model.run != nil
            skip?.isEnabled = self.model.available && self.model.run != nil; stop?.isEnabled = self.model.run != nil
        }
        add(UI.caption("Activities advance automatically. Sleep, switching away from your session, and Suspend All pause the countdown. Quit ends playback."), to: playback)

        let notifications = card("Notifications")
        soundPicker = ActionPopup(items: TimelyNotificationSound.names) { [weak self] index in
            self?.model.setNotificationSound(TimelyNotificationSound.names[index])
        }
        let preview = ActionButton("Preview") { [weak self] in self?.model.previewNotificationSound() }
        add(UI.horizontal([UI.label("Shared notification sound"), NSView(), soundPicker, preview]), to: notifications)
        metadata(soundPicker, id: "timelyHelper.notificationSound", label: "Shared Notification Sound", description: "Choose one sound for all activities and saved schedules.", keywords: ["audio", "alert", "global", "volume"], section: "Notifications")
        metadata(preview, id: "timelyHelper.previewSound", label: "Preview Notification Sound", description: "Play the shared sound at the selected system volume, then restore the previous volume.", section: "Notifications")
        refreshers.append { [weak self, weak preview] in preview?.isEnabled = self?.model.available == true }
        soundVolume.minValue = 0; soundVolume.maxValue = 100; soundVolume.isContinuous = true
        soundVolume.setContentHuggingPriority(.defaultLow, for: .horizontal)
        soundVolume.target = self; soundVolume.action = #selector(changeSoundVolume(_:))
        soundVolumeLabel.alignment = .right
        soundVolumeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        soundVolumeLabel.widthAnchor.constraint(equalToConstant: 44).isActive = true
        add(UI.horizontal([UI.label("Notification volume"), soundVolume, soundVolumeLabel]), to: notifications)
        metadata(soundVolume, id: "timelyHelper.notificationVolume", label: "Notification Volume", description: "Choose the temporary system output volume for notification sounds, from 0% to 100%.", keywords: ["volume", "sound", "slider", "system", "audio"], section: "Notifications", value: { [weak self] in self.map { "\($0.model.notificationSoundVolume)%" } })
        add(UI.caption("Checked activities play this sound when they finish, including the last activity. The selected volume and unmute apply temporarily; your previous output settings are restored afterward. At 0%, notifications are silent."), to: notifications)
        soundError.textColor = .systemOrange; soundError.isHidden = true; add(soundError, to: notifications)

        let editor = card("")
        add(draftTitle, to: editor)
        buildTable(to: editor)
        action("Add Activity", id: "timelyHelper.add", description: "Append another activity to the sequence.", keywords: ["task", "row", "duration"], to: editor) { [weak self] in
            self?.draft.steps.append(TimelyStep()); self?.rebuildRows()
        }
        add(total, to: editor)
        errorLabel.textColor = .systemRed; errorLabel.isHidden = true; add(errorLabel, to: editor)

        rebuildRows()
        tickObserver = NotificationCenter.default.addObserver(forName: .timelyHelperTick, object: model, queue: .main) { [weak self] _ in self?.refreshPlayback() }
    }
    private func buildLibrary() {
        let library = card("Saved Schedules")
        savedPicker = ActionPopup(items: ["Choose a saved schedule…"]) { [weak self] index in
            guard let self, index > 0, self.pickerIDs.indices.contains(index - 1), let schedule = self.model.saved.first(where: { $0.id == self.pickerIDs[index - 1] }) else { return }
            self.savedPicker.selectItem(at: 0)
            self.resolveDraft { [weak self] in self?.load(schedule, original: schedule) }
        }
        savedPicker.setContentHuggingPriority(.defaultLow, for: .horizontal)
        savedPicker.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let new = libraryButton("doc.badge.plus", "New Schedule") { [weak self] in self?.resolveDraft { [weak self] in self?.load(TimelySchedule(), original: nil) } }
        let save = libraryButton("square.and.arrow.down", "Save Schedule") { [weak self] in self?.save() }
        let delete = libraryButton("trash", "Delete Saved Schedule") { [weak self] in self?.deleteSaved() }
        let reset = libraryButton("arrow.counterclockwise", "Reset Saved Schedules") { [weak self] in
            self?.context.confirm?("Reset Saved Schedules?", "All saved Timely Helper schedules will be removed. The current editor and playback will remain.") { [weak self] in self?.model.resetSaved() }
        }
        add(UI.horizontal([savedPicker, new, save, delete, reset], spacing: 8), to: library)
        metadata(savedPicker, id: "timelyHelper.saved", label: "Saved Schedules", description: "Load a named schedule into the editor. Playback uses its own copy.", section: "Library")
        metadata(new, id: "timelyHelper.new", label: "New Schedule", description: "Create an unnamed schedule with a blank activity.", keywords: ["quick", "temporary"], section: "Library")
        metadata(save, id: "timelyHelper.save", label: "Save Schedule", description: "Name and save this schedule locally for reuse.", section: "Library")
        metadata(delete, id: "timelyHelper.delete", label: "Delete Saved Schedule", description: "Remove the saved version of the schedule in the editor.", section: "Library")
        metadata(reset, id: "timelyHelper.reset", label: "Reset Saved Schedules", description: "Remove all saved schedules. The current editor and playback are kept.", section: "Library")
        refreshers.append { [weak self, weak delete, weak reset] in
            guard let self else { return }
            delete?.isEnabled = self.model.saved.contains { $0.id == self.draft.id }
            reset?.isEnabled = !self.model.saved.isEmpty || self.model.loadError != nil
        }
    }
    private func libraryButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> ActionButton {
        let button = ActionButton("") { action() }
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.imagePosition = .imageOnly; button.toolTip = label
        button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        button.heightAnchor.constraint(equalToConstant: 28).isActive = true
        button.setAccessibilityLabel(label)
        return button
    }
    @objc private func changeSoundVolume(_ sender: NSSlider) {
        model.setNotificationSoundVolume(Int(sender.doubleValue.rounded()))
        soundVolumeLabel.stringValue = "\(model.notificationSoundVolume)%"
    }
    private func buildTable(to editor: NSStackView) {
        table.delegate = self; table.dataSource = self; table.rowHeight = 26
        table.intercellSpacing = .zero; table.style = .plain
        table.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        table.gridColor = .separatorColor; table.backgroundColor = .textBackgroundColor
        table.usesAlternatingRowBackgroundColors = true; table.selectionHighlightStyle = .regular
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.allowsColumnReordering = false; table.allowsColumnResizing = true
        for (id, title, width) in [("icon", "Icon", 30.0), ("title", "Activity", 180), ("duration", "hh:mm:ss", 84), ("sound", "Notification Sound", 118), ("actions", "", 60)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); column.title = title; column.width = width
            if id == "title" { column.minWidth = 95; column.resizingMask = [.autoresizingMask, .userResizingMask] }
            else { column.minWidth = width; column.maxWidth = width; column.resizingMask = [] }
            column.headerCell.font = .systemFont(ofSize: 11, weight: .medium)
            column.headerCell.alignment = id == "sound" ? .center : .left
            table.addTableColumn(column)
        }
        if let header = table.headerView { var frame = header.frame; frame.size.height = 22; header.frame = frame }
        let sheet = NSScrollView(); sheet.documentView = table; sheet.hasVerticalScroller = true; sheet.autohidesScrollers = true
        sheet.borderType = .lineBorder; sheet.drawsBackground = true
        tableHeight = sheet.heightAnchor.constraint(equalToConstant: 102); tableHeight.isActive = true
        add(sheet, to: editor)
        metadata(table, id: "timelyHelper.editor", label: "Schedule Activities", description: "A compact spreadsheet of activity icons, titles, durations, and notification sound checkboxes.", keywords: ["table", "spreadsheet", "rows", "columns"], section: "Editor")
    }
    private func rebuildRows() {
        iconPopover?.close(); iconPopover = nil
        context.catalog.remove { $0.id.hasPrefix("timelyHelper.row.") }
        controls = controls.filter { !$0.key.hasPrefix("timelyHelper.row.") }
        tableHeight.constant = max(78, min(284, CGFloat(draft.steps.count) * 26 + 24))
        table.reloadData(); view.layoutSubtreeIfNeeded()
        // Materialize row controls for keyboard/search navigation, including rows below the viewport.
        for row in draft.steps.indices { for column in table.tableColumns.indices { _ = table.view(atColumn: column, row: row, makeIfNecessary: true) } }
        updateTotal()
    }
    func numberOfRows(in tableView: NSTableView) -> Int { draft.steps.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard draft.steps.indices.contains(row), let column = tableColumn else { return nil }
        let step = draft.steps[row]
        func register(_ control: NSView, _ suffix: String, _ label: String, _ description: String) {
            metadata(control, id: "timelyHelper.row.\(step.id).\(suffix)", label: "Activity \(row + 1) \(label)", description: description, keywords: ["activity", suffix], section: "Editor")
        }
        func cell(_ control: NSView, centered: Bool = false) -> NSView {
            let cell = NSTableCellView(); control.translatesAutoresizingMaskIntoConstraints = false; cell.addSubview(control)
            control.centerYAnchor.constraint(equalTo: cell.centerYAnchor).isActive = true
            if centered { control.centerXAnchor.constraint(equalTo: cell.centerXAnchor).isActive = true }
            else {
                control.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4).isActive = true
                control.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4).isActive = true
            }
            return cell
        }
        switch column.identifier.rawValue {
        case "icon":
            let icon = ActionButton("") {}; icon.image = TimelyIconArt.image(step.iconID); icon.isBordered = false; icon.imageScaling = .scaleProportionallyDown
            icon.widthAnchor.constraint(equalToConstant: 24).isActive = true; icon.heightAnchor.constraint(equalToConstant: 24).isActive = true
            icon.handler = { [weak self, weak icon] in if let icon { self?.chooseIcon(step.id, anchor: icon) } }
            register(icon, "icon", "Icon", "Choose an icon from the searchable library, or use automatic title matching.")
            return cell(icon, centered: true)
        case "title", "duration":
            let isTitle = column.identifier.rawValue == "title"
            let field = TimelyLiveField(isTitle ? step.title : TimelyDuration.text(step.seconds))
            field.isBezeled = false; field.isBordered = false; field.drawsBackground = false; field.focusRingType = .none
            field.font = isTitle ? .systemFont(ofSize: 12) : .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            field.alignment = isTitle ? .left : .right; field.controlSize = .small
            field.placeholderString = isTitle ? "Activity title" : "hh:mm:ss"
            field.heightAnchor.constraint(equalToConstant: 20).isActive = true
            field.changed = { [weak self, weak field] text in
                guard let self, let i = self.draft.steps.firstIndex(where: { $0.id == step.id }) else { return }
                if isTitle {
                    self.draft.steps[i].setTitle(text)
                    (self.controls["timelyHelper.row.\(step.id).icon"] as? NSButton)?.image = TimelyIconArt.image(self.draft.steps[i].iconID)
                } else {
                    let value = TimelyDuration.parse(text); self.draft.steps[i].seconds = value ?? 0
                    field?.textColor = value == nil ? .systemRed : .labelColor
                    field?.toolTip = value == nil ? "Enter hours:minutes:seconds, at least 00:00:01. Minutes and seconds must be 0–59." : "Duration in hours:minutes:seconds"
                    self.updateTotal()
                }
            }
            register(field, isTitle ? "title" : "duration", isTitle ? "Title" : "Duration", isTitle ? "Enter a title. Its icon matches automatically until you choose one." : "Enter a count of hours, minutes, and seconds (hh:mm:ss).")
            return cell(field)
        case "sound":
            let checkbox = ActionButton("") {}; checkbox.setButtonType(.switch); checkbox.controlSize = .small
            checkbox.state = step.notificationSound ? .on : .off
            checkbox.handler = { [weak self, weak checkbox] in
                guard let self, let i = self.draft.steps.firstIndex(where: { $0.id == step.id }) else { return }
                self.draft.steps[i].notificationSound = checkbox?.state == .on
            }
            checkbox.toolTip = "Play the shared notification sound at the selected volume when this activity finishes."
            register(checkbox, "sound", "Notification Sound", checkbox.toolTip!)
            return cell(checkbox, centered: true)
        default:
            let up = mini("chevron.up", "Move activity up") { [weak self] in self?.move(step.id, by: -1) }; up.isEnabled = row > 0
            let down = mini("chevron.down", "Move activity down") { [weak self] in self?.move(step.id, by: 1) }; down.isEnabled = row + 1 < draft.steps.count
            let remove = mini("minus.circle", "Remove activity") { [weak self] in self?.draft.steps.removeAll { $0.id == step.id }; self?.rebuildRows() }
            register(up, "up", "Move Up", "Move this activity earlier in the sequence.")
            register(down, "down", "Move Down", "Move this activity later in the sequence.")
            register(remove, "remove", "Remove", "Remove this activity from the editor.")
            return cell(UI.horizontal([up, down, remove], spacing: 0), centered: true)
        }
    }
    private func mini(_ symbol: String, _ label: String, action: @escaping () -> Void) -> ActionButton {
        let button = ActionButton("") { action() }; button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label); button.toolTip = label
        button.widthAnchor.constraint(equalToConstant: 18).isActive = true
        return button
    }
    private func move(_ id: UUID, by offset: Int) {
        guard let index = draft.steps.firstIndex(where: { $0.id == id }), draft.steps.indices.contains(index + offset) else { return }
        draft.steps.swapAt(index, index + offset); rebuildRows()
    }
    private func chooseIcon(_ id: UUID, anchor: NSView) {
        iconPopover?.close()
        let picker = TimelyIconPicker(), popover = NSPopover(); popover.behavior = .transient; popover.contentViewController = picker
        popover.contentSize = NSSize(width: 418, height: 410)
        picker.select = { [weak self, weak popover, weak anchor] choice in
            guard let self, let i = self.draft.steps.firstIndex(where: { $0.id == id }) else { return }
            self.draft.steps[i].manualIcon = choice != nil
            self.draft.steps[i].iconID = choice ?? TimelyIcons.match(self.draft.steps[i].title) ?? "clock"
            (anchor as? NSButton)?.image = TimelyIconArt.image(self.draft.steps[i].iconID)
            popover?.close()
        }
        iconPopover = popover; popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        popover.contentViewController?.view.window?.makeFirstResponder(picker.search)
    }
    private func validatedDraft() throws -> TimelySchedule {
        view.window?.makeFirstResponder(nil)
        if let error = draft.validationError { throw TimelyError(error) }
        return draft
    }
    private func save(completion: (() -> Void)? = nil) {
        do { _ = try validatedDraft() } catch { showError(error); return }
        guard let window = view.window, window.attachedSheet == nil else { return }
        let alert = NSAlert(); alert.messageText = "Save Schedule"; alert.informativeText = "Give this schedule a name so you can use it again."
        alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Cancel")
        let field = NSTextField(string: draft.name); field.frame = NSRect(x: 0, y: 0, width: 300, height: 24); field.placeholderString = "Schedule name"; field.setAccessibilityLabel("Schedule name"); alert.accessoryView = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            self.perform {
                let saved = try self.model.save(self.draft, name: field.stringValue)
                self.draft = saved; self.original = saved; self.draftTitle.stringValue = saved.name; completion?()
            }
        }
        alert.window.makeFirstResponder(field)
    }
    private func resolveDraft(_ next: @escaping () -> Void) {
        let meaningful = draft.steps.contains { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard meaningful, original != draft, let window = view.window else { next(); return }
        let alert = NSAlert(); alert.messageText = "Keep this schedule?"; alert.informativeText = "Save the schedule before opening another, or discard your editor changes. Playback will continue."
        alert.addButton(withTitle: "Save…"); alert.addButton(withTitle: "Discard"); alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertFirstButtonReturn { DispatchQueue.main.async { self?.save(completion: next) } }
            else if response == .alertSecondButtonReturn { next() }
        }
    }
    private func deleteSaved() {
        guard let window = view.window else { return }
        let alert = NSAlert(); alert.messageText = "Delete Saved Schedule?"; alert.informativeText = "The saved version will be removed. Your editor and any playback will remain."
        alert.addButton(withTitle: "Delete"); alert.addButton(withTitle: "Cancel")
        let id = draft.id
        alert.beginSheetModal(for: window) { [weak self] response in if response == .alertFirstButtonReturn { self?.perform { try self?.model.deleteSaved(id) }; self?.original = nil } }
    }
    private func load(_ schedule: TimelySchedule, original: TimelySchedule?) {
        draft = schedule; self.original = original; draftTitle.stringValue = schedule.name.isEmpty ? "New schedule" : schedule.name
        errorLabel.isHidden = true; rebuildRows(); refreshValues()
    }
    private func updateTotal() { total.stringValue = "\(draft.steps.count) activities · Total: \(TimelyDuration.description(draft.totalSeconds))" }
    private func perform(_ work: () throws -> Void) {
        do { try work(); errorLabel.isHidden = true } catch { showError(error) }
        refreshValues()
    }
    private func showError(_ error: Error) { errorLabel.stringValue = error.localizedDescription; errorLabel.isHidden = false }
    private func refreshPlayback() {
        status.stringValue = model.summary; pauseButton?.title = model.paused ? "Resume" : "Pause"
    }
    override func refreshValues() {
        guard savedPicker != nil else { return }
        super.refreshValues(); refreshPlayback()
        soundPicker.selectItem(withTitle: model.notificationSoundName)
        soundVolume.doubleValue = Double(model.notificationSoundVolume)
        soundVolumeLabel.stringValue = "\(model.notificationSoundVolume)%"
        soundError.stringValue = model.soundError ?? ""; soundError.isHidden = model.soundError == nil
        if savedSnapshot != model.saved || savedPicker.numberOfItems == 1 {
            savedSnapshot = model.saved; pickerIDs = model.saved.map(\.id)
            savedPicker.removeAllItems(); savedPicker.addItems(withTitles: [model.saved.isEmpty ? "No saved schedules yet" : "Choose a saved schedule…"] + model.saved.map(\.name))
        }
        savedPicker.isEnabled = !model.saved.isEmpty
        if let error = model.loadError { errorLabel.stringValue = error; errorLabel.isHidden = false }
    }
    deinit { if let tickObserver { NotificationCenter.default.removeObserver(tickObserver) }; iconPopover?.close() }
}
