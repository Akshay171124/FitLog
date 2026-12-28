import Foundation
import os

/// One plan field. Its range is the one the build settings and the account values must stay inside.
nonisolated enum PlanField: String, CaseIterable, Sendable {
    case kcal, protein, carbs, fat, goalWeight, dietBreakKcal, reducedKcal, reducedKcalWeight

    var range: ClosedRange<Double> {
        switch self {
        case .kcal: return 1000...5000
        case .protein: return 30...300
        case .carbs: return 30...600
        case .fat: return 20...200
        case .goalWeight: return 30...250
        case .dietBreakKcal: return 1000...6000
        case .reducedKcal: return 1000...5000
        case .reducedKcalWeight: return 30...250
        }
    }

    var label: String {
        switch self {
        case .kcal: return "Daily calories"
        case .protein: return "Protein"
        case .carbs: return "Carbs"
        case .fat: return "Fat"
        case .goalWeight: return "Goal weight"
        case .dietBreakKcal: return "Diet-break calories (week 13)"
        case .reducedKcal: return "Reduced calories"
        case .reducedKcalWeight: return "Switch to reduced calories at"
        }
    }

    var unit: String {
        switch self {
        case .kcal, .dietBreakKcal, .reducedKcal: return "kcal"
        case .protein, .carbs, .fat: return "g"
        case .goalWeight: return "kg"
        case .reducedKcalWeight: return "kg, 7-day average"
        }
    }

    /// The Info.plist key the build uses for this field.
    fileprivate var buildKey: String {
        switch self {
        case .kcal: return "FitLogKcal"
        case .protein: return "FitLogProtein"
        case .carbs: return "FitLogCarbs"
        case .fat: return "FitLogFat"
        case .goalWeight: return "FitLogGoalWeight"
        case .dietBreakKcal: return "FitLogDietBreakKcal"
        case .reducedKcal: return "FitLogReducedKcal"
        case .reducedKcalWeight: return "FitLogReducedKcalWeight"
        }
    }
}

/// The plan start and the eight plan numbers, held as one value.
nonisolated struct PlanNumbers: Codable, Equatable, Sendable {
    var startKey: String
    var kcal, protein, carbs, fat, goalWeight, dietBreakKcal, reducedKcal, reducedKcalWeight: Double

    static let originalStartKey = "2026-12-28"

    static let placeholders = PlanNumbers(
        startKey: originalStartKey, kcal: 2000, protein: 120, carbs: 250, fat: 65,
        goalWeight: 70, dietBreakKcal: 2500, reducedKcal: 1900, reducedKcalWeight: 73)

    static func fromBuild(startKey: String) -> PlanNumbers {
        var p = placeholders
        p.startKey = startKey
        for f in PlanField.allCases {
            p[f] = PlanSetting.number(f.buildKey, default: placeholders[f], range: f.range)
        }
        return p
    }

    subscript(field: PlanField) -> Double {
        get {
            switch field {
            case .kcal: return kcal
            case .protein: return protein
            case .carbs: return carbs
            case .fat: return fat
            case .goalWeight: return goalWeight
            case .dietBreakKcal: return dietBreakKcal
            case .reducedKcal: return reducedKcal
            case .reducedKcalWeight: return reducedKcalWeight
            }
        }
        set {
            switch field {
            case .kcal: kcal = newValue
            case .protein: protein = newValue
            case .carbs: carbs = newValue
            case .fat: fat = newValue
            case .goalWeight: goalWeight = newValue
            case .dietBreakKcal: dietBreakKcal = newValue
            case .reducedKcal: reducedKcal = newValue
            case .reducedKcalWeight: reducedKcalWeight = newValue
            }
        }
    }

    func sanitized() -> PlanNumbers {
        var p = self
        for f in PlanField.allCases {
            let v = p[f]
            if !v.isFinite || !f.range.contains(v) { p[f] = Self.placeholders[f] }
        }
        if !PlanNumbers.isMonday(startKey) { p.startKey = Self.originalStartKey }
        return p
    }

    private static func isMonday(_ key: String) -> Bool {
        DayKit.isValidKey(key) && DayKit.calendar.component(.weekday, from: DayKit.dateFor(key)) == 2
    }

    private enum CodingKeys: String, CodingKey {
        case startKey, kcal, protein, carbs, fat, goalWeight, dietBreakKcal, reducedKcal, reducedKcalWeight
    }

    init(startKey: String, kcal: Double, protein: Double, carbs: Double, fat: Double,
         goalWeight: Double, dietBreakKcal: Double, reducedKcal: Double, reducedKcalWeight: Double) {
        self.startKey = startKey
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.goalWeight = goalWeight
        self.dietBreakKcal = dietBreakKcal
        self.reducedKcal = reducedKcal
        self.reducedKcalWeight = reducedKcalWeight
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Self.placeholders
        self.init(
            startKey: (try? c.decode(String.self, forKey: .startKey)) ?? d.startKey,
            kcal: (try? c.decode(Double.self, forKey: .kcal)) ?? d.kcal,
            protein: (try? c.decode(Double.self, forKey: .protein)) ?? d.protein,
            carbs: (try? c.decode(Double.self, forKey: .carbs)) ?? d.carbs,
            fat: (try? c.decode(Double.self, forKey: .fat)) ?? d.fat,
            goalWeight: (try? c.decode(Double.self, forKey: .goalWeight)) ?? d.goalWeight,
            dietBreakKcal: (try? c.decode(Double.self, forKey: .dietBreakKcal)) ?? d.dietBreakKcal,
            reducedKcal: (try? c.decode(Double.self, forKey: .reducedKcal)) ?? d.reducedKcal,
            reducedKcalWeight: (try? c.decode(Double.self, forKey: .reducedKcalWeight)) ?? d.reducedKcalWeight)
        self = sanitized()
    }

    /// Mondays within four weeks either side of today, oldest first. A phone that adopted an
    /// existing log can also start from the original start.
    static func startChoices(today: String, adoptedLog: Bool) -> [String] {
        var list: [String] = []
        for offset in -28...28 {
            let k = DayKit.add(today, days: offset)
            if DayKit.calendar.component(.weekday, from: DayKit.dateFor(k)) == 2 { list.append(k) }
        }
        if adoptedLog && !list.contains(originalStartKey) { list.insert(originalStartKey, at: 0) }
        return list
    }

    static func defaultStart(today: String, adoptedLog: Bool) -> String {
        if adoptedLog { return originalStartKey }
        let weekday = DayKit.calendar.component(.weekday, from: DayKit.dateFor(today)) // 1 is Sunday
        return DayKit.add(today, days: -((weekday + 5) % 7))
    }
}

/// A lock-protected holder, so the plan can change while any code reads it.
nonisolated final class PlanBox: Sendable {
    private let lock: OSAllocatedUnfairLock<PlanNumbers>

    init(_ initial: PlanNumbers) {
        lock = OSAllocatedUnfairLock(initialState: initial)
    }

    var current: PlanNumbers { lock.withLock { $0 } }

    func set(_ numbers: PlanNumbers) {
        let clean = numbers.sanitized()
        lock.withLock { $0 = clean }
    }
}

/// The plan every screen reads. Starts from the build values.
nonisolated enum ActivePlan {
    static let shared = PlanBox(.fromBuild(startKey: PlanNumbers.originalStartKey))
}
