import Foundation

// AI food estimate: the pure rules that turn the model's item list into the
// four numbers the user sees. Calories are computed from the macros so the
// numbers always agree with each other.

nonisolated struct EstimatedItem: Equatable, Sendable {
    var name: String
    var amount: String
    var p: Double
    var c: Double
    var f: Double
}

nonisolated struct FoodEstimate: Equatable, Sendable {
    let items: [EstimatedItem]
    /// kcal rounded to the nearest 5, grams to whole numbers.
    let totals: Macros
    /// "Roti, 2 medium · Dal, 1 cup"
    let summary: String
}

nonisolated enum FoodEstimateRules {
    static let maxTextLength = 200
    static let maxItems = 8
    static let maxGrams = 300.0
    static let maxKcal = 6_000.0

    static func cleanText(_ s: String) -> String {
        String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxTextLength))
    }

    /// Nil when nothing usable is left or the total is outside 1 to 6,000 kcal.
    static func make(from items: [EstimatedItem]) -> FoodEstimate? {
        let kept = items
            .filter { [$0.p, $0.c, $0.f].allSatisfy { $0.isFinite && $0 >= 0 && $0 <= maxGrams } }
            .prefix(maxItems)
            .map { EstimatedItem(name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines),
                                 amount: $0.amount.trimmingCharacters(in: .whitespacesAndNewlines),
                                 p: $0.p, c: $0.c, f: $0.f) }
        guard !kept.isEmpty else { return nil }
        let p = kept.reduce(0) { $0 + $1.p }
        let c = kept.reduce(0) { $0 + $1.c }
        let f = kept.reduce(0) { $0 + $1.f }
        let kcal = ((4 * p + 4 * c + 9 * f) / 5).rounded() * 5
        guard kcal >= 1, kcal <= maxKcal else { return nil }
        let summary = kept
            .map { $0.amount.isEmpty ? $0.name : "\($0.name), \($0.amount)" }
            .joined(separator: " · ")
        return FoodEstimate(items: kept,
                            totals: Macros(kcal: kcal, p: p.rounded(), c: c.rounded(), f: f.rounded()),
                            summary: summary)
    }
}
