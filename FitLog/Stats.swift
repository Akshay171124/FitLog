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

nonisolated enum Adjustment: Equatable, Sendable {
    case eatLess(kcal: Double), eatMore(kcal: Double), moreSteps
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

    // The earliest weigh-in on or after the plan’s start.
    static func firstWeighIn(_ days: [String: DayLog], from startKey: String) -> (date: String, weight: Double)? {
        days.values
            .filter { ($0.weight ?? 0) > 0 && $0.date >= startKey }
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

    // Compares the 7-day average with the person’s pace band.
    static func trend(_ days: [String: DayLog], asOf key: String, plan: PersonalPlan) -> Trend {
        guard let first = firstWeighIn(days, from: plan.numbers.startKey), first.date <= key,
              let avg = rollingAvg(days, key) else { return .early }
        let span = DayKit.diff(first.date, key)
        if span < 14 { return .early }
        let weeks = Double(span) / 7
        let lost = first.weight - avg
        let eps = 1e-9
        let band = plan.trendBand
        if lost < band.lowerBound * weeks - eps { return .behind }
        if lost > band.upperBound * weeks + eps { return .ahead }
        return .onTrack
    }

    static func weightProgress(_ days: [String: DayLog], asOf key: String, plan: PersonalPlan) -> WeightProgress? {
        guard let first = firstWeighIn(days, from: plan.numbers.startKey), first.date <= key,
              let avg = latestAvg(days, asOf: key) else { return nil }
        let total = first.weight - plan.numbers.goalWeight
        let lost = first.weight - avg
        return WeightProgress(total: total, lost: lost, toGo: total - lost)
    }

    static func kcalTarget(_ days: [String: DayLog], _ key: String, plan: PersonalPlan) -> (value: Double, note: String?) {
        let n = plan.numbers
        let week = plan.week(key)
        if plan.phases.isDeload(week) {
            let value: Double
            if let setup = plan.setup {
                let weekStart = DayKit.add(n.startKey, days: (week - 1) * 7)
                let w = rollingAvg(days, DayKit.add(weekStart, days: -1))
                    ?? PlanRules.expectedWeight(plan, atStartOfWeek: week) ?? setup.timeline.startWeight
                value = PlanRules.dietBreakKcal(setup, weightKg: w)
            } else {
                value = n.dietBreakKcal
            }
            return (value, "Diet-break week: eat at maintenance, about \(fmt(value)) kcal.")
        }
        if let a = rollingAvg(days, key), a <= n.reducedKcalWeight {
            return (n.reducedKcal, "Target is now \(fmt(n.reducedKcal)) kcal because your 7-day average is \(fmt1(n.reducedKcalWeight)) kg or less.")
        }
        return (n.kcal, nil)
    }

    // A suggestion from the weekly averages, Monday to Sunday. Only from week 5, never across a diet-break week.
    // After a suggestion was accepted in `acceptedWeek`, none until the 4 weeks it reads all come after that week.
    static func adjustment(_ days: [String: DayLog], asOf key: String, plan: PersonalPlan,
                           acceptedWeek: Int? = nil) -> Adjustment? {
        guard let setup = plan.setup else { return nil }
        let c = plan.week(key)
        guard c >= 5 else { return nil }
        if let acceptedWeek, c - 5 < acceptedWeek { return nil }   // c < acceptedWeek + 5, without overflow
        var sums: [Int: (total: Double, count: Int)] = [:]
        for d in days.values {
            guard let w = d.weight, w > 0 else { continue }
            let wk = plan.week(d.date)
            guard wk >= c - 4 && wk < c else { continue }
            let old = sums[wk] ?? (0, 0)
            sums[wk] = (old.total + w, old.count + 1)
        }
        func avgs(_ range: ClosedRange<Int>) -> [Double]? {
            let xs = range.compactMap { wk in sums[wk].map { $0.total / Double($0.count) } }
            guard xs.count == range.count, !range.contains(where: { plan.phases.isDeload($0) }) else { return nil }
            return xs
        }
        func drops(_ xs: [Double]) -> [Double] { zip(xs, xs.dropFirst()).map { $0 - $1 } }
        let kcal = plan.numbers.kcal
        if let xs = avgs((c - 3)...(c - 1)), drops(xs).allSatisfy({ $0 > 1.0 }) {
            return .eatMore(kcal: kcal + 100)
        }
        if let xs = avgs((c - 4)...(c - 1)), drops(xs).allSatisfy({ $0 < setup.timeline.pace / 2 }) {
            let less = kcal - 100
            return less < PlanRules.floor(setup.answers.about.sex) ? .moreSteps : .eatLess(kcal: less)
        }
        return nil
    }

    // Tap glass k (1 to 10). Tapping the last filled glass empties it.
    static func waterAfterTap(glass k: Int, current: Int) -> Int {
        if current > 10 { return k }
        return current == k ? k - 1 : k
    }
}
