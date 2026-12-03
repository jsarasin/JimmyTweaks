import AppKit

private final class TimelyActivityInset: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
        NSGradient(starting: NSColor(calibratedRed: 0.12, green: 0.15, blue: 0.20, alpha: 1),
                   ending: NSColor(calibratedRed: 0.065, green: 0.08, blue: 0.11, alpha: 1))?.draw(in: outline, angle: -90)
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        NSGradient(starting: NSColor.systemBlue.withAlphaComponent(0.18), ending: NSColor.systemBlue.withAlphaComponent(0))?
            .draw(fromCenter: center, radius: 0, toCenter: center, radius: 78, options: [])
        let accent = NSBezierPath(roundedRect: NSRect(x: bounds.midX - 32, y: 0, width: 64, height: 2), xRadius: 1, yRadius: 1)
        NSColor.systemBlue.withAlphaComponent(0.8).setFill(); accent.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.12).setStroke(); outline.lineWidth = 1; outline.stroke()
    }
}

enum TimelyEncouragement {
    static func sayings(for next: TimelyStep?) -> [String] {
        guard let next else {
            return ["You did it!", "Great work today!", "Every little step counts.", "Enjoy a well-earned break!", "Give yourself a little credit!"]
        }
        switch TimelyIcons.match(next.title) ?? next.iconID {
        case "textbook", "notebook", "calculator", "research", "backpack":
            return ["You're rocking it!", "One idea at a time. You've got this!", "Keep learning, keep growing!", "Look at you making progress!", "Your effort is paying off!"]
        case "break", "coffee", "kettle", "sleep", "stretch", "water":
            return ["Don't forget to take a break!", "A little rest goes a long way.", "Time to recharge. You've earned it!", "Breathe, stretch, and reset.", "Taking care of yourself counts too!"]
        default:
            return ["Keep up the good work!", "You've got this!", "One step at a time.", "Small steps add up!", "You're making progress!", "Keep going. You're doing great!", "Don't forget to take a break!", "Here's to your next little win!"]
        }
    }
}

