import Foundation

struct BedtimeNagSettings: Codable, Equatable {
    var intervalMinutes = 30
    var cutoffMinutes = 5 * 60
    var soundEnabled = true
    var isValid: Bool { (1...180).contains(intervalMinutes) && (0..<1440).contains(cutoffMinutes) }
}

/// A single night, driven by wall time rather than Timely's elapsed-time schedule.
struct BedtimeNagSession: Codable, Equatable {
    let id: UUID
    let startedAt: Date
    var cutoff: Date
    var nextReminder: Date
    var snoozedUntil: Date?

    init(now: Date, settings: BedtimeNagSettings, calendar: Calendar) {
        id = UUID(); startedAt = now
        cutoff = Self.deadline(after: now, minutes: settings.cutoffMinutes, calendar: calendar)
        nextReminder = now
    }
    static func deadline(after start: Date, minutes: Int, calendar: Calendar) -> Date {
        // Calendar matching handles missing/repeated local times at DST transitions.
        calendar.nextDate(after: start, matching: DateComponents(hour: minutes / 60, minute: minutes % 60, second: 0),
                          matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)!
    }
    var isValid: Bool {
        cutoff > startedAt && cutoff.timeIntervalSince(startedAt) <= 26 * 3600 &&
        nextReminder >= startedAt && nextReminder <= cutoff &&
        (snoozedUntil == nil || (snoozedUntil! >= startedAt && snoozedUntil! <= cutoff))
    }
    mutating func delivered(at now: Date, settings: BedtimeNagSettings) {
        snoozedUntil = nil
        nextReminder = min(cutoff, now.addingTimeInterval(Double(settings.intervalMinutes * 60)))
    }
    mutating func snooze(minutes: Int, at now: Date) {
        nextReminder = min(cutoff, now.addingTimeInterval(Double(minutes * 60)))
        snoozedUntil = nextReminder
    }
    mutating func updateInterval(at now: Date, settings: BedtimeNagSettings) {
        nextReminder = min(cutoff, max(snoozedUntil ?? now, now.addingTimeInterval(Double(settings.intervalMinutes * 60))))
    }
}

/// A shuffle bag exhausts the library before repeating, including at bag boundaries.
struct BedtimeShuffleBag<Value: Equatable> {
    private var remaining: [Value] = []
    private var last: Value?
    mutating func next(from values: [Value]) -> Value {
        precondition(!values.isEmpty)
        if remaining.isEmpty {
            remaining = values.shuffled()
            if remaining.count > 1, remaining.last == last { remaining.swapAt(0, remaining.count - 1) }
        }
        let value = remaining.removeLast(); last = value; return value
    }
}
