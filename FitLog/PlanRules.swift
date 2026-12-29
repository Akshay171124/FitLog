import Foundation

nonisolated struct Milestone: Equatable, Sendable {
    let weight: Double
    let dateKey: String
}

nonisolated enum SetupProblem: Equatable, Sendable {
    case under18, pregnant, lowBMI, noRoom, ageRange, heightRange, weightRange

    var message: String {
        switch self {
        case .under18: return "FitLog is for adults 18 and over."
        case .pregnant: return "FitLog’s plans aren’t made for pregnancy or breastfeeding. A doctor or midwife can help you plan."
        case .lowBMI: return "FitLog makes fat-loss plans, and losing more at your weight isn’t advised."
        case .noRoom: return "At your numbers, eating less isn’t advised. A doctor or dietitian can help you plan."
        case .ageRange: return "Enter an age from 18 to 80."
        case .heightRange: return "Enter a height from 130 to 220 cm."
        case .weightRange: return "Enter a weight from 35 to 250 kg."
        }
    }

    /// True when the person can't get a plan at all, as opposed to fixing a number.
    var isIneligible: Bool {
        switch self {
        case .under18, .pregnant, .lowBMI, .noRoom: return true
        case .ageRange, .heightRange, .weightRange: return false
        }
    }
}

/// The plan formulas. Pure; `.rounded()` is schoolbook rounding.
nonisolated enum PlanRules {
    private static func round10(_ x: Double) -> Double { (x / 10).rounded() * 10 }
    private static func round1(_ x: Double) -> Double { (x * 10).rounded() / 10 }
    private static func clamp(_ x: Double, _ f: PlanField) -> Double {
        min(max(x, f.range.lowerBound), f.range.upperBound)
    }

    static func restingBurn(_ a: AboutYou, weightKg: Double? = nil) -> Double {
        let kg = weightKg ?? a.weightKg
        return 10 * kg + 6.25 * a.heightCm - 5 * Double(a.age) + (a.sex == .male ? 5 : -161)
    }

    static func activityFactor(_ life: DailyLife, trainingDays: Int) -> Double {
        let bump = trainingDays >= 5 ? 2 : (trainingDays >= 2 ? 1 : 0)
        return [1.2, 1.375, 1.55, 1.725][min(3, life.level + bump)]
    }

    static func maintenance(_ a: AboutYou, trainingDays: Int, weightKg: Double? = nil) -> Double {
        restingBurn(a, weightKg: weightKg) * activityFactor(a.dailyLife, trainingDays: trainingDays)
    }

    static func floor(_ sex: Sex) -> Double { sex == .male ? 1500 : 1200 }

    static func targetKcal(maintenance: Double, sex: Sex) -> Double {
        clamp(round10(max(maintenance - 500, 0.75 * maintenance, floor(sex))), .kcal)
    }

    static func macros(kcal: Double, goalWeight: Double) -> (protein: Double, carbs: Double, fat: Double) {
        let protein = min(1.8 * goalWeight, 0.35 * kcal / 4).rounded()
        let fat = (0.25 * kcal / 9).rounded()
        let carbs = ((kcal - 4 * protein - 9 * fat) / 4).rounded()
        return (clamp(protein, .protein), clamp(carbs, .carbs), clamp(fat, .fat))
    }

    /// Kg a week.
    static func pace(maintenance: Double, target: Double) -> Double {
        (maintenance - target) * 7 / 7700
    }

    static func bmi(weightKg: Double, heightCm: Double) -> Double {
        let m = heightCm / 100
        return weightKg / (m * m)
    }

    static func suggestedGoal(_ a: AboutYou) -> Double {
        let m = a.heightCm / 100
        let kg = a.weightKg
        let goal: Double
        if bmi(weightKg: kg, heightCm: a.heightCm) > 23 {
            goal = max((23 * m * m).rounded(.down), (0.85 * kg).rounded(.up))
        } else {
            goal = max((0.95 * kg).rounded(.down), (20 * m * m).rounded(.up))
        }
        return min(goal, kg - 1)
    }

    static func goalRange(_ a: AboutYou) -> ClosedRange<Double> {
        let m = a.heightCm / 100
        let low = (18.5 * m * m).rounded(.up)
        return low ... max(low, a.weightKg - 1)
    }

    /// Not clamped to the plan's 8 to 52 weeks. Bounded to 1...1000 before it becomes an Int, so a huge
    /// typed goal or a tiny pace can't trap; anything over 52 already means more than a year.
    static func weeksNeeded(weightKg: Double, goal: Double, pace: Double) -> Int {
        guard pace > 0 else { return 52 }
        let weeks = ((weightKg - goal) / pace).rounded(.up)
        guard !weeks.isNaN else { return 52 }
        return Int(min(max(weeks, 1), 1000))
    }

    static func planWeeks(weightKg: Double, goal: Double, pace: Double) -> Int {
        min(max(weeksNeeded(weightKg: weightKg, goal: goal, pace: pace), 8), 52)
    }

    static func reachableIn52Weeks(weightKg: Double, pace: Double) -> Double {
        (weightKg - 52 * pace).rounded(.up)
    }

    static func problem(_ a: AboutYou, pregnant: Bool) -> SetupProblem? {
        if a.age < 18 { return .under18 }
        if a.age > 80 { return .ageRange }
        if !(130...220).contains(a.heightCm) { return .heightRange }
        if !(35...250).contains(a.weightKg) { return .weightRange }
        if pregnant { return .pregnant }
        if bmi(weightKg: a.weightKg, heightCm: a.heightCm) < 20 { return .lowBMI }
        // The room check runs before the training days are known. 2 is the smallest allowed,
        // and more days only add room, so nobody passes here and fails later.
        if maintenance(a, trainingDays: 2) - floor(a.sex) < 250 { return .noRoom }
        return nil
    }

    static func expectedWeight(_ plan: PersonalPlan, atStartOfWeek week: Int) -> Double? {
        guard let t = plan.setup?.timeline else { return nil }
        return max(plan.numbers.goalWeight, t.startWeight - t.pace * Double(week - 1))
    }

    static func dietBreakKcal(_ setup: PlanSetup, weightKg: Double) -> Double {
        let a = setup.answers.about
        let m = maintenance(a, trainingDays: setup.answers.training.days, weightKg: weightKg)
        return clamp(round10(m), .dietBreakKcal)
    }

    static func withKcal(_ numbers: PlanNumbers, kcal: Double) -> PlanNumbers {
        var n = numbers
        n.kcal = kcal
        let m = macros(kcal: kcal, goalWeight: n.goalWeight)
        n.protein = m.protein
        n.carbs = m.carbs
        n.fat = m.fat
        return n
    }

    /// Moves the daily and the reduced targets by `delta` kcal, each clamped to its range, with the macros
    /// worked out again for the new daily target. A cut never takes a target below `floor`; one already
    /// below it stays where it is.
    static func shiftedKcal(_ numbers: PlanNumbers, by delta: Double, floor: Double?) -> PlanNumbers {
        func moved(_ value: Double, _ field: PlanField) -> Double {
            let v = clamp(value + delta, field)
            guard delta < 0, let floor else { return v }
            return max(v, min(value, floor))
        }
        var n = withKcal(numbers, kcal: moved(numbers.kcal, .kcal))
        n.reducedKcal = moved(numbers.reducedKcal, .reducedKcal)
        return n
    }

    static func makePlan(_ answers: SetupAnswers, startKey: String) -> PersonalPlan {
        let about = answers.about
        let days = answers.training.days
        let goal = clamp(answers.goalWeight, .goalWeight)
        let maint = maintenance(about, trainingDays: days)
        let target = targetKcal(maintenance: maint, sex: about.sex)
        let pace = pace(maintenance: maint, target: target)
        let weeks = planWeeks(weightKg: about.weightKg, goal: goal, pace: pace)
        let timeline = PlanTimeline(startWeight: about.weightKg, pace: pace, weeks: weeks)
        let setup = PlanSetup(version: 1, answers: answers, timeline: timeline)

        let mac = macros(kcal: target, goalWeight: goal)
        let week13 = max(goal, about.weightKg - pace * 12)
        let reducedWeight = clamp(round1((about.weightKg + goal) / 2), .reducedKcalWeight)
        let reducedMaint = maintenance(about, trainingDays: days, weightKg: reducedWeight)

        let numbers = PlanNumbers(
            startKey: startKey,
            kcal: target,
            protein: mac.protein,
            carbs: mac.carbs,
            fat: mac.fat,
            goalWeight: goal,
            dietBreakKcal: dietBreakKcal(setup, weightKg: week13),
            reducedKcal: clamp(targetKcal(maintenance: reducedMaint, sex: about.sex), .reducedKcal),
            reducedKcalWeight: reducedWeight)
        return PersonalPlan(numbers: numbers, setup: setup, training: TrainingBuilder.build(answers.training), meals: nil)
    }

    static func nextMilestone(_ plan: PersonalPlan, asOf key: String) -> Milestone? {
        guard let t = plan.setup?.timeline else { return nil }
        var weeks = Array(stride(from: 4, to: t.weeks, by: 4))
        weeks.append(t.weeks)
        for w in weeks {
            let date = DayKit.add(plan.numbers.startKey, days: 7 * w - 1)
            if date >= key {
                let weight = round1(max(plan.numbers.goalWeight, t.startWeight - t.pace * Double(w)))
                return Milestone(weight: weight, dateKey: date)
            }
        }
        return nil
    }
}
