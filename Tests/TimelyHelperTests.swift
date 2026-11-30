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
        for text in ["", "30", "00:30", "00:00:00", "-1:00:01", "1000:00:00", "0:60:0", "0:0:60", "1.5:00:00", "0:00:١", "99999999999999999999:00:00"] { assert(TimelyDuration.parse(text) == nil, text) }
        assert(TimelyDuration.text(3723) == "01:02:03")
        assert(TimelyIcons.all.count == 80 && Set(TimelyIcons.all.map(\.id)).count == 80)
        for (title, icon) in [("Vibe code", "code"), ("Study for my test", "textbook"), ("Walk the dog", "dog"), ("coffee break", "coffee"), ("WASH DISHES", "dishes"), ("Téa", "kettle"), ("Team", "meeting")] { assert(TimelyIcons.match(title) == icon, title) }
        assert(TimelyIcons.match("Steam the curtains") == nil, "Whole-word matching avoids tea in steam")
        assert(TimelyIcons.search("laundry").map(\.id).contains("laundry"))
        assert(TimelyIcons.search("qwerty-no-match").isEmpty)
        var step = TimelyStep(); step.setTitle("study"); assert(step.iconID == "textbook")
        step.manualIcon = true; step.iconID = "wrench"; step.setTitle("code"); assert(step.iconID == "wrench")
        step.manualIcon = false; step.setTitle("code"); assert(step.iconID == "code")
        try playback(); try persistence(); try notificationSound(); try editor(logger: logger, root: root)
        try iconSheet(root: root)
        print("Timely Helper passed: 80 distinct icons, title matching, durations, saved schedules, elapsed-time transitions, sleep/suspension/manual pause, menu countdown, popup, and native editor.")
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
        assert(table.tableColumns.map(\.title) == ["Icon", "Activity", "hh:mm:ss", "Notification Sound", ""])
        button("timelyHelper.row.\(page.draft.steps[0].id).sound").performClick(nil)
        assert(page.draft.steps[0].notificationSound)
        assert(page.draft.steps[0].iconID == "code")
        button("timelyHelper.add").performClick(nil); edit("title", "Study for my test", row: 1)
        edit("duration", "00:00:00", row: 1); button("timelyHelper.play").performClick(nil); assert(model.run == nil)
        edit("duration", "00:30:00", row: 1); button("timelyHelper.play").performClick(nil); assert(model.run?.current?.title == "Vibe code" && model.saved.isEmpty)
        edit("title", "Changed editor"); assert(model.run?.current?.title == "Vibe code")
        edit("title", "Vibe code")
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
        views(popup.contentView!).compactMap { $0 as? NSButton }.first { $0.title == "Dismiss" }!.performClick(nil)
        assert(model.popupForTesting.panel == nil && model.run != nil, "Dismissal does not change playback")
        window.orderOut(nil); now += 1800; model.tick(); assert(model.completed, "Closing Settings does not stop the schedule")
        let completion = model.popupForTesting.panel!; completion.layoutIfNeeded()
        try snapshot(completion.contentView!, root.appendingPathComponent("complete.png"))
    }
    private static func snapshot(_ view: NSView, _ url: URL) throws {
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
