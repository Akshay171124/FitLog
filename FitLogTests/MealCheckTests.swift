import Foundation
import Testing
@testable import FitLog

struct MealCheckTests {
    private struct Bad: Error {}

    private func one(_ json: String) throws -> WrittenMeal {
        guard let options = MealResponse.decode(json), options.count == 1 else { throw Bad() }
        return options[0]
    }

    private func food(_ diet: Diet?, allergies: [Allergy] = [], rules: String = "", other: String = "", dislikes: String = "") -> FoodAnswers {
        var f = FoodAnswers.defaults
        f.diet = diet
        f.allergies = allergies
        f.rules = rules
        f.otherAllergies = other
        f.dislikes = dislikes
        return f
    }

    @Test func realOptionsThatShouldPass() throws {
        #expect(MealCheck.problems(try one(MealFixtures.congee), MealFixtures.vegan) == [])
        #expect(MealCheck.problems(try one(MealFixtures.tunaSalad), MealFixtures.pescatarianCeliac) == [])
        #expect(MealCheck.problems(try one(MealFixtures.paneerThepla), MealFixtures.vegetarianNoEggs) == [])
    }

    @Test func kimchiIsBlockedForAVegan() throws {
        var meal = try one(MealFixtures.kimchiScramble)
        let problems = MealCheck.problems(meal, MealFixtures.vegan)
        #expect(problems.count == 1)
        guard case .blocked(let ingredient, _) = problems.first else { Issue.record("not blocked"); return }
        #expect(ingredient == "Kimchi")
        meal.ingredients[2].name = "Vegan kimchi"
        #expect(MealCheck.problems(meal, MealFixtures.vegan) == [])
    }

    @Test func farOverCaloriesFails() throws {
        let problems = MealCheck.problems(try one(MealFixtures.eggScramble), MealFixtures.meatLactose)
        #expect(problems.contains(.calories(1001, low: 578, high: 706)))
    }

    @Test func cottageCheeseInsteadOfPaneerIsBlockedForAVegan() throws {
        let meal = try one(MealFixtures.paneerThepla)
        var vegan = MealFixtures.vegetarianNoEggs
        vegan.food.diet = .vegan
        let names = MealCheck.problems(meal, vegan).compactMap { p -> String? in
            if case .blocked(let n, _) = p { return n }
            return nil
        }
        #expect(names == ["Low-fat cottage cheese (Paneer substitute)", "Nonfat Greek Yogurt", "Ghee"])
        var celiac = MealFixtures.vegetarianNoEggs
        celiac.food.allergies = [.gluten]
        let celiacNames = MealCheck.problems(meal, celiac).compactMap { p -> String? in
            if case .blocked(let n, _) = p { return n }
            return nil
        }
        #expect(celiacNames == ["Whole wheat flour"])
    }

    // MARK: one test per rule

    @Test func proteinRule() throws {
        var meal = try one(MealFixtures.congee)
        let context = MealFixtures.vegan
        func total(_ m: WrittenMeal) -> Double { m.protein }
        // Lower protein lines until the total is 25 g.
        var excess = total(meal) - 25
        for i in meal.ingredients.indices where excess > 0 {
            let p = meal.ingredients[i].protein ?? 0
            let cut = min(p, excess)
            meal.ingredients[i].protein = p - cut
            excess -= cut
        }
        // Keep the macros check out of this test: 25 g still gives a sane total.
        #expect(MealCheck.problems(meal, context).contains(.protein(25, minimum: 29)))
        meal.ingredients[0].protein = (meal.ingredients[0].protein ?? 0) + 4
        #expect(!MealCheck.problems(meal, context).contains { if case .protein = $0 { return true }; return false })
    }

    @Test func macrosDontAddUp() throws {
        var meal = try one(MealFixtures.congee)
        for i in meal.ingredients.indices { meal.ingredients[i].carbs = 0 }
        #expect(MealCheck.problems(meal, MealFixtures.vegan).contains(.macrosDontAddUp))
    }

