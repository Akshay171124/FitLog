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
        // The meal name also says "Thepla", which has no ingredient line of its own.
        #expect(celiacNames == ["Whole wheat flour", meal.name])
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

    // MARK: fix round 1

    @Test func freeTextTermsKeepOnlyShortRealTerms() throws {
        #expect(BlockedWords.terms("I really don’t enjoy very spicy food") == [])
        #expect(BlockedWords.terms("ok, n/a") == [])
        #expect(BlockedWords.terms("kiwi, ox") == ["kiwi"])
        let longDislike = food(.meat, dislikes: "the red chili peppers in curry")
        #expect(BlockedWords.reason("Red chili peppers", food: longDislike) == nil)
        #expect(BlockedWords.terms("allergic to strawberries") == ["strawberries"])
        #expect(BlockedWords.terms("kiwi (mild)") == ["kiwi", "mild"])
        #expect(BlockedWords.terms("no pork") == ["pork"])
        #expect(BlockedWords.reason("Strawberry jam", food: food(.meat, other: "allergic to strawberries")) != nil)
    }

    @Test(arguments: [
        ("Soy sauce or tamari", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Rice flour and wheat flour", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Almond milk with whey", FoodAnswers.defaults.with(.meat, allergies: [.milk])),
        ("Chicken with vegan mayo", FoodAnswers.defaults.with(.vegetarianEggs)),
        ("Mixed seafood", FoodAnswers.defaults.with(.meat, allergies: [.shellfish])),
        ("Mixed seafood", FoodAnswers.defaults.with(.meat, allergies: [.fish])),
        ("Shellfish stock", FoodAnswers.defaults.with(.vegetarianEggs)),
    ])
    func eachPartOfANameIsJudged(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) != nil)
    }

    @Test func hugeNumbersAreBadNotACrash() throws {
        let huge = MealFixtures.congee.replacingOccurrences(of: "\"prepMinutes\": 25", with: "\"prepMinutes\": 1e300")
        #expect(huge != MealFixtures.congee)
        let meal = try one(huge)
        let problems = MealCheck.problems(meal, MealFixtures.vegan)
        #expect(problems.contains(.badNumber("prep time")))
        #expect(!problems.contains { if case .tooLong = $0 { return true }; return false })
        var ingredient = try one(MealFixtures.congee)
        ingredient.ingredients[0].kcal = 1e300
        #expect(MealCheck.problems(ingredient, MealFixtures.vegan).contains(.badNumber(ingredient.ingredients[0].name)))
        let json = #"{"options":[{"name":"A","prepMinutes":5,"ingredients":[{"name":"X","grams":5,"kcal":1e300,"protein":1,"carbs":1,"fat":1},{"name":"Y","grams":5,"kcal":1,"protein":1,"carbs":1,"fat":1}],"steps":["a"]}]}"#
        let decoded = try #require(MealResponse.decode(json))
        #expect(decoded[0].ingredients[0].kcal == nil)
    }

    @Test func allergensInStepsNameAndNoteAreChecked() throws {
        var sesame = MealFixtures.vegan
        sesame.food.allergies = [.sesame]
        var meal = try one(MealFixtures.congee)
        // congee has sesame oil as an ingredient; swap it out so only the step names sesame.
        meal.ingredients.removeAll { $0.name == "Sesame oil" }
        meal.steps[0] = "Garnish with sesame seeds"
        let problems = MealCheck.problems(meal, sesame)
        #expect(problems.contains(.blocked(ingredient: "step 1", because: "you’re allergic to sesame")))

        var peanut = MealFixtures.vegan
        peanut.food.allergies = [.peanuts]
        var noodles = try one(MealFixtures.congee)
        noodles.name = "Peanut noodles"
        #expect(MealCheck.problems(noodles, peanut).contains(.blocked(ingredient: "Peanut noodles", because: "you’re allergic to peanuts")))
        noodles.name = "Fine"
        noodles.planAhead = "Soak the peanuts"
        #expect(MealCheck.problems(noodles, peanut).contains(.blocked(ingredient: "plan ahead", because: "you’re allergic to peanuts")))

        var kimchi = try one(MealFixtures.kimchiScramble)
        kimchi.ingredients[2].name = "Vegan kimchi"
        kimchi.name = "Kimchi tofu scramble"
        #expect(MealCheck.problems(kimchi, MealFixtures.vegan) == [])
    }

    // MARK: fix round 2

    @Test func bracketedAllergiesBecomeTerms() {
        #expect(BlockedWords.terms("stone fruit (peach, plum)") == ["stone fruit", "peach", "plum"])
        #expect(BlockedWords.terms("anything containing mustard") == ["mustard"])
        #expect(BlockedWords.terms("anything made from lupin") == ["lupin"])
    }

    @Test func moreWordsSplitAName() throws {
        var vegetarian = MealFixtures.vegan
        vegetarian.food = food(.vegetarianEggs)
        var meal = try one(MealFixtures.congee)
        meal.steps[0] = "Drizzle vegan mayo over the fish"
        #expect(MealCheck.problems(meal, vegetarian).contains(.blocked(ingredient: "step 1", because: "it isn’t vegetarian")))
        #expect(BlockedWords.reason("Chicken in vegan butter sauce", food: food(.vegetarianEggs)) != nil)
        #expect(BlockedWords.reason("Peanut-free granola", food: food(.meat, allergies: [.peanuts])) == nil)
    }

    @Test(arguments: [
        ("Oats (gluten-free)", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Soy sauce (certified gluten-free)", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Mayo (vegan)", FoodAnswers.defaults.with(.vegetarianNoEggs)),
    ])
    func aQualifierInBracketsCoversItsItem(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) == nil)
    }

    @Test(arguments: [
        ("Chicken breast (or vegan alternative)", FoodAnswers.defaults.with(.vegetarianEggs)),
        ("Wheat flour (or gluten-free flour)", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
    ])
    func anOrInBracketsCoversNothing(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) != nil)
    }

    // MARK: fix round 3

    @Test(arguments: [
        ("Honey (non-vegan)", FoodAnswers.defaults.with(.vegan)),
        ("Chicken (not vegetarian)", FoodAnswers.defaults.with(.vegetarianEggs)),
        ("Butter (use vegan butter if needed)", FoodAnswers.defaults.with(.vegan)),
        ("Chicken with (vegan) mayo", FoodAnswers.defaults.with(.vegetarianEggs)),
        ("Wheat flour and (gluten-free) oats", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
    ])
    func bracketsThatAreNotPlainlySafeClearNothing(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) != nil)
    }

    @Test func aStepWithAVeganNoteStillBlocksChicken() throws {
        var vegan = MealFixtures.vegan
        vegan.food = food(.vegan)
        var meal = try one(MealFixtures.congee)
        meal.steps[0] = "Fry the chicken. (Vegan: use tofu)"
        #expect(MealCheck.problems(meal, vegan).contains(.blocked(ingredient: "step 1", because: "it isn’t vegan")))
    }

    @Test func aTermWithASplitWordStillMatches() {
        let f = food(.meat, other: "beans in sauce")
        #expect(BlockedWords.reason("Beans in sauce", food: f) != nil)
        #expect(BlockedWords.terms("beans in sauce") == ["beans in sauce"])
    }

    // MARK: final review: category words typed as allergies (F3)

    @Test(arguments: [
        ("nuts", "Almonds"), ("nuts", "Cashews"), ("tree nuts", "Pistachios"), ("allergic to nuts", "Walnut halves"),
        ("nut allergy", "Cashew butter"),
        ("lactose", "Greek yogurt"), ("lactose", "Paneer"), ("lactose intolerant", "Paneer"), ("dairy", "Ghee"),
        ("milk", "Paneer"),
        ("seafood", "Prawns"), ("seafood", "Salmon"), ("fish", "Anchovies"), ("shellfish", "Crab"),
        ("peanuts", "Groundnut oil"), ("eggs", "Mayonnaise"), ("soya", "Tofu"), ("sesame", "Tahini"),
        ("gluten", "Semolina"), ("wheat", "Couscous"), ("celiac", "Whole wheat roti"), ("coeliac", "Sourdough bread"),
    ])
    func aCategoryWordTypedAsAnAllergyCoversItsFoods(_ typed: String, _ ingredient: String) {
        #expect(BlockedWords.reason(ingredient, food: food(.meat, other: typed)) != nil)
    }

    @Test(arguments: [
        ("lactose", "Almond milk"), ("dairy", "Coconut milk"), ("milk", "Almond milk"), ("dairy", "Peanut butter"),
        ("nuts", "Water chestnuts"), ("nuts", "Nutmeg"), ("nuts", "Butternut squash"), ("nuts", "Coconut"),
        ("peanuts", "Peanut-free granola"), ("seafood", "Oyster mushrooms"), ("eggs", "Eggplant"),
        ("gluten", "Rice flour"), ("celiac", "Gluten-free oats"),
    ])
    func aCategoryWordKeepsItsSafePhrases(_ typed: String, _ ingredient: String) {
        #expect(BlockedWords.reason(ingredient, food: food(.meat, other: typed)) == nil)
    }

    @Test func aCategoryWordSaysWhatWasTyped() throws {
        #expect(BlockedWords.reason("Almonds", food: food(.meat, other: "nuts")) == "you listed nuts")
        // A word that names no listed allergen still blocks only itself.
        #expect(BlockedWords.reason("Kiwi", food: food(.meat, other: "kiwi")) == "you listed kiwi")
        #expect(BlockedWords.reason("Almonds", food: food(.meat, other: "kiwi")) == nil)
        var meal = try one(MealFixtures.congee)
        meal.steps[0] = "Top with toasted almonds."
        let nuts = MealCheckContext(food: food(.meat, other: "nuts"), kcal: 375, protein: 34, takenNames: [])
        #expect(MealCheck.problems(meal, nuts).contains(.blocked(ingredient: "step 1", because: "you listed nuts")))
    }

    // MARK: final review: word-list gaps and celiac false positives (F4)

    @Test(arguments: [
        ("Chicken keema", Diet.vegetarianEggs), ("Keema", .vegetarianEggs), ("Lean beef mince", .vegan), ("Lean mince", .pescatarian),
        ("Sirloin steak", .vegetarianNoEggs), ("Pancetta", .pescatarian), ("Jerky", .vegetarianEggs), ("Meat stock", .vegan),
    ])
    func moreMeatWordsBlock(_ ingredient: String, _ diet: Diet) {
        #expect(BlockedWords.reason(ingredient, food: food(diet)) != nil)
    }

    @Test(arguments: [
        ("Vermicelli upma", Allergy.gluten), ("Pav bhaji", .gluten), ("Pav", .gluten), ("Dalia", .gluten), ("Sevai", .gluten),
        ("Khakhra", .gluten), ("Rusk", .gluten), ("Digestive biscuits", .gluten), ("Puff pastry", .gluten),
        ("Pizza base", .gluten), ("Low-carb wrap", .gluten), ("Ramen", .gluten), ("Udon", .gluten),
        ("Vegetable dumplings", .gluten), ("Roasted soybeans", .soy),
    ])
    func moreAllergyWordsBlock(_ ingredient: String, _ allergy: Allergy) {
        #expect(BlockedWords.reason(ingredient, food: food(.meat, allergies: [allergy])) != nil)
    }

    @Test(arguments: [
        ("Soya keema", FoodAnswers.defaults.with(.vegetarianEggs)),
        ("Soy mince", FoodAnswers.defaults.with(.vegan)),
        ("Soya mince", FoodAnswers.defaults.with(.vegetarianNoEggs)),
        ("Veggie mince", FoodAnswers.defaults.with(.pescatarian)),
        ("Mushroom jerky", FoodAnswers.defaults.with(.vegan)),
        ("Chickpea pasta", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Lentil pasta", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Rice pasta", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Zucchini noodles", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Shirataki noodles", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Lettuce wraps", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Rice paper wraps", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Rice noodles", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        // Vermicelli and sevai are blocked now, and both are also made from rice.
        ("Rice vermicelli", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Rice sevai", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
    ])
    func plainPlantFormsStayAllowed(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) == nil)
    }

    @Test func cookingVerbsInStepsDontBlockAMeal() throws {
        // "Mince" and "wrap" are cooking verbs in nearly every recipe: in steps and the plan-ahead note they block nothing.
        var veg = try one(MealFixtures.congee)
        veg.steps[0] = "Mince the garlic and ginger."
        veg.steps[1] = "Wrap the mushrooms in foil and bake for 10 minutes."
        veg.planAhead = "Mince the garlic the night before."
        let vegetarian = MealCheckContext(food: food(.vegetarianEggs), kcal: 375, protein: 34, takenNames: [])
        #expect(MealCheck.problems(veg, vegetarian) == [])

        var fish = try one(MealFixtures.tunaSalad)
        fish.steps[2] = "Wrap the tuna in foil and bake for 12 minutes."
        #expect(MealCheck.problems(fish, MealFixtures.pescatarianCeliac) == [])
    }

    @Test func cookingVerbsStillCountInTheNameAndIngredients() throws {
        func blocked(_ meal: WrittenMeal, _ context: MealCheckContext) -> [String] {
            MealCheck.problems(meal, context).compactMap { if case .blocked(let n, _) = $0 { return n }; return nil }
        }
        let vegetarian = MealCheckContext(food: food(.vegetarianEggs), kcal: 375, protein: 34, takenNames: [])
        var pav = try one(MealFixtures.congee)
        pav.name = "Keema pav"
        #expect(blocked(pav, vegetarian) == ["Keema pav"])
        var curry = try one(MealFixtures.congee)
        curry.name = "Mince curry"
        #expect(blocked(curry, vegetarian) == ["Mince curry"])
        var line = try one(MealFixtures.congee)
        line.ingredients[0].name = "200 g mince"
        line.steps[0] = "Brown the mince."
        #expect(blocked(line, vegetarian) == ["200 g mince"])

        let celiac = MealFixtures.pescatarianCeliac
        var wraps = try one(MealFixtures.tunaSalad)
        wraps.ingredients[1].name = "2 wheat wraps"
        #expect(blocked(wraps, celiac) == ["2 wheat wraps"])
        var named = try one(MealFixtures.tunaSalad)
        named.name = "Chicken wrap"
        #expect(blocked(named, celiac).contains("Chicken wrap"))
        named.name = "Tuna wrap"
        #expect(blocked(named, celiac) == ["Tuna wrap"])
    }

    @Test(arguments: ["Cauliflower steak", "Tofu steaks", "Mushroom steak", "Paneer steak"])
    func aPlantSteakIsVegetarian(_ name: String) {
        #expect(BlockedWords.reason(name, food: food(.vegetarianEggs)) == nil)
        #expect(BlockedWords.reason("Beef steak", food: food(.vegetarianEggs)) != nil)
    }

    @Test func aFishSteakIsPescatarianButNotVegetarian() {
        // "Raw Yellowfin Tuna Steak" is in a real answer (MealFixtures.tunaSalad).
        for name in ["Raw Yellowfin Tuna Steak", "Salmon steak", "Swordfish steaks"] {
            #expect(BlockedWords.reason(name, food: food(.pescatarian)) == nil, "\(name)")
            #expect(BlockedWords.reason(name, food: food(.vegetarianEggs)) != nil, "\(name)")
        }
        #expect(BlockedWords.reason("Tuna steak and beef steak", food: food(.pescatarian)) != nil)
    }

    // MARK: before testers: natural allergy phrasings and food-name safe phrases

    @Test(arguments: [
        ("celiac disease", "Whole wheat roti"), ("coeliac disease", "Couscous"), ("gluten intolerance", "Semolina"),
        ("lactose intolerance", "Paneer"), ("dairy products", "Ghee"), ("dairy free", "Greek yogurt"),
        ("nut allergies", "Cashews"), ("allergies to nuts", "Almonds"), ("sea food", "Prawns"), ("shell fish", "Crab"),
        ("sea food allergy", "Salmon"), ("pea nuts", "Groundnut oil"),
    ])
    func naturalAllergyPhrasingsCoverTheirFoods(_ typed: String, _ ingredient: String) {
        #expect(BlockedWords.reason(ingredient, food: food(.meat, other: typed)) == "you listed \(typed)")
    }

    @Test(arguments: [
        ("lactose intolerance", "Almond milk"), ("dairy products", "Coconut milk"), ("celiac disease", "Rice flour"),
        ("sea food", "Oyster mushrooms"), ("nut allergies", "Water chestnuts"), ("dairy free", "Dairy-free yogurt"),
    ])
    func naturalAllergyPhrasingsKeepTheirSafePhrases(_ typed: String, _ ingredient: String) {
        #expect(BlockedWords.reason(ingredient, food: food(.meat, other: typed)) == nil)
    }

    @Test(arguments: [
        ("Bacon-wrapped salmon steak", FoodAnswers.defaults.with(.pescatarian)),
        ("Peanut butter milk smoothie", FoodAnswers.defaults.with(.meat, allergies: [.milk])),
        ("Peanut butter cream", FoodAnswers.defaults.with(.vegan)),
        ("Almond milk whey shake", FoodAnswers.defaults.with(.vegan)),
        ("Prawn oyster mushroom stir fry", FoodAnswers.defaults.with(.meat, allergies: [.shellfish])),
        ("Chicken soy mince bowl", FoodAnswers.defaults.with(.vegetarianEggs)),
    ])
    func aFoodNameSafePhraseClearsOnlyItsOwnWords(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) != nil)
    }

    @Test func aTypedAllergenIsNotHiddenByAFoodNameInTheSameName() throws {
        #expect(BlockedWords.reason("Peanut butter milk smoothie", food: food(.meat, other: "milk")) == "you listed milk")
        // In a meal name the blocked food counts when no ingredient line names it.
        var meal = try one(MealFixtures.tunaSalad)
        meal.name = "Bacon-wrapped tuna steak"
        let names = MealCheck.problems(meal, MealFixtures.pescatarianCeliac).compactMap { p -> String? in
            if case .blocked(let n, _) = p { return n }
            return nil
        }
        #expect(names == ["Bacon-wrapped tuna steak"])
    }

    @Test(arguments: [
        ("Meat-free sausages", FoodAnswers.defaults.with(.vegetarianEggs)),
        ("Dairy-free cheese sauce", FoodAnswers.defaults.with(.vegan)),
        ("Vegan cheese pizza", FoodAnswers.defaults.with(.vegan)),
        ("Egg-free mayo", FoodAnswers.defaults.with(.vegetarianNoEggs)),
        ("Plant-based chicken strips", FoodAnswers.defaults.with(.vegetarianEggs)),
        ("Gluten-free bread rolls", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Jowar roti", FoodAnswers.defaults.with(.meat, allergies: [.gluten])),
        ("Coconut cream pie", FoodAnswers.defaults.with(.vegan)),
        ("Cream of tartar", FoodAnswers.defaults.with(.vegan)),
    ])
    func aQualifierStillCoversItsWholePart(_ ingredient: String, _ food: FoodAnswers) {
        #expect(BlockedWords.reason(ingredient, food: food) == nil)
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
