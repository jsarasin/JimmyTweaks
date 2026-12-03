import Foundation

struct TimelyIcon: Equatable {
    let id: String
    let title: String
    let aliases: [String]
}

/// Local vocabulary shared by the picker and automatic title matching. No network or model calls.
enum TimelyIcons {
    static let all: [TimelyIcon] = [
        .init(id: "wrench", title: "Wrench", aliases: ["repair", "fix", "mechanic", "plumbing", "spanner"]),
        .init(id: "hammer", title: "Hammer", aliases: ["carpentry", "nail", "build", "woodwork"]),
        .init(id: "screwdriver", title: "Screwdriver", aliases: ["screws", "assemble", "assembly"]),
        .init(id: "saw", title: "Saw", aliases: ["sawing", "cut wood", "cutting wood"]),
        .init(id: "drill", title: "Drill", aliases: ["drilling", "power tool"]),
        .init(id: "tape", title: "Tape Measure", aliases: ["measure", "measuring", "measurements"]),
        .init(id: "pliers", title: "Pliers", aliases: ["wire", "wiring", "electrical", "electrician"]),
        .init(id: "paint", title: "Paint Brush", aliases: ["paint", "painting", "decorate"]),
        .init(id: "ladder", title: "Ladder", aliases: ["roof", "roofing", "gutters"]),
        .init(id: "hardhat", title: "Hard Hat", aliases: ["construction", "site work", "safety"]),
        .init(id: "toolbox", title: "Toolbox", aliases: ["tools", "workshop", "maintenance"]),
        .init(id: "solder", title: "Soldering Iron", aliases: ["solder", "soldering", "electronics"]),
        .init(id: "novel", title: "Novel", aliases: ["read", "reading", "fiction", "novel book"]),
        .init(id: "textbook", title: "Textbook", aliases: ["study", "studying", "test", "exam", "learn", "learning", "homework"]),
        .init(id: "pen", title: "Writing Pen", aliases: ["write", "writing", "essay", "journal"]),
        .init(id: "pencil", title: "Drawing Pencil", aliases: ["draw", "drawing", "sketch", "sketching"]),
        .init(id: "notebook", title: "Notebook", aliases: ["notes", "note taking", "plan", "planning"]),
        .init(id: "calculator", title: "Calculator", aliases: ["math", "maths", "calculate", "accounting", "budget"]),
        .init(id: "backpack", title: "Backpack", aliases: ["school", "class", "college", "pack bag"]),
        .init(id: "music", title: "Music", aliases: ["listen", "listening", "song", "sing", "singing"]),
        .init(id: "headphones", title: "Headphones", aliases: ["podcast", "audiobook", "audio"]),
        .init(id: "guitar", title: "Guitar", aliases: ["instrument", "practice guitar", "play guitar"]),
        .init(id: "camera", title: "Camera", aliases: ["photo", "photography", "photos", "photograph"]),
        .init(id: "gamepad", title: "Game Controller", aliases: ["game", "gaming", "video games", "play games"]),
        .init(id: "puzzle", title: "Puzzle", aliases: ["jigsaw", "puzzles", "brain teaser"]),
        .init(id: "computer", title: "Computer", aliases: ["computer work", "work", "desktop", "office"]),
        .init(id: "code", title: "Coding", aliases: ["code", "coding", "vibe code", "vibe coding", "program", "programming", "develop"]),
        .init(id: "keyboard", title: "Keyboard", aliases: ["type", "typing", "data entry"]),
        .init(id: "mouse", title: "Mouse", aliases: ["browsing", "browse", "surf", "internet"]),
        .init(id: "terminal", title: "Terminal", aliases: ["shell", "command line", "scripts", "server"]),
        .init(id: "meeting", title: "Meeting", aliases: ["video call", "conference", "team", "zoom"]),
        .init(id: "email", title: "Email", aliases: ["mail", "inbox", "messages", "reply"]),
        .init(id: "research", title: "Research", aliases: ["search", "researching", "investigate", "look up"]),
        .init(id: "spreadsheet", title: "Spreadsheet", aliases: ["excel", "sheets", "spreadsheet work"]),
        .init(id: "design", title: "Design", aliases: ["graphic", "graphics", "layout", "illustration"]),
        .init(id: "backup", title: "Backup", aliases: ["back up", "files", "organize files", "sync"]),
        .init(id: "printer", title: "Printer", aliases: ["print", "printing", "scan", "paperwork"]),
        .init(id: "pan", title: "Cooking Pan", aliases: ["cook", "cooking", "fry", "dinner", "supper"]),
        .init(id: "eating", title: "Eating", aliases: ["eat", "meal", "lunch", "breakfast", "snack", "food"]),
        .init(id: "coffee", title: "Coffee", aliases: ["coffee break", "espresso", "caffeine"]),
        .init(id: "kettle", title: "Kettle", aliases: ["tea", "boil", "brew"]),
        .init(id: "baking", title: "Baking", aliases: ["bake", "bread", "cake", "cookies"]),
        .init(id: "chopping", title: "Chopping Board", aliases: ["meal prep", "chop", "vegetables", "prep food"]),
        .init(id: "groceries", title: "Groceries", aliases: ["shopping", "shop", "supermarket", "errands"]),
        .init(id: "dishes", title: "Washing Dishes", aliases: ["wash dishes", "dishwashing", "washing up", "dishwasher"]),
        .init(id: "spray", title: "Spray Bottle", aliases: ["clean", "cleaning", "wipe", "disinfect", "clean bathroom"]),
        .init(id: "laundry", title: "Washing Machine", aliases: ["laundry", "wash clothes", "washing clothes"]),
        .init(id: "clothesline", title: "Clothesline", aliases: ["hang clothes", "dry clothes", "drying", "clothes line", "clothline"]),
        .init(id: "vacuum", title: "Vacuum", aliases: ["vacuuming", "hoover", "carpet"]),
        .init(id: "broom", title: "Broom", aliases: ["sweep", "sweeping", "floor"]),
        .init(id: "trash", title: "Rubbish Bin", aliases: ["trash", "garbage", "rubbish", "recycling", "take out bins"]),
        .init(id: "bed", title: "Make the Bed", aliases: ["bedding", "make bed", "tidy bedroom"]),
        .init(id: "sewing", title: "Sewing", aliases: ["sew", "mend", "stitch", "knit", "knitting"]),
        .init(id: "iron", title: "Clothes Iron", aliases: ["ironing", "iron clothes", "press clothes"]),
        .init(id: "plant", title: "Houseplant", aliases: ["plants", "water plants", "gardening", "garden"]),
        .init(id: "dog", title: "Dog with Leash", aliases: ["walk dog", "dog walk", "walk the dog", "puppy", "dog walking"]),
        .init(id: "cat", title: "Cat", aliases: ["feed cat", "pet care", "litter", "kitten"]),
        .init(id: "walking", title: "Walking", aliases: ["walk", "stroll", "hike", "hiking", "fresh air"]),
        .init(id: "cycling", title: "Cycling", aliases: ["bike", "bicycle", "cycle", "biking"]),
        .init(id: "running", title: "Running", aliases: ["run", "jog", "jogging", "cardio"]),
        .init(id: "stretch", title: "Stretching", aliases: ["stretch", "mobility", "physio", "physiotherapy"]),
        .init(id: "weights", title: "Weights", aliases: ["gym", "workout", "exercise", "lift", "strength"]),
        .init(id: "yoga", title: "Yoga", aliases: ["pilates", "yoga practice"]),
        .init(id: "meditation", title: "Meditation", aliases: ["meditate", "mindfulness", "breathe", "breathing"]),
        .init(id: "water", title: "Water", aliases: ["hydrate", "hydration", "drink", "drink water"]),
        .init(id: "shower", title: "Shower", aliases: ["wash", "bath", "bathing", "showering"]),
        .init(id: "toothbrush", title: "Toothbrush", aliases: ["teeth", "brush teeth", "dental", "floss"]),
        .init(id: "medicine", title: "Medicine", aliases: ["medication", "pills", "vitamins", "take medicine"]),
        .init(id: "sleep", title: "Sleep", aliases: ["nap", "rest", "bedtime", "sleeping"]),
        .init(id: "phone", title: "Phone Receiver", aliases: ["call", "telephone", "phone call", "ring"]),
        .init(id: "break", title: "Break", aliases: ["pause", "relax", "downtime", "rest break"]),
        .init(id: "car", title: "Car", aliases: ["drive", "driving", "commute", "travel"]),
        .init(id: "mailbox", title: "Post", aliases: ["post office", "letters", "parcels", "postage"]),
        .init(id: "calendar", title: "Calendar", aliases: ["appointment", "appointments", "organize", "schedule"]),
        .init(id: "hair", title: "Hair Care", aliases: ["haircut", "comb", "groom", "grooming"]),
        .init(id: "mop", title: "Mop", aliases: ["mopping", "mop floor", "wash floor"]),
        .init(id: "window", title: "Window Cleaning", aliases: ["clean windows", "wash windows", "glass"]),
        .init(id: "basket", title: "Laundry Basket", aliases: ["fold clothes", "folding", "sort laundry"]),
        .init(id: "ruler", title: "Ruler", aliases: ["drafting", "technical drawing", "ruler work"]),
        .init(id: "clock", title: "Timer", aliases: ["task", "activity", "focus", "timer"])
    ]
    static func icon(_ id: String) -> TimelyIcon { all.first { $0.id == id } ?? all.last! }
    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }
    static func search(_ query: String) -> [TimelyIcon] {
        let words = normalized(query).split(separator: " ")
        return all.filter { icon in
            let text = normalized(([icon.title] + icon.aliases).joined(separator: " "))
            return words.allSatisfy { text.contains($0) }
        }
    }
    static func match(_ title: String) -> String? {
        let text = " " + normalized(title) + " "
        // Whole words avoid matching "tea" in "team"; longest phrases win, with stable catalog ties.
        var best: (Int, String)?
        for icon in all {
            for alias in [icon.title] + icon.aliases {
                let phrase = normalized(alias)
                if text.contains(" " + phrase + " "), best == nil || phrase.count > best!.0 { best = (phrase.count, icon.id) }
            }
        }
        return best?.1
    }
}

