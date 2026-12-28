import Foundation

// The targets, meals and training split this app is built around.
enum Plan {
    /// Day 1, a Monday. Plan weeks count in 7-day blocks from here, so they run Monday to Sunday.
    nonisolated static var startKey: String { ActivePlan.shared.current.startKey }
    static let waterGoal = 10

    // Personal numbers. At launch they are the build values from the git-ignored
    // Config/Personal.xcconfig (neutral placeholders otherwise, because the repo is public).
    // A signed-in account can replace them at run time through `ActivePlan`.
    nonisolated static var kcal: Double { ActivePlan.shared.current.kcal }
    nonisolated static var protein: Double { ActivePlan.shared.current.protein }
    nonisolated static var carbs: Double { ActivePlan.shared.current.carbs }
    nonisolated static var fat: Double { ActivePlan.shared.current.fat }
    nonisolated static var goalWeight: Double { ActivePlan.shared.current.goalWeight }
    /// Week 13 target: eat at maintenance.
    nonisolated static var dietBreakKcal: Double { ActivePlan.shared.current.dietBreakKcal }
    /// Target once the 7-day average is at or below `reducedKcalWeight`.
    nonisolated static var reducedKcal: Double { ActivePlan.shared.current.reducedKcal }
    nonisolated static var reducedKcalWeight: Double { ActivePlan.shared.current.reducedKcalWeight }
}

/// Reads a plan number the build put in Info.plist (from Config/Personal.xcconfig).
/// A missing, unset or out-of-range value falls back to the placeholder.
nonisolated enum PlanSetting {
    static let keys = ["FitLogKcal", "FitLogProtein", "FitLogCarbs", "FitLogFat", "FitLogGoalWeight",
                       "FitLogDietBreakKcal", "FitLogReducedKcal", "FitLogReducedKcalWeight"]

    static func number(_ key: String, default fallback: Double, range: ClosedRange<Double>) -> Double {
        parse(Bundle.main.object(forInfoDictionaryKey: key), default: fallback, range: range)
    }

    static func parse(_ raw: Any?, default fallback: Double, range: ClosedRange<Double>) -> Double {
        guard let text = raw as? String,
              let value = Double(text.trimmingCharacters(in: .whitespaces)),
              range.contains(value) else { return fallback }
        return value
    }
}

nonisolated struct Macros: Equatable, Sendable {
    var kcal: Double = 0
    var p: Double = 0
    var c: Double = 0
    var f: Double = 0

    static func + (a: Macros, b: Macros) -> Macros {
        Macros(kcal: a.kcal + b.kcal, p: a.p + b.p, c: a.c + b.c, f: a.f + b.f)
    }

    func scaled(_ q: Double) -> Macros {
        Macros(kcal: kcal * q, p: p * q, c: c * q, f: f * q)
    }
}

// MARK: Food

struct MealOption: Identifiable {
    let id: String
    let name: String
    let macros: Macros
    // Display-only name for the meal tiles. Never saved.
    let short: String
}

struct MealSlot: Identifiable {
    let id: String
    let label: String
    let letter: String
    let options: [MealOption]
}

let mealSlots: [MealSlot] = [
    MealSlot(id: "breakfast", label: "Breakfast", letter: "B", options: [
        MealOption(id: "A", name: "Moong dal paneer chilla", macros: Macros(kcal: 600, p: 38, c: 61, f: 22), short: "Moong dal chilla"),
        MealOption(id: "B", name: "Sprout chaat and hung curd", macros: Macros(kcal: 575, p: 42, c: 64, f: 16), short: "Sprout chaat"),
        MealOption(id: "C", name: "Masala oats with soya", macros: Macros(kcal: 535, p: 34, c: 66, f: 15), short: "Masala oats")
    ]),
    MealSlot(id: "lunch", label: "Lunch", letter: "L", options: [
        MealOption(id: "A", name: "Gujarati thali with soya shaak", macros: Macros(kcal: 740, p: 50, c: 105, f: 14), short: "Gujarati thali"),
        MealOption(id: "B", name: "Rajma-soya and rice", macros: Macros(kcal: 740, p: 45, c: 112, f: 12), short: "Rajma-soya rice"),
        MealOption(id: "C", name: "Khichdi, kadhi and sprouts", macros: Macros(kcal: 765, p: 39, c: 115, f: 16), short: "Khichdi, kadhi")
    ]),
    MealSlot(id: "dinner", label: "Dinner", letter: "D", options: [
        MealOption(id: "A", name: "Tofu bhurji and rotis", macros: Macros(kcal: 595, p: 38, c: 65, f: 22), short: "Tofu bhurji"),
        MealOption(id: "B", name: "Palak paneer and rotis", macros: Macros(kcal: 640, p: 36, c: 67, f: 27), short: "Palak paneer"),
        MealOption(id: "C", name: "Soya veg pulao and raita", macros: Macros(kcal: 605, p: 38, c: 84, f: 12), short: "Soya pulao")
    ])
]

