#if DEBUG
import Testing
@testable import FitLog

/// Demo mode’s launch options and the made-up person its screenshots show. Never real data.
struct DemoDataTests {
    @Test func demoModeNeedsTheSwitch() {
        #expect(DemoLaunch.parse(["FitLog"]) == nil)
        #expect(DemoLaunch.parse(["FitLog", "-FitLogDemo", "NO"]) == nil)
        #expect(DemoLaunch.parse(["FitLog", "-FitLogDemoTab", "body"]) == nil)
        #expect(DemoLaunch.parse(["FitLog", "-FitLogDemo", "YES"]) == DemoLaunch(tab: .food, sheet: nil))
    }

    @Test func theTabAndSheetComeFromTheirArguments() {
        let args = ["FitLog", "-FitLogDemo", "YES", "-FitLogDemoTab", "progress", "-FitLogDemoSheet", "recipe"]
        #expect(DemoLaunch.parse(args) == DemoLaunch(tab: .progress, sheet: .recipe))
    }

    @Test func unknownValuesFallBackToTheDefaults() {
        let args = ["FitLog", "-FitLogDemo", "YES", "-FitLogDemoTab", "nope", "-FitLogDemoSheet", "nope"]
        #expect(DemoLaunch.parse(args) == DemoLaunch(tab: .food, sheet: nil))
        #expect(DemoLaunch.parse(["FitLog", "-FitLogDemo", "YES", "-FitLogDemoTab"]) == DemoLaunch(tab: .food, sheet: nil))
    }

    @Test func thePersonIsNotTheOwner() {
        let a = DemoData.answers
        #expect(a.training != TrainingAnswers.legacy)
        #expect(a.training.days == 3 && a.training.weekdays == [1, 3, 5])
        #expect(a.training.equipment == .fullGym && a.training.minutes == 60)
        #expect(a.training.experience == .experienced && a.training.soreSpots == [.knees])
        #expect(a.food.diet == .meat && !a.food.snack)
        #expect(PlanRules.problem(a.about, pregnant: false) == nil)
    }

    @Test(arguments: ["2026-12-30", "2027-01-03", "2027-01-04", "2027-02-27"])
    func everyLaunchDayIsWeekSixWithAWorkoutToday(today: String) throws {
        let plan = DemoData.plan(today: today)
        let start = DemoData.startKey(today: today)
        #expect(DayKit.mondayIndex(start) == 0)
        #expect(plan.numbers.startKey == start && plan.week(today) == 6 && plan.setup != nil)
        let days = DemoData.days(today: today, plan: plan)
        #expect(days.first?.date == start && days.last?.date == today)
        #expect(days.count == DayKit.diff(start, today) + 1)
        let now = try #require(days.last)
        #expect(now.meals["breakfast"]?.meal != nil && now.meals["lunch"]?.meal != nil && now.meals["dinner"] == nil)
        #expect(now.workout.session != nil && now.workout.session != "rest" && !now.workout.done)
        #expect(!now.workout.sets.isEmpty)
    }

    @Test func theMealsAreCompleteAndPassTheChecks() throws {
        let plan = DemoData.plan(today: "2026-12-30")
        let meals = try #require(plan.meals)
        #expect(meals.slots.map(\.id) == ["breakfast", "lunch", "dinner"])
        for slot in meals.slots {
            #expect(slot.options.count == 3 && slot.wanted == 0 && !slot.failed && !slot.replacing)
            for meal in slot.options {
                let taken = slot.options.filter { $0.id != meal.id }.map(\.name)
                let context = MealCheckContext(food: meals.food, kcal: slot.kcal, protein: slot.protein, takenNames: taken)
                #expect(MealCheck.problems(written(meal), context).isEmpty, "\(meal.name)")
                #expect(meal.ingredients.allSatisfy { (5...600).contains($0.grams) })
            }
        }
    }

    @Test func theLogTrendsDownAndIsTheSameEveryTime() throws {
        let plan = DemoData.plan(today: "2026-12-30")
        let a = DemoData.days(today: "2026-12-30", plan: plan)
        #expect(a == DemoData.days(today: "2026-12-30", plan: plan))
        let weights = a.compactMap(\.weight)
        #expect(weights.count >= a.count - 6)
        let first = weights.prefix(7).reduce(0, +) / 7, last = weights.suffix(7).reduce(0, +) / 7
        #expect(first - last >= 1.5)
        let names = Set(try #require(plan.meals).slots.flatMap(\.options).map(\.name))
        #expect(a.allSatisfy { $0.meals.values.allSatisfy { $0.meal.map { names.contains($0.name) } ?? true } })
    }

    @Test(arguments: ["2026-12-30", "2027-02-27"])
    func pastCardioDaysLogTheirCardio(today: String) throws {
        let plan = DemoData.plan(today: today)
        let cardio = DemoData.days(today: today, plan: plan).dropLast().filter { day in
            guard let key = day.workout.session, key != "rest" else { return false }
            return TrainingBuilder.session(key, in: plan.trainingPlan).exercises.isEmpty
        }
        #expect(!cardio.isEmpty)
        #expect(cardio.allSatisfy { $0.workout.cardioMin == 25 }, "\(cardio.map { $0.workout.cardioMin ?? 0 })")
    }

    @Test func theRecipeIsTodaysLunch() throws {
        let plan = DemoData.plan(today: "2026-12-30")
        let today = try #require(DemoData.days(today: "2026-12-30", plan: plan).last)
        let recipe = try #require(DemoData.recipe(plan: plan, today: "2026-12-30"))
        #expect(recipe.slotId == "lunch" && recipe.meal.id == today.meals["lunch"]?.meal?.id)
    }

    private func written(_ meal: PlannedMeal) -> WrittenMeal {
        WrittenMeal(name: meal.name, prepMinutes: Double(meal.prepMinutes), planAhead: meal.planAhead,
                    ingredients: meal.ingredients.map {
                        WrittenIngredient(name: $0.name, grams: $0.grams, kcal: $0.kcal,
                                          protein: $0.protein, carbs: $0.carbs, fat: $0.fat)
                    },
                    steps: meal.steps)
    }
}
#endif