enum TimelyDuration {
    static let maximum = 999 * 3600 + 59 * 60 + 59
    private static let unitPattern = try! NSRegularExpression(pattern: "([0-9]+(?:\\.[0-9]+)?)[ \\t]*([hms])")
    static func parse(_ text: String) -> Int? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if input.contains(":") {
            let parts = input.split(separator: ":", omittingEmptySubsequences: false)
            guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
                  let hours = Int(parts[0]), let minutes = Int(parts[1]),
                  let seconds = parts.count == 3 ? Int(parts[2]) : 0,
                  (0...999).contains(hours), (0...59).contains(minutes), (0...59).contains(seconds) else { return nil }
            let total = hours * 3600 + minutes * 60 + seconds
            return total > 0 ? total : nil
        }
        let source = input as NSString
        let matches = unitPattern.matches(in: input, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return nil }
        var end = 0, previousUnit = 3601
        var total = Decimal(0)
        for match in matches {
            let separator = source.substring(with: NSRange(location: end, length: match.range.location - end)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard separator.isEmpty || (end > 0 && separator == ","),
                  let amount = Decimal(string: source.substring(with: match.range(at: 1)), locale: Locale(identifier: "en_US_POSIX")) else { return nil }
            let unit: Int
            switch source.substring(with: match.range(at: 2)) {
            case "h": unit = 3600
            case "m": unit = 60
            default: unit = 1
            }
            guard unit < previousUnit else { return nil }
            total += amount * Decimal(unit)
            guard !total.isNaN, total <= Decimal(maximum) else { return nil }
            previousUnit = unit; end = NSMaxRange(match.range)
        }
        guard end == source.length, total >= 1 else { return nil }
        let seconds = NSDecimalNumber(decimal: total).intValue
        return Decimal(seconds) == total ? seconds : nil
    }
    static func text(_ seconds: Int) -> String {
        let value = max(0, min(maximum, seconds))
        return String(format: "%02d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
    }
    static func description(_ seconds: Int) -> String {
        guard seconds > 0 else { return "0 sec" }
        let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
        return [(h, "hr"), (m, "min"), (s, "sec")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " ")
    }
}

struct TimelyStep: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var iconID = "clock"
    var manualIcon = false
    var seconds = 30 * 60
    var notificationSound = false
    enum CodingKeys: String, CodingKey { case id, title, iconID, manualIcon, seconds, notificationSound }
    init(id: UUID = UUID(), title: String = "", iconID: String = "clock", manualIcon: Bool = false, seconds: Int = 30 * 60, notificationSound: Bool = false) {
        self.id = id; self.title = title; self.iconID = iconID; self.manualIcon = manualIcon; self.seconds = seconds; self.notificationSound = notificationSound
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id); title = try values.decode(String.self, forKey: .title)
        iconID = try values.decode(String.self, forKey: .iconID); manualIcon = try values.decode(Bool.self, forKey: .manualIcon)
        seconds = try values.decode(Int.self, forKey: .seconds)
        notificationSound = try values.decodeIfPresent(Bool.self, forKey: .notificationSound) ?? false
    }
    mutating func setTitle(_ text: String) {
        title = text
        if !manualIcon { iconID = TimelyIcons.match(text) ?? "clock" }
    }
    var validationError: String? {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Give each activity a title." }
        if !(1...TimelyDuration.maximum).contains(seconds) { return "Each duration must be at least one second, up to 999:59:59." }
        return nil
    }
}

