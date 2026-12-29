import Testing
import Foundation
@testable import FitLog

struct MealPlanTests {
    func meal(_ id: String, _ name: String, kcal: Double) -> PlannedMeal {
        PlannedMeal(id: id, name: name, prepMinutes: 10, planAhead: nil,
                    ingredients: [
                        MealIngredient(name: "A", grams: 100, kcal: kcal / 2, protein: 10, carbs: 10, fat: 5),
                        MealIngredient(name: "B", grams: 100, kcal: kcal / 2, protein: 10, carbs: 10, fat: 5)],
                    steps: ["Cook"])
    }

    func fullPlan() -> MealPlan {
        var plan = MealPlan.fresh(food: People.food, kcal: 2000, protein: 150, reasons: [], generation: "g1")
        for i in plan.slots.indices {
            plan.slots[i].options = ["a", "b", "c"].map { meal("\(plan.slots[i].id)-\($0)", $0, kcal: 500) }
            plan.slots[i].wanted = 0
        }
        return plan
    }

    @Test func slotTargetsSplitTheDay() {
        let three = MealSlots.targets(kcal: 2000, protein: 150, snack: false)
        #expect(three == [SlotTarget(id: "breakfast", kcal: 600, protein: 45),
                          SlotTarget(id: "lunch", kcal: 700, protein: 53),
                          SlotTarget(id: "dinner", kcal: 700, protein: 53)])
        let four = MealSlots.targets(kcal: 2000, protein: 150, snack: true)
        #expect(four.map(\.id) == ["breakfast", "lunch", "snack", "dinner"])
        #expect(four.map(\.kcal) == [500, 600, 300, 600])
        #expect(four.map(\.protein) == [38, 45, 23, 45])
    }

    @Test func freshPlanWantsThreeOptionsPerSlot() {
        let plan = MealPlan.fresh(food: People.food, kcal: 2000, protein: 150, reasons: ["X: too long"], generation: "g1")
        #expect(plan.slots.map(\.wanted) == [3, 3, 3])
        #expect(plan.slots.allSatisfy { $0.options.isEmpty && !$0.replacing && !$0.failed })
        #expect(plan.dailyKcal == 2000 && plan.generation == "g1" && plan.reasons == ["X: too long"])
        #expect(plan.hasPending)
    }

    @Test func macrosAddUpTheIngredients() {
        let m = PlannedMeal(id: "m", name: "M", prepMinutes: 5, planAhead: nil, ingredients: [
            MealIngredient(name: "A", grams: 100, kcal: 300, protein: 20, carbs: 30, fat: 10),
            MealIngredient(name: "B", grams: 100, kcal: 200, protein: 10, carbs: 20, fat: 5)], steps: [])
        #expect(m.macros == Macros(kcal: 500, p: 30, c: 50, f: 15))
    }

    @Test func rewrittenKeepingOldMarksSlotsReplacing() {
        let plan = fullPlan()
        let kept = plan.rewritten(kcal: 1800, protein: 140, keepingOld: true, generation: "g2")
        let targets = MealSlots.targets(kcal: 1800, protein: 140, snack: plan.food.snack)
        #expect(kept.slots.map(\.id) == targets.map(\.id))
        #expect(kept.slots.map(\.kcal) == targets.map(\.kcal))
        #expect(kept.slots.map(\.protein) == targets.map(\.protein))
        #expect(kept.slots.allSatisfy { $0.options.count == 3 && $0.replacing && $0.wanted == 3 && !$0.failed })
        #expect(kept.dailyKcal == 1800 && kept.keptKcal == nil && kept.generation == "g2")
        let dropped = plan.rewritten(kcal: 1800, protein: 140, keepingOld: false, generation: "g2")
        #expect(dropped.slots.allSatisfy { $0.options.isEmpty && !$0.replacing && $0.wanted == 3 })
    }

    @Test func rewrittenFollowsTheSnackAnswer() {
        var plan = fullPlan()
        plan.food.snack = true
        let r = plan.rewritten(kcal: 2000, protein: 150, keepingOld: true, generation: "g2")
        #expect(r.slots.map(\.id) == ["breakfast", "lunch", "snack", "dinner"])
        let snack = r.slot("snack")
        #expect(snack?.options.isEmpty == true && snack?.replacing == false && snack?.wanted == 3)
        #expect(r.slot("lunch")?.options.count == 3)
    }

    @Test func requestingMoreAsksForTheMissingOnes() {
        var plan = fullPlan()
        plan.slots[0].options.removeLast(2)
        plan.slots[0].failed = true
        plan.slots[0].wanted = 0
        let more = plan.requestingMore("breakfast")
        #expect(more.slot("breakfast")?.wanted == 2 && more.slot("breakfast")?.failed == false)
        #expect(more.requestingMore("lunch").slot("lunch")?.wanted == 0)
        #expect(more.requestingMore("brunch") == more)
    }

    @Test func tryAgainAfterAFailedRewriteWritesNewIdeas() {
        var plan = fullPlan()
        plan.slots[0].replacing = true
        plan.slots[0].failed = true
        plan.slots[0].wanted = 0
        let again = plan.requestingMore("breakfast").slot("breakfast")
        // The old options stay on screen until the new ones arrive.
        #expect(again?.wanted == 3)
        #expect(again?.replacing == true)
        #expect(again?.failed == false)
        #expect(again?.options == plan.slots[0].options)

        var partial = fullPlan()
        partial.slots[1].options.removeLast()
        partial.slots[1].failed = true
        let more = partial.requestingMore("lunch").slot("lunch")
        #expect(more?.wanted == 1)
        #expect(more?.replacing == false)
        #expect(more?.failed == false)
    }

    @Test func removingAnOptionAsksForOneAndSavesTheReason() {
        let plan = fullPlan()
        let one = plan.removing("lunch-b", from: "lunch", reason: "Too long")
        #expect(one.slot("lunch")?.options.map(\.id) == ["lunch-a", "lunch-c"])
        #expect(one.slot("lunch")?.wanted == 1)
        #expect(one.reasons == ["Too long"])
        let two = one.removing("lunch-a", from: "lunch", reason: "")
        #expect(two.slot("lunch")?.wanted == 2)
        #expect(two.reasons == ["Too long"])
        var many = plan
        many.reasons = (1...20).map { "r\($0)" }
        let over = many.removing("lunch-a", from: "lunch", reason: "r21")
        #expect(over.reasons.count == 20 && over.reasons.first == "r2" && over.reasons.last == "r21")
        let long = plan.removing("lunch-a", from: "lunch", reason: String(repeating: "x", count: 300))
        #expect(long.reasons.last?.count == 200)
    }

    @Test func removingAnUnknownMealChangesNothing() {
        // A Not for me sheet left open while a download replaced the options names a meal that's gone.
        let plan = fullPlan()
        #expect(plan.removing("lunch-z", from: "lunch", reason: "Too long") == plan)
        #expect(plan.removing("breakfast-a", from: "lunch", reason: "Too long") == plan)
    }

    @Test func keepingRecordsTheKcal() {
        #expect(fullPlan().keeping(kcal: 1500).keptKcal == 1500)
    }

    @Test func mealsJsonWithNoUsableSlotsIsNoMeals() throws {
        var empty = fullPlan()
        empty.slots = []
        let unknown = #"{"version": 1, "generation": "g", "dailyKcal": 2000, "dailyProtein": 150, "slots": [{"id": "brunch"}]}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(MealPlan.self, from: JSONEncoder().encode(empty)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(MealPlan.self, from: Data(unknown.utf8)) }

        // The cached profile: the numbers, setup and training survive, and the Food tab gets the plan's empty state.
        let plan = People.planA()
        let profile = RemoteProfile(plan: plan.numbers, setup: plan.setup, training: plan.trainingPlan, meals: empty,
                                    updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let decoded = try JSONDecoder().decode(RemoteProfile.self, from: JSONEncoder().encode(profile))
        #expect(decoded.meals == nil)
        #expect(decoded.personalPlan.meals == nil)
        #expect(decoded.plan == plan.numbers)
        #expect(decoded.setup == plan.setup)
        #expect(decoded.training == plan.trainingPlan)
    }

    @Test func mealsThatLostTheirDietTakeTheSetupsFood() throws {
        let setup = try #require(People.planA().setup)
        #expect(setup.answers.food.diet != nil && !setup.answers.food.allergies.isEmpty)
        var damaged = fullPlan()
        damaged.food = .defaults
        let plan = PersonalPlan(numbers: People.planA().numbers, setup: setup, training: nil, meals: damaged)
        #expect(plan.meals?.food == setup.answers.food.cleaned())
        #expect(plan.meals?.slots == damaged.slots)
        #expect(plan.meals?.generation == damaged.generation)
        // So the writer's request and the checks see the diet and the allergies.
        #expect(MealRequest.make(plan.meals!.emptied("lunch"), slotId: "lunch")?.food.allergies == setup.answers.food.allergies)

        // The same through the cached profile.
        let profile = RemoteProfile(plan: plan.numbers, setup: setup, training: nil, meals: damaged,
                                    updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let decoded = try JSONDecoder().decode(RemoteProfile.self, from: JSONEncoder().encode(profile))
        #expect(decoded.personalPlan.meals?.food == setup.answers.food.cleaned())

        // Meals with a diet keep their own food (Change food), and a legacy plan has no setup food to take.
        var changed = fullPlan()
        changed.food.diet = .vegan
        #expect(PersonalPlan(numbers: plan.numbers, setup: setup, training: nil, meals: changed).meals?.food == changed.food)
        #expect(People.legacy().withMeals(damaged).meals?.food.diet == nil)
    }

    @Test func damagedMealsJsonDecodesSafely() throws {
        let step = String(repeating: "s", count: 500)
        let reasons = (1...25).map { "\"r\($0)\"" }.joined(separator: ",")
        let json = """
        {"version": 2, "generation": "g", "dailyKcal": 2000, "dailyProtein": 150, "keptKcal": "x",
         "reasons": [\(reasons)],
         "slots": [
          {"id": "brunch", "kcal": 100, "protein": 10, "options": []},
          {"id": "lunch", "kcal": 700, "protein": 50, "wanted": 99, "options": [
            {"name": "No id"},
            {"id": "m1", "name": "Meal", "prepMinutes": -4, "steps": ["\(step)", "  "],
             "ingredients": [{"name": "Oats", "grams": 1e9, "kcal": 300}]}]},
          {"id": "lunch", "kcal": 1, "protein": 1, "options": []}
         ]}
        """
        let plan = try JSONDecoder().decode(MealPlan.self, from: Data(json.utf8))
        #expect(plan.slots.map(\.id) == ["lunch"])
        let lunch = try #require(plan.slot("lunch"))
        #expect(lunch.kcal == 700 && lunch.wanted == 0)
        #expect(lunch.options.map(\.id) == ["m1"])
        let m = lunch.options[0]
        #expect(m.prepMinutes == 0 && m.ingredients[0].grams == 0 && m.ingredients[0].kcal == 300)
        #expect(m.steps.count == 1 && m.steps[0].count == 400)
        #expect(plan.reasons.count == 20 && plan.reasons.first == "r6" && plan.reasons.last == "r25")
        #expect(plan.keptKcal == nil)
        let again = try JSONDecoder().decode(MealPlan.self, from: JSONEncoder().encode(plan))
        #expect(again == plan)
    }
}
