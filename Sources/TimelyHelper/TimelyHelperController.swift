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
    private var sessionActive = true
    private var manuallyPaused = false
    private var stopped = false
    private let popup = TimelyTransitionPopup()
    private(set) var saved: [TimelySchedule] = []
    private(set) var loadError: String?
    private(set) var run: TimelyRun?
    private(set) var completed = false
    private(set) var soundError: String?
    var onTransition: ((TimelyStep, TimelyStep?) -> Void)?

    init(preferences: PreferenceStore, clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, automaticTimers: Bool = true, observeWorkspace: Bool = true, showsPopups: Bool = true, soundPlayer: TimelySoundPlaying? = nil) {
        self.preferences = preferences; self.clock = clock; self.automaticTimers = automaticTimers; self.showsPopups = showsPopups
        self.sound = soundPlayer ?? TimelyNotificationSound()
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
        observe(.default, .preferencesChanged, object: preferences) { [weak self] in self?.reconcilePause() }
        if observeWorkspace {
            let center = NSWorkspace.shared.notificationCenter
            observe(center, NSWorkspace.willSleepNotification) { [weak self] in self?.setSleeping(true) }
            observe(center, NSWorkspace.didWakeNotification) { [weak self] in self?.setSleeping(false) }
            observe(center, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.setSessionActive(false) }
            observe(center, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in self?.setSessionActive(true) }
            observe(center, NSWorkspace.willPowerOffNotification) { [weak self] in self?.shutdown() }
        }
    }
    private func observe(_ center: NotificationCenter, _ name: Notification.Name, object: AnyObject? = nil, action: @escaping () -> Void) {
        observers.append((center, center.addObserver(forName: name, object: object, queue: .main) { _ in action() }))
    }
    var available: Bool { !stopped && !sleeping && sessionActive && !preferences.bool(.suspended) }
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
        sound.play(named: notificationSoundName, volume: Float(notificationSoundVolume) / 100)
    }
    var paused: Bool { run?.paused == true }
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
        guard available else { throw TimelyError("Resume Jimmy Tweaks before playing a schedule.") }
        if let error = schedule.validationError { throw TimelyError(error) }
        sound.stop(); popup.dismiss(); run = TimelyRun(schedule: schedule, now: clock()); completed = false; manuallyPaused = false
        scheduleTimer(); changed()
    }
    func togglePause() {
        guard run != nil, available else { return }
        manuallyPaused.toggle(); reconcilePause()
    }
    func stop() { timer?.invalidate(); timer = nil; run = nil; manuallyPaused = false; completed = false; popup.dismiss(); sound.stop(); changed() }
    func skip() {
        guard available, let transition = run?.skip(at: clock()) else { return }
        transitionTo(transition); changed()
    }
    func tick() {
        guard !stopped, run != nil else { return }
        let previousSeconds = remainingSeconds
        if let transition = run?.advance(at: clock()) { transitionTo(transition); changed() }
        if remainingSeconds != previousSeconds { NotificationCenter.default.post(name: .timelyHelperTick, object: self) }
    }
    private func transitionTo(_ transition: (TimelyStep, TimelyStep?)) {
        if showsPopups { popup.show(previous: transition.0, next: transition.1) }
        if available && transition.0.notificationSound { sound.play(named: notificationSoundName, volume: Float(notificationSoundVolume) / 100) }
        onTransition?(transition.0, transition.1)
        if run?.finished == true { run = nil; completed = true; manuallyPaused = false; timer?.invalidate(); timer = nil }
    }
    func setSleeping(_ value: Bool) { sleeping = value; reconcilePause() }
    func setSessionActive(_ value: Bool) { sessionActive = value; reconcilePause() }
    private func reconcilePause() {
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
        guard automaticTimers, run != nil, !paused, !stopped else { return }
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 0.05; RunLoop.main.add(timer, forMode: .common); self.timer = timer
    }
    private func changed() { NotificationCenter.default.post(name: .timelyHelperChanged, object: self) }
    func shutdown() { stopped = true; stop(); observers.forEach { $0.0.removeObserver($0.1) }; observers = [] }
    deinit { timer?.invalidate(); observers.forEach { $0.0.removeObserver($0.1) }; popup.dismiss(); sound.stop() }
    #if TESTING
    var popupForTesting: TimelyTransitionPopup { popup }
    var hasTimerForTesting: Bool { timer != nil }
    #endif
}
