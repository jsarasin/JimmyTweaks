import AppKit

final class BedtimeNagController {
    static let settingsKey = "timelyHelper.bedtime.settings.v1"
    static let sessionKey = "timelyHelper.bedtime.session.v1"
    private let preferences: PreferenceStore
    private let now: () -> Date
    private let calendar: () -> Calendar
    private let automaticTimers: Bool
    private let showsPopups: Bool
    private let sound: TimelySoundPlaying
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var stopped = false
    private var reminderID: UUID?
    private var messages = BedtimeShuffleBag<Int>()
    private var pictures = BedtimeShuffleBag<String>()
    let popup = BedtimeNagPopup()
    private(set) var settings = BedtimeNagSettings()
    private(set) var session: BedtimeNagSession?
    var canPresent: () -> Bool = { true }
    var soundConfiguration: () -> (String, Float) = { (TimelyNotificationSound.defaultName, 1) }
    var beforeSound: () -> Void = {}
    var onReminder: ((BedtimeMessage, String) -> Void)?
    var onSoundError: ((String?) -> Void)?
    var enabled: Bool { session != nil }
    var status: String {
        guard let session else { return "Off · Check to start reminders for tonight only." }
        return "Next: \(TimelyClockTime.text(session.nextReminder, relativeTo: now())) · Until \(TimelyClockTime.text(session.cutoff, relativeTo: now()))"
    }
    init(preferences: PreferenceStore, now: @escaping () -> Date = Date.init,
         calendar: @escaping () -> Calendar = { .current }, automaticTimers: Bool = true,
         showsPopups: Bool = true, soundPlayer: TimelySoundPlaying? = nil) {
        self.preferences = preferences; self.now = now; self.calendar = calendar
        self.automaticTimers = automaticTimers; self.showsPopups = showsPopups
        sound = soundPlayer ?? TimelyNotificationSound()
        if let data = preferences.defaults.object(forKey: Self.settingsKey) as? Data,
           let value = try? JSONDecoder().decode(BedtimeNagSettings.self, from: data), value.isValid { settings = value }
        if let data = preferences.defaults.object(forKey: Self.sessionKey) as? Data,
           let value = try? JSONDecoder().decode(BedtimeNagSession.self, from: data), value.isValid, value.cutoff > now() { session = value }
        else { preferences.defaults.removeObject(forKey: Self.sessionKey) }
        sound.onError = { [weak self] error in self?.onSoundError?(error) }
        for name in [Notification.Name("NSSystemClockDidChangeNotification"), .NSSystemTimeZoneDidChange] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.tick() })
        }
    }
    func setEnabled(_ enabled: Bool) {
        guard !stopped else { return }
        if enabled, session == nil { session = BedtimeNagSession(now: now(), settings: settings, calendar: calendar()) }
        else if !enabled { session = nil; dismiss() }
        persist(); tick(); changed()
    }
    func setInterval(_ minutes: Int) {
        guard (1...180).contains(minutes), minutes != settings.intervalMinutes else { return }
        settings.intervalMinutes = minutes
        session?.updateInterval(at: now(), settings: settings)
        persist(); tick(); changed()
    }
    func setCutoff(_ minutes: Int) {
        guard (0..<1440).contains(minutes), minutes != settings.cutoffMinutes else { return }
        settings.cutoffMinutes = minutes
        if var active = session {
            active.cutoff = BedtimeNagSession.deadline(after: active.startedAt, minutes: minutes, calendar: calendar())
            active.nextReminder = min(active.nextReminder, active.cutoff)
            active.snoozedUntil = active.snoozedUntil.map { min($0, active.cutoff) }
            session = active
        }
        persist(); tick(); changed()
    }
    func setSoundEnabled(_ enabled: Bool) {
        settings.soundEnabled = enabled
        if !enabled { sound.stop() }
        persist(); changed()
    }
    func tick() {
        guard !stopped else { return }
        let date = now()
        if let cutoff = session?.cutoff, date >= cutoff {
            session = nil; dismiss(); persist(); changed()
        }
        guard let snapshot = session else { scheduleTimer(); return }
        guard canPresent() else { dismiss(); scheduleTimer(); return }
        if date >= snapshot.nextReminder {
            let message = BedtimeMessages.all[messages.next(from: Array(BedtimeMessages.all.indices))]
            let picture = pictures.next(from: BedtimeArt.all)
            let id = UUID(); reminderID = id
            session?.delivered(at: date, settings: settings); persist()
            if showsPopups {
                popup.show(message: message, artID: picture, cutoff: snapshot.cutoff,
                           snooze: { [weak self] minutes in self?.snooze(minutes: minutes, reminder: id) },
                           close: { [weak self] in self?.dismiss(reminder: id) })
            }
            if settings.soundEnabled { beforeSound(); let config = soundConfiguration(); sound.play(named: config.0, volume: config.1) }
            onReminder?(message, picture); changed()
        }
        scheduleTimer()
    }
    func snooze(minutes: Int, reminder: UUID) {
        guard !stopped, [1, 5, 10, 30, 60].contains(minutes), reminderID == reminder,
              let cutoff = session?.cutoff, now() < cutoff, canPresent() else { tick(); return }
        session?.snooze(minutes: minutes, at: now()); dismiss(); persist(); scheduleTimer(); changed()
    }
    /// Preserve a visible bedtime card as one pending reminder while a schedule card has priority.
    func deferForTransition() {
        if reminderID != nil, var active = session {
            active.nextReminder = min(active.nextReminder, now()); session = active; persist()
        }
        dismiss(); scheduleTimer()
    }
    func dismiss(reminder: UUID? = nil) {
        if let reminder, reminder != reminderID { return }
        reminderID = nil; popup.dismiss(); sound.stop()
    }
    func stopSound() { sound.stop() }
    private func scheduleTimer() {
        timer?.invalidate(); timer = nil
        guard automaticTimers, !stopped, let session else { return }
        // A blocked due reminder is retried without accumulating a backlog.
        let date = now(), untilReminder = session.nextReminder.timeIntervalSince(now())
        let delay = max(0.1, min(session.cutoff.timeIntervalSince(date), untilReminder > 0 ? untilReminder : 30))
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.tick() }
        timer.tolerance = min(1, delay / 10); RunLoop.main.add(timer, forMode: .common); self.timer = timer
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(settings) { preferences.defaults.set(data, forKey: Self.settingsKey) }
        if let session, let data = try? JSONEncoder().encode(session) { preferences.defaults.set(data, forKey: Self.sessionKey) }
        else { preferences.defaults.removeObject(forKey: Self.sessionKey) }
    }
    private func changed() { NotificationCenter.default.post(name: .timelyHelperChanged, object: self) }
    func shutdown() {
        stopped = true; timer?.invalidate(); timer = nil; dismiss()
        observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = []
    }
    deinit { timer?.invalidate(); popup.dismiss(); sound.stop(); observers.forEach { NotificationCenter.default.removeObserver($0) } }
    #if TESTING
    var reminderForTesting: UUID? { reminderID }
    var hasTimerForTesting: Bool { timer != nil }
    #endif
}
