import AppKit

enum BedtimeArt {
    static let all = ["star-candle", "judging-sheep", "moon-nightcap", "owl-clock", "bear-pillow", "rabbit-teeth", "cat-slippers", "fox-laptop", "raccoon-phone", "hedgehog-blanket", "badger-bottle", "sleepy-cloud", "penguin-duvet", "tortoise-bed", "stern-clock", "pillow-person"]
    static func image(_ id: String) -> NSImage? {
        guard all.contains(id) else { return nil }
        if let url = Bundle.main.url(forResource: id, withExtension: "png", subdirectory: "BedtimeArt") { return NSImage(contentsOf: url) }
        #if TESTING
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return NSImage(contentsOf: source.appendingPathComponent("Resources/BedtimeArt/\(id).png"))
        #else
        return nil
        #endif
    }
}

private final class BedtimeNagPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Explicit keyboard access also works when full keyboard navigation is disabled.
final class BedtimePopupButton: NSButton {
    var handler: (() -> Void)?
    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(frame: .zero)
        self.title = title; bezelStyle = .rounded; target = self; action = #selector(invoke)
        setContentHuggingPriority(.required, for: .horizontal)
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    override var acceptsFirstResponder: Bool { isEnabled }
    @objc private func invoke() { handler?() }
    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " ", event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            if !event.isARepeat { performClick(nil) }
        } else { super.keyDown(with: event) }
    }
}

/// Two keyboard-accessible actions inside one continuous button border.
final class BedtimeSnoozeButton: NSView {
    let primary: BedtimePopupButton
    let disclosure: BedtimePopupButton
    let durationMenu = NSMenu()
    private let snooze: (Int) -> Void
    init(snooze: @escaping (Int) -> Void) {
        self.snooze = snooze
        primary = BedtimePopupButton("One more minute!") { snooze(1) }
        disclosure = BedtimePopupButton("") {}
        super.init(frame: .zero)
        wantsLayer = true; layer?.cornerRadius = 8; layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        primary.isBordered = false; disclosure.isBordered = false
        primary.font = .systemFont(ofSize: 13, weight: .semibold)
        primary.attributedTitle = NSAttributedString(string: primary.title, attributes: [.foregroundColor: NSColor.labelColor, .font: primary.font!])
        primary.keyEquivalent = "\r"
        disclosure.contentTintColor = .labelColor
        primary.identifier = NSUserInterfaceItemIdentifier("timelyHelper.bedtime.snooze")
        primary.setAccessibilityLabel("One more minute! Snooze bedtime reminder for one minute")
        disclosure.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "More snooze durations")
        disclosure.identifier = NSUserInterfaceItemIdentifier("timelyHelper.bedtime.snoozeMenu")
        disclosure.setAccessibilityLabel("Choose bedtime snooze duration")
        disclosure.handler = { [weak self] in
            guard let self else { return }
            self.durationMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: self.bounds.minY), in: self)
        }
        for (title, minutes) in [("1m", 1), ("5m", 5), ("10m", 10), ("30m", 30), ("1h", 60)] {
            let item = NSMenuItem(title: title, action: #selector(selectDuration(_:)), keyEquivalent: "")
            item.target = self; item.tag = minutes; durationMenu.addItem(item)
        }
        let divider = NSBox(); divider.boxType = .separator
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
        divider.heightAnchor.constraint(equalToConstant: 20).isActive = true
        disclosure.widthAnchor.constraint(equalToConstant: 30).isActive = true
        primary.widthAnchor.constraint(equalToConstant: 156).isActive = true
        let row = UI.horizontal([primary, divider, disclosure], spacing: 0)
        UI.pin(row, in: self, inset: 2)
        heightAnchor.constraint(equalToConstant: 36).isActive = true
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    @objc private func selectDuration(_ item: NSMenuItem) { snooze(item.tag) }
}

final class BedtimeNagPopup {
    private(set) var panel: NSPanel?
    private var displayObserver: NSObjectProtocol?
    func show(message: BedtimeMessage, artID: String, cutoff: Date, snooze: @escaping (Int) -> Void, close: @escaping () -> Void) {
        dismiss()
        let width = min(510, (NSScreen.main?.visibleFrame.width ?? 550) - 36)
        let panel = BedtimeNagPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: 360), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.title = "Bed time nag"; panel.level = .floating; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; panel.isReleasedWhenClosed = false
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        let material = NSVisualEffectView(); material.material = .popover; material.state = .active; material.blendingMode = .behindWindow
        material.wantsLayer = true; material.layer?.cornerRadius = 18; material.layer?.masksToBounds = true
        material.layer?.borderWidth = 1; material.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        panel.contentView = material
        let dismiss = BedtimePopupButton("Dismiss", handler: close)
        dismiss.keyEquivalent = "\u{1b}"
        dismiss.identifier = NSUserInterfaceItemIdentifier("timelyHelper.bedtime.dismiss")
        dismiss.setAccessibilityHelp("Close this reminder. Bedtime reminders keep running until the cutoff or until unchecked in Settings.")
        dismiss.controlSize = .small
        let heading = UI.horizontal([UI.label("Bed time. Seriously.", size: 17, weight: .bold), NSView(), dismiss])
        let art = NSImageView(); art.image = BedtimeArt.image(artID)
        art.imageScaling = .scaleProportionallyUpOrDown
        art.setAccessibilityLabel(artID.replacingOccurrences(of: "-", with: " "))
        art.widthAnchor.constraint(equalToConstant: 216).isActive = true
        art.heightAnchor.constraint(equalToConstant: 144).isActive = true
        let artRow = UI.horizontal([NSView(), art, NSView()]); artRow.distribution = .equalCentering
        let text = UI.label(message.text, size: 15, weight: .semibold)
        text.alignment = .center; text.maximumNumberOfLines = 0
        text.preferredMaxLayoutWidth = width - 40
        text.identifier = NSUserInterfaceItemIdentifier("timelyHelper.bedtime.message")
        let source = BedtimePopupButton(message.source ?? "") {
            if let url = message.sourceURL { NSWorkspace.shared.open(url) }
        }
        source.isBordered = false; source.controlSize = .small; source.contentTintColor = .secondaryLabelColor
        source.isHidden = message.source == nil; source.setAccessibilityRole(.link)
        let split = BedtimeSnoozeButton(snooze: snooze)
        panel.defaultButtonCell = split.primary.cell as? NSButtonCell
        panel.initialFirstResponder = split.primary
        dismiss.nextKeyView = split.primary; split.primary.nextKeyView = split.disclosure
        split.disclosure.nextKeyView = source.isHidden ? dismiss : source; source.nextKeyView = dismiss
        let footer = UI.horizontal([UI.caption("Until \(TimelyClockTime.time(cutoff))"), NSView(), split])
        let content = UI.vertical([heading, artRow, text, source, footer], spacing: 12)
        for view in [heading, artRow, text, footer] { view.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true }
        UI.pin(content, in: material, inset: 20)
        // Grow for long reminders rather than truncating the stern bit.
        let height = max(350, content.fittingSize.height + 40)
        panel.setContentSize(NSSize(width: width, height: height))
        self.panel = panel; position(); panel.orderFrontRegardless()
        displayObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.position() }
        NSAccessibility.post(element: material, notification: .announcementRequested, userInfo: [.announcement: "Bed time reminder. " + message.text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    private func position() {
        guard let panel, let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.maxX - panel.frame.width - 18, y: frame.maxY - panel.frame.height - 18))
    }
    func dismiss() {
        if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) }; displayObserver = nil
        panel?.orderOut(nil); panel = nil
    }
    deinit { dismiss() }
}
