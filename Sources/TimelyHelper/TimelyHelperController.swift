import AppKit

extension Notification.Name {
    static let timelyHelperChanged = Notification.Name("JimmyTweaks.timelyHelperChanged")
    static let timelyHelperTick = Notification.Name("JimmyTweaks.timelyHelperTick")
}

/// Lives with the application, independently of the Settings window. All access is on the main thread.
final class TimelyHelperController {
    static let savedKey = "timelyHelper.savedSchedules.v1"
    static let soundKey = "timelyHelper.notificationSoundName.v1"
    static let soundVolumeKey = "timelyHelper.notificationSoundVolume.v1"
    private let preferences: PreferenceStore
    private let clock: () -> TimeInterval
    private let automaticTimers: Bool
    private let showsPopups: Bool
    private let sound: TimelySoundPlaying
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var timer: Timer?
    private var sleeping = false
    private var displaysAsleep = false
    let bedtime: BedtimeNagController
    private var sessionActive = true
    private var manuallyPaused = false
    private var pauseUntil: TimeInterval?
    private var pausedForAvailability = false
    private var stopped = false
    private let popup = TimelyTransitionPopup()
    private(set) var saved: [TimelySchedule] = []
    private(set) var loadError: String?
    private(set) var run: TimelyRun?
    private var finishedRun: TimelyRun?
    private var notificationTransition: (id: UUID, previous: TimelyStep)?
    private(set) var completed = false
    private(set) var soundError: String?
    var onTransition: ((TimelyStep, TimelyStep?) -> Void)?

