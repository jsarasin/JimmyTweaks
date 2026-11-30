import AppKit

extension Notification.Name { static let scriptsChanged = Notification.Name("JimmyTweaks.scriptsChanged") }

final class ScriptController {
    private struct Active {
        var record: ScriptRun
        var uptime: TimeInterval
        var operation: ScriptOperation?
        var cancellation: String?
    }
    let store: ScriptStore
    private let preferences: PreferenceStore
    private let runner: ScriptRunning
    private let clock: () -> Date
    private let uptime: () -> TimeInterval
    private let calendar: () -> Calendar
    private let automaticScheduling: Bool
    private var observers: [NSObjectProtocol] = []
    private var active: [UUID: Active] = [:]
    private var nextRuns: [UUID: Date] = [:]
    private var scheduledDefinitions: [UUID: ScriptDefinition] = [:]
    private var timer: DispatchWorkItem?
    private var sleeping = false, sessionActive = true, resetting = false
    private var shutdownCompletions: [() -> Void] = []
    private(set) var stopped = false
    private(set) var error: String?
    var state: ScriptState { store.state }
    var available: Bool { !stopped && !resetting && state.enabled && store.loadError == nil && !preferences.bool(.suspended) && !sleeping && sessionActive }
    var status: String {
        if let error = error ?? store.loadError { return error }
        if resetting { return "Stopping scripts before reset…" }
        if stopped { return active.isEmpty ? "Stopped" : "Stopping scripts…" }
        let running = "\(active.count) running"
        if !state.enabled { return "Scripts are off · \(running). Active runs may finish." }
        if preferences.bool(.suspended) || sleeping || !sessionActive { return "New runs paused · \(running). Active runs may finish." }
        return "\(running) · \(nextRuns.count) scheduled. Missed runs are skipped."
    }
    init(preferences: PreferenceStore, store: ScriptStore, runner: ScriptRunning = ShellScriptRunner(),
         clock: @escaping () -> Date = Date.init, uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         calendar: @escaping () -> Calendar = { .current }, automaticScheduling: Bool = true, observeWorkspace: Bool = true) {
        self.preferences = preferences; self.store = store; self.runner = runner
        self.clock = clock; self.uptime = uptime; self.calendar = calendar; self.automaticScheduling = automaticScheduling
        observers.append(NotificationCenter.default.addObserver(forName: .preferencesChanged, object: preferences, queue: .main) { [weak self] _ in self?.reconcile() })
        if observeWorkspace {
            let workspace = NSWorkspace.shared.notificationCenter
            for (name, action) in [
                (NSWorkspace.willSleepNotification, { [weak self] in self?.setSleeping(true) }),
                (NSWorkspace.didWakeNotification, { [weak self] in self?.setSleeping(false) }),
                (NSWorkspace.sessionDidResignActiveNotification, { [weak self] in self?.setSessionActive(false) }),
                (NSWorkspace.sessionDidBecomeActiveNotification, { [weak self] in self?.setSessionActive(true) })
            ] {
                observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { _ in action() })
            }
            for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.reschedule() })
            }
        }
        reconcile()
    }
    deinit {
        timer?.cancel(); active.values.forEach { $0.operation?.cancel() }
        for observer in observers { NotificationCenter.default.removeObserver(observer); NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }
    func isRunning(_ id: UUID) -> Bool { active[id] != nil }
    func nextRun(_ id: UUID) -> Date? { nextRuns[id] }
    func setEnabled(_ enabled: Bool) throws { try save { $0.enabled = enabled } }
    @discardableResult func add() throws -> UUID {
        let definition = ScriptDefinition(); try save { $0.scripts.append(definition) }; return definition.id
    }
    @discardableResult func duplicate(_ id: UUID) throws -> UUID {
        guard var copy = state.scripts.first(where: { $0.id == id }) else { throw ScriptError("Select a script first.") }
        copy.id = UUID(); copy.name = String((copy.name + " Copy").prefix(80)); copy.enabled = false
        try save { $0.scripts.append(copy) }; return copy.id
    }
    func update(_ definition: ScriptDefinition) throws {
        if let error = definition.validationError { throw ScriptError(error) }
        guard let index = state.scripts.firstIndex(where: { $0.id == definition.id }) else { throw ScriptError("This script was removed.") }
        try save { $0.scripts[index] = definition }
    }
    func remove(_ id: UUID) throws {
        try save { $0.scripts.removeAll { $0.id == id }; $0.lastDailyRuns.removeValue(forKey: id.uuidString) }
        cancel(id)
    }
    func clearHistory() throws { try save { $0.history.removeAll() } }
    func reset() throws {
        guard !stopped else { throw ScriptError("Scripts are stopping.") }
        resetting = true; reconcile()
        for id in Array(active.keys) { cancel(id) }
        if active.isEmpty { try finishReset() }
    }
    private func finishReset() throws {
        defer { resetting = false; reconcile() }
        try store.update(replacingUnreadableData: true) { $0 = ScriptState() }
        error = nil
    }
    private func save(_ change: (inout ScriptState) -> Void) throws {
        guard !stopped && !resetting else { throw ScriptError("Wait for scripts to finish stopping.") }
        do { try store.update(change); error = nil; reconcile() }
        catch { self.error = error.localizedDescription; changed(); throw error }
    }
    func runNow(_ id: UUID) throws {
        guard available else { throw ScriptError("Enable Recurring Scripts and resume Jimmy Tweaks before starting a script.") }
        guard let definition = state.scripts.first(where: { $0.id == id }) else { throw ScriptError("Select a saved script first.") }
        guard !isRunning(id) else { throw ScriptError("This script is already running.") }
        try start(definition); changed()
    }
    private func start(_ definition: ScriptDefinition, scheduled: Bool = false) throws {
        if let error = definition.validationError { throw ScriptError(error) }
        let record = ScriptRun(scriptID: definition.id, name: definition.name, started: clock(), filePath: definition.output.filePath.map(ScriptDefinition.expandedPath))
        try store.update {
            $0.history.insert(record, at: 0)
            if scheduled, case .daily = definition.schedule { $0.lastDailyRuns[definition.id.uuidString] = record.started }
        }
        active[definition.id] = Active(record: record, uptime: uptime())
        let operation = runner.start(definition) { [weak self] result in
            DispatchQueue.main.async { self?.finish(definition.id, runID: record.id, result: result) }
        }
        active[definition.id]?.operation = operation
    }
    private func finish(_ id: UUID, runID: UUID, result: ScriptResult) {
        guard let run = active[id], run.record.id == runID else { return }
        active.removeValue(forKey: id)
        var record = run.record
        record.duration = max(0, uptime() - run.uptime); record.exitCode = result.exitCode; record.signal = result.signal
        record.outcome = run.cancellation ?? result.failure ?? result.signal.map { "Signal \($0)" } ?? (result.exitCode == 0 ? "Success" : "Exit \(result.exitCode.map(String.init) ?? "unknown")")
        record.output = record.filePath == nil ? Data(result.output.prefix(65_536)) : Data()
        record.truncated = result.truncated || result.output.count > 65_536
        do {
            try store.update { state in
                state.history.removeAll { $0.id == runID }; state.history.insert(record, at: 0)
            }
            error = nil
        } catch { self.error = error.localizedDescription }
        if resetting && active.isEmpty {
            do { try finishReset() } catch { self.error = error.localizedDescription }
        }
        changed(); finishShutdownIfReady()
    }
    func cancel(_ id: UUID) {
        guard active[id] != nil else { return }
        active[id]?.cancellation = "Cancelled"; active[id]?.operation?.cancel(); changed()
    }
    func setSleeping(_ value: Bool) { sleeping = value; reconcile() }
    func setSessionActive(_ value: Bool) { sessionActive = value; reconcile() }
    func reschedule() { nextRuns.removeAll(); scheduledDefinitions.removeAll(); reconcile() }
    func reconcile() {
        timer?.cancel(); timer = nil
        guard available else { nextRuns.removeAll(); scheduledDefinitions.removeAll(); changed(); return }
        let eligible = state.scripts.filter { $0.enabled && $0.schedule != .manual && $0.validationError == nil }
        let ids = Set(eligible.map(\.id))
        nextRuns = nextRuns.filter { ids.contains($0.key) }; scheduledDefinitions = scheduledDefinitions.filter { ids.contains($0.key) }
        for definition in eligible where scheduledDefinitions[definition.id] != definition || nextRuns[definition.id] == nil {
            nextRuns[definition.id] = nextDate(for: definition, after: clock()); scheduledDefinitions[definition.id] = definition
        }
        armTimer(); changed()
    }
    func tick() {
        guard available else { return }
        let now = clock()
        for definition in state.scripts {
            guard let due = nextRuns[definition.id], due <= now else { continue }
            nextRuns[definition.id] = nextDate(for: definition, after: now)
            guard now.timeIntervalSince(due) < 5, !isRunning(definition.id) else { continue }
            do { try start(definition, scheduled: true) } catch { self.error = error.localizedDescription }
        }
        armTimer(); changed()
    }
    private func nextDate(for definition: ScriptDefinition, after now: Date) -> Date? {
        let calendar = calendar()
        guard let next = definition.schedule.next(after: now, calendar: calendar) else { return nil }
        if case .daily = definition.schedule, let last = state.lastDailyRuns[definition.id.uuidString], calendar.isDate(last, inSameDayAs: next) {
            return definition.schedule.next(after: next, calendar: calendar)
        }
        return next
    }
    private func armTimer() {
        timer?.cancel(); timer = nil
        guard automaticScheduling, available, let next = nextRuns.values.min() else { return }
        let work = DispatchWorkItem { [weak self] in self?.tick() }; timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, next.timeIntervalSince(clock())), execute: work)
    }
    func shutdown(completion: @escaping () -> Void = {}) {
        stopped = true; timer?.cancel(); timer = nil; nextRuns.removeAll(); scheduledDefinitions.removeAll()
        shutdownCompletions.append(completion)
        for id in Array(active.keys) { cancel(id) }
        changed(); finishShutdownIfReady()
    }
    private func finishShutdownIfReady() {
        guard stopped && active.isEmpty else { return }
        let callbacks = shutdownCompletions; shutdownCompletions.removeAll(); callbacks.forEach { $0() }
    }
    private func changed() { NotificationCenter.default.post(name: .scriptsChanged, object: self) }
    #if TESTING
    var hasTimerForTesting: Bool { timer != nil }
    #endif
}