struct QuickExtra: Identifiable {
    let name: String
    let macros: Macros
    var id: String { name }
}

let quickExtras: [QuickExtra] = [
    QuickExtra(name: "Chai, no sugar", macros: Macros(kcal: 50, p: 3, c: 5, f: 2)),
    QuickExtra(name: "Chai with sugar", macros: Macros(kcal: 90, p: 3, c: 15, f: 2)),
    QuickExtra(name: "Extra roti", macros: Macros(kcal: 100, p: 3.5, c: 21, f: 0.6)),
    QuickExtra(name: "Banana", macros: Macros(kcal: 105, p: 1.3, c: 27, f: 0.4)),
    QuickExtra(name: "Apple", macros: Macros(kcal: 95, p: 0.5, c: 25, f: 0.3)),
    QuickExtra(name: "Roasted chana, 30 g", macros: Macros(kcal: 110, p: 6, c: 17, f: 2)),
    QuickExtra(name: "Whey, 1 scoop", macros: Macros(kcal: 120, p: 24, c: 3, f: 1.5))
]

struct PortionChoice: Identifiable {
    let value: Double
    let label: String
    var id: Double { value }
}

let portionChoices: [PortionChoice] = [
    PortionChoice(value: 0.75, label: "¾ portion"),
    PortionChoice(value: 1, label: "Full portion"),
    PortionChoice(value: 1.25, label: "1¼ portions"),
    PortionChoice(value: 1.5, label: "1½ portions")
]

// MARK: Training

enum SessionKind {
    case lift, walk, cardio, rest
}

struct Exercise: Identifiable {
    let id: String
    let name: String
    let sets: Int
    let reps: String
    let rest: String
    var load: Bool = true
    var timed: Bool = false
}

struct TrainingSession {
    let key: String
    let name: String
    let kind: SessionKind
    var exercises: [Exercise] = []
}

