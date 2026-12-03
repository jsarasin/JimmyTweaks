import AppKit

private final class TimelyPickerDocument: NSView { override var isFlipped: Bool { true } }

private final class TimelyLiveField: NSTextField, NSTextFieldDelegate {
    var changed: ((String) -> Void)?
    var committed: ((String) -> Void)?
    var navigate: ((Bool) -> Bool)?
    init(_ text: String) {
        super.init(frame: .zero); stringValue = text; delegate = self
        usesSingleLineMode = true; cell?.isScrollable = true
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    func controlTextDidChange(_ obj: Notification) { changed?(stringValue) }
    func controlTextDidEndEditing(_ obj: Notification) { committed?(stringValue) }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertTab(_:)) { return navigate?(false) ?? false }
        if commandSelector == #selector(NSResponder.insertBacktab(_:)) { return navigate?(true) ?? false }
        return false
    }
}

/// Row buttons remain keyboard accessible even when macOS's full keyboard
/// access is off. Pointer focus never draws the keyboard selection outline.
final class TimelyActivityButton: NSButton {
    var handler: (() -> Void)?
    var navigate: ((Bool) -> Bool)?
    private(set) var showsKeyboardFocus = false
    init() {
        super.init(frame: .zero)
        title = ""; target = self; action = #selector(invoke); focusRingType = .none
        setContentHuggingPriority(.required, for: .horizontal)
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    override var acceptsFirstResponder: Bool { isEnabled }
    @objc private func invoke() { handler?() }
    func focusFromKeyboard() {
        if window?.makeFirstResponder(self) == true { showsKeyboardFocus = true; needsDisplay = true }
    }
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            showsKeyboardFocus = NSApp.currentEvent?.type == .keyDown && NSApp.currentEvent?.keyCode == 48
            needsDisplay = true
        }
        return accepted
    }
    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { showsKeyboardFocus = false; needsDisplay = true }
        return accepted
    }
    override func mouseDown(with event: NSEvent) {
        showsKeyboardFocus = false; needsDisplay = true
        super.mouseDown(with: event)
    }
    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function])
        if event.keyCode == 48, modifiers.isEmpty || modifiers == .shift,
           navigate?(modifiers.contains(.shift)) == true { return }
        if event.charactersIgnoringModifiers == " ", modifiers.isEmpty {
            if !event.isARepeat { performClick(nil) }
            return
        }
        super.keyDown(with: event)
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard showsKeyboardFocus, window?.firstResponder === self else { return }
        NSColor.systemBlue.setStroke()
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3)
        outline.lineWidth = 2; outline.stroke()
    }
}

