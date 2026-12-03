import AppKit

private final class TimelyMenuButton: NSButton {
    private var hoverArea: NSTrackingArea?
    var hoverChanged: ((Bool) -> Void)?
    private var hovered = false {
        didSet {
            updateAppearance()
            hoverChanged?(hovered)
        }
    }
    override var isEnabled: Bool { didSet { updateAppearance() } }

    private func updateAppearance() {
        contentTintColor = isEnabled ? (hovered ? .white : .labelColor) : .disabledControlTextColor
        needsDisplay = true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        // Menus also call this while moving into a control to begin tracking.
        // Only a real press should start the button's click tracking.
        guard event.type == .leftMouseDown, isEnabled else { return }
        super.mouseDown(with: event)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag], owner: self)
        addTrackingArea(area); hoverArea = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        hovered = false
    }
    override func draw(_ dirtyRect: NSRect) {
        if isEnabled && (hovered || cell?.isHighlighted == true) {
            NSColor.controlAccentColor.withAlphaComponent(cell?.isHighlighted == true ? 1 : 0.85).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        super.draw(dirtyRect)
    }
}

private final class TimelyScheduleDocument: NSView {
    override var isFlipped: Bool { true }
}

private final class TimelyScheduleBackground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let panel = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        NSColor.black.withAlphaComponent(0.3).setFill(); panel.fill()
    }
}

private final class TimelyScheduleMenuRow: NSView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let scheduledTime = NSTextField(labelWithString: "")
    private let state = NSTextField(labelWithString: "")
    private var isCurrent = false
    var collapse: (() -> Void)?
    override var isFlipped: Bool { true }
    init() {
        super.init(frame: .zero)
        title.font = .menuFont(ofSize: 12)
        detail.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        scheduledTime.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        scheduledTime.textColor = .secondaryLabelColor; scheduledTime.alignment = .right
        state.font = .systemFont(ofSize: 10, weight: .medium); state.alignment = .right
        for field in [title, detail, scheduledTime, state] { field.lineBreakMode = .byTruncatingTail; addSubview(field) }
        icon.imageScaling = .scaleProportionallyDown; addSubview(icon)
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    override func layout() {
        super.layout()
        icon.frame = NSRect(x: 18, y: 12, width: 22, height: 22)
        title.frame = NSRect(x: 50, y: 5, width: bounds.width - 114, height: 18)
        state.frame = NSRect(x: bounds.width - 60, y: 7, width: 44, height: 15)
        detail.frame = NSRect(x: 50, y: 24, width: bounds.width - 166, height: 17)
        scheduledTime.frame = NSRect(x: bounds.width - 104, y: 24, width: 88, height: 17)
    }
    func refresh(_ activity: TimelyTimeline.Activity, paused: Bool, at date: Date) {
        isCurrent = activity.phase == .current
        identifier = isCurrent ? NSUserInterfaceItemIdentifier("timelyHelper.menu.current") : nil
        setAccessibilityElement(isCurrent)
        setAccessibilityRole(isCurrent ? .button : .group)
        if isCurrent { setAccessibilityLabel("Hide schedule, \(activity.step.title)") }
        icon.image = TimelyIconArt.image(activity.step.iconID)
        title.stringValue = activity.step.title; title.toolTip = activity.step.title
        let past = activity.phase == .past
        icon.alphaValue = past ? 0.35 : 1
        title.textColor = past ? .disabledControlTextColor : .labelColor
        detail.textColor = past ? .disabledControlTextColor : .secondaryLabelColor
        state.textColor = activity.phase == .current ? .controlAccentColor : .disabledControlTextColor
        state.stringValue = past ? "Past" : activity.phase == .current ? (paused ? "Paused" : "Now") : ""
        detail.stringValue = TimelyDuration.description(activity.step.seconds)
        let time = activity.phase == .current ? activity.endsAt : activity.startsAt
        scheduledTime.stringValue = time.map(TimelyClockTime.time) ?? ""
        scheduledTime.toolTip = time.map { (isCurrent ? "Ends at " : "Starts at ") + TimelyClockTime.text($0, relativeTo: date) }
        scheduledTime.setAccessibilityLabel(isCurrent ? "Activity ends at" : "Activity starts at")
        detail.toolTip = detail.stringValue
    }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return isCurrent && bounds.contains(local) ? self : super.hitTest(point)
    }
    override func mouseDown(with event: NSEvent) {
        guard event.type == .leftMouseDown, isCurrent else { return }
        collapse?()
    }
    override func accessibilityPerformPress() -> Bool {
        guard isCurrent else { return false }; collapse?(); return true
    }
}

