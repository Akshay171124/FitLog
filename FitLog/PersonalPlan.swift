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

    static func legacy(_ numbers: PlanNumbers) -> PersonalPlan {
        PersonalPlan(numbers: numbers, setup: nil)
    }

    static let signedOut = PersonalPlan.legacy(.placeholders)

    var isLegacy: Bool { setup == nil }

    var weeks: Int { setup?.timeline.weeks ?? 26 }

    var phases: PhaseRules {
        guard let setup else { return .legacy }
        return PhaseRules(weeks: setup.timeline.weeks,
                          learns: setup.answers.training.experience == .new, isLegacy: false)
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
        PersonalPlan(numbers: numbers.sanitized(), setup: setup)
    }
}
