import AppKit

private final class TimelySoundSpy: TimelySoundPlaying {
    var onError: ((String?) -> Void)?
    var names: [String] = []
    var volumes: [Float] = []
    var stops = 0
    func play(named: String, volume: Float) { names.append(named); volumes.append(volume) }
    func stop() { stops += 1 }
}

private final class TimelyAudioFixture: OutputAudioHardware {
    var current = AudioEndpoint(id: 1, uid: "speakers")
    var devices = [UInt32(1): "speakers", 2: "headphones"]
    var levels = [UInt32(1): [AudioGain(channel: 1, value: 0.4), AudioGain(channel: 2, value: 0.2)], 2: [AudioGain(channel: 0, value: 0.6)]]
    var mute = [UInt32(1): [AudioMute(channel: 0, muted: true)], 2: [AudioMute(channel: 0, muted: false)]]
    var failedChannel: UInt32?
    func defaultOutput() throws -> AudioEndpoint { current }
    func endpoint(_ device: UInt32) throws -> AudioEndpoint { AudioEndpoint(id: device, uid: devices[device] ?? "gone") }
    func gains(_ device: UInt32) throws -> [AudioGain] { levels[device] ?? [] }
    func mutes(_ device: UInt32) throws -> [AudioMute] { mute[device] ?? [] }
    func setGain(_ device: UInt32, channel: UInt32, value: Float32) throws {
        if failedChannel == channel { throw OutputAudioError.failed(-1) }
        if let index = levels[device]?.firstIndex(where: { $0.channel == channel }) { levels[device]![index].value = value }
    }
    func setMute(_ device: UInt32, channel: UInt32, muted: Bool) throws {
        if let index = mute[device]?.firstIndex(where: { $0.channel == channel }) { mute[device]![index] = AudioMute(channel: channel, muted: muted) }
    }
}

private final class TimelyClipFixture: TimelySoundClip {
    var volume: Float = 0.2
    var deviceUID: String?
    var duration: TimeInterval = 1
    var finished: (() -> Void)?
    var onPlay: (() -> Void)?
    var succeeds = true
    var stopped = false
    func play() -> Bool { onPlay?(); return succeeds }
    func stop() { stopped = true }
}

