import Foundation

// Pure rules behind the setup screens. The plan formulas themselves are in PlanRules.

nonisolated extension SetupStep {
    /// The position in the flow; About you is 0.
    var order: Int { SetupStep.allCases.firstIndex(of: self) ?? 0 }

    /// The screen after this one. The review screen is the last.
    var next: SetupStep {
        let all = SetupStep.allCases
        return all[min(order + 1, all.count - 1)]
    }

    /// The navigation path that shows this screen, with About you as the root.
    var path: [SetupStep] {
        SetupStep.allCases.filter { $0 != .about && $0.order <= order }
    }
}

nonisolated extension SetupDraft {
    /// The screen to reopen on: the saved step, or the first screen whose answers are missing if that comes sooner.
    var resumeStep: SetupStep {
        let reachable: SetupStep
        if about == nil {
            reachable = .about
        } else if goalWeight == nil {
            reachable = .goal
        } else if training == nil {
            reachable = .training
        } else if answers == nil {
            reachable = .food
        } else {
            reachable = .review
        }
        return step.order <= reachable.order ? step : reachable
    }
}

nonisolated enum SetupFlowRules {
    /// A new draft’s food answers: no diet yet, comfortable cook, 30 minutes, moderate budget, 3 meals.
    static var newFood: FoodAnswers {
        var f = FoodAnswers.defaults
        f.cookMinutes = 30
        return f
    }

    /// The weight to prefill: the draft’s typed weight, else the hint (a 7-day average) rounded to 0.1 kg.
    static func prefillWeight(hint: Double?, draft: AboutYou?) -> Double? {
        if let draft { return draft.weightKg }
        return roundedWeight(hint)
    }

    /// A 7-day average rounded to 0.1 kg, as setup shows it.
    static func roundedWeight(_ kg: Double?) -> Double? {
        guard let kg, kg.isFinite else { return nil }
        return (kg * 10).rounded() / 10
    }

    /// The About you answers, or nil until every field has a value.
    /// The age is bounded before it becomes an Int, so a huge typed number can’t trap.
    static func about(sex: Sex?, age: Double?, heightCm: Double?, weightKg: Double?,
                      dailyLife: DailyLife?) -> AboutYou? {
        guard let sex, let age, let heightCm, let weightKg, let dailyLife else { return nil }
        return AboutYou(sex: sex, age: Int(min(max(age, 0), 200)), heightCm: heightCm,
                        weightKg: weightKg, dailyLife: dailyLife)
    }

    /// The problem to show on About you. Pregnancy only counts for women, since the toggle only shows for them.
    static func problem(_ about: AboutYou, pregnant: Bool) -> SetupProblem? {
        PlanRules.problem(about, pregnant: pregnant && about.sex == .female)
    }

    /// The goal the goal screen opens with: the draft’s if it’s still allowed, else the suggested one.
    static func initialGoal(_ goal: Double?, about: AboutYou) -> Double {
        if let goal, PlanRules.goalRange(about).contains(goal) { return goal }
        return PlanRules.suggestedGoal(about)
    }

    /// The choices in their order: an item turned on or off, and anything not in `order` dropped.
    static func toggled<T: Equatable>(_ list: [T], _ item: T, in order: [T]) -> [T] {
        let on = !list.contains(item)
        return order.filter { $0 == item ? on : list.contains($0) }
    }

    /// The start choices, plus the key the picker opened with if it isn’t among them, so the picker always has a match.
    static func startChoices(_ choices: [String], keeping key: String) -> [String] {
        choices.contains(key) ? choices : [key] + choices
    }

    /// The rows Adjust numbers shows. A personal plan’s diet-break target is computed live, so it isn’t typed in.
    static func adjustFields(_ plan: PersonalPlan) -> [PlanField] {
        plan.isLegacy ? PlanField.allCases : PlanField.allCases.filter { $0 != .dietBreakKcal }
    }

    /// The plan the review screen shows and starts: built from the answers, with any numbers
    /// changed in Adjust numbers. The start date and the diet-break target (computed live) stay the plan’s own.
    static func reviewPlan(_ answers: SetupAnswers, startKey: String, adjusted: PlanNumbers?) -> PersonalPlan {
        var plan = PlanRules.makePlan(answers, startKey: startKey)
        if var numbers = adjusted {
            numbers.startKey = startKey
            numbers.dietBreakKcal = plan.numbers.dietBreakKcal
            plan.numbers = numbers
        }
        return plan
    }
}

/// What the goal screen shows for a goal: the weekly pace, the plan length and its end date,
/// and whether the goal is allowed or too far for one year.
nonisolated struct GoalPreview: Equatable, Sendable {
    let range: ClosedRange<Double>
    /// Kg a week.
    let pace: Double
    let inRange: Bool
    let weeks: Int
    let endKey: String
    /// More than 52 weeks away.
    let tooFar: Bool
    /// The weight 52 weeks of the pace reach.
    let reachable: Double

    init(about: AboutYou, goal: Double?, trainingDays: Int, startKey: String) {
        let maintenance = PlanRules.maintenance(about, trainingDays: trainingDays)
        let target = PlanRules.targetKcal(maintenance: maintenance, sex: about.sex)
        let pace = PlanRules.pace(maintenance: maintenance, target: target)
        let range = PlanRules.goalRange(about)
        // The weeks only show for a goal in range, so an empty or out-of-range box (even a huge
        // typed number) is measured at the nearest allowed goal.
        let g = min(max(goal ?? range.lowerBound, range.lowerBound), range.upperBound)
        self.range = range
        self.pace = pace
        inRange = goal.map { range.contains($0) } ?? false
        weeks = PlanRules.planWeeks(weightKg: about.weightKg, goal: g, pace: pace)
        endKey = DayKit.add(startKey, days: 7 * weeks - 1)
        tooFar = PlanRules.weeksNeeded(weightKg: about.weightKg, goal: g, pace: pace) > 52
        reachable = PlanRules.reachableIn52Weeks(weightKg: about.weightKg, pace: pace)
    }
}

/// A number with exactly 2 decimals, for the weekly pace.
nonisolated func fmt2(_ v: Double) -> String {
    guard v.isFinite else { return "0.00" }
    return v.formatted(.number.precision(.fractionLength(2)))
}
