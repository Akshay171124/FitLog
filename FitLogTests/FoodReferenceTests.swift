import Testing
import Foundation
@testable import FitLog

struct FoodReferenceTests {
    private var allNames: [String] {
        foodReference.flatMap { [$0.name] + $0.aliases }.map { $0.lowercased() }
    }

    @Test func tableHasAboutFiftyFoods() {
        #expect((45...60).contains(foodReference.count))
    }

    @Test func namesAndAliasesAreUnique() {
        var seen = Set<String>()
        for n in allNames {
            #expect(!seen.contains(n), "duplicate: \(n)")
            seen.insert(n)
        }
    }

    @Test func servingsAreFilledIn() {
        for r in foodReference {
            #expect(!r.serving.trimmingCharacters(in: .whitespaces).isEmpty, "\(r.name)")
        }
    }

    @Test func valuesAreInRange() {
        for r in foodReference {
            #expect((1...2000).contains(r.kcal), "\(r.name)")
            #expect((0...300).contains(r.p), "\(r.name)")
            #expect((0...300).contains(r.c), "\(r.name)")
            #expect((0...300).contains(r.f), "\(r.name)")
        }
    }

    @Test func kcalMatchesMacros() {
        for r in foodReference {
            let m = 4 * r.p + 4 * r.c + 9 * r.f
            #expect(abs(r.kcal - m) <= max(0.15 * r.kcal, 15), "\(r.name): \(r.kcal) vs \(m)")
        }
    }

    @Test func renderedTableFitsTheBudget() {
        #expect(renderFoodReference().count < 6000)
    }

    @Test func everyFoodIsRendered() {
        let text = renderFoodReference()
        for r in foodReference { #expect(text.contains(r.name), "\(r.name)") }
    }

    @Test func renderedLineFormat() {
        let r = FoodRef(name: "roti", aliases: ["chapati", "phulka"], serving: "1 medium 40 g", kcal: 120, p: 3, c: 18, f: 3.5)
        #expect(renderFoodReference([r]) == "roti (also chapati, phulka), 1 medium 40 g: 120 kcal, 3 g protein, 18 g carbs, 3.5 g fat")
        let plain = FoodRef(name: "idli", aliases: [], serving: "1 piece", kcal: 60, p: 2, c: 12, f: 0.4)
        #expect(renderFoodReference([plain]) == "idli, 1 piece: 60 kcal, 2 g protein, 12 g carbs, 0.4 g fat")
    }

    @Test func coversThePlanFoods() {
        let names = Set(allNames)
        for n in ["roti", "dal", "rice", "moong dal chilla", "sprouts", "hung curd", "oats", "soya chunks",
                  "rajma", "khichdi", "kadhi", "tofu", "palak paneer", "raita", "chai", "banana",
                  "roasted chana", "whey"] {
            #expect(names.contains(n), "\(n)")
        }
    }
}