private final class TimelyActivityMenuView: NSView {
    private let heading = NSTextField(labelWithString: "Timely Helper")
    private let chevron = NSImageView()
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let remaining = NSTextField(labelWithString: "")
    private let disclosure = TimelyMenuButton()
    private let expandedBackground = TimelyScheduleBackground()
    private let completion = NSTextField(labelWithString: "")
    private let scroll = NSScrollView()
    private let document = TimelyScheduleDocument()
    private var rows: [TimelyScheduleMenuRow] = []
    private var timeline: TimelyTimeline?
    private weak var controller: TimelyHelperController?
    private let pause = TimelyMenuButton()
    private let pause5 = TimelyMenuButton()
    private let pause10 = TimelyMenuButton()
    private var controlsHeight: CGFloat { pause.isHidden ? 0 : 34 }
    private var headerHeight: CGFloat { 64 + controlsHeight }
    private(set) var expanded = false
    let skip = TimelyMenuButton()
    override var isFlipped: Bool { true }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 64))
        autoresizingMask = [.width]
        heading.font = .systemFont(ofSize: 12, weight: .semibold); heading.textColor = .secondaryLabelColor
        title.font = .menuFont(ofSize: 0); title.lineBreakMode = .byTruncatingTail
        remaining.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        remaining.textColor = .secondaryLabelColor; remaining.alignment = .right
        remaining.setAccessibilityLabel("Time remaining")
        icon.imageScaling = .scaleProportionallyDown
        chevron.imageScaling = .scaleProportionallyDown; chevron.contentTintColor = .secondaryLabelColor
        skip.title = ""
        skip.image = NSImage(systemSymbolName: "forward.end.fill", accessibilityDescription: "Skip to next")
        skip.imagePosition = .imageOnly; skip.isBordered = false
        skip.toolTip = "skip to next"; skip.setAccessibilityLabel("Skip to next")
        skip.identifier = NSUserInterfaceItemIdentifier("timelyHelper.menu.skip")
        disclosure.title = ""; disclosure.isBordered = false
        disclosure.target = self; disclosure.action = #selector(toggleSchedule)
        disclosure.identifier = NSUserInterfaceItemIdentifier("timelyHelper.menu.schedule")
        disclosure.hoverChanged = { [weak self] hovered in
            self?.title.textColor = hovered ? .white : .labelColor
            self?.remaining.textColor = hovered ? .white : .secondaryLabelColor
            self?.chevron.contentTintColor = hovered ? .white : .secondaryLabelColor
        }
        for (button, label, id, action) in [
            (pause, "Pause", "pause", #selector(togglePause)),
            (pause5, "Pause 5m", "pause5", #selector(pauseFiveMinutes)),
            (pause10, "Pause 10m", "pause10", #selector(pauseTenMinutes))
        ] {
            button.title = label; button.isBordered = false
            button.font = .systemFont(ofSize: 12, weight: .medium)
            button.identifier = NSUserInterfaceItemIdentifier("timelyHelper.menu.\(id)")
            button.target = self; button.action = action; button.isHidden = true
            addSubview(button)
        }
        completion.font = .systemFont(ofSize: 11); completion.textColor = .secondaryLabelColor
        completion.maximumNumberOfLines = 2
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.documentView = document
        for view in [disclosure, heading, chevron, icon, title, remaining, skip, expandedBackground, completion, scroll] { addSubview(view) }
        updateExpansion()
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }
        for button in [pause, pause5, pause10] where !button.isHidden && button.frame.contains(local) { return button }
        if skip.frame.contains(local) { return skip }
        if disclosure.frame.contains(local) { return disclosure }
        return super.hitTest(point)
    }
    override func layout() {
        super.layout()
        let width = bounds.width
        let offset = controlsHeight
        disclosure.frame = NSRect(x: 8, y: 28 + offset, width: width - 50, height: 28)
        heading.frame = NSRect(x: 14, y: 5, width: width - 48, height: 18)
        let buttonWidth = (width - 40) / 3
        for (index, button) in [pause, pause5, pause10].enumerated() {
            button.frame = NSRect(x: 14 + CGFloat(index) * (buttonWidth + 6), y: 27, width: buttonWidth, height: 26)
        }
        chevron.frame = NSRect(x: 14, y: 37 + offset, width: 10, height: 10)
        icon.frame = NSRect(x: 32, y: 30 + offset, width: 24, height: 24)
        title.frame = NSRect(x: 64, y: 32 + offset, width: width - 202, height: 22)
        remaining.frame = NSRect(x: width - 132, y: 33 + offset, width: 86, height: 20)
        skip.frame = NSRect(x: width - 38, y: 28 + offset, width: 28, height: 28)
        expandedBackground.frame = NSRect(x: 8, y: headerHeight, width: width - 16, height: max(0, bounds.height - headerHeight - 4))
        completion.frame = NSRect(x: 20, y: 72 + offset, width: width - 40, height: 32)
        scroll.frame = NSRect(x: 8, y: 104 + offset, width: width - 16, height: max(0, bounds.height - 112 - offset))
        let rowWidth = scroll.contentSize.width
        document.frame = NSRect(x: 0, y: 0, width: rowWidth, height: CGFloat(rows.count) * 46)
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: 0, y: CGFloat(index) * 46, width: rowWidth, height: 46)
        }
    }
    @objc private func toggleSchedule() {
        expanded.toggle(); updateExpansion()
        enclosingMenuItem?.menu?.update()
    }
    @objc private func togglePause() { controller?.togglePause() }
    @objc private func pauseFiveMinutes() { controller?.pause(minutes: 5) }
    @objc private func pauseTenMinutes() { controller?.pause(minutes: 10) }
    private func updateExpansion() {
        expandedBackground.isHidden = !expanded
        completion.isHidden = !expanded; scroll.isHidden = !expanded || rows.isEmpty
        chevron.image = NSImage(systemSymbolName: expanded ? "chevron.down" : "chevron.right", accessibilityDescription: nil)
        disclosure.setAccessibilityLabel(expanded ? "Hide Timely Helper schedule" : "Show Timely Helper schedule")
        disclosure.setAccessibilityValue(expanded ? "Expanded" : "Collapsed")
        disclosure.toolTip = expanded ? "Hide schedule" : "Show schedule"
        let detailHeight = expanded ? 48 + min(CGFloat(rows.count) * 46, 276) : 0
        let size = NSSize(width: frame.width, height: headerHeight + detailHeight)
        if frame.size != size { setFrameSize(size) }
        needsLayout = true
    }
    func refresh(_ controller: TimelyHelperController?) {
        self.controller = controller
        let date = Date(), step = controller?.run?.current
        pause.isHidden = step == nil
        pause.title = controller?.paused == true ? "Resume" : "Pause"
        pause5.isHidden = step == nil || controller?.paused == true
        pause10.isHidden = pause5.isHidden
        for button in [pause, pause5, pause10] { button.isEnabled = controller?.available == true }
        icon.image = TimelyIconArt.image(step?.iconID ?? "clock")
        title.stringValue = step?.title ?? (controller?.completed == true ? "Schedule complete" : "Ready to play")
        title.toolTip = title.stringValue
        remaining.stringValue = step == nil ? "—" : TimelyDuration.text(controller?.remainingSeconds ?? 0)
        skip.isEnabled = step != nil && controller?.available == true
        timeline = controller?.timeline(at: date)
        let activities = timeline?.activities ?? []
        if rows.count != activities.count {
            rows.forEach { $0.removeFromSuperview() }
            rows = activities.map { _ in TimelyScheduleMenuRow() }
            rows.forEach { row in
                row.collapse = { [weak self] in
                    guard let self, self.expanded else { return }; self.toggleSchedule()
                }
                document.addSubview(row)
            }
        }
        for (row, activity) in zip(rows, activities) { row.refresh(activity, paused: timeline?.paused == true, at: date) }
        if let end = timeline?.completion {
            completion.stringValue = "Completes at \(TimelyClockTime.text(end, relativeTo: date))" + (timeline?.paused == true ? "\nIf resumed now" : "")
        } else { completion.stringValue = controller?.completed == true ? "All activities have finished." : "Play a schedule in Settings to see its activities." }
        updateExpansion(); needsDisplay = true
    }
}

