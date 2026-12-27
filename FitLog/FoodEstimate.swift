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

// MARK: Running an estimate

/// What a model call can report besides items.
nonisolated enum ModelCallError: Error, Equatable, Sendable {
    /// The model's safety filter blocked the request (worth one retry).
    case blocked
    /// Anything else.
    case failed
}

/// The one failure the user sees: "Couldn’t estimate this one."
nonisolated enum FoodEstimateError: Error, Equatable, Sendable {
    case couldNotEstimate
}

protocol FoodEstimator: Sendable {
    func estimate(_ text: String) async throws -> FoodEstimate
}

nonisolated enum EstimateRunner {
    typealias Call = @Sendable (_ text: String, _ attempt: Int) async throws -> [EstimatedItem]

    private enum Outcome: Sendable {
        case items([EstimatedItem])
        case failed
    }

    /// Cleans the text, calls the model (once more after a safety block),
    /// and gives up at the deadline. Throws `CancellationError` when the
    /// caller was cancelled, so a result never lands after the user left.
    static func run(_ text: String, deadline: Duration, call: @escaping Call) async throws -> FoodEstimate {
        let clean = FoodEstimateRules.cleanText(text)
        guard !clean.isEmpty else { throw FoodEstimateError.couldNotEstimate }

        let outcome = await withTaskGroup(of: Outcome?.self) { group -> Outcome in
            group.addTask { await attempts(clean, call) }
            group.addTask {
                do {
                    try await Task.sleep(for: deadline)
                    return .failed
                } catch {
                    return nil   // cancelled: let the call's own result decide
                }
            }
            var result = Outcome.failed
            for await r in group {
                if let r { result = r; break }
            }
            group.cancelAll()
            return result
        }

        try Task.checkCancellation()
        guard case .items(let items) = outcome, let estimate = FoodEstimateRules.make(from: items) else {
            throw FoodEstimateError.couldNotEstimate
        }
        return estimate
    }

    private static func attempts(_ text: String, _ call: Call) async -> Outcome {
        for attempt in 0...1 {
            do {
                return .items(try await call(text, attempt))
            } catch ModelCallError.blocked where attempt == 0 {
                continue
            } catch {
                return .failed
            }
        }
        return .failed
    }
}