enum TimelyHelperTests {
    private static func schedule(_ durations: [Int] = [30, 20, 10]) -> TimelySchedule {
        TimelySchedule(steps: durations.enumerated().map { i, seconds in
            var step = TimelyStep(seconds: seconds); step.setTitle(["Vibe code", "Study for my test", "Break"][i % 3]); return step
        })
    }
    private static func settle(_ duration: TimeInterval = 0.06) {
        let end = Date().addingTimeInterval(duration)
        while Date() < end { _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.005)) }
    }
    private static func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
    static func run(logger: FileLogger, root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        assert(TimelyDuration.parse("00:00:01") == 1)
        assert(TimelyDuration.parse("1:02:03") == 3723)
        assert(TimelyDuration.parse("999:59:59") == TimelyDuration.maximum)
        for (text, seconds) in [
            ("1:40", 6000), ("01:40:30", 6030), ("1.5h", 5400),
            ("1h 30m", 5400), ("1h, 30m", 5400), ("1h,30m", 5400), ("1h30m", 5400),
            ("1.5m", 90), ("1m30s", 90), ("1m 30s", 90),
            ("  1H, 30M  ", 5400), ("1h 2m 3s", 3723), ("5m", 300),
            ("00:30", 1800), ("0:01", 60), ("1s", 1), ("0.1m", 6),
            ("0.0005h 0.2s", 2), ("999h59m59s", TimelyDuration.maximum),
            ("3599999s", TimelyDuration.maximum), ("60m", 3600)
        ] { assert(TimelyDuration.parse(text) == seconds, text) }
        for text in ["", "30", "00:00", "00:00:00", "-1:00:01", "1000:00:00", "0:60:0", "0:0:60", "1.5:00:00", "0:00:١", "99999999999999999999:00:00",
                     "0h", "-1h", "+1h", "1.5s", "0.001m", "1000h", "3599999.1s", "1h1h", "1m1h", "1s1m", "1h,,30m", ",1h", "1h,", "1h30", "1:30m", "1hour", "1e2h", "NaNh", "١h", "1..5h", ".5h", "1.h"] { assert(TimelyDuration.parse(text) == nil, text) }
        assert(TimelyDuration.text(3723) == "01:02:03")
        assert(TimelyIcons.all.count == 80 && Set(TimelyIcons.all.map(\.id)).count == 80)
        for (title, icon) in [("Vibe code", "code"), ("Study for my test", "textbook"), ("Walk the dog", "dog"), ("coffee break", "coffee"), ("WASH DISHES", "dishes"), ("Téa", "kettle"), ("Team", "meeting")] { assert(TimelyIcons.match(title) == icon, title) }
        assert(TimelyIcons.match("Steam the curtains") == nil, "Whole-word matching avoids tea in steam")
        assert(TimelyIcons.search("laundry").map(\.id).contains("laundry"))
        assert(TimelyIcons.search("qwerty-no-match").isEmpty)
        var step = TimelyStep(); step.setTitle("study"); assert(step.iconID == "textbook")
        step.manualIcon = true; step.iconID = "wrench"; step.setTitle("code"); assert(step.iconID == "wrench")
        step.manualIcon = false; step.setTitle("code"); assert(step.iconID == "code")
        try BedtimeNagTests.run(logger: logger, root: root)
        try playback(); try timedPauses(); try timeline(); try snoozing(root: root); try menuExpansion(root: root); try persistence(); try notificationSound(); try editor(logger: logger, root: root)
        try activityEditing(logger: logger, root: root)
        try iconSheet(root: root)
        print("Timely Helper passed: 80 distinct icons, title matching, durations, saved schedules, elapsed-time transitions, sleep/suspension/manual pause, menu expansion/collapse, projected completion, popup, and native editor.")
    }
    private static func timeline() throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults())
        var now = 100.0
        let model = TimelyHelperController(preferences: preferences, clock: { now }, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        defer { model.shutdown() }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        try model.play(schedule())
        assert(model.timeline(at: start)?.completion == start.addingTimeInterval(60))
        now += 12.5
        let first = model.timeline(at: start.addingTimeInterval(12.5))!
        assert(first.completion == start.addingTimeInterval(60), "Tick timing must not drift the estimated finish")
        assert(first.activities[1].startsAt == start.addingTimeInterval(30))
        model.togglePause()
        now += 600
        let paused = model.timeline(at: start.addingTimeInterval(612.5))!
        assert(paused.paused && paused.completion == start.addingTimeInterval(660), "Paused estimates assume resuming now")
        model.togglePause(); now += 17.5; model.tick()
        let next = model.timeline(at: start.addingTimeInterval(630))!
        assert(next.activities.map(\.phase) == [.past, .current, .upcoming])
        assert(next.activities[0].startsAt == nil && next.activities[0].endsAt == nil)
        assert(next.activities[2].startsAt == start.addingTimeInterval(650))
        model.skip()
        assert(model.timeline(at: start.addingTimeInterval(630))?.completion == start.addingTimeInterval(640))
        now += 10; model.tick()
        assert(model.timeline()?.activities.allSatisfy { $0.phase == .past } == true && model.timeline()?.completion == nil)
        model.stop(); assert(model.timeline() == nil)
    }
    private static func snoozing(root: URL) throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults()), sound = TimelySoundSpy()
        var now = 100.0
        let model = TimelyHelperController(preferences: preferences, clock: { now }, automaticTimers: false, observeWorkspace: false, soundPlayer: sound)
        defer { model.shutdown() }
        var sequence = schedule(); sequence.steps[0].notificationSound = true
        sequence = try model.save(sequence, name: "Snooze fixture")
        let stored = preferences.defaults.object(forKey: TimelyHelperController.savedKey) as! Data
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        func controls() -> (ActionButton, ActionPopup) {
            let content = model.popupForTesting.panel!.contentView!
            return (views(content).compactMap { $0 as? ActionButton }.first { $0.title == "Snooze" }!,
                    views(content).compactMap { $0 as? ActionPopup }.first!)
        }
        func delayLabel() -> NSTextField {
            views(model.popupForTesting.panel!.contentView!).compactMap { $0 as? NSTextField }
                .first { $0.identifier?.rawValue == "timelyHelper.transition.delay" }!
        }
        func snooze(_ minutes: Int? = nil) {
            let (button, picker) = controls()
            assert(picker.itemTitles == ["1m", "5m", "10m"] && picker.titleOfSelectedItem == "5m")
            if let minutes {
                picker.selectItem(withTitle: "\(minutes)m"); _ = picker.sendAction(picker.action, to: picker.target)
            }
            button.performClick(nil)
            assert(model.popupForTesting.panel == nil && model.run?.schedule == sequence)
            assert(model.saved == [sequence] && preferences.defaults.object(forKey: TimelyHelperController.savedKey) as? Data == stored)
        }
        try model.play(sequence); now += 30; model.tick()
        assert(delayLabel().isHidden, "A new transition has no snooze warning")
        now += 2
        snooze()
        assert(model.run?.index == 0 && model.remainingSeconds == 300 && sound.stops > 0)
        assert(model.timeline(at: date)?.completion == date.addingTimeInterval(328), "Snooze shifts completion by exactly five minutes, preserving elapsed progress")
        model.setSleeping(true); now += 600; model.setSleeping(false)
        assert(model.remainingSeconds == 300, "Sleep freezes snooze")
        now += 299; model.tick(); assert(model.popupForTesting.panel == nil && model.remainingSeconds == 1)
        now += 1; model.tick(); assert(model.run?.index == 1 && model.remainingSeconds == 18 && sound.names.count == 2)
        assert(delayLabel().stringValue == "Snoozed for 5m 0s" && delayLabel().textColor == .systemRed)
        assert(model.run?.totalSnoozedSeconds == 300 && model.run?.totalPausedSeconds == 600, "Sleep is paused time, not snoozed time")
        let oldButton = controls().0
        snooze(1); now += 60; model.tick()
        assert(model.run?.index == 1 && model.remainingSeconds == 18)
        assert(delayLabel().stringValue == "Snoozed for 6m 0s", "Repeated snoozes accumulate for the same activity")
        oldButton.performClick(nil)
        assert(model.run?.index == 1 && model.remainingSeconds == 18, "A replaced popup cannot snooze a later transition")
        snooze(10); assert(model.remainingSeconds == 600)
        now += 17
        model.skip()
        assert(model.run?.index == 1 && model.remainingSeconds == 18, "Skip ends the snooze and resumes preserved progress")
        assert(delayLabel().stringValue == "Snoozed for 6m 17s", "Only consumed snooze time is counted when switching early")
        model.popupForTesting.panel!.layoutIfNeeded()
        try snapshot(model.popupForTesting.panel!.contentView!, root.appendingPathComponent("snoozed-transition.png"))
        now += 18; model.tick(); assert(model.run?.index == 2)
        assert(delayLabel().isHidden, "The next activity starts a fresh snooze warning")
        now += 10; model.tick(); assert(model.completed && model.run == nil)
        let completion = views(model.popupForTesting.panel!.contentView!).compactMap { $0 as? NSTextField }
        assert(completion.contains { $0.stringValue.hasPrefix("Completed at ") })
        assert(delayLabel().stringValue == "Total delay: 16m 17s\nSnoozed: 6m 17s · Paused: 10m 0s")
        snooze(1)
        assert(!model.completed && model.run?.index == 2 && model.remainingSeconds == 60)
        assert(model.timeline(at: date)?.completion == date.addingTimeInterval(60))
        model.togglePause(); now += 90; model.tick(); assert(model.remainingSeconds == 60)
        model.togglePause(); now += 60; model.tick(); assert(model.completed)
        assert(delayLabel().stringValue == "Total delay: 18m 47s\nSnoozed: 7m 17s · Paused: 11m 30s", "Completion includes repeated final snoozes and manual pauses")
        model.popupForTesting.panel!.layoutIfNeeded()
        try snapshot(model.popupForTesting.panel!.contentView!, root.appendingPathComponent("delay-totals.png"))
        snooze(10); model.stop(); now += 1000; model.tick()
        assert(model.run == nil && model.popupForTesting.panel == nil && !model.completed)
        try model.play(sequence); now += 55; model.tick(); snooze(1)
        assert(model.timeline(at: date)?.activities.map(\.phase) == [.current, .past, .upcoming])
        now += 62; model.tick()
        assert(model.run?.index == 2 && model.remainingSeconds == 3, "Late snooze expiry coalesces without replaying skipped activities")
        assert(model.run?.totalSnoozedSeconds == 60, "Late ticks do not overcount snoozed time")
        try model.play(sequence); now += 30; model.tick()
        assert(model.run?.totalSnoozedSeconds == 0 && model.run?.totalPausedSeconds == 0, "A new run resets delay totals")
        let expiredButton = controls().0
        now += 30; expiredButton.performClick(nil)
        assert(model.completed && model.run == nil, "A click after the next boundary cannot snooze an expired transition")
    }
    private static func menuExpansion(root: URL) throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults())
        preferences.set(true, for: .showMenuBarIcon)
        var now = 100.0
        let model = TimelyHelperController(preferences: preferences, clock: { now }, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        let menuController = MenuBarController(preferences: preferences, openSettings: {}, timelyHelper: model)
        defer { menuController.shutdown(); model.shutdown() }
        let sequence = TimelySchedule(name: "Afternoon", steps: [
            TimelyStep(title: "Lunch", iconID: "eating", seconds: 1200),
            TimelyStep(title: "Study Welding", iconID: "textbook", seconds: 1800),
            TimelyStep(title: "Walk the dog", iconID: "dog", seconds: 900),
            TimelyStep(title: "Vibe code", iconID: "code", seconds: 2700),
            TimelyStep(title: "Make dinner", iconID: "pan", seconds: 1800)
        ])
        try model.play(sequence); now += 1864; model.tick()
        let menu = menuController.menuForTesting!
        let area = menu.items.compactMap(\.view).first { views($0).contains { $0.identifier?.rawValue == "timelyHelper.menu.schedule" } }!
        let toggle = views(area).compactMap { $0 as? NSButton }.first { $0.identifier?.rawValue == "timelyHelper.menu.schedule" }!
        let skip = views(area).compactMap { $0 as? NSButton }.first { $0.identifier?.rawValue == "timelyHelper.menu.skip" }!
        func button(_ id: String) -> NSButton {
            views(area).compactMap { $0 as? NSButton }.first { $0.identifier?.rawValue == "timelyHelper.menu.\(id)" }!
        }
        let pause = button("pause"), pause5 = button("pause5"), pause10 = button("pause10")
        area.layoutSubtreeIfNeeded()
        assert(area.frame.height == 98)
        assert([pause, pause5, pause10].map(\.title) == ["Pause", "Pause 5m", "Pause 10m"])
        assert([pause, pause5, pause10].allSatisfy { !$0.isHidden && $0.isEnabled && $0.frame.minY == pause.frame.minY })
        for control in [pause, pause5, pause10] {
            let point = area.convert(NSPoint(x: control.frame.midX, y: control.frame.midY), to: area.superview)
            assert(area.hitTest(point) === control)
        }
        pause.performClick(nil)
        assert(model.paused && pause.title == "Resume" && pause5.isHidden && pause10.isHidden)
        pause.performClick(nil)
        assert(!model.paused && pause.title == "Pause" && !pause5.isHidden && !pause10.isHidden)
        pause5.performClick(nil); now += 300; model.tick()
        assert(!model.paused && model.remainingSeconds == 1136 && pause.title == "Pause")
        pause10.performClick(nil)
        assert(model.paused && pause.title == "Resume")
        pause.performClick(nil)
        // Menu hover events must never expand the schedule or skip an activity.
        let hover = NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
        toggle.mouseDown(with: hover); skip.mouseDown(with: hover)
        assert(area.frame.height == 98 && model.run?.index == 1)
        toggle.performClick(nil); area.layoutSubtreeIfNeeded()
        assert(area.frame.height == 376 && model.run?.index == 1, "Disclosure expands inline without affecting playback")
        let fields = views(area).compactMap { $0 as? NSTextField }
        assert(fields.contains { $0.stringValue == "Lunch" && $0.textColor == .disabledControlTextColor })
        assert(fields.contains { $0.stringValue == "15 min" })
        let currentRow = views(area).first { $0.identifier?.rawValue == "timelyHelper.menu.current" }!
        assert(currentRow.accessibilityPerformPress() && area.frame.height == 98, "Clicking the current expanded activity contracts the schedule")

        // Exercise resizing during native menu tracking, then capture the actual dropdown.
        var stage = 0, captureError: Error?, expandedWindowHeight: CGFloat = 0, collapsedWindowHeight: CGFloat = 0
        let timer = Timer(timeInterval: 0.25, repeats: true) { _ in
            guard let window = area.window else { menu.cancelTracking(); return }
            if stage == 0 {
                collapsedWindowHeight = window.frame.height
                toggle.performClick(nil)
            } else if stage == 1 {
                window.layoutIfNeeded(); expandedWindowHeight = window.frame.height
                do { try snapshot(window.contentView!, root.appendingPathComponent("expanded-dropdown.png")) } catch { captureError = error }
                toggle.performClick(nil)
            } else { menu.cancelTracking() }
            stage += 1
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        menu.popUp(positioning: nil, at: NSPoint(x: 300, y: 700), in: nil)
        timer.invalidate()
        if let captureError { throw captureError }
        assert(stage >= 2 && expandedWindowHeight > collapsedWindowHeight + 200, "The visible native dropdown grows without closing")
        skip.performClick(nil)
        assert(model.run?.index == 2 && area.frame.height == 98, "Skip remains independent of disclosure")
        toggle.performClick(nil)
        try model.play(schedule(Array(repeating: 60, count: 30)))
        assert(area.frame.height == 422, "Long schedules scroll inside a bounded dropdown")
        model.stop(); assert(area.frame.height == 112, "An empty expanded schedule displays guidance")
        assert([pause, pause5, pause10].allSatisfy(\.isHidden))
    }
    private static func timedPauses() throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults())
        var now = 100.0
        let model = TimelyHelperController(preferences: preferences, clock: { now }, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        defer { model.shutdown() }
        try model.play(schedule([1800]))
        now += 12; model.pause(minutes: 5)
        assert(model.paused && model.remainingSeconds == 1788)
        now += 299; model.tick(); assert(model.paused && model.remainingSeconds == 1788)
        now += 3; model.tick()
        assert(!model.paused && model.remainingSeconds == 1786, "A late tick counts only time after the five-minute pause")
        model.pause(minutes: 10); now += 599; model.tick(); assert(model.paused)
        now += 1; model.tick(); assert(!model.paused && model.remainingSeconds == 1786)
        model.pause(minutes: 5); now += 30; model.togglePause()
        model.togglePause(); now += 600; model.tick()
        assert(model.paused && model.remainingSeconds == 1786, "Early Resume cancels the deadline; a later manual pause stays paused")
        model.togglePause(); model.pause(minutes: 5); model.setSleeping(true)
        now += 600; model.setSleeping(false); now += 1; model.tick()
        assert(!model.paused && model.remainingSeconds == 1785, "A late wake never counts sleeping time after the deadline")
        model.pause(minutes: 5); preferences.set(true, for: .suspended); settle()
        now += 600; model.tick(); assert(model.paused)
        preferences.set(false, for: .suspended); settle()
        assert(!model.paused && model.remainingSeconds == 1785, "An expired timed pause still respects Suspend All")
        model.pause(minutes: 10); model.stop(); now += 600; model.tick(); assert(model.run == nil)
        try model.play(schedule([1800])); model.togglePause(); now += 1000; model.tick()
        assert(model.paused && model.remainingSeconds == 1800, "A new run cannot inherit an old pause deadline")

        let automatic = TimelyHelperController(preferences: preferences, clock: { now }, observeWorkspace: false, showsPopups: false)
        defer { automatic.shutdown() }
        try automatic.play(schedule([1800])); automatic.pause(minutes: 5)
        assert(automatic.hasTimerForTesting, "Timed pauses keep a timer alive to resume automatically")
        now += 300; settle(0.35)
        assert(!automatic.paused)
        automatic.togglePause(); assert(!automatic.hasTimerForTesting)
    }
    private static func playback() throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults())
        var now = 100.0
        let model = TimelyHelperController(preferences: preferences, clock: { now }, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        defer { model.shutdown() }
        var transitions: [(TimelyStep, TimelyStep?)] = []; model.onTransition = { transitions.append(($0, $1)) }
        var sequence = schedule(); try model.play(sequence)
        sequence.steps[0].title = "Edited draft"
        assert(model.run?.current?.title == "Vibe code", "Playback owns a snapshot")
        assert(model.countdown == "30s")
        now += 12; model.tick(); assert(model.remainingSeconds == 18)
        model.setSleeping(true); now += 600; model.tick(); assert(model.remainingSeconds == 18 && model.paused)
        preferences.set(true, for: .suspended); settle(); model.setSleeping(false)
        assert(model.paused, "Suspend All still owns pause after wake")
        preferences.set(false, for: .suspended); settle(); assert(!model.paused)
        now += 18; model.tick(); assert(model.run?.index == 1 && model.remainingSeconds == 20 && transitions.count == 1)
        assert(transitions[0].0.title == "Vibe code" && transitions[0].1?.iconID == "textbook")
        model.togglePause(); model.setSleeping(true); now += 50; model.setSleeping(false)
        assert(model.paused, "A manual pause survives sleep/wake")
        model.togglePause(); now += 7; model.tick(); assert(model.remainingSeconds == 13)
        model.setSessionActive(false); now += 100; model.setSessionActive(true); assert(model.remainingSeconds == 13)
        model.skip(); assert(model.run?.index == 2 && model.remainingSeconds == 10)
        now += 10; model.tick(); assert(model.run == nil && model.completed && model.countdown.isEmpty)
        try model.play(schedule()); let count = transitions.count
        now += 55; model.tick(); assert(model.run?.index == 2 && model.remainingSeconds == 5 && transitions.count == count + 1, "Late ticks coalesce directly to the relevant task")
        now += 100; model.tick(); assert(model.run == nil && model.completed)
        try model.play(schedule()); model.stop(); now += 999; model.tick(); assert(model.run == nil && !model.completed)
        try model.play(schedule([1800])); assert(model.countdown == "30m")
        preferences.set(true, for: .showMenuBarIcon)
        let menu = MenuBarController(preferences: preferences, openSettings: {}, timelyHelper: model)
        assert(menu.buttonForTesting?.title == "30m")
        now += 1741; model.tick(); assert(menu.buttonForTesting?.title == "59s")
        model.togglePause(); assert(menu.buttonForTesting?.title == "Ⅱ 59s")
        preferences.set(false, for: .showMenuBarIcon); settle(); assert(menu.buttonForTesting == nil)
        preferences.set(true, for: .showMenuBarIcon); settle(); assert(menu.buttonForTesting?.title == "Ⅱ 59s")
        model.stop(); assert(menu.buttonForTesting?.title == "")
        menu.shutdown(); model.shutdown()
        do { try model.play(schedule()); assertionFailure("Stopped controller played") } catch {}
    }
    private static func persistence() throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults())
        let model = TimelyHelperController(preferences: preferences, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        defer { model.shutdown() }
        do { _ = try model.save(schedule(), name: "  "); assertionFailure("An unnamed schedule was saved") } catch {}
        var saved = try model.save(schedule(), name: "  Afternoon  "); assert(saved.name == "Afternoon")
        saved.steps[0].manualIcon = true; saved.steps[0].iconID = "pan"
        saved.steps[0].notificationSound = true
        saved = try model.save(saved, name: "Study and code"); assert(model.saved.count == 1)
        let loaded = TimelyHelperController(preferences: preferences, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        assert(loaded.saved == [saved] && loaded.run == nil, "Only named templates persist, never active timers")
        var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved.steps[0])) as! [String: Any]
        legacy.removeValue(forKey: "notificationSound")
        let legacyStep = try JSONDecoder().decode(TimelyStep.self, from: JSONSerialization.data(withJSONObject: legacy))
        assert(!legacyStep.notificationSound && legacyStep.title == saved.steps[0].title, "Existing schedules remain readable and silent")
        loaded.shutdown()
        try model.play(saved); try model.deleteSaved(saved.id); assert(model.run != nil && model.saved.isEmpty)
        preferences.defaults.set(Data("corrupt".utf8), forKey: TimelyHelperController.savedKey)
        let broken = TimelyHelperController(preferences: preferences, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        assert(broken.loadError != nil)
        do { _ = try broken.save(schedule(), name: "New"); assertionFailure("Corrupted data overwritten") } catch {}
        assert(preferences.defaults.object(forKey: TimelyHelperController.savedKey) as? Data == Data("corrupt".utf8))
        broken.resetSaved(); _ = try broken.save(schedule(), name: "Recovered"); assert(broken.saved.count == 1); broken.shutdown()
    }
    private static func notificationSound() throws {
        let hardware = TimelyAudioFixture()
        let originalGains = hardware.levels[1]!, originalMute = hardware.mute[1]!
        var clips: [TimelyClipFixture] = [], errors: [String] = []
        let player = TimelyNotificationSound(hardware: hardware) { _ in
            let clip = TimelyClipFixture(); clips.append(clip); return clip
        }
        player.onError = { if let error = $0 { errors.append(error) } }
        player.play(named: "Glass")
        assert(clips.last!.volume == 1 && clips.last!.deviceUID == "speakers")
        assert(hardware.levels[1]!.allSatisfy { $0.value == 1 } && hardware.mute[1]!.allSatisfy { !$0.muted }, "Maximum hardware and clip volume, even from mute")
        clips.last!.finished?(); assert(hardware.levels[1] == originalGains && hardware.mute[1] == originalMute)
        player.play(named: "Glass", volume: 0.35)
        assert(hardware.levels[1]!.allSatisfy { abs($0.value - 0.35) < 0.001 } && clips.last!.volume == 1)
        hardware.levels[1]![0].value = 0.15; player.stop()
        assert(hardware.levels[1]![0].value == 0.15 && hardware.levels[1]![1].value == originalGains[1].value, "Selected-volume playback restores unchanged channels and preserves manual changes")
        hardware.levels[1] = originalGains
        let clipCount = clips.count
        player.play(named: "Glass", volume: 0)
        assert(clips.count == clipCount && hardware.levels[1] == originalGains && hardware.mute[1] == originalMute, "Zero volume stays silent without changing output")
        player.play(named: "Ping"); let first = clips.last!; player.play(named: "Glass")
        assert(first.stopped, "Overlapping sounds replace cleanly")
        hardware.current = AudioEndpoint(id: 2, uid: "headphones")
        player.stop(); assert(hardware.levels[1] == originalGains && hardware.levels[2]![0].value == 0.6, "Restore the original device after an output switch")
        hardware.current = AudioEndpoint(id: 1, uid: "speakers")
        player.play(named: "Glass"); hardware.levels[1]![0].value = 0.15; player.stop()
        assert(hardware.levels[1]![0].value == 0.15 && hardware.levels[1]![1].value == 0.2, "Preserve manual volume changes during an alert")
        hardware.levels[1] = originalGains; hardware.failedChannel = 2
        player.play(named: "Glass"); player.stop(); assert(hardware.levels[1] == originalGains && !errors.isEmpty, "Partial writes roll back")
        hardware.failedChannel = nil; player.play(named: "Glass"); hardware.failedChannel = 2; player.stop()
        hardware.failedChannel = nil; player.stop(); assert(hardware.levels[1] == originalGains, "A failed restoration can be retried")
        hardware.levels[1] = []; player.play(named: "Glass", volume: 0.35); assert(clips.last!.volume == 0.35 && !errors.isEmpty); player.stop()
        hardware.levels[1] = originalGains
        let failure = TimelyClipFixture(); failure.succeeds = false
        let failingPlayer = TimelyNotificationSound(hardware: hardware, makeClip: { _ in failure })
        failingPlayer.play(named: "Glass"); assert(hardware.levels[1] == originalGains && hardware.mute[1] == originalMute, "Playback failure restores output")
        let preferences = PreferenceStore(defaults: MemoryDefaults()), spy = TimelySoundSpy()
        var now = 100.0
        let model = TimelyHelperController(preferences: preferences, clock: { now }, automaticTimers: false, observeWorkspace: false, showsPopups: false, soundPlayer: spy)
        defer { model.shutdown() }
        var row = schedule([1, 1, 1]); row.steps[0].notificationSound = true; row.steps[2].notificationSound = true
        assert(model.notificationSoundVolume == 100)
        model.setNotificationSoundVolume(35)
        model.setNotificationSound("Ping"); try model.play(row); assert(spy.names.isEmpty, "Play does not ring a completion alarm")
        now += 1; model.tick(); assert(spy.names == ["Ping"] && spy.volumes == [0.35])
        model.setNotificationSound("Glass"); now += 1; model.tick(); assert(spy.names == ["Ping"], "Unchecked activities stay silent")
        now += 1; model.tick(); assert(model.completed && spy.names == ["Ping", "Glass"], "The last activity uses the current global sound")
        let reloaded = TimelyHelperController(preferences: preferences, automaticTimers: false, observeWorkspace: false, showsPopups: false, soundPlayer: TimelySoundSpy())
        assert(reloaded.notificationSoundName == "Glass" && reloaded.notificationSoundVolume == 35); reloaded.shutdown()
        let count = spy.stops; preferences.set(true, for: .suspended); assert(spy.stops > count)
        let sounds = spy.names.count; model.previewNotificationSound(); assert(spy.names.count == sounds, "Suspension blocks sound previews")
        preferences.set(false, for: .suspended); model.previewNotificationSound(); assert(spy.names.count == sounds + 1)
        assert(spy.volumes.last == 0.35, "Preview uses the same selected system volume as transitions")
        model.setNotificationSoundVolume(-1); assert(model.notificationSoundVolume == 0)
        model.setNotificationSoundVolume(101); assert(model.notificationSoundVolume == 100)
    }
    private static func editor(logger: FileLogger, root: URL) throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults()), permissions = PermissionCoordinator()
        let runtime = RuntimeCoordinator(preferences: preferences, permissions: permissions, logger: logger)
        var now = 100.0
        let soundSpy = TimelySoundSpy()
        let model = TimelyHelperController(preferences: preferences, clock: { now }, automaticTimers: false, observeWorkspace: false, soundPlayer: soundSpy)
        let context = SettingsContext(preferences: preferences, permissions: permissions, runtime: runtime, logger: logger, login: LoginService(preferences: preferences), timelyHelper: model)
        let page = TimelyHelperPageController(.timelyHelper, context: context)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 700), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentViewController = page
        window.setContentSize(NSSize(width: 545, height: 700)); window.makeKeyAndOrderFront(nil); settle(); window.layoutIfNeeded()
        defer { model.shutdown(); window.close(); context.requests.shutdown(); context.scripts.shutdown {}; runtime.shutdown { _ in } }
        func edit(_ suffix: String, _ value: String, row: Int = 0) {
            let id = page.draft.steps[row].id
            let field = page.controls["timelyHelper.row.\(id).\(suffix)"] as! NSTextField
            field.stringValue = value; field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        }
        func button(_ id: String) -> NSButton { page.controls[id] as! NSButton }
        let volume = page.controls["timelyHelper.notificationVolume"] as! NSSlider
        let completionTime = views(page.view).compactMap { $0 as? NSTextField }.first { $0.identifier?.rawValue == "timelyHelper.completion" }!
        assert(completionTime.isHidden, "An incomplete draft has no completion estimate")
        volume.doubleValue = 35; _ = volume.sendAction(volume.action, to: volume.target)
        assert(model.notificationSoundVolume == 35)
        for id in ["new", "save", "delete", "reset"] {
            let control = button("timelyHelper.\(id)")
            assert(control.title.isEmpty && control.image != nil && control.toolTip != nil)
            assert(control.superview === page.controls["timelyHelper.saved"]?.superview)
        }
        edit("title", "Vibe code"); edit("duration", "00:00:02")
        let table = page.controls["timelyHelper.editor"] as! NSTableView
        assert(table.rowHeight == 26 && table.intercellSpacing == .zero && table.gridStyleMask.contains(.solidVerticalGridLineMask) && table.gridStyleMask.contains(.solidHorizontalGridLineMask))
        assert(table.tableColumns.map(\.title) == ["Icon", "Activity", "Duration", "Notification Sound", ""])
        let durationHelp = views(page.view).compactMap { $0 as? NSTextField }.first { $0.identifier?.rawValue == "timelyHelper.durationHelp" }!
        let editor = durationHelp.superview as! NSStackView
        let helpIndex = editor.arrangedSubviews.firstIndex(of: durationHelp)!
        assert(editor.arrangedSubviews[helpIndex + 1] === table.enclosingScrollView, "Format guidance sits directly above the table")
        assert(durationHelp.frame.height >= durationHelp.font!.pointSize * 2, "Guidance wraps at the narrow editor width")
        let duration = page.controls["timelyHelper.row.\(page.draft.steps[0].id).duration"] as! NSTextField
        edit("duration", "1h,30m")
        assert(page.draft.steps[0].seconds == 5400 && duration.stringValue == "1h,30m", "Typing updates the model without replacing the entered text")
        assert(completionTime.stringValue.contains("if started now"))
        assert(views(page.view).compactMap { $0 as? NSTextField }.contains { $0.stringValue == "1 activities · Total: 1 hr 30 min" })
        duration.delegate?.controlTextDidEndEditing?(Notification(name: NSControl.textDidEndEditingNotification, object: duration))
        assert(duration.stringValue == "01:30:00")
        edit("duration", "1h,")
        duration.delegate?.controlTextDidEndEditing?(Notification(name: NSControl.textDidEndEditingNotification, object: duration))
        assert(duration.stringValue == "1h," && duration.textColor == .systemRed && page.draft.steps[0].seconds == 0)
        button("timelyHelper.play").performClick(nil); assert(model.run == nil)
        button("timelyHelper.save").performClick(nil); assert(window.attachedSheet == nil && model.saved.isEmpty)
        edit("duration", "00:00:02")
        button("timelyHelper.row.\(page.draft.steps[0].id).sound").performClick(nil)
        assert(page.draft.steps[0].notificationSound)
        assert(page.draft.steps[0].iconID == "code")
        button("timelyHelper.add").performClick(nil); edit("title", "Study for my test", row: 1)
        edit("duration", "00:00:00", row: 1); button("timelyHelper.play").performClick(nil); assert(model.run == nil)
        edit("duration", "0.5h", row: 1); button("timelyHelper.play").performClick(nil); assert(model.run?.current?.title == "Vibe code" && model.saved.isEmpty)
        assert(completionTime.stringValue.hasPrefix("Completes at ") && !completionTime.stringValue.contains("if started now"))
        model.togglePause(); page.refreshValues()
        assert(completionTime.stringValue.hasSuffix("if resumed now"))
        model.togglePause(); page.refreshValues()
        edit("title", "Changed editor"); assert(model.run?.current?.title == "Vibe code")
        edit("title", "Vibe code")
        editor.scrollToVisible(editor.bounds); settle()
        window.layoutIfNeeded(); try snapshot(page.view, root.appendingPathComponent("editor.png"))
        let icon = button("timelyHelper.row.\(page.draft.steps[0].id).icon")
        icon.performClick(nil); settle(0.35)
        let pickerWindow = NSApp.windows.first { views($0.contentView ?? NSView()).contains { ($0 as? NSSearchField)?.placeholderString?.hasPrefix("Search icons:") == true } }!
        assert(pickerWindow.frame.width >= 418, "The fully opened icon picker must fit its contents")
        try snapshot(pickerWindow.contentView!, root.appendingPathComponent("icon-library.png"))
        let search = views(pickerWindow.contentView!).compactMap { $0 as? NSSearchField }.first!
        assert(search.frame.width > 350, "The picker keeps a useful fixed width")
        search.stringValue = "wrench"; search.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: search)); settle()
        let wrench = views(pickerWindow.contentView!).compactMap { $0 as? NSButton }.first { $0.toolTip?.hasPrefix("Wrench,") == true }!
        try snapshot(pickerWindow.contentView!, root.appendingPathComponent("icon-picker.png"))
        wrench.performClick(nil); settle(); edit("title", "Study"); assert(page.draft.steps[0].manualIcon && page.draft.steps[0].iconID == "wrench")
        now += 2; model.tick(); assert(model.run?.current?.title == "Study for my test")
        assert(soundSpy.names == ["Glass"], "Checked table rows ring using the shared sound")
        let popup = model.popupForTesting.panel!
        popup.layoutIfNeeded(); assert(popup.styleMask.contains(.nonactivatingPanel) && !popup.isKeyWindow)
        let texts = views(popup.contentView!).compactMap { $0 as? NSTextField }.map(\.stringValue)
        assert(texts.contains("Vibe code") && texts.contains("Study for my test") && texts.contains("30 min"))
        assert(texts.contains { $0.hasPrefix("Completes at ") })
        let arrow = views(popup.contentView!).compactMap { $0 as? NSImageView }.first { $0.image === TimelyIconArt.nextArrow }!
        assert(arrow.frame.height > arrow.frame.width && arrow.frame.width >= 48)
        assert(texts.contains { TimelyEncouragement.sayings(for: model.run?.current).contains($0) })
        for field in views(popup.contentView!).compactMap({ $0 as? NSTextField }).filter({ ["Vibe code", "Study for my test"].contains($0.stringValue) }) {
            let naturalWidth = (field.stringValue as NSString).size(withAttributes: [.font: field.font!]).width
            assert(field.frame.width >= min(100, naturalWidth.rounded(.down)) && field.frame.height >= 15, "Activity titles must have visible layout, not just text values")
        }
        let screen = NSScreen.screens.first { $0.visibleFrame.contains(popup.frame) }!
        assert(abs(screen.visibleFrame.maxX - popup.frame.maxX - 18) < 1 && abs(screen.visibleFrame.maxY - popup.frame.maxY - 18) < 1)
        try snapshot(popup.contentView!, root.appendingPathComponent("transition.png"))
        let draftBeforeSnooze = page.draft
        views(popup.contentView!).compactMap { $0 as? NSButton }.first { $0.title == "Snooze" }!.performClick(nil)
        page.refreshValues()
        assert(page.draft == draftBeforeSnooze && model.saved.isEmpty, "Snooze never edits the Settings schedule")
        assert((page.controls["timelyHelper.row.\(page.draft.steps[0].id).duration"] as! NSTextField).stringValue == "00:00:02")
        now += 300; model.tick()
        assert(model.run?.current?.title == "Study for my test")
        views(model.popupForTesting.panel!.contentView!).compactMap { $0 as? NSButton }.first { $0.title == "Next Activity" }!.performClick(nil)
        assert(model.popupForTesting.panel == nil && model.run != nil, "Dismissal does not change playback")
        window.orderOut(nil); now += 1800; model.tick(); assert(model.completed, "Closing Settings does not stop the schedule")
        let completion = model.popupForTesting.panel!; completion.layoutIfNeeded()
        try snapshot(completion.contentView!, root.appendingPathComponent("complete.png"))
    }
    private static func activityEditing(logger: FileLogger, root: URL) throws {
        let preferences = PreferenceStore(defaults: MemoryDefaults()), permissions = PermissionCoordinator()
        let runtime = RuntimeCoordinator(preferences: preferences, permissions: permissions, logger: logger)
        let model = TimelyHelperController(preferences: preferences, automaticTimers: false, observeWorkspace: false, showsPopups: false)
        let context = SettingsContext(preferences: preferences, permissions: permissions, runtime: runtime, logger: logger, login: LoginService(preferences: preferences), timelyHelper: model)
        let page = TimelyHelperPageController(.timelyHelper, context: context)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 900), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentViewController = page
        window.setContentSize(NSSize(width: 700, height: 900)); window.makeKeyAndOrderFront(nil); settle(); window.layoutIfNeeded()
        defer { model.shutdown(); window.close(); context.requests.shutdown(); context.scripts.shutdown {}; runtime.shutdown { _ in } }
        func button(_ id: String) -> NSButton { page.controls[id] as! NSButton }
        button("timelyHelper.add").performClick(nil); button("timelyHelper.add").performClick(nil)
        for (row, title) in ["Code", "Stretch", "Study"].enumerated() {
            let field = page.controls["timelyHelper.row.\(page.draft.steps[row].id).title"] as! NSTextField
            field.stringValue = title; field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        }
        button("timelyHelper.row.\(page.draft.steps[0].id).sound").performClick(nil)
        let original = page.draft.steps
        try model.play(page.draft)
        let table = page.controls["timelyHelper.editor"] as! TimelyActivityTable
        let document = page.scroll.documentView!
        // Position the complete nested sheet inside the outer viewport, regardless of cards above it.
        let sheet = table.enclosingScrollView!
        let sheetRect = sheet.convert(sheet.bounds, to: document)
        let clip = page.scroll.contentView
        let top = min(max(0, document.bounds.height - clip.bounds.height), max(0, sheetRect.minY - 160))
        clip.scroll(to: NSPoint(x: 0, y: top)); page.scroll.reflectScrolledClipView(clip)
        sheet.contentView.scroll(to: .zero); sheet.reflectScrolledClipView(sheet.contentView)
        settle(); window.layoutIfNeeded()
        func point(_ row: Int) -> NSPoint { NSPoint(x: table.rect(ofColumn: 1).midX, y: table.rect(ofRow: row).midY) }
        func mouse(_ type: NSEvent.EventType, _ location: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: table.convert(location, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func menu(_ row: Int) -> NSMenu { table.menu(for: mouse(.rightMouseDown, point(row)))! }
        func invoke(_ item: NSMenuItem) { assert(NSApp.sendAction(item.action!, to: item.target, from: item)) }
        assert(!page.controls.keys.contains { $0.hasSuffix(".up") || $0.hasSuffix(".down") })
        assert(table.tableColumns.last!.width == 24)
        assert(table.visibleRect.contains(point(2)), "The fixture must expose all three activity rows: \(table.visibleRect)")
        assert(table.beginReordering(row: 0, at: point(0)))
        table.updateReordering(at: point(2)); settle(0.2)
        assert(page.draft.steps == original, "Hovering must not edit the draft")
        try snapshot(table.enclosingScrollView!, root.appendingPathComponent("activity-drag.png"))
        assert(table.movingRow == 2, "Drop destination: \(String(describing: table.movingRow)); visible \(table.visibleRect), pointer \(point(2))")
        assert(table.rowView(atRow: 2, makeIfNecessary: true)!.alphaValue == 0, "The preview slot must be empty; alpha \(table.rowView(atRow: 2, makeIfNecessary: true)!.alphaValue)")
        let line = views(table).first { $0.identifier?.rawValue == "timelyHelper.dropLine" }!
        assert(!line.isHidden && line.frame.minY == table.rect(ofRow: 2).minY && line.frame.height == 2)
        assert(table.menu(for: mouse(.rightMouseDown, point(2))) == nil, "Right-click during dragging cancels without opening a menu")
        assert(page.draft.steps == original && table.movingRow == nil && !line.isDescendant(of: table))
        assert(table.selectedRow == 0)
        assert(table.beginReordering(row: 0, at: point(0)))
        table.updateReordering(at: point(2)); table.endReordering(commit: true); settle(0.2)
        assert(page.draft.steps.map(\.id) == [original[1].id, original[2].id, original[0].id] && table.selectedRow == 2)
        assert(table.beginReordering(row: 2, at: point(2)))
        table.updateReordering(at: point(0)); table.endReordering(commit: true); settle(0.2)
        assert(page.draft.steps == original && table.selectedRow == 0)
        assert(table.beginReordering(row: 1, at: point(1)))
        table.updateReordering(at: point(2)); table.updateReordering(at: point(1)); table.endReordering(commit: true)
        assert(page.draft.steps == original, "Returning to the starting slot is a no-op")

        // Exercise the actual pointer tracking loop, including secondary-click
        // cancellation before the primary button is released.
        NSApp.postEvent(mouse(.rightMouseDown, point(2)), atStart: true)
        NSApp.postEvent(mouse(.leftMouseDragged, point(2)), atStart: true)
        table.mouseDown(with: mouse(.leftMouseDown, point(0)))
        assert(page.draft.steps == original && table.movingRow == nil)
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
        NSApp.postEvent(escape, atStart: true)
        NSApp.postEvent(mouse(.leftMouseDragged, point(2)), atStart: true)
        table.mouseDown(with: mouse(.leftMouseDown, point(0)))
        assert(page.draft.steps == original && table.movingRow == nil)
        NSApp.postEvent(mouse(.leftMouseUp, NSPoint(x: -20, y: 0)), atStart: true)
        NSApp.postEvent(mouse(.leftMouseDragged, point(2)), atStart: true)
        table.mouseDown(with: mouse(.leftMouseDown, point(0)))
        assert(page.draft.steps == original && table.movingRow == nil, "Dropping outside cancels")
        NSApp.postEvent(mouse(.leftMouseUp, point(0)), atStart: true)
        table.mouseDown(with: mouse(.leftMouseDown, point(0)))
        let title = page.controls["timelyHelper.row.\(original[0].id).title"] as! NSTextField
        assert(title.currentEditor() != nil, "An ordinary click still edits the text; responder \(String(describing: window.firstResponder)), key \(window.isKeyWindow), title \(title.frame), table \(table.visibleRect), event \(String(describing: NSApp.currentEvent?.type))")
        window.makeFirstResponder(table)

        table.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        let actions = menu(0)
        assert(actions.items.map(\.title) == ["Duplicate", "Delete"] && table.selectedRow == 0)
        invoke(actions.items[0])
        var expected = original[0]; expected.id = page.draft.steps[1].id
        assert(page.draft.steps[1] == expected && expected.id != original[0].id && table.selectedRow == 1)
        assert(Set(page.draft.steps.map(\.id)).count == 4 && model.run?.schedule.steps == original && model.saved.isEmpty)
        invoke(menu(1).items[1]); assert(page.draft.steps == original)
        for _ in 0..<14 { button("timelyHelper.add").performClick(nil) }
        document.scrollToVisible(table.enclosingScrollView!.convert(table.enclosingScrollView!.bounds, to: document))
        table.scrollRowToVisible(0); settle(); window.layoutIfNeeded()
        let longDraft = page.draft.steps
        let edge = NSPoint(x: point(0).x, y: table.visibleRect.maxY - 4)
        NSApp.postEvent(mouse(.rightMouseDown, edge), atStart: true)
        for _ in 0..<24 { NSApp.postEvent(mouse(.leftMouseDragged, edge), atStart: true) }
        table.mouseDown(with: mouse(.leftMouseDown, point(0)))
        assert(table.enclosingScrollView!.contentView.bounds.minY > 0, "Dragging near the lower edge scrolls long schedules")
        assert(page.draft.steps == longDraft && table.movingRow == nil, "Cancellation restores order after scrolling")
        table.scrollRowToVisible(0)
        while !page.draft.steps.isEmpty { invoke(menu(0).items[1]) }
        assert(table.numberOfRows == 0 && table.menu(for: mouse(.rightMouseDown, .zero)) == nil)
        assert(model.run?.schedule.steps == original, "Editor operations leave active playback intact")
        // Send keyboard events through the window and field editor rather than
        // calling navigation closures, to cover AppKit's actual Tab routing.
        button("timelyHelper.add").performClick(nil); button("timelyHelper.add").performClick(nil)
        func control(_ row: Int, _ column: String) -> NSView {
            page.controls["timelyHelper.row.\(page.draft.steps[row].id).\(column)"]!
        }
        func key(_ characters: String, code: UInt16, shift: Bool = false, repeatKey: Bool = false) {
            let text = shift && code == 48 ? "\u{19}" : characters
            window.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: repeatKey, keyCode: code)!)
        }
        let keyboardTitle = control(0, "title") as! NSTextField
        keyboardTitle.selectText(nil)
        (keyboardTitle.currentEditor() as! NSTextView).insertText("Keyboard activity", replacementRange: NSRange(location: NSNotFound, length: 0))
        key("\t", code: 48)
        let duration = control(0, "duration") as! NSTextField
        assert(duration.currentEditor() != nil && page.draft.steps[0].title == "Keyboard activity", "Tab from Activity edits Duration and preserves the title")
        (duration.currentEditor() as! NSTextView).insertText("1m30s", replacementRange: NSRange(location: NSNotFound, length: 0))
        key("\t", code: 48)
        let sound = control(0, "sound") as! TimelyActivityButton
        assert(window.firstResponder === sound && sound.showsKeyboardFocus)
        assert(page.draft.steps[0].seconds == 90 && duration.stringValue == "00:01:30", "Tab commits and normalizes duration")
        key(" ", code: 49)
        assert(sound.state == .on && page.draft.steps[0].notificationSound && window.firstResponder === sound)
        key(" ", code: 49, repeatKey: true)
        assert(sound.state == .on, "Holding Space must not repeatedly toggle")
        key(" ", code: 49)
        assert(sound.state == .off && !page.draft.steps[0].notificationSound && window.firstResponder === sound)
        try snapshot(table.enclosingScrollView!, root.appendingPathComponent("activity-sound-focus.png"))
        key("\t", code: 48)
        let nextIcon = control(1, "icon") as! TimelyActivityButton
        assert(window.firstResponder === nextIcon && nextIcon.showsKeyboardFocus && !sound.showsKeyboardFocus && page.draft.steps.count == 2, "Tab skips Remove and focuses the existing next row icon")
        try snapshot(table.enclosingScrollView!, root.appendingPathComponent("activity-icon-focus.png"))
        key("\t", code: 48, shift: true)
        assert(window.firstResponder === sound && sound.showsKeyboardFocus && !nextIcon.showsKeyboardFocus)
        key("\t", code: 48, shift: true)
        assert(duration.currentEditor() != nil && !sound.showsKeyboardFocus)
        key("\t", code: 48, shift: true)
        assert(keyboardTitle.currentEditor() != nil, "Shift-Tab from Duration must edit Activity; responder: \(String(describing: window.firstResponder))")
        key("\t", code: 48, shift: true)
        let firstIcon = control(0, "icon") as! TimelyActivityButton
        assert(window.firstResponder === firstIcon && firstIcon.showsKeyboardFocus)
        key("\t", code: 48); assert(keyboardTitle.currentEditor() != nil)
        for _ in 0..<7 { key("\t", code: 48) }
        let newIcon = control(2, "icon") as! TimelyActivityButton
        assert(page.draft.steps.count == 3 && window.firstResponder === newIcon && newIcon.showsKeyboardFocus, "Tab past the final sound checkbox creates exactly one activity and focuses its icon")
        key("\t", code: 48)
        assert((control(2, "title") as! NSTextField).currentEditor() != nil && !newIcon.showsKeyboardFocus)
        let lastSound = control(2, "sound") as! TimelyActivityButton
        key("\t", code: 48); key("\t", code: 48)
        assert(lastSound.showsKeyboardFocus)
        let clickPoint = lastSound.convert(NSPoint(x: lastSound.bounds.midX, y: lastSound.bounds.midY), to: nil)
        func clickEvent(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: clickPoint, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        NSApp.postEvent(clickEvent(.leftMouseUp), atStart: true)
        lastSound.mouseDown(with: clickEvent(.leftMouseDown))
        assert(!lastSound.showsKeyboardFocus && lastSound.state == .on && page.draft.steps[2].notificationSound, "Mouse clicks toggle without a blue keyboard outline")
        assert(model.run?.schedule.steps == original, "Keyboard row creation leaves playback intact")
        print("Activity editor passed: animated drag preview, commit, right-click/Escape/outside cancellation, text editing, duplicate identity, context targeting, and deletion.")
    }
    fileprivate static func snapshot(_ view: NSView, _ url: URL) throws {
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("No view bitmap for \(url.lastPathComponent): \(view.bounds)") }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
    private static func iconSheet(root: URL) throws {
        let canvas = NSImage(size: NSSize(width: 800, height: 800), flipped: false) { _ in
            NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 800, height: 800).fill()
            for (index, icon) in TimelyIcons.all.enumerated() {
                let x = CGFloat(index % 8) * 100, y = CGFloat(9 - index / 8) * 80
                TimelyIconArt.image(icon.id).draw(in: NSRect(x: x + 18, y: y + 15, width: 64, height: 64))
                (icon.title as NSString).draw(in: NSRect(x: x + 2, y: y, width: 96, height: 15), withAttributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor.black])
            }
            return true
        }
        var signatures = Set<Data>()
        for icon in TimelyIcons.all {
            let image = TimelyIconArt.image(icon.id); assert(image.size == NSSize(width: 64, height: 64))
            let data = image.tiffRepresentation!; assert(signatures.insert(data).inserted, "Duplicate artwork: \(icon.id)")
        }
        try NSBitmapImageRep(data: canvas.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("icons.png"))
    }
}

