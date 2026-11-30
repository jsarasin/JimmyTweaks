import AppKit

private final class TimelySkipButton: NSButton {
    private var hoverArea: NSTrackingArea?
    private var hovered = false {
        didSet { updateAppearance() }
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

private final class TimelyActivityMenuView: NSView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let remaining = NSTextField(labelWithString: "")
    let skip = TimelySkipButton()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 38))
        autoresizingMask = [.width]
        title.font = .menuFont(ofSize: 0)
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        remaining.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        remaining.textColor = .secondaryLabelColor
        remaining.alignment = .right
        remaining.setAccessibilityLabel("Time remaining")
        icon.imageScaling = .scaleProportionallyDown
        skip.title = ""
        skip.image = NSImage(systemSymbolName: "forward.end.fill", accessibilityDescription: "Skip to next")
        skip.imagePosition = .imageOnly
        skip.isBordered = false
        skip.toolTip = "skip to next"
        skip.setAccessibilityLabel("Skip to next")
        skip.identifier = NSUserInterfaceItemIdentifier("timelyHelper.menu.skip")
        for view in [icon, title, remaining, skip] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            remaining.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 12),
            remaining.widthAnchor.constraint(equalToConstant: 76),
            skip.leadingAnchor.constraint(equalTo: remaining.trailingAnchor, constant: 8),
            skip.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            skip.widthAnchor.constraint(equalToConstant: 28),
            skip.heightAnchor.constraint(equalToConstant: 28)
        ])
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }

    func refresh(_ controller: TimelyHelperController?) {
        let step = controller?.run?.current
        icon.image = TimelyIconArt.image(step?.iconID ?? "clock")
        title.stringValue = step?.title ?? (controller?.completed == true ? "Schedule complete" : "Ready to play")
        title.toolTip = title.stringValue
        remaining.stringValue = step == nil ? "—" : TimelyDuration.text(controller?.remainingSeconds ?? 0)
        skip.isEnabled = step != nil && controller?.available == true
        toolTip = controller?.summary
        needsDisplay = true
    }
}