    @Test func ingredientCount() throws {
        var meal = try one(MealFixtures.congee)
        let one = WrittenMeal(name: meal.name, prepMinutes: meal.prepMinutes, planAhead: nil,
                              ingredients: [meal.ingredients[0]], steps: meal.steps)
        #expect(MealCheck.problems(one, MealFixtures.vegan).contains(.ingredientCount(1)))
        meal.ingredients = (0..<16).map { _ in meal.ingredients[0] }
        #expect(MealCheck.problems(meal, MealFixtures.vegan).contains(.ingredientCount(16)))
    }

    @Test func gramsRule() throws {
        var meal = try one(MealFixtures.congee)
        let name = meal.ingredients[0].name
        meal.ingredients[0].grams = 0.5
        #expect(MealCheck.problems(meal, MealFixtures.vegan).contains(.grams(name)))
        meal.ingredients[0].grams = 1200
        #expect(MealCheck.problems(meal, MealFixtures.vegan).contains(.grams(name)))
    }

    @Test func missingNumberIsBad() throws {
        var meal = try one(MealFixtures.congee)
        let name = meal.ingredients[1].name
        meal.ingredients[1].kcal = nil
        #expect(MealCheck.problems(meal, MealFixtures.vegan).contains(.badNumber(name)))
    }

    @Test func tooLongForTheCookingLimit() throws {
        var context = MealFixtures.pescatarianCeliac
        context.food.cookMinutes = 15
        #expect(MealCheck.problems(try one(MealFixtures.tunaSalad), context).contains(.tooLong(minutes: 25, limit: 15)))
    }

    @Test func sameNameAsATakenOne() throws {
        var context = MealFixtures.vegan
        context.takenNames = ["  japanese PROTEIN congee with edamame "]
        #expect(MealCheck.problems(try one(MealFixtures.congee), context).contains(.sameName))
    }

    @Test func noStepsAndNoName() throws {
        var meal = try one(MealFixtures.congee)
        meal.steps = ["", "  "]
        #expect(MealCheck.problems(meal, MealFixtures.vegan).contains(.noSteps))
        meal.steps = ["Cook."]
        meal.name = ""
        #expect(MealCheck.problems(meal, MealFixtures.vegan).contains(.noName))
    }

    // MARK: blocked words

    @Test(arguments: [
        ("Chicken breast", Diet.vegetarianEggs), ("Fish sauce", .vegetarianEggs), ("Anchovies", .vegetarianEggs), ("Gelatin", .vegetarianEggs),
        ("Egg whites", .vegetarianNoEggs), ("Mayonnaise", .vegetarianNoEggs),
        ("Ghee", .vegan), ("Honey", .vegan), ("Paneer", .vegan), ("Whey protein", .vegan),
        ("Bacon", .pescatarian),
    ])
    func blockedByDiet(_ ingredient: String, _ diet: Diet) {
        #expect(BlockedWords.reason(ingredient, food: food(diet)) != nil)
    }

    @Test func pescatarianAllowsSalmon() {
        #expect(BlockedWords.reason("Salmon", food: food(.pescatarian)) == nil)
    }

    @Test(arguments: [
        ("Roasted peanuts", Allergy.peanuts), ("Almond milk", .treeNuts), ("Mixed nuts", .treeNuts), ("Butter", .milk),
        ("Egg noodles", .eggs), ("Soy sauce", .gluten), ("Rolled oats", .gluten), ("Whole wheat flour", .gluten), ("Couscous", .gluten),
        ("Firm tofu", .soy), ("TVP", .soy), ("Tuna", .fish), ("Prawns", .shellfish), ("Oyster sauce", .shellfish),
        ("Tahini", .sesame), ("Za’atar", .sesame),
    ])
    func blockedByAllergy(_ ingredient: String, _ allergy: Allergy) {
        #expect(BlockedWords.reason(ingredient, food: food(.meat, allergies: [allergy])) != nil)
    }