private final class TimelyDragOverlay: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Tracks a local row move rather than starting a system drag session, so a
/// secondary click can cancel immediately, including while the primary button is held.
final class TimelyActivityTable: NSTableView {
    var beginMove: ((Int) -> Void)?
    var previewMove: ((Int, Int) -> Void)?
    var finishMove: ((Bool) -> Void)?
    var activityMenu: ((Int) -> NSMenu)?
    private(set) var movingRow: Int?
    private var dragOffset: CGFloat = 0
    private var overlay: TimelyDragOverlay?
    private var floatingRow: NSImageView?
    private var insertionLine: NSView?
    private var trackingPointer = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        guard hit != nil, let event = NSApp.currentEvent,
              row(at: convert(point, from: superview)) >= 0 else { return hit }
        if event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) { return self }
        // AppKit may hit a cell or row container instead of its text field.
        // Route every idle row surface through the same click/drag threshold.
        // Buttons and active text editors retain their own tracking.
        if event.type == .leftMouseDown {
            var target = hit
            while let view = target, view !== self {
                if view is NSButton || view is NSTextView { return hit }
                if let field = view as? NSTextField, field.currentEditor() != nil { return hit }
                target = view.superview
            }
            return self
        }
        return hit
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        let point = convert(event.locationInWindow, from: nil), row = row(at: point)
        guard row >= 0, let window else { super.mouseDown(with: event); return }
        let column = column(at: point)
        let clickedField = column >= 0 ? view(atColumn: column, row: row, makeIfNecessary: true)?.subviews.compactMap { $0 as? NSTextField }.first : nil
        trackingPointer = true
        let focusObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            self?.trackingPointer = false
        }
        defer {
            NotificationCenter.default.removeObserver(focusObserver)
            trackingPointer = false; endReordering(commit: false)
        }
        while trackingPointer && self.window === window && window.isVisible {
            guard let next = window.nextEvent(matching: .any, until: Date().addingTimeInterval(0.04), inMode: .eventTracking, dequeue: true) else {
                if movingRow != nil {
                    scrollDuringDrag(at: window.mouseLocationOutsideOfEventStream)
                }
                continue
            }
            switch next.type {
            case .leftMouseDragged:
                let location = convert(next.locationInWindow, from: nil)
                if movingRow == nil, hypot(location.x - point.x, location.y - point.y) >= 4 {
                    guard beginReordering(row: row, at: point) else { return }
                }
                if movingRow != nil { scrollDuringDrag(at: next.locationInWindow) }
            case .leftMouseUp:
                if movingRow != nil {
                    let location = convert(next.locationInWindow, from: nil)
                    updateReordering(at: location)
                    endReordering(commit: visibleRect.contains(location))
                } else {
                    // Replay the ordinary click with its mouse-up available for
                    // AppKit's text-field/table tracking loop.
                    NSApp.postEvent(next, atStart: true)
                    if let field = clickedField {
                        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                        field.selectText(nil)
                        field.currentEditor()?.mouseDown(with: event)
                    } else { super.mouseDown(with: event) }
                }
                return
            case .rightMouseDown:
                endReordering(commit: false); return
            case .keyDown:
                if next.keyCode == 53 { endReordering(commit: false); return }
                if movingRow == nil { NSApp.sendEvent(next) }
            default:
                NSApp.sendEvent(next)
            }
        }
    }

    @discardableResult func beginReordering(row: Int, at point: NSPoint) -> Bool {
        guard movingRow == nil, row >= 0, row < numberOfRows,
              window?.makeFirstResponder(self) != false,
              let source = rowView(atRow: row, makeIfNecessary: true),
              let bitmap = source.bitmapImageRepForCachingDisplay(in: source.bounds) else { return false }
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        source.displayIfNeeded()
        source.cacheDisplay(in: source.bounds, to: bitmap)
        let image = NSImage(size: source.bounds.size); image.addRepresentation(bitmap)
        let overlay = TimelyDragOverlay(frame: bounds)
        overlay.autoresizingMask = [.width, .height]
        let floating = NSImageView(frame: rect(ofRow: row)); floating.image = image
        floating.imageScaling = .scaleAxesIndependently; floating.alphaValue = 0.9
        floating.wantsLayer = true; floating.layer?.shadowOpacity = 0.3
        floating.layer?.shadowRadius = 5; floating.layer?.shadowOffset = CGSize(width: 0, height: -2)
        let line = NSView(); line.wantsLayer = true; line.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        line.identifier = NSUserInterfaceItemIdentifier("timelyHelper.dropLine")
        overlay.addSubview(floating); overlay.addSubview(line)
        addSubview(overlay, positioned: .above, relativeTo: nil)
        self.overlay = overlay; floatingRow = floating; insertionLine = line
        dragOffset = point.y - rect(ofRow: row).minY; movingRow = row
        beginMove?(row)
        source.alphaValue = 0
        updateReordering(at: point)
        return true
    }

    func updateReordering(at point: NSPoint) {
        guard let previous = movingRow, let floatingRow else { return }
        floatingRow.frame.origin.y = point.y - dragOffset
        let inside = visibleRect.contains(point)
        insertionLine?.isHidden = !inside
        guard inside else { return }
        let destination = min(numberOfRows - 1, max(0, Int(floor((floatingRow.frame.midY) / (rowHeight + intercellSpacing.height)))))
        if destination != previous {
            movingRow = destination
            NSAnimationContext.runAnimationGroup { animation in
                animation.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16
                animation.allowsImplicitAnimation = true
                previewMove?(previous, destination)
            }
        }
        rowView(atRow: destination, makeIfNecessary: true)?.alphaValue = 0
        if let overlay { addSubview(overlay, positioned: .above, relativeTo: nil) }
        let slot = rect(ofRow: destination)
        insertionLine?.frame = NSRect(x: visibleRect.minX, y: slot.minY, width: visibleRect.width, height: 2)
    }

    func endReordering(commit: Bool) {
        guard movingRow != nil else { return }
        movingRow = nil; trackingPointer = false
        enumerateAvailableRowViews { view, _ in view.alphaValue = 1 }
        overlay?.removeFromSuperview(); overlay = nil; floatingRow = nil; insertionLine = nil
        finishMove?(commit)
    }

    private func scrollDuringDrag(at windowPoint: NSPoint) {
        guard let scroll = enclosingScrollView else { return }
        let point = convert(windowPoint, from: nil), visible = visibleRect
        if point.x >= visible.minX && point.x <= visible.maxX {
            let delta: CGFloat = point.y < visible.minY + 20 ? -8 : (point.y > visible.maxY - 20 ? 8 : 0)
            if delta != 0 {
                let clip = scroll.contentView
                let y = max(0, min(bounds.height - clip.bounds.height, clip.bounds.minY + delta))
                clip.scroll(to: NSPoint(x: clip.bounds.minX, y: y)); scroll.reflectScrolledClipView(clip)
            }
        }
        updateReordering(at: convert(windowPoint, from: nil))
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        if movingRow != nil { endReordering(commit: false); return nil }
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0, row < numberOfRows else { return nil }
        window?.makeFirstResponder(self)
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        return activityMenu?(row)
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { trackingPointer = false; endReordering(commit: false) }
        super.viewWillMove(toWindow: newWindow)
    }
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
    private let table = TimelyActivityTable()
    private var previewSteps: [TimelyStep]?
    private var draggedActivityID: UUID?
    private var editorSteps: [TimelyStep] { previewSteps ?? draft.steps }
    private var tableHeight: NSLayoutConstraint!
    private var soundPicker: ActionPopup!
    private let soundVolume = NSSlider()
    private let soundVolumeLabel = UI.label("100%")
    private let soundError = UI.caption("")
    private let status = UI.label("", size: 15, weight: .medium)
    private let completion = UI.caption("")
    private let total = UI.caption("")
    private let draftTitle = UI.label("New schedule", size: 15, weight: .semibold)
    private let errorLabel = UI.caption("")
    private var savedPicker: ActionPopup!
    private var pickerIDs: [UUID] = []
    private var savedSnapshot: [TimelySchedule] = []
    private var iconPopover: NSPopover?
    private var tickObserver: NSObjectProtocol?
    private var completionTimer: Timer?
    private var pauseButton: ActionButton!

    override func build() {
        buildBedtime()
        buildLibrary()
        add(UI.caption("Make a little time for each activity. Enter durations in hours, minutes, and seconds, then press Play. No schedule name is needed."))
        let playback = card("Now Playing")
        add(status, to: playback)
        completion.identifier = NSUserInterfaceItemIdentifier("timelyHelper.completion")
        add(completion, to: playback)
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
        let durationHelp = UI.caption("Enter h:mm (1:40 = 1h 40m) or h:mm:ss (01:40:30). Or use h, m and s: 1.5h, 1h 30m, 1.5m or 1m30s. Spaces and commas between units are optional.")
        durationHelp.identifier = NSUserInterfaceItemIdentifier("timelyHelper.durationHelp")
        add(durationHelp, to: editor)
        buildTable(to: editor)
        action("Add Activity", id: "timelyHelper.add", description: "Append another activity to the sequence.", keywords: ["task", "row", "duration"], to: editor) { [weak self] in
            self?.draft.steps.append(TimelyStep()); self?.rebuildRows()
        }
        add(total, to: editor)
        errorLabel.textColor = .systemRed; errorLabel.isHidden = true; add(errorLabel, to: editor)

        rebuildRows()
        tickObserver = NotificationCenter.default.addObserver(forName: .timelyHelperTick, object: model, queue: .main) { [weak self] _ in self?.refreshPlayback() }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.view.window?.isVisible == true else { return }
            self.refreshPlayback()
        }
        timer.tolerance = 0.1; RunLoop.main.add(timer, forMode: .common); completionTimer = timer
    }
    private func buildBedtime() {
        let bedtime = model.bedtime
        let section = card("")
        let enabled = ActionButton("Bed time nag") {}
        enabled.setButtonType(.switch); enabled.font = .systemFont(ofSize: 14, weight: .semibold)
        enabled.handler = { [weak enabled] in bedtime.setEnabled(enabled?.state == .on) }
        add(enabled, to: section)
        metadata(enabled, id: "timelyHelper.bedtime.enabled", label: "Bed time nag", description: "Start reminders immediately for tonight only, independently of schedules. Automatically turns off at the cutoff.", keywords: ["bedtime", "sleep", "nag", "reminder", "night"], section: "Bedtime", value: { bedtime.enabled ? "On" : "Off" })
        let interval = CommitField(value: "\(bedtime.settings.intervalMinutes)")
        interval.alignment = .right; interval.widthAnchor.constraint(equalToConstant: 52).isActive = true
        let validation = UI.caption(""); validation.textColor = .systemOrange; validation.isHidden = true
        interval.commit = { [weak interval, weak validation] text in
            guard let value = Int(text.trimmingCharacters(in: .whitespaces)), (1...180).contains(value) else {
                validation?.stringValue = "Enter a whole number of minutes from 1 to 180."; validation?.isHidden = false; return
            }
            validation?.isHidden = true; bedtime.setInterval(value); interval?.stringValue = "\(value)"
        }
        let cutoff = NSDatePicker()
        cutoff.datePickerStyle = .textFieldAndStepper; cutoff.datePickerElements = .hourMinute
        cutoff.target = self; cutoff.action = #selector(changeBedtimeCutoff(_:))
        add(UI.horizontal([UI.label("Remind every"), interval, UI.caption("minutes"), NSView(), UI.label("Stop at"), cutoff]), to: section)
        add(validation, to: section)
        metadata(interval, id: "timelyHelper.bedtime.interval", label: "Bedtime reminder interval", description: "Minutes between bedtime reminders, from 1 to 180. Snooze overrides the next reminder.", keywords: ["bedtime", "repeat", "frequency", "nag"], section: "Bedtime", value: { "\(bedtime.settings.intervalMinutes) minutes" })
        metadata(cutoff, id: "timelyHelper.bedtime.cutoff", label: "Bedtime reminder cutoff", description: "Stop at the next occurrence of this local time. Evening reminders continue across midnight.", keywords: ["bedtime", "morning", "5 AM", "midnight", "until"], section: "Bedtime")
        let sound = ActionButton("Play notification sound") {}
        sound.setButtonType(.switch)
        sound.handler = { [weak sound] in bedtime.setSoundEnabled(sound?.state == .on) }
        add(sound, to: section)
        metadata(sound, id: "timelyHelper.bedtime.sound", label: "Bedtime notification sound", description: "Use the shared Timely notification sound and volume selected below.", keywords: ["bedtime", "audio", "alert", "silent"], section: "Bedtime")
        let status = UI.caption(bedtime.status)
        status.identifier = NSUserInterfaceItemIdentifier("timelyHelper.bedtime.status")
        add(status, to: section)
        add(UI.caption("For tonight only. Closing a popup keeps reminders running. Uncheck Bed time nag to stop early. Sound uses the notification sound and volume below."), to: section)
        refreshers.append { [weak enabled, weak interval, weak cutoff, weak sound, weak status] in
            enabled?.state = bedtime.enabled ? .on : .off
            if interval?.currentEditor() == nil, validation.isHidden { interval?.stringValue = "\(bedtime.settings.intervalMinutes)" }
            let calendar = Calendar.current
            cutoff?.dateValue = calendar.date(bySettingHour: bedtime.settings.cutoffMinutes / 60, minute: bedtime.settings.cutoffMinutes % 60, second: 0, of: Date()) ?? Date()
            sound?.state = bedtime.settings.soundEnabled ? .on : .off
            status?.stringValue = bedtime.status
        }
    }
    @objc private func changeBedtimeCutoff(_ sender: NSDatePicker) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: sender.dateValue)
        model.bedtime.setCutoff((parts.hour ?? 5) * 60 + (parts.minute ?? 0))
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
        table.beginMove = { [weak self] row in
            guard let self else { return }
            self.previewSteps = self.draft.steps; self.draggedActivityID = self.draft.steps[row].id
            self.iconPopover?.close()
        }
        table.previewMove = { [weak self] from, to in
            guard let self, var steps = self.previewSteps else { return }
            let step = steps.remove(at: from); steps.insert(step, at: to); self.previewSteps = steps
            self.table.moveRow(at: from, to: to)
        }
        table.finishMove = { [weak self] commit in
            guard let self else { return }
            if commit, let steps = self.previewSteps { self.draft.steps = steps }
            let id = self.draggedActivityID
            self.previewSteps = nil; self.draggedActivityID = nil; self.rebuildRows()
            if let row = self.draft.steps.firstIndex(where: { $0.id == id }) {
                self.table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }
        }
        table.activityMenu = { [weak self] row in self?.activityMenu(for: row) ?? NSMenu() }
        for (id, title, width) in [("icon", "Icon", 30.0), ("title", "Activity", 180), ("duration", "Duration", 84), ("sound", "Notification Sound", 118), ("actions", "", 24)] {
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
        table.toolTip = "Drag an activity to reorder it. Right-click while dragging to cancel, or right-click an activity to duplicate or delete it."
        metadata(table, id: "timelyHelper.editor", label: "Schedule Activities", description: "Edit activities, drag rows to reorder, or right-click to duplicate or delete. Right-click during a drag cancels the move.", keywords: ["table", "spreadsheet", "rows", "columns", "reorder", "duplicate", "delete"], section: "Editor")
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
    @discardableResult private func navigateActivity(_ id: UUID, from column: String, backwards: Bool) -> Bool {
        let columns = ["icon", "title", "duration", "sound"]
        guard var row = draft.steps.firstIndex(where: { $0.id == id }),
              let current = columns.firstIndex(of: column) else { return false }
        var next = current + (backwards ? -1 : 1)
        if next < 0 {
            guard row > 0 else { return false }
            row -= 1; next = columns.count - 1
        } else if next == columns.count {
            row += 1; next = 0
            if row == draft.steps.count {
                draft.steps.append(TimelyStep()); rebuildRows()
            }
        }
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        if let scroll = table.enclosingScrollView { scroll.scrollToVisible(scroll.bounds) }
        table.scrollRowToVisible(row)
        guard let cell = table.view(atColumn: next, row: row, makeIfNecessary: true),
              let control = cell.subviews.first else { return false }
        if let button = control as? TimelyActivityButton { button.focusFromKeyboard() }
        else if let field = control as? NSTextField { field.selectText(nil) }
        return true
    }
    func numberOfRows(in tableView: NSTableView) -> Int { editorSteps.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard editorSteps.indices.contains(row), let column = tableColumn else { return nil }
        let step = editorSteps[row]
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
            let icon = TimelyActivityButton(); icon.image = TimelyIconArt.image(step.iconID); icon.isBordered = false; icon.imageScaling = .scaleProportionallyDown
            icon.widthAnchor.constraint(equalToConstant: 24).isActive = true; icon.heightAnchor.constraint(equalToConstant: 24).isActive = true
            icon.handler = { [weak self, weak icon] in if let icon { self?.chooseIcon(step.id, anchor: icon) } }
            icon.navigate = { [weak self] backwards in self?.navigateActivity(step.id, from: "icon", backwards: backwards) ?? false }
            register(icon, "icon", "Icon", "Choose an icon from the searchable library, or use automatic title matching.")
            return cell(icon, centered: true)
        case "title", "duration":
            let isTitle = column.identifier.rawValue == "title"
            let field = TimelyLiveField(isTitle ? step.title : TimelyDuration.text(step.seconds))
            field.navigate = { [weak self] backwards in self?.navigateActivity(step.id, from: isTitle ? "title" : "duration", backwards: backwards) ?? false }
            field.isBezeled = false; field.isBordered = false; field.drawsBackground = false; field.focusRingType = .none
            field.font = isTitle ? .systemFont(ofSize: 12) : .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            field.alignment = isTitle ? .left : .right; field.controlSize = .small
            let durationHelp = "Enter h:mm, h:mm:ss, or h/m/s units (1.5h, 1h 30m, 1m30s). Spaces and commas between units are optional."
            field.placeholderString = isTitle ? "Activity title" : "1h 30m"
            if !isTitle { field.toolTip = durationHelp }
            field.heightAnchor.constraint(equalToConstant: 20).isActive = true
            field.changed = { [weak self, weak field] text in
                guard let self, let i = self.draft.steps.firstIndex(where: { $0.id == step.id }) else { return }
                if isTitle {
                    self.draft.steps[i].setTitle(text)
                    (self.controls["timelyHelper.row.\(step.id).icon"] as? NSButton)?.image = TimelyIconArt.image(self.draft.steps[i].iconID)
                    self.refreshPlayback()
                } else {
                    let value = TimelyDuration.parse(text); self.draft.steps[i].seconds = value ?? 0
                    field?.textColor = value == nil ? .systemRed : .labelColor
                    field?.toolTip = value == nil ? "\(durationHelp) Use whole-second totals from 00:00:01 to 999:59:59; colon minutes and seconds must be 0–59." : durationHelp
                    self.updateTotal()
                }
            }
            if !isTitle {
                field.committed = { [weak field] text in
                    guard let seconds = TimelyDuration.parse(text) else { return }
                    field?.stringValue = TimelyDuration.text(seconds)
                }
            }
            register(field, isTitle ? "title" : "duration", isTitle ? "Title" : "Duration", isTitle ? "Enter a title. Its icon matches automatically until you choose one." : durationHelp)
            return cell(field)
        case "sound":
            let checkbox = TimelyActivityButton(); checkbox.setButtonType(.switch); checkbox.controlSize = .small
            checkbox.widthAnchor.constraint(equalToConstant: 20).isActive = true
            checkbox.heightAnchor.constraint(equalToConstant: 20).isActive = true
            checkbox.navigate = { [weak self] backwards in self?.navigateActivity(step.id, from: "sound", backwards: backwards) ?? false }
            checkbox.state = step.notificationSound ? .on : .off
            checkbox.handler = { [weak self, weak checkbox] in
                guard let self, let i = self.draft.steps.firstIndex(where: { $0.id == step.id }) else { return }
                self.draft.steps[i].notificationSound = checkbox?.state == .on
            }
            checkbox.toolTip = "Play the shared notification sound at the selected volume when this activity finishes."
            register(checkbox, "sound", "Notification Sound", checkbox.toolTip!)
            return cell(checkbox, centered: true)
        default:
            let remove = mini("minus.circle", "Remove activity") { [weak self] in self?.removeActivity(step.id) }
            register(remove, "remove", "Remove", "Remove this activity from the editor.")
            return cell(remove, centered: true)
        }
    }
    private func mini(_ symbol: String, _ label: String, action: @escaping () -> Void) -> ActionButton {
        let button = ActionButton("") { action() }; button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label); button.toolTip = label
        button.widthAnchor.constraint(equalToConstant: 18).isActive = true
        return button
    }
    private func activityMenu(for row: Int) -> NSMenu {
        let menu = NSMenu(); menu.autoenablesItems = false
        for (title, action) in [("Duplicate", #selector(duplicateActivity(_:))), ("Delete", #selector(deleteActivity(_:)))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self; item.representedObject = draft.steps[row].id; menu.addItem(item)
        }
        return menu
    }
    @objc private func duplicateActivity(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let row = draft.steps.firstIndex(where: { $0.id == id }) else { return }
        var copy = draft.steps[row]; copy.id = UUID()
        draft.steps.insert(copy, at: row + 1); rebuildRows()
        table.selectRowIndexes(IndexSet(integer: row + 1), byExtendingSelection: false)
        table.scrollRowToVisible(row + 1)
    }
    @objc private func deleteActivity(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { removeActivity(id) }
    }
    private func removeActivity(_ id: UUID) {
        guard let row = draft.steps.firstIndex(where: { $0.id == id }) else { return }
        draft.steps.remove(at: row); rebuildRows()
        if !draft.steps.isEmpty { table.selectRowIndexes(IndexSet(integer: min(row, draft.steps.count - 1)), byExtendingSelection: false) }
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
    private func updateTotal() {
        total.stringValue = "\(draft.steps.count) activities · Total: \(TimelyDuration.description(draft.totalSeconds))"
        refreshPlayback()
    }
    private func perform(_ work: () throws -> Void) {
        do { try work(); errorLabel.isHidden = true } catch { showError(error) }
        refreshValues()
    }
    private func showError(_ error: Error) { errorLabel.stringValue = error.localizedDescription; errorLabel.isHidden = false }
    private func refreshPlayback() {
        status.stringValue = model.summary; pauseButton?.title = model.paused ? "Resume" : "Pause"
        let date = Date()
        if let timeline = model.timeline(at: date), let end = timeline.completion {
            completion.stringValue = "Completes at \(TimelyClockTime.text(end, relativeTo: date))" + (timeline.paused ? " if resumed now" : "")
        } else if model.run == nil, draft.validationError == nil {
            let end = date.addingTimeInterval(Double(draft.totalSeconds))
            completion.stringValue = "Completes at \(TimelyClockTime.text(end, relativeTo: date)) if started now"
        } else { completion.stringValue = "" }
        completion.isHidden = completion.stringValue.isEmpty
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
    deinit { completionTimer?.invalidate(); if let tickObserver { NotificationCenter.default.removeObserver(tickObserver) }; iconPopover?.close() }
}