/// An optional, first-party status item. It never changes foreign status items.
final class MenuBarController: NSObject, NSMenuDelegate {
    private let preferences: PreferenceStore
    private let openSettings: () -> Void
    private var item: NSStatusItem?
    private var observation: NSObjectProtocol?
    private let audio: OutputAudioController
    private let powerMenu: AwakeSleepMenu?
    private let iconAbsorber: IconAbsorberController?
    private let timelyHelper: TimelyHelperController?
    private var timelyObservers: [NSObjectProtocol] = []
    private let timelyStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let timelyActivity = TimelyActivityMenuView()
    private var absorbedMenuItems: [NSMenuItem] = []
    private let audioQueue = DispatchQueue(label: "app.jimmytweaks.status-volume", qos: .userInitiated)
    private let audioAllowed = Locked(false)
    private var stopped = false
    init(preferences: PreferenceStore, openSettings: @escaping () -> Void, audio: OutputAudioController = OutputAudioController(), awakeSleep: AwakeSleepController? = nil, iconAbsorber: IconAbsorberController? = nil, timelyHelper: TimelyHelperController? = nil) {
        self.preferences = preferences; self.openSettings = openSettings
        self.audio = audio
        self.powerMenu = awakeSleep.map(AwakeSleepMenu.init(controller:))
        self.iconAbsorber = iconAbsorber
        self.timelyHelper = timelyHelper
        super.init()
        observation = NotificationCenter.default.addObserver(forName: .preferencesChanged, object: preferences, queue: .main) { [weak self] _ in self?.update() }
        if let timelyHelper {
            for name in [Notification.Name.timelyHelperChanged, .timelyHelperTick] {
                timelyObservers.append(NotificationCenter.default.addObserver(forName: name, object: timelyHelper, queue: .main) { [weak self] _ in self?.updateCountdown() })
            }
        }
        update()
    }
    static func makeIcon() -> NSImage {
        BrandIcon.menuBarImage()
    }
    private func update() {
        guard !stopped else { return }
        let enabled = preferences.bool(.showMenuBarIcon) && preferences.bool(.menuBarAudio) && !preferences.bool(.suspended)
        audioAllowed.withValue { $0 = enabled }
        item?.button?.toolTip = enabled ? "Jimmy Tweaks — scroll for volume; middle-click to mute" : "Jimmy Tweaks"
        guard preferences.bool(.showMenuBarIcon) else {
            if let item { item.menu?.removeAllItems(); NSStatusBar.system.removeStatusItem(item) }; item = nil; return
        }
        guard item == nil else { updateCountdown(); return }
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.autosaveName = "JimmyTweaks.MenuBar"
        status.button?.image = Self.makeIcon(); status.button?.toolTip = "Jimmy Tweaks"
        status.button?.setAccessibilityLabel("Jimmy Tweaks")
        if let button = status.button {
            let overlay = StatusAudioView(frame: button.bounds)
            overlay.autoresizingMask = [.width, .height]
            overlay.enabled = { [weak self] in self?.audioAllowed.snapshot == true }
            overlay.adjust = { [weak self] delta in self?.audioAction { try $0.adjust(by: delta) } }
            overlay.toggleMute = { [weak self] in self?.audioAction { try $0.toggleMute() } }
            overlay.setAccessibilityHidden(true)
            button.addSubview(overlay)
            button.toolTip = enabled ? "Jimmy Tweaks — scroll for volume; middle-click to mute" : "Jimmy Tweaks"
        }
        let menu = NSMenu(); menu.delegate = self; menu.autoenablesItems = false
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ","); settings.target = self
        menu.addItem(settings); menu.addItem(.separator())
        if timelyHelper != nil {
            menu.addItem(.sectionHeader(title: "Timely Helper"))
            timelyActivity.skip.target = self; timelyActivity.skip.action = #selector(skipActivity)
            timelyStatus.view = timelyActivity; menu.addItem(timelyStatus)
            menu.addItem(.separator())
        }
        powerMenu?.append(to: menu)
        menu.addItem(withTitle: "Quit Jimmy Tweaks", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu; item = status; updateCountdown()
    }
    private func updateCountdown() {
        timelyStatus.title = timelyHelper?.summary ?? ""
        timelyActivity.refresh(timelyHelper)
        guard let item, let button = item.button else { return }
        let text = timelyHelper?.countdown ?? ""
        item.length = text.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
        button.imagePosition = .imageLeading
        if button.title != text {
            button.attributedTitle = NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.labelColor])
        }
        let audioHelp = audioAllowed.snapshot ? " — scroll for volume; middle-click to mute" : ""
        button.toolTip = text.isEmpty ? "Jimmy Tweaks" + audioHelp : "Jimmy Tweaks — " + (timelyHelper?.summary ?? "") + audioHelp
        button.setAccessibilityValue(text.isEmpty ? "" : timelyHelper?.summary ?? "")
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        powerMenu?.refresh()
        updateCountdown()
        refreshAbsorbedItems(in: menu)
    }
    private func refreshAbsorbedItems(in menu: NSMenu) {
        for row in absorbedMenuItems where row.menu === menu { menu.removeItem(row) }
        absorbedMenuItems = []
        guard let iconAbsorber, iconAbsorber.enabled, !iconAbsorber.absorbedItems.isEmpty else { return }
        absorbedMenuItems.append(.sectionHeader(title: "Absorbed Icons"))
        for absorbed in iconAbsorber.absorbedItems {
            let siblings = iconAbsorber.absorbedItems.filter { $0.bundle == absorbed.bundle }
            var title = absorbed.name
            if siblings.count > 1 {
                let label = absorbed.label.trimmingCharacters(in: .whitespacesAndNewlines)
                let uniqueLabel = !label.isEmpty && label != absorbed.name && siblings.filter { $0.label.trimmingCharacters(in: .whitespacesAndNewlines) == label }.count == 1
                title += uniqueLabel ? " — \(label)" : " — Item \(absorbed.index + 1)"
            }
            let row = NSMenuItem(title: title, action: #selector(openAbsorbedItem(_:)), keyEquivalent: "")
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
            absorbedMenuItems.append(row)
        }
        absorbedMenuItems.append(.separator())
        // Settings and its separator stay above the dynamic absorbed-app section.
        for (index, row) in absorbedMenuItems.enumerated() { menu.insertItem(row, at: index + 2) }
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
    private func audioAction(_ operation: @escaping (OutputAudioController) throws -> AudioFeedback) {
        audioQueue.async { [weak self] in
            guard let self, self.audioAllowed.snapshot else { return }
            let message: String
            do { message = try operation(self.audio).text }
            catch { message = error.localizedDescription }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.stopped, self.audioAllowed.snapshot else { return }
                self.item?.button?.toolTip = "Jimmy Tweaks — " + message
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
        if let observation { NotificationCenter.default.removeObserver(observation) }; observation = nil
        timelyObservers.forEach(NotificationCenter.default.removeObserver); timelyObservers = []
        if let item { item.menu?.removeAllItems(); NSStatusBar.system.removeStatusItem(item) }; item = nil
    }
    deinit { shutdown() }
    #if TESTING
    var buttonForTesting: NSStatusBarButton? { item?.button }
    var menuForTesting: NSMenu? { item?.menu }
    #endif
}