/// A nonactivating notification card; opening it never changes the frontmost application.
final class TimelyTransitionPopup {
    private(set) var panel: NSPanel?
    var onDismiss: (() -> Void)?
    private var displayObserver: NSObjectProtocol?
    private var lastSaying: String?
    private var lastCharacter: TimelyEncouragementArt.Character?
    func show(previous: TimelyStep, next: TimelyStep?, completion: Date, snoozedSeconds: TimeInterval,
              totalSnoozedSeconds: TimeInterval, totalPausedSeconds: TimeInterval, snooze: @escaping (Int) -> Void) {
        dismiss()
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 510, height: 360), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Timely Helper"; panel.level = .floating; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; panel.isReleasedWhenClosed = false
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        let material = NSVisualEffectView(); material.material = .popover; material.state = .active; material.blendingMode = .behindWindow
        material.wantsLayer = true; material.layer?.cornerRadius = 18; material.layer?.masksToBounds = true
        material.layer?.borderWidth = 1; material.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        panel.contentView = material
        let close = ActionButton(next == nil ? "Done" : "Next Activity") { [weak self] in self?.dismiss() }
        close.controlSize = .regular; close.setAccessibilityLabel(close.title)
        close.keyEquivalent = "\r"; close.isBordered = false
        close.wantsLayer = true; close.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        close.layer?.cornerRadius = 8
        close.font = .systemFont(ofSize: 13, weight: .semibold)
        close.attributedTitle = NSAttributedString(string: close.title, attributes: [.foregroundColor: NSColor.white, .font: close.font!])
        if next != nil {
            close.image = NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil)
            close.imagePosition = .imageTrailing; close.contentTintColor = .white
        }
        close.widthAnchor.constraint(equalToConstant: close.intrinsicContentSize.width + 28).isActive = true
        close.heightAnchor.constraint(equalToConstant: 32).isActive = true
        panel.defaultButtonCell = close.cell as? NSButtonCell
        let heading = UI.horizontal([UI.label(next == nil ? "Schedule complete" : "Time for your next activity", size: 14, weight: .semibold), NSView(), close])
        let arrow = NSImageView(image: TimelyIconArt.nextArrow)
        arrow.imageScaling = .scaleProportionallyDown
        arrow.widthAnchor.constraint(equalToConstant: 54).isActive = true
        arrow.heightAnchor.constraint(equalToConstant: 72).isActive = true
        let previousCard = activity(previous, caption: "Finished", duration: nil)
        let nextCard = next.map { activity($0, caption: "Up next", duration: TimelyDuration.description($0.seconds)) }
            ?? completionCard()
        let row = UI.horizontal([previousCard, arrow, nextCard], spacing: 12)
        row.distribution = .fill
        previousCard.widthAnchor.constraint(equalTo: nextCard.widthAnchor).isActive = true
        let inset = TimelyActivityInset()
        inset.appearance = NSAppearance(named: .darkAqua)
        inset.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.inset")
        UI.pin(row, in: inset, inset: 14)
        inset.heightAnchor.constraint(equalToConstant: 132).isActive = true
        let sayings = TimelyEncouragement.sayings(for: next).filter { $0 != lastSaying }
        let saying = sayings.randomElement() ?? "Keep up the good work!"; lastSaying = saying
        let encouragement = UI.label(saying, size: 13, weight: .medium)
        encouragement.alignment = .center; encouragement.maximumNumberOfLines = 2
        encouragement.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.encouragement")
        let characters = TimelyEncouragementArt.Character.allCases.filter { $0 != lastCharacter }
        let character = characters.randomElement() ?? .sunflower; lastCharacter = character
        let companion = NSImageView(image: TimelyEncouragementArt.image(character))
        companion.imageScaling = .scaleProportionallyDown; companion.toolTip = character.title
        companion.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.character")
        companion.widthAnchor.constraint(equalToConstant: 44).isActive = true
        companion.heightAnchor.constraint(equalToConstant: 44).isActive = true
        companion.setAccessibilityHidden(true)
        let encouragementRow = UI.horizontal([companion, encouragement], spacing: 9)
        let footer = NSView(); encouragementRow.translatesAutoresizingMaskIntoConstraints = false; footer.addSubview(encouragementRow)
        NSLayoutConstraint.activate([
            encouragementRow.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            encouragementRow.widthAnchor.constraint(lessThanOrEqualTo: footer.widthAnchor),
            encouragementRow.topAnchor.constraint(equalTo: footer.topAnchor),
            encouragementRow.bottomAnchor.constraint(equalTo: footer.bottomAnchor)
        ])
        let finish = UI.caption("\(next == nil ? "Completed at" : "Completes at") \(TimelyClockTime.text(completion))")
        finish.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.completion")
        let delayText: String
        if next == nil {
            delayText = "Total delay: \(Self.elapsedText(totalSnoozedSeconds + totalPausedSeconds))\nSnoozed: \(Self.elapsedText(totalSnoozedSeconds)) · Paused: \(Self.elapsedText(totalPausedSeconds))"
        } else {
            delayText = "Snoozed for \(Self.elapsedText(snoozedSeconds))"
        }
        let delay = UI.label(delayText, size: 12, weight: .semibold)
        delay.textColor = next == nil && totalSnoozedSeconds + totalPausedSeconds == 0 ? .secondaryLabelColor : .systemRed
        delay.isHidden = next != nil && snoozedSeconds == 0
        delay.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.delay")
        let timing = UI.vertical([finish, delay], spacing: 4)
        let minutes = [1, 5, 10]
        var selectedMinutes = 5
        let duration = ActionPopup(items: minutes.map { "\($0)m" }) { selectedMinutes = minutes[$0] }
        duration.selectItem(at: 1); duration.controlSize = .small
        duration.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.snoozeDuration")
        duration.setAccessibilityLabel("Snooze duration")
        let snoozeButton = ActionButton("Snooze") { snooze(selectedMinutes) }
        snoozeButton.controlSize = .small
        snoozeButton.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.snooze")
        snoozeButton.setAccessibilityLabel("Snooze activity notification")
        let actions = UI.horizontal([timing, NSView(), snoozeButton, duration], spacing: 6)
        let content = UI.vertical([heading, inset, footer, actions], spacing: 16)
        UI.pin(content, in: material, inset: 20)
        heading.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        inset.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        footer.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        actions.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        self.panel = panel; position()
        displayObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.position() }
        panel.orderFrontRegardless()
        let announcement = next.map { "Finished \(previous.title). Next: \($0.title), for \(TimelyDuration.description($0.seconds))." } ?? "Finished \(previous.title). Schedule complete."
        NSAccessibility.post(element: material, notification: .announcementRequested, userInfo: [.announcement: announcement + " " + finish.stringValue + ". " + (delay.isHidden ? "" : delayText + ". ") + saying, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    private static func elapsedText(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.down)))
        if seconds >= 3600 { return "\(seconds / 3600)h \(seconds / 60 % 60)m \(seconds % 60)s" }
        return seconds >= 60 ? "\(seconds / 60)m \(seconds % 60)s" : "\(seconds)s"
    }
    private func activity(_ step: TimelyStep, caption: String, duration: String?) -> NSView {
        let icon = NSImageView(image: TimelyIconArt.image(step.iconID))
        icon.widthAnchor.constraint(equalToConstant: 48).isActive = true; icon.heightAnchor.constraint(equalToConstant: 48).isActive = true
        let title = UI.label(step.title, size: 15, weight: .semibold); title.maximumNumberOfLines = 2; title.lineBreakMode = .byTruncatingTail
        let titleWidth = min(124, max(1, (step.title as NSString).size(withAttributes: [.font: title.font!]).width.rounded(.up)))
        title.toolTip = step.title; title.preferredMaxLayoutWidth = titleWidth
        title.setContentHuggingPriority(.required, for: .horizontal)
        title.widthAnchor.constraint(equalToConstant: titleWidth).isActive = true
        let activityRow = UI.horizontal([icon, title], spacing: 8); activityRow.distribution = .fill
        activityRow.identifier = NSUserInterfaceItemIdentifier("timelyHelper.transition.activityPair")
        let heading = UI.caption(caption), durationLabel = UI.caption(duration ?? " ")
        heading.font = .systemFont(ofSize: 11, weight: .semibold)
        heading.textColor = caption == "Finished" ? .systemMint : .systemBlue
        heading.alignment = .center
        durationLabel.textColor = .secondaryLabelColor; durationLabel.alignment = .center
        durationLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        let column = UI.vertical([heading, activityRow, durationLabel], spacing: 7)
        column.alignment = .centerX
        heading.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        durationLabel.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        activityRow.widthAnchor.constraint(lessThanOrEqualTo: column.widthAnchor).isActive = true
        return column
    }
    private func completionCard() -> NSView {
        let seal = NSImageView(image: NSImage(systemSymbolName: "checkmark.seal.fill", accessibilityDescription: "Complete")!)
        seal.imageScaling = .scaleProportionallyUpOrDown
        seal.contentTintColor = .systemMint
        seal.widthAnchor.constraint(equalToConstant: 42).isActive = true; seal.heightAnchor.constraint(equalToConstant: 42).isActive = true
        let title = UI.label("All done!", size: 16, weight: .semibold), detail = UI.caption("Enjoy the rest of your day.")
        title.alignment = .center; detail.alignment = .center
        let column = UI.vertical([seal, title, detail], spacing: 5); column.alignment = .centerX
        title.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        detail.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        return column
    }
    private func position() {
        guard let panel, let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: visible.maxX - panel.frame.width - 18, y: visible.maxY - panel.frame.height - 18))
    }
    func dismiss() {
        let wasVisible = panel != nil
        if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) }; displayObserver = nil
        panel?.orderOut(nil); panel = nil
        if wasVisible { onDismiss?() }
    }
    deinit { dismiss() }
}