    init(preferences: PreferenceStore, clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, automaticTimers: Bool = true, observeWorkspace: Bool = true, showsPopups: Bool = true, soundPlayer: TimelySoundPlaying? = nil, wallClock: @escaping () -> Date = Date.init, calendar: @escaping () -> Calendar = { .current }, bedtimeSoundPlayer: TimelySoundPlaying? = nil) {
        self.preferences = preferences; self.clock = clock; self.automaticTimers = automaticTimers; self.showsPopups = showsPopups
        self.sound = soundPlayer ?? TimelyNotificationSound()
        self.bedtime = BedtimeNagController(preferences: preferences, now: wallClock, calendar: calendar, automaticTimers: automaticTimers, showsPopups: showsPopups, soundPlayer: bedtimeSoundPlayer)
        self.sound.onError = { [weak self] message in
            guard let self, self.soundError != message else { return }
            self.soundError = message; self.changed()
        }
        if let data = preferences.defaults.object(forKey: Self.savedKey) as? Data {
            do {
                let schedules = try JSONDecoder().decode([TimelySchedule].self, from: data)
                guard Set(schedules.map(\.id)).count == schedules.count,
                      schedules.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.validationError == nil && Set($0.steps.map(\.id)).count == $0.steps.count }) else { throw TimelyError("Invalid schedules") }
                saved = schedules
            } catch { loadError = "Saved schedules could not be read. Your original data has been kept. Reset saved schedules to replace it." }
        } else if preferences.defaults.object(forKey: Self.savedKey) != nil {
            loadError = "Saved schedules could not be read. Your original data has been kept. Reset saved schedules to replace it."
        }
        bedtime.canPresent = { [weak self] in self?.available == true && self?.popup.panel == nil }
        bedtime.soundConfiguration = { [weak self] in
            guard let self else { return (TimelyNotificationSound.defaultName, 0) }
            return (self.notificationSoundName, Float(self.notificationSoundVolume) / 100)
        }
        bedtime.beforeSound = { [weak self] in self?.sound.stop() }
        bedtime.onSoundError = { [weak self] error in self?.soundError = error; self?.changed() }
        popup.onDismiss = { [weak self] in
            // Replacement cards are constructed synchronously; check priority after that work finishes.
            DispatchQueue.main.async { [weak self] in self?.bedtime.tick() }
        }
        observe(.default, .preferencesChanged, object: preferences) { [weak self] in self?.reconcilePause() }
        if observeWorkspace {
            let center = NSWorkspace.shared.notificationCenter
            observe(center, NSWorkspace.willSleepNotification) { [weak self] in self?.setSleeping(true) }
            observe(center, NSWorkspace.didWakeNotification) { [weak self] in self?.setSleeping(false) }
            observe(center, NSWorkspace.screensDidSleepNotification) { [weak self] in self?.setDisplaysAsleep(true) }
            observe(center, NSWorkspace.screensDidWakeNotification) { [weak self] in self?.setDisplaysAsleep(false) }
            observe(center, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.setSessionActive(false) }
            observe(center, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in self?.setSessionActive(true) }
            observe(center, NSWorkspace.willPowerOffNotification) { [weak self] in self?.shutdown() }
        }
        bedtime.tick()
    }
    private func observe(_ center: NotificationCenter, _ name: Notification.Name, object: AnyObject? = nil, action: @escaping () -> Void) {
        observers.append((center, center.addObserver(forName: name, object: object, queue: .main) { _ in action() }))
    }
    var available: Bool { !stopped && !sleeping && !displaysAsleep && sessionActive && !preferences.bool(.suspended) }
    var notificationSoundName: String {
        let stored = preferences.defaults.string(forKey: Self.soundKey) ?? TimelyNotificationSound.defaultName
        return TimelyNotificationSound.names.contains(stored) ? stored : TimelyNotificationSound.defaultName
    }
    func setNotificationSound(_ name: String) {
        guard TimelyNotificationSound.names.contains(name) else { return }
        preferences.defaults.set(name, forKey: Self.soundKey); changed()
    }
    var notificationSoundVolume: Int {
        guard let stored = preferences.defaults.object(forKey: Self.soundVolumeKey) as? NSNumber else { return 100 }
        return min(100, max(0, stored.intValue))
    }
    func setNotificationSoundVolume(_ percent: Int) {
        preferences.defaults.set(min(100, max(0, percent)), forKey: Self.soundVolumeKey); changed()
    }
    func previewNotificationSound() {
        guard available else { return }
        bedtime.stopSound()
        sound.play(named: notificationSoundName, volume: Float(notificationSoundVolume) / 100)
    }
    var paused: Bool { run?.paused == true }
    func timeline(at date: Date = Date()) -> TimelyTimeline? {
        guard var snapshot = run ?? finishedRun else { return nil }
        _ = snapshot.advance(at: clock())
        return TimelyTimeline(run: snapshot, at: date)
    }
    var remainingSeconds: Int { Int(ceil(run?.remaining ?? 0)) }
    var countdown: String {
        guard run != nil else { return "" }
        let value = remainingSeconds
        return (paused ? "Ⅱ " : "") + (value < 60 ? "\(value)s" : "\(Int(ceil(Double(value) / 60)))m")
    }
    var summary: String {
        guard let run, let step = run.current else { return completed ? "Schedule complete" : "Ready to play" }
        let reason = preferences.bool(.suspended) ? "Suspended" : sleeping ? "Paused for sleep" : !sessionActive ? "Paused while away" : paused ? "Paused" : "Playing"
        return "\(reason) · \(step.title) · \(TimelyDuration.text(remainingSeconds)) · \(run.index + 1) of \(run.schedule.steps.count)"
    }
    @discardableResult func save(_ schedule: TimelySchedule, name: String) throws -> TimelySchedule {
        guard loadError == nil else { throw TimelyError(loadError!) }
        var value = schedule; value.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.name.isEmpty else { throw TimelyError("Enter a name to save this schedule.") }
        if let error = value.validationError { throw TimelyError(error) }
        var updated = saved
        if let index = updated.firstIndex(where: { $0.id == value.id }) { updated[index] = value }
        else { updated.append(value) }
        try persist(updated); changed(); return value
    }
    func deleteSaved(_ id: UUID) throws { try persist(saved.filter { $0.id != id }); changed() }
    func resetSaved() { preferences.defaults.removeObject(forKey: Self.savedKey); saved = []; loadError = nil; changed() }
    private func persist(_ schedules: [TimelySchedule]) throws {
        guard loadError == nil else { throw TimelyError(loadError!) }
        let data = try JSONEncoder().encode(schedules)
        preferences.defaults.set(data, forKey: Self.savedKey); saved = schedules
    }
    func play(_ schedule: TimelySchedule) throws {
        guard available else { throw TimelyError("Resume JTweakz before playing a schedule.") }
        if let error = schedule.validationError { throw TimelyError(error) }
        sound.stop(); popup.dismiss(); notificationTransition = nil; run = TimelyRun(schedule: schedule, now: clock()); finishedRun = nil; completed = false; manuallyPaused = false; pauseUntil = nil
        scheduleTimer(); changed()
    }
    func togglePause() {
        guard run != nil, available else { return }
        pauseUntil = nil; manuallyPaused.toggle(); reconcilePause()
    }
    func pause(minutes: Int) {
        guard run != nil, available, !paused, [5, 10].contains(minutes) else { return }
        pauseUntil = clock() + Double(minutes * 60)
        manuallyPaused = true; reconcilePause()
    }
    func stop() { timer?.invalidate(); timer = nil; run = nil; finishedRun = nil; notificationTransition = nil; manuallyPaused = false; pauseUntil = nil; completed = false; popup.dismiss(); sound.stop(); changed() }
    func skip() {
        guard available, let transition = run?.skip(at: clock()) else { return }
        transitionTo(transition); changed()
    }
    func tick() {
        guard !stopped, run != nil else { return }
        if let deadline = pauseUntil, clock() >= deadline {
            pauseUntil = nil; manuallyPaused = false
            // Late ticks count only the interval after the timed pause ended.
            if available { run?.setPaused(false, at: deadline) }
            scheduleTimer(); changed()
        }
        let previousSeconds = remainingSeconds
        if let transition = run?.advance(at: clock()) { transitionTo(transition); changed() }
        if remainingSeconds != previousSeconds { NotificationCenter.default.post(name: .timelyHelperTick, object: self) }
    }
    private func transitionTo(_ transition: (TimelyStep, TimelyStep?)) {
        let id = UUID()
        notificationTransition = (id, transition.0)
        if showsPopups {
            bedtime.deferForTransition()
            let date = Date()
            let end = run.flatMap { TimelyTimeline(run: $0, at: date).completion }
            popup.show(previous: transition.0, next: transition.1, completion: end ?? date,
                       snoozedSeconds: run?.snoozedSeconds(for: transition.0) ?? 0,
                       totalSnoozedSeconds: run?.totalSnoozedSeconds ?? 0,
                       totalPausedSeconds: run?.totalPausedSeconds ?? 0) { [weak self] minutes in
                self?.snoozeNotification(minutes: minutes, id: id)
            }
        }
        if available && transition.0.notificationSound { bedtime.stopSound(); sound.play(named: notificationSoundName, volume: Float(notificationSoundVolume) / 100) }
        onTransition?(transition.0, transition.1)
        if run?.finished == true { finishedRun = run; run = nil; completed = true; manuallyPaused = false; pauseUntil = nil; timer?.invalidate(); timer = nil }
    }
    private func snoozeNotification(minutes: Int, id: UUID) {
        guard available, [1, 5, 10].contains(minutes), notificationTransition?.id == id else { return }
        // A card can stay open between ticks; settle elapsed time and reject a replaced transition.
        tick()
        guard let transition = notificationTransition, transition.id == id,
              var snapshot = run ?? finishedRun,
              snapshot.snooze(previous: transition.previous, seconds: minutes * 60, at: clock()) else { return }
        run = snapshot; finishedRun = nil; completed = false; notificationTransition = nil
        popup.dismiss(); sound.stop(); scheduleTimer(); changed()
    }
    func setDisplaysAsleep(_ value: Bool) { displaysAsleep = value; reconcilePause() }
    func setSleeping(_ value: Bool) { sleeping = value; reconcilePause() }
    func setSessionActive(_ value: Bool) { sessionActive = value; reconcilePause() }
    private func reconcilePause() {
        bedtime.tick()
        if pausedForAvailability, available, let deadline = pauseUntil {
            // A deadline that passed during sleep or suspension resumes from our return.
            pauseUntil = max(deadline, clock())
        }
        pausedForAvailability = !available
        if !available { sound.stop() }
        guard run != nil else { return }
        let shouldPause = !available || manuallyPaused
        if run?.paused != shouldPause {
            // Count the awake interval before freezing; never count time spent asleep or suspended.
            if shouldPause { tick() }
            run?.setPaused(shouldPause, at: clock())
            if shouldPause { popup.dismiss(); sound.stop() }
            scheduleTimer(); changed()
        }
    }
    private func scheduleTimer() {
        timer?.invalidate(); timer = nil
        guard automaticTimers, run != nil, (!paused || pauseUntil != nil), !stopped else { return }
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 0.05; RunLoop.main.add(timer, forMode: .common); self.timer = timer
    }
    private func changed() { NotificationCenter.default.post(name: .timelyHelperChanged, object: self) }
    func shutdown() { stopped = true; bedtime.shutdown(); stop(); observers.forEach { $0.0.removeObserver($0.1) }; observers = [] }
    deinit { bedtime.shutdown(); timer?.invalidate(); observers.forEach { $0.0.removeObserver($0.1) }; popup.dismiss(); sound.stop() }
    #if TESTING
    var popupForTesting: TimelyTransitionPopup { popup }
    var hasTimerForTesting: Bool { timer != nil }
    #endif
}