    @Test(arguments: [
        ("Eggplant", FoodAnswers.defaults.with(.vegan)),
        ("Halal turkey bacon", FoodAnswers.defaults.with(.meat, rules: "halal")),
        ("Peanut-free granola", FoodAnswers.defaults.with(.meat, allergies: [.peanuts])),
        ("Rice crackers", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Tamari", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Gluten-free oats", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Coconut milk", FoodAnswers.defaults.with(.vegan)),
        ("Peanut butter", FoodAnswers.defaults.with(.vegan)),
        ("Almond milk", FoodAnswers.defaults.with(.vegan)),
        ("Vegan kimchi", FoodAnswers.defaults.with(.vegan)),
        ("Water chestnuts", FoodAnswers.defaults.with(.meat, allergies: [.treeNuts])),
        ("Oyster mushrooms", FoodAnswers.defaults.with(.meat, allergies: [.shellfish])),
        ("Butternut squash", FoodAnswers.defaults.with(.meat, allergies: [.treeNuts])),
        ("Nutmeg", FoodAnswers.defaults.with(.meat, allergies: [.treeNuts])),
    ])
    func falsePositivesStayAllowed(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) == nil)
    }

    @Test func freeTextAllergiesAndDislikesBlock() {
        let allergic = food(.meat, other: "kiwi, mustard")
        #expect(BlockedWords.reason("Dijon mustard", food: allergic) != nil)
        #expect(BlockedWords.reason("Kiwis", food: allergic) != nil)
        let dislikes = food(.meat, dislikes: "mushrooms and eggplant")
        #expect(BlockedWords.reason("Shiitake mushrooms", food: dislikes) != nil)
        #expect(BlockedWords.reason("Eggplant", food: dislikes) != nil)
        #expect(BlockedWords.reason("Mushrooms", food: food(.meat, dislikes: "none")) == nil)
        #expect(BlockedWords.reason("Chili", food: food(.meat, dislikes: "I really don’t enjoy very spicy food")) == nil)
        #expect(BlockedWords.terms("kiwi; mustard / okra or none") == ["kiwi", "mustard", "okra"])
    }

    // MARK: decoding

    @Test func decodingToleratesMissingAndExtraFields() throws {
        let json = #"""
        {"extra": 1, "options": [
          {"name": "A", "bonus": true, "ingredients": [
            {"name": "X", "grams": 100, "kcal": 10, "protein": 1, "carbs": 1, "fat": 1},
            {"name": "Y", "grams": 50, "protein": 1, "carbs": 1, "fat": 1}],
           "steps": ["One", 5, "Two"], "prepMinutes": 10},
          {"ingredients": [], "steps": []}
        ]}
        """#
        let options = try #require(MealResponse.decode(json))
        #expect(options.count == 1)
        #expect(options[0].planAhead == nil)
        #expect(options[0].steps == ["One", "Two"])
        #expect(options[0].ingredients[1].kcal == nil)
        #expect(options[0].ingredients[0].grams == 100)
        #expect(MealCheck.problems(options[0], MealFixtures.vegan).contains(.badNumber("Y")))
        let fenced = "```json\n{\"options\":[]}\n```"
        #expect(MealResponse.decode(fenced) == [])
        #expect(MealResponse.decode("not json") == nil)
        #expect(MealResponse.decode(#"{"meals":[]}"#) == nil)
        #expect(MealResponse.decode(#"{"options":[]}"#) == [])
    }

    @Test func problemTextReadsPlainly() {
        #expect(MealProblem.calories(612, low: 540, high: 660).text == "612 kcal; it needs 540 to 660")
        #expect(MealProblem.protein(28, minimum: 29).text == "28 g protein; it needs at least 29")
        #expect(MealProblem.blocked(ingredient: "Kimchi", because: "it isn’t vegan").text == "Kimchi: it isn’t vegan")
        #expect(MealProblem.tooLong(minutes: 25, limit: 15).text == "takes 25 minutes; the limit is 15")
    }
}

private extension FoodAnswers {
    func with(_ diet: Diet, allergies: [Allergy] = [], rules: String = "") -> FoodAnswers {
        var f = self
        f.diet = diet
        f.allergies = allergies
        f.rules = rules
        return f
    }
}
