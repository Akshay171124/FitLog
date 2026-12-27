import Testing
import Foundation
@testable import FitLog

/// A report, not a gate: the model isn't deterministic. Runs only when asked:
/// TEST_RUNNER_FITLOG_ACCURACY=1 xcodebuild test ... -only-testing:FitLogTests/FoodAccuracyCheck
/// Target: at least 10 of 15 within 25% of the reference, none below 60%.
struct FoodAccuracyCheck {
    /// Foods the model has to estimate without a table entry.
    static let unseen = ["pav bhaji", "aloo paratha", "chole bhature", "vada pav", "maggi", "dhokla", "mango lassi"]

    static let cases: [(text: String, kcal: Double)] = [
        ("2 rotis with dal and a bowl of rice", 680),
        ("masala dosa with sambar", 530),
        ("1 samosa", 260),
        ("chicken biryani, restaurant plate", 750),
        ("a banana and a glass of milk", 255),
        ("2 thepla with curd", 360),
        ("paneer butter masala with 2 naan", 1050),
        ("Big Mac, medium fries and a medium coke", 1100),
        ("pav bhaji", 600),
        ("aloo paratha with butter", 400),
        ("chole bhature", 850),
        ("vada pav", 300),
        ("a bowl of maggi noodles", 350),
        ("dhokla, 4 pieces", 160),
        ("mango lassi, one glass", 300)
    ]

    @Test(.enabled(if: ProcessInfo.processInfo.environment["FITLOG_ACCURACY"] != nil))
    func accuracyReport() async throws {
        let names = Set(foodReference.flatMap { [$0.name] + $0.aliases }.map { $0.lowercased() })
        for u in Self.unseen { #expect(!names.contains(u), "\(u) must stay out of the table") }
        let estimator = try #require(availableFoodEstimator(), "the on-device model isn’t available")

        var within = 0
        var lowest = Double.infinity
        for c in Self.cases {
            do {
                let e = try await estimator.estimate(c.text)
                let ratio = e.totals.kcal / c.kcal
                if abs(ratio - 1) <= 0.25 { within += 1 }
                lowest = min(lowest, ratio)
                print(String(format: "ACCURACY | %@ | %.0f kcal vs %.0f | %+.0f%% | %@",
                             c.text, e.totals.kcal, c.kcal, (ratio - 1) * 100, e.summary))
            } catch {
                lowest = 0
                print("ACCURACY | \(c.text) | failed: \(error)")
            }
        }
        print(String(format: "ACCURACY | within 25%%: %d of %d | lowest ratio %.2f", within, Self.cases.count, lowest))
    }
}
