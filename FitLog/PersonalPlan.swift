import Foundation

nonisolated enum Phase: Equatable, Sendable { case learn, build, deload, push }

nonisolated struct PhaseRules: Equatable, Sendable {
    let weeks: Int
    let learns: Bool
    let isLegacy: Bool

    static let legacy = PhaseRules(weeks: 26, learns: true, isLegacy: true)

    func isDeload(_ week: Int) -> Bool {
        isLegacy ? week == 13 : (week >= 13 && week % 13 == 0 && week < weeks)
    }

    func phase(_ week: Int) -> Phase {
        if learns && week <= 2 { return .learn }
        if isDeload(week) { return .deload }
        return week >= 14 ? .push : .build
    }
}

nonisolated struct PersonalPlan: Equatable, Sendable {
    var numbers: PlanNumbers
    /// nil for a legacy plan.
    var setup: PlanSetup?
    /// nil: built from the answers when read (a legacy plan uses TrainingAnswers.legacy).
    var training: TrainingPlan?
    /// nil until meals are written.
    var meals: MealPlan?

    /// Explicit, so no argument has a default: every call site chooses its setup, training and meals.
    /// Meals whose food has no diet (damaged JSON decodes to the defaults) take the setup's food when that has one,
    /// so every writer and check sees the person's diet and allergies.
    init(numbers: PlanNumbers, setup: PlanSetup?, training: TrainingPlan?, meals: MealPlan?) {
        self.numbers = numbers
        self.setup = setup
        self.training = training
        if var meals, meals.food.diet == nil, let food = setup?.answers.food, food.diet != nil {
            meals.food = food.cleaned()
            self.meals = meals
        } else {
            self.meals = meals
        }
    }

    static func legacy(_ numbers: PlanNumbers) -> PersonalPlan {
        PersonalPlan(numbers: numbers, setup: nil, training: nil, meals: nil)
    }

    static let signedOut = PersonalPlan.legacy(.placeholders)

    var isLegacy: Bool { setup == nil }

    var weeks: Int { setup?.timeline.weeks ?? 26 }

    var phases: PhaseRules {
        let learns = trainingAnswers.experience == .new
        guard let setup else { return PhaseRules(weeks: 26, learns: learns, isLegacy: true) }
        return PhaseRules(weeks: setup.timeline.weeks, learns: learns, isLegacy: false)
    }

    var trendBand: ClosedRange<Double> {
        guard let setup else { return 0.35...0.5 }
        let pace = setup.timeline.pace
        return 0.8 * pace ... 1.2 * pace
    }

    func week(_ key: String) -> Int {
        let d = DayKit.diff(numbers.startKey, key)
        return Int((Double(d) / 7).rounded(.down)) + 1
    }

    func sanitized() -> PersonalPlan {
        PersonalPlan(numbers: numbers.sanitized(), setup: setup, training: training, meals: meals)
    }

    // MARK: Training

    var trainingAnswers: TrainingAnswers {
        setup?.answers.training ?? training?.answers ?? .legacy
    }

    /// The stored training when it's usable, else one built from the answers.
    var trainingPlan: TrainingPlan {
        if let training, training.isUsable { return training }
        return TrainingBuilder.build(trainingAnswers)
    }

    /// The week's entry for the weekday of the day key.
    func plannedSession(_ key: String) -> String {
        let week = trainingPlan.week
        let index = DayKit.mondayIndex(key)
        return week.indices.contains(index) ? week[index] : "rest"
    }

    func session(_ key: String) -> TrainingSession {
        TrainingBuilder.session(key, in: trainingPlan)
    }

    var intervalSessions: [String] { TrainingBuilder.intervalSessions(trainingPlan) }

    /// New numbers; the setup and training stay as they are.
    func withNumbers(_ numbers: PlanNumbers) -> PersonalPlan {
        PersonalPlan(numbers: numbers, setup: setup, training: training, meals: meals)
    }

    /// Training built fresh from the answers, never carrying swaps over: slot ids depend on the minutes, so a
    /// swap kept by id could land in the wrong slot. A personal plan's setup answers change to match.
    func withTraining(_ answers: TrainingAnswers) -> PersonalPlan {
        var newSetup = setup
        newSetup?.answers.training = answers
        return PersonalPlan(numbers: numbers, setup: newSetup, training: TrainingBuilder.build(answers), meals: meals)
    }

    func withMeals(_ meals: MealPlan?) -> PersonalPlan {
        PersonalPlan(numbers: numbers, setup: setup, training: training, meals: meals)
    }

    /// New food answers, and fresh empty meals for the plan's numbers. A legacy plan stays legacy.
    func withFood(_ food: FoodAnswers, clearReasons: Bool, generation: String) -> PersonalPlan {
        let cleaned = food.cleaned()
        var newSetup = setup
        newSetup?.answers.food = cleaned
        let fresh = MealPlan.fresh(food: cleaned, kcal: numbers.kcal, protein: numbers.protein,
                                   reasons: clearReasons ? [] : (meals?.reasons ?? []), generation: generation)
        return PersonalPlan(numbers: numbers, setup: newSetup, training: training, meals: fresh)
    }
}