struct TimelySchedule: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var steps: [TimelyStep] = [TimelyStep()]
    var validationError: String? {
        if steps.isEmpty { return "Add at least one activity." }
        return steps.compactMap(\.validationError).first
    }
    var totalSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }
}

struct TimelyError: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

/// An elapsed-time sequence; sleeping and suspension are explicitly excluded by the owner.
struct TimelyRun {
    struct Continuation {
        let index: Int
        let remaining: TimeInterval
    }
    let schedule: TimelySchedule
    private(set) var index = 0
    private(set) var remaining: TimeInterval
    private var lastTime: TimeInterval
    private(set) var paused = false
    private(set) var continuation: Continuation?
    private(set) var totalSnoozedSeconds: TimeInterval = 0
    private(set) var totalPausedSeconds: TimeInterval = 0
    private var snoozedActivityID: UUID?
    private var activitySnoozedSeconds: TimeInterval = 0
    func snoozedSeconds(for activity: TimelyStep) -> TimeInterval {
        snoozedActivityID == activity.id ? activitySnoozedSeconds : 0
    }
    var finished: Bool { index >= schedule.steps.count }
    var current: TimelyStep? { finished ? nil : schedule.steps[index] }
    init(schedule: TimelySchedule, now: TimeInterval) {
        self.schedule = schedule; remaining = Double(schedule.steps.first?.seconds ?? 0); lastTime = now
    }
    /// Returns at most one transition: delayed ticks coalesce to the currently relevant task.
    mutating func advance(at now: TimeInterval) -> (TimelyStep, TimelyStep?)? {
        let elapsed = max(0, now - lastTime); lastTime = now
        if paused { totalPausedSeconds += elapsed; return nil }
        guard let previous = current else { return nil }
        if continuation != nil { recordSnooze(min(elapsed, max(0, remaining))) }
        remaining -= elapsed
        if remaining <= 0, let continuation {
            index = continuation.index; remaining += continuation.remaining
            self.continuation = nil
        }
        while remaining <= 0 && !finished {
            index += 1
            if let next = current { remaining += Double(next.seconds) }
        }
        if finished { remaining = 0 }
        return previous.id != current?.id ? (previous, current) : nil
    }
    mutating func setPaused(_ value: Bool, at now: TimeInterval) {
        if paused { totalPausedSeconds += max(0, now - lastTime) }
        paused = value; lastTime = now
    }
    private mutating func recordSnooze(_ seconds: TimeInterval) {
        totalSnoozedSeconds += seconds; activitySnoozedSeconds += seconds
    }
    /// Hold the finished activity for extra time without changing any activity durations.
    /// Keep the continuation's progress, including coalesced or partially elapsed activities.
    @discardableResult mutating func snooze(previous: TimelyStep, seconds: Int, at now: TimeInterval) -> Bool {
        guard seconds > 0, continuation == nil,
              let previousIndex = schedule.steps.firstIndex(where: { $0.id == previous.id }), previousIndex < index else { return false }
        if snoozedActivityID != previous.id { snoozedActivityID = previous.id; activitySnoozedSeconds = 0 }
        continuation = Continuation(index: index, remaining: remaining)
        index = previousIndex; remaining = Double(seconds); lastTime = now
        return true
    }
    mutating func skip(at now: TimeInterval) -> (TimelyStep, TimelyStep?)? {
        guard let previous = current else { return nil }
        let elapsed = max(0, now - lastTime)
        if paused { totalPausedSeconds += elapsed }
        else if continuation != nil { recordSnooze(min(elapsed, max(0, remaining))) }
        if let continuation {
            index = continuation.index; remaining = continuation.remaining; self.continuation = nil
        } else {
            index += 1; remaining = Double(current?.seconds ?? 0)
        }
        lastTime = now
        return (previous, current)
    }
}