/// An optional, first-party status item. It never changes foreign status items.
final class MenuBarController: NSObject, NSMenuDelegate {
    private let preferences: PreferenceStore
    private let openSettings: () -> Void
    private var item: NSStatusItem?
    private var audioInput: StatusAudioInput?
    private var observation: NSObjectProtocol?
    private let audio: OutputAudioController
    private let powerMenu: AwakeSleepMenu?
    private let iconAbsorber: IconAbsorberController?
    private let timelyHelper: TimelyHelperController?
    private var timelyObservers: [NSObjectProtocol] = []
    private var timelyMenuTimer: Timer?
    private let timelyStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let brightnessView = BrightnessMenuView()
    private let brightnessItem = NSMenuItem(title: "Display Brightness", action: nil, keyEquivalent: "")
    private var baseItems: [NSMenuItem] = []
    private(set) var entries: [MenuBarEntry] = []
    private var contentsObservers: [NSObjectProtocol] = []
    private let timelyActivity = TimelyActivityMenuView()
    private let absorbedHeading: NSMenuItem = {
        let row = NSMenuItem.sectionHeader(title: "Absorbed Icons")
        row.identifier = NSUserInterfaceItemIdentifier("absorbed.heading")
        return row
    }()
    private var sectionSeparators: [String: NSMenuItem] = [:]
    private var absorbedMenuItems: [NSMenuItem] = []
    private let audioQueue = DispatchQueue(label: "app.jimmytweaks.status-volume", qos: .userInitiated)
    private let audioAllowed = Locked(false)
    private struct AudioRequest {
        let endpoint: AudioEndpoint?
        var delta: Float32? // nil is a mute toggle, which must retain its order.
        let epoch: UInt64
        let feedbackGeneration: Int
    }
    private struct AudioWork {
        var pending: [AudioRequest] = []
        var running = false
        var enabled = false
        var monitorEnabled = false
        var endpoint: AudioEndpoint?
        var epoch: UInt64 = 0
    }
    private let audioWork = Locked(AudioWork())
    private let reduceMotion: () -> Bool
    private var audioFeedback: AudioFeedback?
    private var audioFeedbackTimer: Timer?
    private var audioFeedbackGeneration = 0
    private var statusWidthTimer: Timer?
    private var statusWidthTarget: CGFloat?
    private var stopped = false
    init(preferences: PreferenceStore, openSettings: @escaping () -> Void, audio: OutputAudioController = OutputAudioController(), awakeSleep: AwakeSleepController? = nil, iconAbsorber: IconAbsorberController? = nil, timelyHelper: TimelyHelperController? = nil, reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }) {
        self.preferences = preferences; self.openSettings = openSettings
        self.audio = audio
        self.powerMenu = awakeSleep.map(AwakeSleepMenu.init(controller:))
        self.iconAbsorber = iconAbsorber
        self.timelyHelper = timelyHelper
        self.reduceMotion = reduceMotion
        super.init()
        observation = NotificationCenter.default.addObserver(forName: .preferencesChanged, object: preferences, queue: .main) { [weak self] _ in self?.update() }
        if let timelyHelper {
            for name in [Notification.Name.timelyHelperChanged, .timelyHelperTick] {
                timelyObservers.append(NotificationCenter.default.addObserver(forName: name, object: timelyHelper, queue: .main) { [weak self] _ in self?.updateCountdown() })
            }
        }
        for name in [Notification.Name.iconAbsorberChanged, .awakeSleepChanged] {
            contentsObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.refreshMenu() })
        }
        update()
    }
    static func makeIcon() -> NSImage {
        BrandIcon.menuBarImage()
    }
    private func update() {
        guard !stopped else { return }
        let enabled = preferences.bool(.showMenuBarIcon) && preferences.bool(.menuBarAudio) && !preferences.bool(.suspended)
        let monitorEnabled = preferences.bool(.monitorAudio)
        let changed = audioWork.withValue { work -> Bool in
            guard work.enabled != enabled || work.monitorEnabled != monitorEnabled else { return false }
            work.enabled = enabled; work.monitorEnabled = monitorEnabled
            work.epoch &+= 1; work.pending.removeAll()
            return true
        }
        audioAllowed.withValue { $0 = enabled }
        if !enabled || changed { clearAudioFeedback() }
        audioInput?.monitorEvents(enabled)
        item?.button?.toolTip = enabled ? "JTweakz — scroll for volume; middle-click to mute" : "JTweakz"
        refreshBrightness()
        guard preferences.bool(.showMenuBarIcon) else {
            if let item { item.menu?.removeAllItems(); NSStatusBar.system.removeStatusItem(item) }; item = nil; audioInput = nil; publishEntries([]); return
        }
        guard item == nil else { updateCountdown(); return }
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.autosaveName = "JimmyTweaks.MenuBar"
        status.button?.image = Self.makeIcon(); status.button?.toolTip = "JTweakz"
        status.button?.setAccessibilityLabel("JTweakz")
        if let button = status.button {
            let input = StatusAudioInput(button: button)
            input.enabled = { [weak self] in self?.audioAllowed.snapshot == true }
            input.adjust = { [weak self] delta in self?.audioAction(delta) }
            input.toggleMute = { [weak self] in self?.audioAction(nil) }
            audioInput = input
            input.monitorEvents(enabled)
            button.toolTip = enabled ? "JTweakz — scroll for volume; middle-click to mute" : "JTweakz"
        }
        let menu = NSMenu(); menu.delegate = self; menu.autoenablesItems = false
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ","); settings.target = self
        settings.identifier = NSUserInterfaceItemIdentifier("settings")
        menu.addItem(settings)
        if timelyHelper != nil {
            timelyActivity.skip.target = self; timelyActivity.skip.action = #selector(skipActivity)
            timelyStatus.view = timelyActivity; menu.addItem(timelyStatus)
            timelyStatus.identifier = NSUserInterfaceItemIdentifier("timely")
        }
        powerMenu?.append(to: menu)
        let quit = menu.addItem(withTitle: "Quit JTweakz", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.identifier = NSUserInterfaceItemIdentifier("quit")
        brightnessItem.view = brightnessView
        brightnessItem.identifier = NSUserInterfaceItemIdentifier("brightness")
        menu.insertItem(brightnessItem, at: 1)
        baseItems = menu.items.filter { !$0.isSeparatorItem }
        status.menu = menu; item = status; updateCountdown()
    }
    private func updateCountdown() {
        let hasActivity = timelyHelper?.run?.current != nil
        timelyStatus.isHidden = !hasActivity
        timelyStatus.title = timelyHelper?.summary ?? ""
        timelyActivity.refresh(timelyHelper)
        renderStatus()
        refreshMenu()
    }
    private func renderStatus(animated: Bool = false) {
        guard let item, let button = item.button else { return }
        let animating = animated || statusWidthTimer != nil
        // Freeze native automatic sizing before changing the title so a countdown
        // cannot jump straight to the feedback width ahead of the animation.
        if animating, item.length <= 0 { item.length = button.frame.width }
        let text = audioFeedback?.statusText ?? timelyHelper?.countdown ?? ""
        button.imagePosition = .imageLeading
        button.cell?.lineBreakMode = .byClipping
        if button.title != text {
            button.attributedTitle = NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.labelColor])
        }
        let audioHelp = audioAllowed.snapshot ? " — scroll for volume; middle-click to mute" : ""
        let description = audioFeedback?.text ?? (text.isEmpty ? "" : timelyHelper?.summary ?? "")
        button.toolTip = "JTweakz" + (description.isEmpty ? "" : " — " + description) + audioHelp
        button.setAccessibilityValue(description)
        let width = text.isEmpty ? NSStatusBar.system.thickness : max(NSStatusBar.system.thickness, ceil(button.cell?.cellSize.width ?? button.intrinsicContentSize.width))
        resizeStatus(to: width, animated: animating)
    }
    private func restoreStatusLength() {
        guard let item else { return }
        if audioFeedback == nil {
            item.length = (timelyHelper?.countdown ?? "").isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
        }
    }
    private func resizeStatus(to width: CGFloat, animated: Bool) {
        guard let item, let button = item.button else { return }
        // Countdown ticks and menu refreshes must not restart an active animation.
        if statusWidthTimer != nil, statusWidthTarget == width { return }
        statusWidthTimer?.invalidate(); statusWidthTimer = nil; statusWidthTarget = nil
        let startWidth = item.length > 0 ? item.length : button.frame.width
        guard animated, !reduceMotion(), abs(startWidth - width) > 0.5 else {
            item.length = width; restoreStatusLength(); return
        }
        statusWidthTarget = width
        let start = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
            guard let self, !self.stopped, let item = self.item else { timer.invalidate(); return }
            let progress = min(1, (ProcessInfo.processInfo.systemUptime - start) / 0.18)
            let eased = progress * progress * (3 - 2 * progress)
            item.length = startWidth + (width - startWidth) * eased
            if progress >= 1 {
                timer.invalidate(); self.statusWidthTimer = nil; self.statusWidthTarget = nil
                self.restoreStatusLength()
            }
        }
        statusWidthTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    private func showAudioFeedback(_ feedback: AudioFeedback) {
        audioFeedbackTimer?.invalidate()
        audioFeedback = feedback
        renderStatus(animated: true)
        let timer = Timer(timeInterval: 2, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.audioFeedbackTimer = nil; self.audioFeedback = nil
            self.renderStatus(animated: true)
        }
        audioFeedbackTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    private func clearAudioFeedback() {
        audioFeedbackGeneration += 1
        audioFeedbackTimer?.invalidate(); audioFeedbackTimer = nil; audioFeedback = nil
        statusWidthTimer?.invalidate(); statusWidthTimer = nil; statusWidthTarget = nil
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        powerMenu?.refresh()
        updateCountdown()
        refreshBrightness()
    }
    private func refreshBrightness() {
        guard preferences.bool(.menuBarBrightness) else { return }
        brightnessView.refresh(screen: item?.button?.window?.screen, suspended: preferences.bool(.suspended))
    }
    func menuWillOpen(_ menu: NSMenu) {
        timelyMenuTimer?.invalidate()
        guard timelyHelper != nil else { return }
        // Paused projections still move with wall time while the dropdown is open.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.updateCountdown() }
        RunLoop.main.add(timer, forMode: .eventTracking); timelyMenuTimer = timer
    }
    func menuDidClose(_ menu: NSMenu) { timelyMenuTimer?.invalidate(); timelyMenuTimer = nil }
    private func publishEntries(_ updated: [MenuBarEntry]) {
        let changed = entries.map { $0.id + $0.title } != updated.map { $0.id + $0.title }
        entries = updated
        if changed { NotificationCenter.default.post(name: .menuBarContentsChanged, object: self) }
    }
    private func refreshMenu() {
        guard !stopped, let menu = item?.menu else { return }
        powerMenu?.refresh()
        brightnessItem.isHidden = !preferences.bool(.menuBarBrightness)
        var candidates = baseItems.filter { !$0.isHidden }
        let previousAbsorbed = Dictionary(absorbedMenuItems.compactMap { row in row.identifier.map { ($0.rawValue, row) } }, uniquingKeysWith: { first, _ in first })
        absorbedMenuItems = []
        if let iconAbsorber, iconAbsorber.enabled {
            for absorbed in iconAbsorber.absorbedItems {
                let siblings = iconAbsorber.absorbedItems.filter { $0.bundle == absorbed.bundle }
                var title = absorbed.name
                if siblings.count > 1 {
                    let label = absorbed.label.trimmingCharacters(in: .whitespacesAndNewlines)
                    let uniqueLabel = !label.isEmpty && label != absorbed.name && siblings.filter { $0.label.trimmingCharacters(in: .whitespacesAndNewlines) == label }.count == 1
                    title += uniqueLabel ? " — \(label)" : " — Item \(absorbed.index + 1)"
                }
                // Keep menu items alive across ticks; replacing them during native menu
                // tracking would interrupt hover, submenus, and custom controls.
                let id = "absorbed.\(absorbed.id)"
                let row = previousAbsorbed[id] ?? NSMenuItem(title: title, action: #selector(openAbsorbedItem(_:)), keyEquivalent: "")
                row.title = title
                row.target = self; row.representedObject = absorbed
                row.isEnabled = iconAbsorber.canInvokeStatusItems
                let picture = iconAbsorber.images[absorbed.id]
                let source = picture ?? NSRunningApplication(processIdentifier: absorbed.pid)?.icon ?? NSImage(systemSymbolName: "app", accessibilityDescription: absorbed.name)
                if let image = source?.copy() as? NSImage {
                    let longest = max(image.size.width, image.size.height)
                    if longest > 0 { image.size = NSSize(width: image.size.width * 18 / longest, height: image.size.height * 18 / longest) }
                    row.image = image
                }
                row.toolTip = iconAbsorber.previewBlockedReason ?? "Open \(absorbed.name)’s original controls" + (picture == nil ? " (application icon; use Refresh Icon Pictures in Settings for the original icon)." : ".")
                // The scanner's stable bundle/item identity survives app relaunches.
                row.identifier = NSUserInterfaceItemIdentifier(id)
                absorbedMenuItems.append(row)
            }
        }
        if !absorbedMenuItems.isEmpty {
            candidates.insert(contentsOf: [absorbedHeading] + absorbedMenuItems, at: min(1, candidates.count))
        }
        let layout = preferences.menuBarLayout
        candidates = layout.ordered(candidates, id: { $0.identifier!.rawValue })
        let allEntries = candidates.map { row in
            let id = row.identifier!.rawValue
            let destination: SearchDestination
            switch id {
            case "settings", "quit": destination = SearchDestination(page: .general, controlID: "general.menuBarIcon")
            case "timely": destination = SearchDestination(page: .timelyHelper, controlID: "timelyHelper.play")
            case "brightness": destination = SearchDestination(page: .mishmash, controlID: "mishmash.menuBarBrightness")
            default:
                destination = id.hasPrefix("absorbed.") ? SearchDestination(page: .iconAbsorber, controlID: "iconAbsorber.applications") : SearchDestination(page: .awakeSleep, controlID: row.representedObject as? String ?? "awakeSleep.cancel")
            }
            return MenuBarEntry(id: id, title: id == "timely" ? "Timely Helper" : row.title, destination: destination)
        }
        // Use the very same native items for both the live menu and its editor.
        let visibleItems = candidates.filter {
            let id = $0.identifier!.rawValue
            return !layout.hidden.contains(id) && !layout.deleted.contains(id)
        }
        // Separators follow the displayed groups, including after a user moves
        // them. Reuse them so ordinary countdown ticks don't rebuild the menu.
        var visible: [NSMenuItem] = []
        var previousSection: String?
        for row in visibleItems {
            let id = row.identifier!.rawValue
            let section = id.hasPrefix("power.") ? "power" : id.hasPrefix("absorbed.") ? "absorbed" : id
            if let previousSection, previousSection != section {
                let separator = sectionSeparators[id] ?? NSMenuItem.separator()
                sectionSeparators[id] = separator; visible.append(separator)
            }
            visible.append(row); previousSection = section
        }
        if menu.items.count != visible.count || !zip(menu.items, visible).allSatisfy({ $0 === $1 }) {
            menu.removeAllItems()
            visible.forEach { menu.addItem($0) }
        }
        publishEntries(allEntries.filter { !layout.deleted.contains($0.id) })
    }
    @objc private func openAbsorbedItem(_ sender: NSMenuItem) {
        guard let absorbed = sender.representedObject as? AbsorbedStatusItem else { return }
        // Let the J menu finish closing before opening another application's controls.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.stopped, let iconAbsorber = self.iconAbsorber else { return }
            var anchor: CGPoint?, visibleFrame = CGRect.zero
            if let button = self.item?.button, let window = button.window, let primaryHeight = NSScreen.screens.first?.frame.height {
                let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
                let screen = window.screen?.visibleFrame ?? .zero
                anchor = CGPoint(x: rect.minX, y: primaryHeight - rect.minY + 8)
                visibleFrame = CGRect(x: screen.minX, y: primaryHeight - screen.maxY, width: screen.width, height: screen.height)
            }
            iconAbsorber.activate(absorbed, anchor: anchor, visibleFrame: visibleFrame)
        }
    }
    private func audioAction(_ delta: Float32?) {
        // Capture routing at input time, before waiting behind a slow DDC read.
        let endpoint = try? audio.currentEndpoint()
        let start = audioWork.withValue { work -> Bool in
            guard work.enabled else { return false }
            if work.endpoint != endpoint {
                work.endpoint = endpoint; work.epoch &+= 1; work.pending.removeAll()
            }
            if let delta, let last = work.pending.last, let previous = last.delta,
               last.epoch == work.epoch, (previous >= 0) == (delta >= 0) {
                work.pending[work.pending.count - 1].delta = min(1, max(-1, previous + delta))
            } else {
                work.pending.append(AudioRequest(endpoint: endpoint, delta: delta, epoch: work.epoch, feedbackGeneration: audioFeedbackGeneration))
            }
            guard !work.running else { return false }
            work.running = true; return true
        }
        if start { audioQueue.async { [weak self] in self?.drainAudio() } }
    }
    private func drainAudio() {
        while true {
            let next = audioWork.withValue { work -> (AudioRequest, Bool)? in
                guard !work.pending.isEmpty else { work.running = false; return nil }
                return (work.pending.removeFirst(), work.monitorEnabled)
            }
            guard let (request, monitorEnabled) = next else { return }
            let allowed = { [weak self] in
                self?.audioWork.withValue { $0.enabled && $0.epoch == request.epoch } == true
            }
            guard allowed() else { continue }
            let message: String
            let feedback: AudioFeedback?
            do {
                guard let endpoint = request.endpoint else { throw OutputAudioError.unavailable }
                let result: AudioFeedback
                if let delta = request.delta {
                    result = try audio.adjust(by: delta, monitorEnabled: monitorEnabled, expectedEndpoint: endpoint, stillAllowed: allowed)
                } else {
                    result = try audio.toggleMute(monitorEnabled: monitorEnabled, expectedEndpoint: endpoint, stillAllowed: allowed)
                }
                feedback = result; message = result.text
            }
            catch { feedback = nil; message = error.localizedDescription }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.stopped, allowed(), self.audioFeedbackGeneration == request.feedbackGeneration else { return }
                if let feedback { self.showAudioFeedback(feedback) }
                self.item?.button?.toolTip = "JTweakz — " + message
                if let button = self.item?.button {
                    button.setAccessibilityValue(message)
                    NSAccessibility.post(element: button, notification: .announcementRequested, userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
                }
            }
        }
    }
    @objc private func showSettings() { openSettings() }
    @objc private func skipActivity() { timelyHelper?.skip() }
    func shutdown() {
        stopped = true; audioAllowed.withValue { $0 = false }
        audioWork.withValue { $0.enabled = false; $0.epoch &+= 1; $0.pending.removeAll() }
        clearAudioFeedback()
        audioInput?.monitorEvents(false); audioInput = nil
        timelyMenuTimer?.invalidate(); timelyMenuTimer = nil
        if let observation { NotificationCenter.default.removeObserver(observation) }; observation = nil
        timelyObservers.forEach(NotificationCenter.default.removeObserver); timelyObservers = []
        contentsObservers.forEach(NotificationCenter.default.removeObserver); contentsObservers = []
        if let item { item.menu?.removeAllItems(); NSStatusBar.system.removeStatusItem(item) }; item = nil
    }
    deinit { shutdown() }
    #if TESTING
    var isAudioBusyForTesting: Bool { audioWork.snapshot.running }
    var buttonForTesting: NSStatusBarButton? { item?.button }
    var menuForTesting: NSMenu? { item?.menu }
    var audioInputForTesting: StatusAudioInput? { audioInput }
    var hasAudioFeedbackTimerForTesting: Bool { audioFeedbackTimer != nil }
    var isResizingStatusForTesting: Bool { statusWidthTimer != nil }
    #endif
}
