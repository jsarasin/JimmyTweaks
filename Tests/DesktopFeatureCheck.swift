import AppKit
import ApplicationServices

private final class FixtureAudio: OutputAudioHardware {
    var volume: Float32 = 0.5
    var muted = false
    var reportsVolume = true
    var fails = false
    var gainWrites = 0, muteWrites = 0
    func defaultOutput() throws -> AudioEndpoint {
        if fails { throw OutputAudioError.unavailable }
        return AudioEndpoint(id: 1, uid: "fixture-only")
    }
    func gains(_ device: UInt32) throws -> [AudioGain] { reportsVolume ? [AudioGain(channel: 0, value: volume)] : [] }
    func setGain(_ device: UInt32, channel: UInt32, value: Float32) throws { volume = value; gainWrites += 1 }
    func mutes(_ device: UInt32) throws -> [AudioMute] { [AudioMute(channel: 0, muted: muted)] }
    func setMute(_ device: UInt32, channel: UInt32, muted: Bool) throws { self.muted = muted; muteWrites += 1 }
}

enum DesktopFeatureCheck {
    static func run(root: URL, logger: FileLogger) throws {
        try MonitorAudioTests.run()
        try MonitorAudioTests.queuedInput()
        try MouseEffectsTests.run(root: root)
        try DesktopInteractionTests.run(logger: logger, root: root)
        try settings(root: root, logger: logger)
        try statusItem()
        try statusFeedback(root: root)
        print("Native desktop feature checks passed; no real output volume was changed.")
    }
    static func settle(_ duration: Double = 0.05, mode: RunLoop.Mode = .default) {
        let end = Date().addingTimeInterval(duration)
        while Date() < end { _ = RunLoop.main.run(mode: mode, before: Date().addingTimeInterval(0.005)) }
    }
    static func settings(root: URL, logger: FileLogger) throws {
        let prefs = PreferenceStore(defaults: MemoryDefaults()); prefs.set(true, for: .suspended)
        let permissions = PermissionCoordinator(checkAccessibility: { false }, checkEventPosting: { false }, requestEventPosting: { false }, checkListening: { false }, requestListening: { false }, checkScreenRecording: { false })
        let runtime = RuntimeCoordinator(preferences: prefs, permissions: permissions, logger: logger)
        let context = SettingsContext(preferences: prefs, permissions: permissions, runtime: runtime, logger: logger, login: LoginService(preferences: prefs))
        let settings = SettingsWindowController(context: context)
        settings.showWindow(nil); let window = settings.window!
        window.orderFrontRegardless(); settle()
        defer { window.orderOut(nil); runtime.shortcuts.shutdown(); context.iconAbsorber.shutdown() }
        func views(_ root: NSView) -> [NSView] { [root] + root.subviews.flatMap(views) }
        let all = views(window.contentView!)
        let table = all.compactMap { $0 as? NSTableView }.first { $0.identifier?.rawValue == "settings.sidebar" }!
        print("Sidebar row geometry: \((0..<SettingsPage.allCases.count).map { table.rect(ofRow: $0).height }); spacing=\(table.intercellSpacing.height)")
        assert(abs(table.rect(ofRow: 0).height - table.intercellSpacing.height - 36) < 0.1)
        assert((1..<table.numberOfRows).allSatisfy {
            let selectable = table.delegate?.tableView?(table, shouldSelectRow: $0) ?? true
            return abs(table.rect(ofRow: $0).height - table.intercellSpacing.height - (selectable ? 26 : 16)) < 0.1
        })
        context.navigate?(SearchDestination(page: .mishmash, controlID: "")); settle()
        let secondRow = table.delegate!.tableView!(table, viewFor: table.tableColumns[0], row: 1)!
        assert(secondRow.identifier?.rawValue == "navigation.mishmash", "Mishmash sits directly below General")
        let mishmashViews = views(window.contentView!)
        let audio = mishmashViews.compactMap { $0 as? ActionButton }.first { $0.identifier?.rawValue == "mishmash.menuBarAudio" }!
        assert(audio.isEnabled && audio.state == .off)
        let monitor = mishmashViews.compactMap { $0 as? ActionButton }.first { $0.identifier?.rawValue == "mishmash.monitorAudio" }!
        assert(!prefs.bool(.monitorAudio) && monitor.state == .off)
        monitor.performClick(nil); assert(prefs.bool(.monitorAudio))
        assert(context.catalog.search("DDC").contains { $0.destination.page == .mishmash })
        assert(!context.catalog.entries.contains { $0.id == "general.menuBarAudio" })
        audio.performClick(nil)
        assert(prefs.bool(.menuBarAudio))
        prefs.set(false, for: .showMenuBarIcon); settings.refreshAll()
        assert(!audio.isEnabled && prefs.bool(.menuBarAudio))
        prefs.set(true, for: .showMenuBarIcon)
        window.layoutIfNeeded()
        let content = window.contentView!, bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
        content.cacheDisplay(in: content.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("mishmash-and-sidebar.png"))
        print("PASS: General is tall, other rows are compact, and Mishmash audio toggles preserve intent")
    }
    static func statusItem() throws {
        let prefs = PreferenceStore(defaults: MemoryDefaults()); prefs.set(true, for: .menuBarAudio)
        let hardware = FixtureAudio()
        let bar = MenuBarController(preferences: prefs, openSettings: {}, audio: OutputAudioController(hardware: hardware))
        defer { bar.shutdown() }
        settle()
        let button = bar.buttonForTesting!
        let input = bar.audioInputForTesting!
        assert(input.isMonitoringEvents)
        let window = button.window!
        func point() -> NSPoint { button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil) }
        func screenPoint() -> CGPoint {
            let p = window.convertPoint(toScreen: point())
            return CGPoint(x: p.x, y: NSScreen.screens[0].frame.maxY - p.y)
        }
        let wheel = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0)!
        wheel.location = screenPoint()
        assert(input.receive(NSEvent(cgEvent: wheel)!))
        settle(0.15)
        assert(hardware.gainWrites == 1 && abs(hardware.volume - 0.54) < 0.001)
        assert(button.toolTip?.contains("54%") == true)
        assert(button.title == "54%")
        func middle(_ type: CGEventType, at location: CGPoint? = nil) -> NSEvent {
            let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location ?? screenPoint(), mouseButton: .center)!
            e.setIntegerValueField(.mouseEventButtonNumber, value: 2)
            return NSEvent(cgEvent: e)!
        }
        // External events have no local window. Route their screen coordinates
        // through the same entry point used by the system-host mouse observer.
        input.receive(middle(.otherMouseDown)); input.receive(middle(.otherMouseUp)); settle(0.15)
        assert(hardware.muted && hardware.muteWrites == 2) // Scroll also clears mute.
        assert(button.title == "(Mute)")
        let writes = hardware.muteWrites
        let outside = CGPoint(x: screenPoint().x, y: screenPoint().y + 200)
        input.receive(middle(.otherMouseDown, at: outside)); input.receive(middle(.otherMouseUp))
        input.receive(middle(.otherMouseDown)); input.receive(middle(.otherMouseUp, at: outside)); settle()
        assert(hardware.muteWrites == writes, "Mute requires both press and release over the icon")
        wheel.location = outside
        assert(!input.receive(NSEvent(cgEvent: wheel)!)); settle()
        assert(hardware.gainWrites == 1, "Scrolling elsewhere must retain normal behavior")
        // Also exercise delivery through the installed local monitor, without
        // posting global input or changing the user's actual sound output.
        for type in [NSEvent.EventType.otherMouseDown, .otherMouseUp] {
            let local = NSEvent.mouseEvent(with: type, location: point(), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!.cgEvent!
            local.setIntegerValueField(.mouseEventButtonNumber, value: 2)
            NSApp.sendEvent(NSEvent(cgEvent: local)!)
        }
        settle(0.15)
        assert(!hardware.muted && hardware.muteWrites == writes + 1, "Local delivery toggles mute exactly once")
        input.receive(middle(.otherMouseDown))
        prefs.set(true, for: .suspended)
        assert(!input.isMonitoringEvents)
        assert(button.title.isEmpty && !bar.hasAudioFeedbackTimerForTesting && !bar.isResizingStatusForTesting)
        input.receive(middle(.otherMouseUp))
        wheel.location = screenPoint(); input.receive(NSEvent(cgEvent: wheel)!); settle(0.08)
        assert(hardware.gainWrites == 1 && hardware.muteWrites == writes + 1)
        prefs.set(false, for: .suspended)
        assert(input.isMonitoringEvents)
        input.receive(middle(.otherMouseUp)); settle()
        assert(hardware.muteWrites == writes + 1, "Suspension discards a held middle click")
        prefs.set(false, for: .menuBarAudio); assert(!input.isMonitoringEvents)
        prefs.set(true, for: .menuBarAudio); assert(input.isMonitoringEvents)
        prefs.set(false, for: .showMenuBarIcon); assert(!input.isMonitoringEvents)
        prefs.set(true, for: .showMenuBarIcon)
        let replacement = bar.audioInputForTesting!
        assert(replacement.isMonitoringEvents)
        bar.shutdown(); assert(!replacement.isMonitoringEvents)
        assert(button.image?.isTemplate == true)
        print("PASS: menu bar local/external mouse routing, icon bounds, audio feedback, suspension, visibility, and shutdown")
    }
    static func statusFeedback(root: URL) throws {
        let prefs = PreferenceStore(defaults: MemoryDefaults()); prefs.set(true, for: .menuBarAudio)
        let hardware = FixtureAudio()
        var now = 100.0, reducedMotion = false
        let timely = TimelyHelperController(preferences: prefs, clock: { now }, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        let bar = MenuBarController(preferences: prefs, openSettings: {}, audio: OutputAudioController(hardware: hardware), timelyHelper: timely, reduceMotion: { reducedMotion })
        defer { bar.shutdown(); timely.shutdown() }
        settle()
        let button = bar.buttonForTesting!, input = bar.audioInputForTesting!
        let normalWidth = button.frame.width
        func capture(_ name: String) throws {
            let bitmap = button.bitmapImageRepForCachingDisplay(in: button.bounds)!
            button.cacheDisplay(in: button.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent(name + ".png"))
        }
        input.adjust?(0.04); settle(0.25)
        assert(button.title == "54%" && button.frame.width > normalWidth)
        assert(bar.hasAudioFeedbackTimerForTesting && !bar.isResizingStatusForTesting)
        try capture("status-volume")
        settle(0.9)
        input.toggleMute?(); settle(0.25)
        assert(button.title == "(Mute)" && button.frame.width > normalWidth)
        try capture("status-mute")
        settle(0.8)
        assert(button.title == "(Mute)", "The earlier volume timeout must not clear newer mute feedback")
        // Common-mode timers must still expire and shrink while a native menu tracks input.
        settle(1.25, mode: .eventTracking)
        assert(button.title.isEmpty && abs(button.frame.width - normalWidth) < 0.5)
        assert(!bar.hasAudioFeedbackTimerForTesting && !bar.isResizingStatusForTesting)
        try capture("status-normal")

        try timely.play(TimelySchedule(steps: [TimelyStep(title: "Test activity", seconds: 120)]))
        assert(button.title == "2m")
        input.toggleMute?()
        let feedbackDeadline = Date().addingTimeInterval(1)
        while !bar.hasAudioFeedbackTimerForTesting && Date() < feedbackDeadline { settle(0.005) }
        assert(bar.isResizingStatusForTesting, "Native countdown sizing must not skip the volume animation")
        settle(0.25)
        assert(button.title == "54%")
        now += 65; timely.tick()
        assert(button.title == "54%", "Countdown ticks must not overwrite temporary volume feedback")
        settle(2.05)
        assert(button.title == timely.countdown && button.title == "55s")
        timely.stop(); settle()

        // Catch a collapse as it starts, then send a new result before it finishes.
        input.adjust?(0); settle(0.25)
        let deadline = Date().addingTimeInterval(2.5)
        while !bar.isResizingStatusForTesting && Date() < deadline { settle(0.005) }
        assert(bar.isResizingStatusForTesting && button.title.isEmpty)
        input.toggleMute?(); settle(0.25)
        assert(button.title == "(Mute)" && button.frame.width > normalWidth && !bar.isResizingStatusForTesting)

        prefs.set(false, for: .menuBarAudio)
        assert(button.title.isEmpty && !bar.hasAudioFeedbackTimerForTesting && !bar.isResizingStatusForTesting)
        prefs.set(true, for: .menuBarAudio)
        reducedMotion = true
        input.toggleMute?(); settle()
        assert(button.title == "54%" && !bar.isResizingStatusForTesting)
        prefs.set(false, for: .showMenuBarIcon)
        assert(bar.buttonForTesting == nil && !bar.hasAudioFeedbackTimerForTesting && !bar.isResizingStatusForTesting)
        prefs.set(true, for: .showMenuBarIcon); settle()
        let replacement = bar.buttonForTesting!, replacementInput = bar.audioInputForTesting!
        assert(replacement.title.isEmpty)

        hardware.reportsVolume = false
        replacementInput.toggleMute?(); settle(); assert(replacement.title == "(Mute)")
        replacementInput.toggleMute?(); settle(); assert(replacement.title == "(Unmuted)")
        prefs.set(false, for: .menuBarAudio); prefs.set(true, for: .menuBarAudio)
        hardware.fails = true
        replacementInput.adjust?(0.04); settle()
        assert(replacement.title.isEmpty && !bar.hasAudioFeedbackTimerForTesting)
        assert(replacement.toolTip?.contains("No active sound output") == true)
        hardware.fails = false; hardware.reportsVolume = true

        replacementInput.adjust?(0.04)
        prefs.set(false, for: .menuBarAudio); prefs.set(true, for: .menuBarAudio); settle(0.25)
        assert(replacement.title.isEmpty && !bar.hasAudioFeedbackTimerForTesting, "A pending result cannot resurrect canceled feedback")
        replacementInput.adjust?(0.04); settle()
        assert(bar.hasAudioFeedbackTimerForTesting)
        bar.shutdown()
        assert(!bar.hasAudioFeedbackTimerForTesting && !bar.isResizingStatusForTesting && bar.buttonForTesting == nil)
        print("PASS: animated volume/mute feedback, two-second timeout reset, menu tracking, countdown restoration, reversal, Reduce Motion, failures, and cancellation")
    }
}