private enum BedtimeNagTests {
    static func run(logger: FileLogger, root: URL) throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Edmonton")!
        func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
        }
        var time = date(2026, 12, 2, 22)
        let defaults = MemoryDefaults(), preferences = PreferenceStore(defaults: MemoryDefaults())
        let persisted = PreferenceStore(defaults: defaults)
        let audio = TimelySoundSpy()
        let bed = BedtimeNagController(preferences: persisted, now: { time }, calendar: { calendar }, automaticTimers: false, showsPopups: false, soundPlayer: audio)
        defer { bed.shutdown() }
        var delivered = 0; bed.onReminder = { _, _ in delivered += 1 }
        assert(!bed.enabled && bed.settings == BedtimeNagSettings())
        bed.setEnabled(true)
        assert(delivered == 1 && bed.session?.cutoff == date(2026, 12, 3, 5))
        assert(bed.session?.nextReminder == date(2026, 12, 2, 22, 30))
        let stale = bed.reminderForTesting!
        time = date(2026, 12, 2, 22, 29); bed.tick(); assert(delivered == 1)
        time = date(2026, 12, 2, 22, 30); bed.tick(); assert(delivered == 2)
        bed.snooze(minutes: 60, reminder: stale)
        assert(bed.session?.nextReminder == date(2026, 12, 2, 23), "A replaced reminder cannot snooze a new card")
        for minutes in [1, 5, 10, 30, 60] {
            let id = bed.reminderForTesting!
            bed.snooze(minutes: minutes, reminder: id)
            let due = time.addingTimeInterval(Double(minutes * 60))
            assert(bed.session?.nextReminder == due && bed.reminderForTesting == nil)
            time = due.addingTimeInterval(-1); bed.tick(); let count = delivered
            time = due; bed.tick(); assert(delivered == count + 1)
        }
        bed.dismiss(); let ordinaryDue = bed.session!.nextReminder
        assert(bed.enabled)
        time = ordinaryDue; bed.tick(); assert(bed.reminderForTesting != nil)
        bed.snooze(minutes: 60, reminder: bed.reminderForTesting!)
        let snoozedDue = bed.session!.nextReminder
        bed.setInterval(1); assert(bed.session?.nextReminder == snoozedDue)
        let restored = BedtimeNagController(preferences: persisted, now: { time }, calendar: { calendar }, automaticTimers: false, showsPopups: false, soundPlayer: TimelySoundSpy())
        assert(restored.session == bed.session && restored.settings.intervalMinutes == 1)
        restored.shutdown()
        time = bed.session!.cutoff.addingTimeInterval(-60)
        bed.tick(); bed.snooze(minutes: 60, reminder: bed.reminderForTesting!)
        assert(bed.session?.nextReminder == bed.session?.cutoff)
        time = bed.session!.cutoff; bed.tick(); assert(!bed.enabled && bed.reminderForTesting == nil)
        let expired = BedtimeNagController(preferences: persisted, now: { time }, automaticTimers: false, showsPopups: false, soundPlayer: TimelySoundSpy())
        assert(!expired.enabled); expired.shutdown()
        time = date(2026, 12, 3, 2); bed.setEnabled(true)
        assert(bed.session?.cutoff == date(2026, 12, 3, 5))
        time = date(2026, 12, 3, 3, 30)
        bed.setCutoff(3 * 60); assert(!bed.enabled, "An edited cutoff already passed ends this session")
        time = date(2026, 12, 3, 2)
        bed.setCutoff(5 * 60); bed.setInterval(30)
        var available = false; bed.canPresent = { available }
        bed.setEnabled(true); let suppressed = delivered
        time = time.addingTimeInterval(3600); bed.tick(); assert(delivered == suppressed)
        available = true; bed.tick(); assert(delivered == suppressed + 1)
        bed.tick(); assert(delivered == suppressed + 1, "Missed reminders coalesce")
        bed.setSoundEnabled(false); let rings = audio.names.count
        time = bed.session!.nextReminder; bed.tick(); assert(audio.names.count == rings)
        let cutoff = bed.session!.cutoff
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!; bed.tick()
        assert(bed.session?.cutoff == cutoff, "Changing timezone does not extend an active night")
        bed.setEnabled(false); assert(!bed.enabled && defaults.object(forKey: BedtimeNagController.sessionKey) == nil)
        calendar.timeZone = TimeZone(identifier: "America/Edmonton")!
        // Historical transitions avoid assuming future timezone legislation.
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let spring = BedtimeNagSession(now: date(2024, 3, 10, 0), settings: BedtimeNagSettings(), calendar: calendar)
        assert(spring.cutoff == date(2024, 3, 10, 5) && spring.cutoff.timeIntervalSince(spring.startedAt) == 4 * 3600)
        let fall = BedtimeNagSession(now: date(2024, 11, 3, 0), settings: BedtimeNagSettings(), calendar: calendar)
        assert(fall.cutoff == date(2024, 11, 3, 5) && fall.cutoff.timeIntervalSince(fall.startedAt) == 6 * 3600)
        let missing = BedtimeNagSession(now: date(2024, 3, 10, 0), settings: BedtimeNagSettings(cutoffMinutes: 150), calendar: calendar)
        assert(calendar.component(.hour, from: missing.cutoff) == 3)
        let repeated = BedtimeNagSession(now: date(2024, 11, 3, 0), settings: BedtimeNagSettings(cutoffMinutes: 90), calendar: calendar)
        assert(repeated.cutoff.timeIntervalSince(repeated.startedAt) == 90 * 60)
        calendar.timeZone = TimeZone(identifier: "America/Edmonton")!
        assert(BedtimeMessages.all.count == 128 && Set(BedtimeMessages.all.map(\.id)).count == 128)
        assert(Set(BedtimeMessages.all.map(\.text)).count == 128)
        assert(BedtimeMessages.all.filter { $0.sourceURL != nil }.count == 32)
        var bag = BedtimeShuffleBag<Int>()
        var cycle: [Int] = []
        for _ in 0..<128 { cycle.append(bag.next(from: Array(0..<128))) }
        assert(Set(cycle).count == 128)
        assert(bag.next(from: Array(0..<128)) != cycle.last)
        assert(BedtimeArt.all.count == 16 && Set(BedtimeArt.all).count == 16)
        var artwork = Set<Data>()
        for id in BedtimeArt.all {
            let image = BedtimeArt.image(id)!
            let bitmap = image.representations.compactMap { $0 as? NSBitmapImageRep }.first!
            assert(bitmap.pixelsWide == 1536 && bitmap.pixelsHigh == 1024 && bitmap.hasAlpha, id)
            assert(bitmap.colorAt(x: 0, y: 0)!.alphaComponent < 0.01, "Transparent padding: \(id)")
            assert(artwork.insert(image.tiffRepresentation!).inserted, "Distinct artwork: \(id)")
        }
        let sheet = NSImage(size: NSSize(width: 1000, height: 760), flipped: false) { _ in
            NSColor(calibratedWhite: 0.14, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: 1000, height: 760).fill()
            for (index, id) in BedtimeArt.all.enumerated() {
                let x = CGFloat(index % 4) * 250, y = CGFloat(3 - index / 4) * 190
                BedtimeArt.image(id)!.draw(in: NSRect(x: x + 10, y: y + 24, width: 230, height: 153))
                (id as NSString).draw(in: NSRect(x: x + 12, y: y + 4, width: 230, height: 18), withAttributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.white])
            }
            return true
        }
        try NSBitmapImageRep(data: sheet.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("bedtime-artwork.png"))
        try integration(logger: logger, preferences: preferences, time: date(2026, 12, 2, 22), calendar: calendar, root: root)
        print("Bedtime passed: independent one-night sessions, cutoff/DST, persistence, availability, snooze, messages, and native popup.")
    }
    private static func integration(logger: FileLogger, preferences: PreferenceStore, time start: Date, calendar: Calendar, root: URL) throws {
        var time = start, uptime = 0.0
        let audio = TimelySoundSpy(), scheduleAudio = TimelySoundSpy()
        let model = TimelyHelperController(preferences: preferences, clock: { uptime }, automaticTimers: false, observeWorkspace: false, soundPlayer: scheduleAudio, wallClock: { time }, calendar: { calendar }, bedtimeSoundPlayer: audio)
        defer { model.shutdown() }
        var deliveries = 0; model.bedtime.onReminder = { _, _ in deliveries += 1 }
        model.setNotificationSound("Ping"); model.setNotificationSoundVolume(73)
        model.bedtime.setEnabled(true)
        assert(audio.names.last == "Ping" && audio.volumes.last == 0.73 && scheduleAudio.stops > 0)
        let beforePreview = audio.stops; model.previewNotificationSound()
        assert(audio.stops > beforePreview, "Preview releases bedtime's output-volume lease before playing")
        let panel = model.bedtime.popup.panel!
        panel.layoutIfNeeded(); assert(panel.styleMask.contains(.nonactivatingPanel) && !panel.isKeyWindow)
        let views = descendants(panel.contentView!)
        let split = views.compactMap { $0 as? BedtimeSnoozeButton }.first!
        assert(split.durationMenu.items.map(\.title) == ["1m", "5m", "10m", "30m", "1h"])
        assert(split.durationMenu.items.map(\.tag) == [1, 5, 10, 30, 60])
        let screen = NSScreen.screens.first { $0.visibleFrame.contains(panel.frame) }!
        assert(abs(screen.visibleFrame.maxX - panel.frame.maxX - 18) < 1)
        assert(abs(screen.visibleFrame.maxY - panel.frame.maxY - 18) < 1)
        try TimelyHelperTests.snapshot(panel.contentView!, root.appendingPathComponent("bedtime.png"))
        assert(panel.canBecomeKey && !panel.canBecomeMain)
        panel.makeKey()
        assert(panel.makeFirstResponder(split.primary))
        assert(split.primary.nextKeyView === split.disclosure)
        let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!
        split.primary.keyDown(with: space)
        assert(model.bedtime.popup.panel == nil && model.bedtime.session?.nextReminder == time.addingTimeInterval(60))
        time = time.addingTimeInterval(60); model.bedtime.tick()
        let menuSplit = descendants(model.bedtime.popup.panel!.contentView!).compactMap { $0 as? BedtimeSnoozeButton }.first!
        let item = menuSplit.durationMenu.items.first { $0.tag == 30 }!
        NSApp.sendAction(item.action!, to: item.target, from: item)
        assert(model.bedtime.session?.nextReminder == time.addingTimeInterval(1800))
        try model.play(TimelySchedule(steps: [TimelyStep(title: "Finish", seconds: 1)]))
        uptime = 1; model.tick()
        time = model.bedtime.session!.nextReminder; let count = deliveries
        model.bedtime.tick(); assert(deliveries == count && model.popupForTesting.panel != nil)
        model.popupForTesting.dismiss(); model.bedtime.tick()
        assert(deliveries == count + 1 && model.bedtime.popup.panel != nil)
        model.stop(); assert(model.bedtime.enabled)
        for block in [0, 1, 2, 3] {
            switch block {
            case 0: model.setSleeping(true)
            case 1: model.setDisplaysAsleep(true)
            case 2: model.setSessionActive(false)
            default: preferences.set(true, for: .suspended)
            }
            assert(model.bedtime.popup.panel == nil)
            time = model.bedtime.session!.nextReminder; let before = deliveries
            model.bedtime.tick(); assert(deliveries == before)
            switch block {
            case 0: model.setSleeping(false)
            case 1: model.setDisplaysAsleep(false)
            case 2: model.setSessionActive(true)
            default: preferences.set(false, for: .suspended)
            }
            assert(deliveries == before + 1)
        }
        time = model.bedtime.session!.cutoff; model.setSleeping(true); model.setSleeping(false)
        assert(!model.bedtime.enabled && model.bedtime.popup.panel == nil)
        let permissions = PermissionCoordinator()
        let runtime = RuntimeCoordinator(preferences: preferences, permissions: permissions, logger: logger)
        let context = SettingsContext(preferences: preferences, permissions: permissions, runtime: runtime, logger: logger, login: LoginService(preferences: preferences), timelyHelper: model)
        let page = TimelyHelperPageController(.timelyHelper, context: context)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 900), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentViewController = page
        window.setContentSize(NSSize(width: 700, height: 900)); window.makeKeyAndOrderFront(nil)
        let settleUntil = Date().addingTimeInterval(0.15)
        while Date() < settleUntil { _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01)) }
        window.layoutIfNeeded()
        defer { window.close(); context.requests.shutdown(); context.scripts.shutdown {}; runtime.shutdown { _ in } }
        let enabled = page.controls["timelyHelper.bedtime.enabled"] as! NSButton
        let sound = page.controls["timelyHelper.bedtime.sound"] as! NSButton
        sound.performClick(nil); assert(!model.bedtime.settings.soundEnabled)
        enabled.performClick(nil); assert(model.bedtime.enabled && model.run == nil)
        let interval = page.controls["timelyHelper.bedtime.interval"] as! CommitField
        interval.commit?("0"); assert(model.bedtime.settings.intervalMinutes == 30)
        interval.commit?("45"); assert(model.bedtime.settings.intervalMinutes == 45)
        page.refreshValues(); assert(enabled.state == .on && interval.stringValue == "45")
        try TimelyHelperTests.snapshot(page.view, root.appendingPathComponent("bedtime-settings.png"))
        enabled.performClick(nil); assert(!model.bedtime.enabled)
        model.bedtime.setEnabled(true); let reminder = model.bedtime.reminderForTesting!
        let currentPanel = model.bedtime.popup.panel!
        let dismiss = descendants(currentPanel.contentView!).compactMap { $0 as? NSButton }.first { $0.identifier?.rawValue == "timelyHelper.bedtime.dismiss" }!
        dismiss.performClick(nil); assert(model.bedtime.popup.panel == nil && model.bedtime.enabled)
        model.bedtime.snooze(minutes: 5, reminder: reminder); assert(model.bedtime.reminderForTesting == nil)
        // Expiration on relaunch is checked even if the app never observed the cutoff.
        time = model.bedtime.session!.cutoff
        let relaunch = BedtimeNagController(preferences: preferences, now: { time }, automaticTimers: false, showsPopups: false, soundPlayer: TimelySoundSpy())
        assert(!relaunch.enabled); relaunch.shutdown()
    }
    private static func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
}
