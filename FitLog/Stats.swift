import Foundation

// Numbers worked out from the saved days. Pure functions, so they can be tested
// without touching the log file. Store forwards to these.

enum Trend: Equatable, Sendable {
    case early, behind, onTrack, ahead
}

struct WeightProgress: Equatable, Sendable {
    let total: Double
    let lost: Double
    let toGo: Double

    // A gain only counts once it shows as at least 0.1 kg.
    var gained: Bool { (-lost * 10).rounded() >= 1 }
}

enum Stats {
    static func rollingAvg(_ days: [String: DayLog], _ key: String) -> Double? {
        let from = DayKit.add(key, days: -6)
        let xs = days.values
            .filter { $0.date >= from && $0.date <= key }
            .compactMap { $0.weight }
            .filter { $0 > 0 }
        return xs.isEmpty ? nil : average(xs)
    }

    // Today’s 7-day average, or after a week without weighing in, the average at the last weigh-in.
    static func latestAvg(_ days: [String: DayLog], asOf key: String) -> Double? {
        if let avg = rollingAvg(days, key) { return avg }
        let last = days.values
            .filter { $0.date <= key && ($0.weight ?? 0) > 0 }
            .max { $0.date < $1.date }
        return last.flatMap { rollingAvg(days, $0.date) }
    }

    static func firstWeighIn(_ days: [String: DayLog]) -> (date: String, weight: Double)? {
        days.values
            .filter { ($0.weight ?? 0) > 0 }
            .min { $0.date < $1.date }
            .map { ($0.date, $0.weight ?? 0) }
    }

    static func daysLogged(_ days: [String: DayLog], through key: String) -> Int {
        days.values.filter { $0.date >= Plan.startKey && $0.date <= key && $0.hasFood }.count
    }

    static func workoutsDone(_ days: [String: DayLog], through key: String) -> Int {
        days.values.filter { d in
            d.date <= key && d.workout.done
                && sessionFor(d.workout.session ?? DayKit.plannedSession(d.date)).kind == .lift
        }.count
    }

    // An exercise is done when every planned set for the day has reps.
    static func exercisesDone(_ day: DayLog) -> (done: Int, total: Int) {
        let session = sessionFor(day.workout.session ?? DayKit.plannedSession(day.date))
        guard session.kind == .lift else { return (0, 0) }
        let phase = DayKit.phase(DayKit.week(day.date))
        var done = 0
        for (i, ex) in session.exercises.enumerated() {
            if isExerciseDone(day, exercise: ex, planned: DayKit.setCount(ex.sets, index: i, phase: phase)) {
                done += 1
            }
        }
        return (done, session.exercises.count)
    }

    static func isExerciseDone(_ day: DayLog, exercise: Exercise, planned: Int) -> Bool {
        let sets = day.workout.sets[exercise.id] ?? []
        return sets.count >= planned && sets.prefix(planned).allSatisfy { $0.r != nil }
    }

    // Compares the 7-day average with the plan’s 0.35 to 0.5 kg a week.
    static func trend(_ days: [String: DayLog], asOf key: String) -> Trend {
        guard let first = firstWeighIn(days), first.date <= key, let avg = rollingAvg(days, key) else { return .early }
        let span = DayKit.diff(first.date, key)
        if span < 14 { return .early }
        let weeks = Double(span) / 7
        let lost = first.weight - avg
        let eps = 1e-9
        if lost < 0.35 * weeks - eps { return .behind }
        if lost > 0.5 * weeks + eps { return .ahead }
        return .onTrack
    }

    static func weightProgress(_ days: [String: DayLog], asOf key: String) -> WeightProgress? {
        guard let first = firstWeighIn(days), first.date <= key, let avg = latestAvg(days, asOf: key) else { return nil }
        let total = first.weight - Plan.goalWeight
        let lost = first.weight - avg
        return WeightProgress(total: total, lost: lost, toGo: total - lost)
    }

    // Tap glass k (1 to 10). Tapping the last filled glass empties it.
    static func waterAfterTap(glass k: Int, current: Int) -> Int {
        if current > 10 { return k }
        return current == k ? k - 1 : k
    }
}