let sessionList: [TrainingSession] = [
    TrainingSession(key: "lowerA", name: "Lower A: squat focus", kind: .lift, exercises: [
        Exercise(id: "gsq", name: "Goblet squat", sets: 3, reps: "8-10", rest: "Rest 2 min"),
        Exercise(id: "drdl", name: "Dumbbell Romanian deadlift", sets: 3, reps: "10-12", rest: "Rest 90 sec"),
        Exercise(id: "rlunge", name: "Reverse lunge", sets: 2, reps: "8 each leg", rest: "Rest 90 sec"),
        Exercise(id: "lcurl", name: "Leg curl machine", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
        Exercise(id: "calf", name: "Standing calf raise", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
        Exercise(id: "deadbug", name: "Dead bug", sets: 3, reps: "8 each side", rest: "Rest 45 sec", load: false)
    ]),
    TrainingSession(key: "upperA", name: "Upper A: horizontal push and pull", kind: .lift, exercises: [
        Exercise(id: "dbbench", name: "Dumbbell bench press", sets: 3, reps: "8-10", rest: "Rest 2 min"),
        Exercise(id: "cablerow", name: "Seated cable row", sets: 3, reps: "10-12", rest: "Rest 90 sec"),
        Exercise(id: "incdb", name: "Incline dumbbell press", sets: 2, reps: "10-12", rest: "Rest 90 sec"),
        Exercise(id: "dbrow", name: "One-arm dumbbell row", sets: 2, reps: "10 each", rest: "Rest 60 sec"),
        Exercise(id: "facepull", name: "Cable face pull", sets: 2, reps: "15", rest: "Rest 60 sec"),
        Exercise(id: "pushdown", name: "Triceps pushdown", sets: 2, reps: "12", rest: "Superset with the curl"),
        Exercise(id: "dbcurl", name: "Dumbbell curl", sets: 2, reps: "12", rest: "Rest 60 sec after both")
    ]),
    TrainingSession(key: "lowerB", name: "Lower B: hip and glute focus", kind: .lift, exercises: [
        Exercise(id: "legpress", name: "Leg press", sets: 3, reps: "10-12", rest: "Rest 2 min"),
        Exercise(id: "hipthrust", name: "Hip thrust", sets: 3, reps: "10-12", rest: "Rest 90 sec"),
        Exercise(id: "backext", name: "45° back extension", sets: 3, reps: "12", rest: "Rest 90 sec"),
        Exercise(id: "stepup", name: "Dumbbell step-up", sets: 2, reps: "10 each leg", rest: "Rest 90 sec"),
        Exercise(id: "legext", name: "Leg extension", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
        Exercise(id: "sideplank", name: "Side plank", sets: 3, reps: "20-30 sec each side", rest: "Rest 45 sec", load: false, timed: true)
    ]),
    TrainingSession(key: "upperB", name: "Upper B: vertical push and pull", kind: .lift, exercises: [
        Exercise(id: "pulldown", name: "Lat pulldown", sets: 3, reps: "8-10", rest: "Rest 2 min"),
        Exercise(id: "dbohp", name: "Seated dumbbell shoulder press", sets: 3, reps: "8-10", rest: "Rest 2 min"),
        Exercise(id: "chestpress", name: "Machine chest press", sets: 2, reps: "10-12", rest: "Rest 90 sec"),
        Exercise(id: "csrow", name: "Chest-supported row", sets: 2, reps: "10-12", rest: "Rest 90 sec"),
        Exercise(id: "latraise", name: "Dumbbell lateral raise", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
        Exercise(id: "hammer", name: "Hammer curl", sets: 2, reps: "12", rest: "Superset with the extension"),
        Exercise(id: "ohext", name: "Overhead dumbbell triceps extension", sets: 2, reps: "12", rest: "Rest 60 sec after both")
    ]),
    TrainingSession(key: "walk", name: "Rest day: walk and mobility", kind: .walk),
    TrainingSession(key: "cardio", name: "Zone 2 cardio, 30 to 40 min", kind: .cardio),
    TrainingSession(key: "rest", name: "Full rest", kind: .rest)
]

// Index 0 is Sunday.
let weekdayPlan = ["rest", "lowerA", "upperA", "walk", "lowerB", "upperB", "cardio"]

func sessionFor(_ key: String) -> TrainingSession {
    sessionList.first { $0.key == key } ?? sessionList[sessionList.count - 1]
}

// MARK: Dates and phases

enum DayKit {
    nonisolated static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    nonisolated static func keyFor(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    nonisolated static func dateFor(_ key: String) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        var dc = DateComponents()
        dc.year = parts[0]
        dc.month = parts[1]
        dc.day = parts[2]
        dc.hour = 12
        return calendar.date(from: dc) ?? Date()
    }

    nonisolated static func add(_ key: String, days n: Int) -> String {
        let d = dateFor(key)
        return keyFor(calendar.date(byAdding: .day, value: n, to: d) ?? d)
    }

    nonisolated static func diff(_ a: String, _ b: String) -> Int {
        calendar.dateComponents([.day], from: dateFor(a), to: dateFor(b)).day ?? 0
    }

    static var today: String { keyFor(Date()) }
    static var latest: String { max(today, Plan.startKey) }

    /// The window of dates a log can hold, whatever the plan start is.
    nonisolated static let earliestKey = "2025-12-28"
    nonisolated static let latestKey = "2036-12-31"

    // A real yyyy-MM-dd date inside the window above.
    // Restore rejects any other key, so a bad date can’t freeze the weekly table.
    nonisolated static func isValidKey(_ key: String) -> Bool {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard key.count == 10, parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return false }
        guard keyFor(dateFor(key)) == key else { return false }
        return key >= earliestKey && key <= latestKey
    }

    // The last plan week a valid key can fall in.
    static var maxWeek: Int { (5 * 365 - 1) / 7 + 1 }

    static func dayNumber(_ key: String) -> Int { diff(Plan.startKey, key) + 1 }

    static func week(_ key: String) -> Int {
        let d = diff(Plan.startKey, key)
        return Int((Double(d) / 7).rounded(.down)) + 1
    }

    static func plannedSession(_ key: String) -> String {
        let weekday = calendar.component(.weekday, from: dateFor(key)) // 1 is Sunday
        return weekdayPlan[max(0, weekday - 1) % 7]
    }

    static func longDate(_ key: String) -> String {
        dateFor(key).formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    static func shortDate(_ key: String) -> String {
        dateFor(key).formatted(.dateTime.month(.abbreviated).day())
    }

    static func phaseText(_ w: Int) -> String {
        if w <= 2 { return "Learn phase: 2 sets of everything, light weights, 3 to 4 reps in the tank." }
        if w <= 12 { return "Build phase: full sets, 2 to 3 reps in the tank. Add weight once you hit the top of the range." }
        if w == 13 { return "Deload week: same weights, half the sets. It’s also your diet-break week." }
        return "Push phase: a 4th set on each day’s first exercise, 1 to 2 reps in the tank on main lifts."
    }

    static func setCount(_ base: Int, index: Int, week w: Int) -> Int {
        if w <= 2 { return 2 }
        if w == 13 { return max(1, Int((Double(base) / 2).rounded(.up))) }
        if w >= 14 && index == 0 { return base + 1 }
        return base
    }

    static func topOf(_ reps: String) -> Int? {
        let nums = reps.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        if reps.contains("-") && nums.count >= 2 { return nums[1] }
        return nums.first
    }
}

// MARK: Headlines

enum Copy {
    static func trainingHeadline(_ sessionKey: String) -> String {
        switch sessionKey {
        case "lowerA": return "Lower A. Squat day!"
        case "upperA": return "Upper A. Push and pull!"
        case "lowerB": return "Lower B. Glute day!"
        case "upperB": return "Upper B. Pull-down day!"
        case "walk": return "Walk and stretch day"
        case "cardio": return "Cardio day. Get moving!"
        default: return "Rest day. Recharge."
        }
    }

    static func trendHeadline(_ t: Trend) -> String {
        switch t {
        case .early: return "Keep logging 💪"
        case .behind: return "Keep going. Small steps add up."
        case .onTrack: return "You’re on track 🚀"
        case .ahead: return "Ahead of plan. Make sure you eat enough."
        }
    }

    static func phaseName(_ week: Int) -> String {
        if week <= 2 { return "Learn" }
        if week <= 12 { return "Build" }
        if week == 13 { return "Deload" }
        return "Push"
    }
}

// MARK: Formatting

func fmt(_ v: Double) -> String {
    guard v.isFinite else { return "0" }
    let r = v.rounded()
    if let i = Int(exactly: r) { return i.formatted() }
    return r.formatted(.number.precision(.fractionLength(0)))
}

func fmt1(_ v: Double) -> String {
    guard v.isFinite else { return "0" }
    return v.formatted(.number.precision(.fractionLength(0...1)))
}

// "+0.5", "−0.4" or "0": changes under 0.05 show without a sign.
func signed1(_ v: Double) -> String {
    let sign = v > 0.04 ? "+" : (v < -0.04 ? "−" : "")
    return sign + fmt1(abs(v))
}

func signedKg(_ v: Double) -> String {
    signed1(v) + " kg"
}

func average(_ xs: [Double]) -> Double {
    xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count)
}
