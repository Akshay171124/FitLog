import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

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

    /// True when every number is finite and inside the limits `make` keeps to:
    /// 1 to 6,000 kcal, and no more grams than 8 items of 300 g.
    static func withinLimits(_ m: Macros) -> Bool {
        let grams = 0...(maxGrams * Double(maxItems))
        return (1...maxKcal).contains(m.kcal) && grams.contains(m.p) && grams.contains(m.c) && grams.contains(m.f)
    }

    static func cleanText(_ s: String) -> String {
        String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxTextLength))
    }

    /// Nil when nothing usable is left or the total is outside 1 to 6,000 kcal.
    /// Items without a name are dropped: the list must account for every number.
    static func make(from items: [EstimatedItem]) -> FoodEstimate? {
        let kept = Array(items
            .map { EstimatedItem(name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines),
                                 amount: $0.amount.trimmingCharacters(in: .whitespacesAndNewlines),
                                 p: $0.p, c: $0.c, f: $0.f) }
            .filter { !$0.name.isEmpty }
            .filter { [$0.p, $0.c, $0.f].allSatisfy { $0.isFinite && $0 >= 0 && $0 <= maxGrams } }
            .prefix(maxItems))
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

// MARK: The on-device model

/// What the model is told before it sees the user's text. The reference
/// table gives it real numbers to scale from; without it the model's
/// estimates ran 30 to 50% low in testing.
nonisolated func foodEstimateInstructions(reference: String = renderFoodReference()) -> String {
    """
    You are a nutrition calculator for a food log. The user describes what they ate. \
    Split it into its separate foods and drinks, keeping each named dish whole: \
    never break a dish into its raw ingredients. Bread served with a dish, such as naan, puri \
    or bread rolls, is its own item. For each item:
    1. Use the amount the user gives. A number means that many pieces or servings: \
    "2 naan" is 2 pieces, with twice the numbers of one. \
    If no amount is given, assume a typical Indian home or restaurant serving.
    2. Estimate the weight of that amount in grams.
    3. Estimate its protein, carbohydrate and fat in grams for that amount.
    Use the reference servings below whenever a food matches, and scale them by the amount. \
    Estimate foods that are not listed from similar foods. \
    Count the oil, ghee, butter and sugar that are part of the dish. Fried foods soak up a lot of oil, \
    and restaurant and street food is richer than home cooking. \
    Write each amount in a few words, such as "2 rotis" or "1 cup cooked".

    Reference servings (per serving: calories, protein, carbohydrate, fat):
    \(reference)
    """
}

/// Nil when the on-device model can't be used: iOS before 26, a phone
/// without Apple Intelligence, Apple Intelligence off, or the model still
/// downloading. The Estimate button is hidden then.
func availableFoodEstimator() -> (any FoodEstimator)? {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *), SystemLanguageModel.default.isAvailable {
        return OnDeviceFoodEstimator()
    }
    #endif
    return nil
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
nonisolated struct GeneratedFoodItem {
    @Guide(description: "Food or drink name")
    var name: String
    @Guide(description: "Amount you assumed, such as '2 rotis' or '1 cup cooked'")
    var amount: String
    @Guide(description: "Approximate weight of that amount in grams")
    var grams: Int
    @Guide(description: "Protein in grams for that amount")
    var protein: Double
    @Guide(description: "Carbohydrate in grams for that amount")
    var carbs: Double
    @Guide(description: "Fat in grams for that amount")
    var fat: Double
}

@available(iOS 26.0, *)
@Generable
nonisolated struct GeneratedMeal {
    @Guide(description: "Each separate food or drink in the description", .maximumCount(8))
    var items: [GeneratedFoodItem]
}

@available(iOS 26.0, *)
struct OnDeviceFoodEstimator: FoodEstimator {
    func estimate(_ text: String) async throws -> FoodEstimate {
        try await EstimateRunner.run(text, deadline: .seconds(20)) { text, attempt in
            let session = LanguageModelSession(instructions: foodEstimateInstructions())
            let prompt = attempt == 0 ? "Meal: \(text)" : "Foods and drinks eaten: \(text)"
            do {
                let response = try await session.respond(to: prompt, generating: GeneratedMeal.self)
                return response.content.items.map {
                    EstimatedItem(name: $0.name, amount: $0.amount, p: $0.protein, c: $0.carbs, f: $0.fat)
                }
            } catch let error as LanguageModelSession.GenerationError {
                if case .guardrailViolation = error { throw ModelCallError.blocked }
                throw ModelCallError.failed
            } catch {
                throw ModelCallError.failed
            }
        }
    }
}
#endif