/// Wall-clock estimates derived from the elapsed-time run, never used to drive playback.
struct TimelyTimeline {
    enum Phase { case past, current, upcoming }
    struct Activity {
        let step: TimelyStep
        let phase: Phase
        let startsAt: Date?
        let endsAt: Date?
    }
    let activities: [Activity]
    let completion: Date?
    let paused: Bool

    init(run: TimelyRun, at date: Date) {
        paused = run.paused
        var nextStart = date
        activities = run.schedule.steps.enumerated().map { index, step in
            guard index >= run.index,
                  !(index > run.index && index < (run.continuation?.index ?? run.index)) else {
                return Activity(step: step, phase: .past, startsAt: nil, endsAt: nil)
            }
            let current = index == run.index
            let duration: TimeInterval
            if let continuation = run.continuation, index == continuation.index { duration = continuation.remaining }
            else { duration = Double(step.seconds) }
            let end = nextStart.addingTimeInterval(current ? run.remaining : duration)
            defer { nextStart = end }
            return Activity(step: step, phase: current ? .current : .upcoming, startsAt: nextStart, endsAt: end)
        }
        completion = run.finished ? nil : nextStart
    }
}

enum TimelyClockTime {
    static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
    /// Include a date when the activity falls on another day; clock times omit seconds.
    static func text(_ date: Date, relativeTo now: Date = Date()) -> String {
        guard !Calendar.current.isDate(date, inSameDayAs: now) else { return time(date) }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "\(formatter.string(from: date)), \(time(date))"
    }
}
