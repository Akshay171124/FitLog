#if DEBUG
import Foundation

/// The made-up person demo mode shows, for the README screenshots. Never real data, and nothing random: the same
/// launch day always gives the same plan and log. Debug builds only.
nonisolated enum DemoData {
    static let uid = "demo-person"

    static var user: FirebaseUser {
        FirebaseUser(uid: uid, email: "sam.rivera@example.com", displayName: "Sam Rivera")
    }

    /// Three full-body days at a full gym with sore knees, so the week is nothing like the legacy training.
    static var answers: SetupAnswers {
        SetupAnswers(
            about: AboutYou(sex: .female, age: 36, heightCm: 168, weightKg: 76.8, dailyLife: .someOnFeet),
            goalWeight: 68,
            training: TrainingAnswers(days: 3, weekdays: [1, 3, 5], minutes: 60, equipment: .fullGym,
                                      experience: .experienced, soreSpots: [.knees]),
            food: FoodAnswers(diet: .meat, rules: "", allergies: [], otherAllergies: "", dislikes: "",
                              cuisines: ["Mediterranean", "Mexican"], otherCuisines: "", place: "Lisbon, Portugal",
                              kitchen: [.oven, .blender], skill: .comfortable, cookMinutes: 30, budget: .moderate,
                              snack: false, loves: ""))
    }

    /// The Monday five weeks before the Monday of today’s week, so today is always in week 6.
    static func startKey(today: String) -> String {
        DayKit.add(DayKit.add(today, days: -DayKit.mondayIndex(today)), days: -35)
    }

    /// The plan from the answers, with the hand-written meals fitted to its targets.
    static func plan(today: String) -> PersonalPlan {
        let plan = PlanRules.makePlan(answers, startKey: startKey(today: today))
        return plan.withMeals(meals(food: answers.food, kcal: plan.numbers.kcal, protein: plan.numbers.protein))
    }

    /// Today’s picked lunch, for the recipe sheet.
    static func recipe(plan: PersonalPlan, today: String) -> (slotId: String, meal: PlannedMeal)? {
        guard let id = days(today: today, plan: plan).last?.meals["lunch"]?.meal?.id,
              let meal = plan.meals?.slot("lunch")?.options.first(where: { $0.id == id }) else { return nil }
        return ("lunch", meal)
    }

    // MARK: Meals

    static func meals(food: FoodAnswers, kcal: Double, protein: Double) -> MealPlan {
        let slots = MealSlots.targets(kcal: kcal, protein: protein, snack: food.snack).map { target in
            MealSlotPlan(id: target.id, kcal: target.kcal, protein: target.protein,
                         options: (recipes[target.id] ?? []).enumerated().map { i, recipe in
                             recipe.planned(id: "demo-\(target.id)-\(i + 1)", kcal: target.kcal)
                         },
                         wanted: 0, replacing: false, failed: false)
        }
        return MealPlan(version: 1, generation: "demo", food: food, dailyKcal: kcal, dailyProtein: protein,
                        slots: slots, reasons: [], keptKcal: nil)
    }

    /// Per 100 g. Calories come from the macros, so every ingredient adds up.
    private struct Food {
        let name: String
        let p, c, f: Double
    }

    private struct Recipe {
        let name: String
        let minutes: Int
        let items: [(Food, Double)]
        let steps: [String]

        /// The recipe scaled to a slot’s calories, grams rounded to 5 g.
        func planned(id: String, kcal target: Double) -> PlannedMeal {
            let base = items.reduce(0.0) { $0 + kcal($1.0, grams: $1.1) }
            let scale = base > 0 ? target / base : 1
            let ingredients = items.map { food, grams -> MealIngredient in
                let g = max(5, (grams * scale / 5).rounded() * 5)
                return MealIngredient(name: food.name, grams: g, kcal: round1(kcal(food, grams: g)),
                                      protein: round1(food.p * g / 100), carbs: round1(food.c * g / 100),
                                      fat: round1(food.f * g / 100))
            }
            return PlannedMeal(id: id, name: name, prepMinutes: minutes, planAhead: nil,
                               ingredients: ingredients, steps: steps)
        }

        private func kcal(_ food: Food, grams: Double) -> Double {
            (4 * food.p + 4 * food.c + 9 * food.f) * grams / 100
        }

        private func round1(_ x: Double) -> Double { (x * 10).rounded() / 10 }
    }

    private static var recipes: [String: [Recipe]] {
        let yogurt = Food(name: "Greek yogurt", p: 10, c: 4, f: 2)
        let oats = Food(name: "Rolled oats", p: 13, c: 67, f: 7)
        let blueberries = Food(name: "Blueberries", p: 0.7, c: 14, f: 0.3)
        let honey = Food(name: "Honey", p: 0.3, c: 82, f: 0)
        let eggs = Food(name: "Eggs", p: 13, c: 1, f: 10)
        let whites = Food(name: "Egg whites", p: 11, c: 1, f: 0.2)
        let spinach = Food(name: "Spinach", p: 3, c: 4, f: 0.4)
        let feta = Food(name: "Feta", p: 14, c: 4, f: 21)
        let bread = Food(name: "Whole-grain bread", p: 13, c: 41, f: 4)
        let tortilla = Food(name: "Whole-wheat tortilla", p: 9, c: 50, f: 7)
        let beans = Food(name: "Black beans, cooked", p: 9, c: 24, f: 0.5)
        let salsa = Food(name: "Tomato salsa", p: 1.5, c: 7, f: 0.2)
        let chicken = Food(name: "Chicken breast", p: 31, c: 0, f: 3.6)
        let quinoa = Food(name: "Quinoa, cooked", p: 4.4, c: 21, f: 1.9)
        let cucumber = Food(name: "Cucumber", p: 0.7, c: 3.6, f: 0.1)
        let tomatoes = Food(name: "Cherry tomatoes", p: 0.9, c: 3.9, f: 0.2)
        let hummus = Food(name: "Hummus", p: 8, c: 14, f: 10)
        let lemon = Food(name: "Lemon juice", p: 0.4, c: 7, f: 0.2)
        let turkey = Food(name: "Lean ground turkey", p: 27, c: 0, f: 8)
        let lettuce = Food(name: "Romaine lettuce", p: 1.2, c: 3.3, f: 0.3)
        let corn = Food(name: "Sweet corn", p: 3.3, c: 19, f: 1.4)
        let avocado = Food(name: "Avocado", p: 2, c: 9, f: 15)
        let lime = Food(name: "Lime juice", p: 0.4, c: 8, f: 0.1)
        let onion = Food(name: "Red onion", p: 1.1, c: 9, f: 0.1)
        let salmon = Food(name: "Salmon fillet", p: 22, c: 0, f: 12)
        let couscous = Food(name: "Couscous, cooked", p: 3.8, c: 23, f: 0.2)
        let zucchini = Food(name: "Zucchini", p: 1.2, c: 3.1, f: 0.3)
        let oil = Food(name: "Olive oil", p: 0, c: 0, f: 100)
        let shrimp = Food(name: "Shrimp", p: 24, c: 0.2, f: 0.3)
        let rice = Food(name: "Brown rice, cooked", p: 2.6, c: 23, f: 0.9)
        let peppers = Food(name: "Bell peppers", p: 1, c: 6, f: 0.3)
        let beef = Food(name: "Lean beef sirloin", p: 27, c: 0, f: 7)
        let sweetPotato = Food(name: "Sweet potato", p: 1.6, c: 20, f: 0.1)
        return [
            "breakfast": [
                Recipe(name: "Greek yogurt bowl with oats and blueberries", minutes: 5,
                       items: [(yogurt, 320), (oats, 40), (blueberries, 100), (honey, 10)],
                       steps: ["Spoon the yogurt into a bowl.", "Top with the oats and blueberries.",
                               "Drizzle with the honey."]),
                Recipe(name: "Spinach and feta scramble on toast", minutes: 12,
                       items: [(eggs, 150), (whites, 100), (spinach, 60), (feta, 30), (bread, 60)],
                       steps: ["Whisk the eggs and egg whites.", "Wilt the spinach in a nonstick pan.",
                               "Add the eggs and stir until just set, then crumble in the feta.",
                               "Serve on the toasted bread."]),
                Recipe(name: "Black bean breakfast burrito", minutes: 15,
                       items: [(tortilla, 70), (whites, 150), (eggs, 50), (beans, 80), (salsa, 60)],
                       steps: ["Scramble the egg whites and egg.", "Warm the beans.",
                               "Fill the warm tortilla with the eggs, beans and salsa, then roll it up."]),
            ],
            "lunch": [
                Recipe(name: "Chicken quinoa bowl with hummus", minutes: 20,
                       items: [(chicken, 150), (quinoa, 150), (cucumber, 100), (tomatoes, 80), (hummus, 40),
                               (lemon, 15)],
                       steps: ["Grill the chicken and slice it.", "Chop the cucumber and halve the tomatoes.",
                               "Build the bowl on the quinoa, add the hummus and finish with lemon juice."]),
                Recipe(name: "Turkey taco salad", minutes: 20,
                       items: [(turkey, 130), (lettuce, 100), (corn, 60), (beans, 60), (avocado, 40), (salsa, 50),
                               (lime, 10)],
                       steps: ["Brown the turkey with a pinch of cumin and chili.", "Chop the lettuce and avocado.",
                               "Top the lettuce with the turkey, corn, beans, avocado and salsa.",
                               "Squeeze over the lime juice."]),
                Recipe(name: "Greek chicken wrap", minutes: 15,
                       items: [(tortilla, 70), (chicken, 120), (yogurt, 60), (cucumber, 50), (tomatoes, 50),
                               (feta, 20), (onion, 20)],
                       steps: ["Grate half the cucumber into the yogurt for a quick sauce.",
                               "Slice the chicken, the rest of the cucumber, the tomatoes and the onion.",
                               "Spread the sauce on the tortilla, add the filling and the feta, and roll it up."]),
            ],
            "dinner": [
                Recipe(name: "Lemon herb salmon with couscous", minutes: 25,
                       items: [(salmon, 170), (couscous, 120), (zucchini, 150), (oil, 5), (lemon, 15)],
                       steps: ["Roast the salmon at 200 °C for 12 to 15 minutes.",
                               "Slice the zucchini and sauté it in the olive oil.",
                               "Serve with the couscous and pour over the lemon juice."]),
                Recipe(name: "Shrimp fajita rice bowl", minutes: 20,
                       items: [(shrimp, 180), (rice, 150), (peppers, 120), (onion, 50), (oil, 5), (lime, 10)],
                       steps: ["Slice the peppers and onion.", "Sear them in the olive oil until charred at the edges.",
                               "Add the shrimp and cook for 3 minutes.", "Serve over the rice with the lime juice."]),
                Recipe(name: "Beef and sweet potato skillet", minutes: 30,
                       items: [(beef, 150), (sweetPotato, 200), (spinach, 80), (onion, 40), (oil, 5)],
                       steps: ["Dice the sweet potato and cook it in the olive oil until tender.",
                               "Add the onion and the sliced beef and cook for 4 minutes.",
                               "Stir in the spinach until it wilts."]),
            ],
        ]
    }

    // MARK: The log

    private static let wobble: [Double] = [0, 0.3, -0.2, 0.4, 0.1, -0.3, 0.2, -0.1, 0.3, -0.2]
    private static let steps: [Double] = [8400, 10250, 7300, 9100, 11800, 6900, 9600, 8800, 12100, 7700]
    private static let water = [8, 7, 9, 6, 10, 8, 7]
    private static let sleep: [Double] = [7.5, 6.8, 7.2, 8, 7, 6.5, 7.8]
    private static let notes = [3: "Felt strong today.", 11: "Prepped lunches for the week.",
                                19: "Long walk after dinner.", 26: "Slept badly, kept the workout light.",
                                33: "New best on the rows."]
    private static let loads: [Double] = [95, 75, 55, 40, 30, 25]

    /// One day for every date from the start to today. Today is half done.
    static func days(today: String, plan: PersonalPlan) -> [DayLog] {
        let start = plan.numbers.startKey
        let total = DayKit.diff(start, today)
        guard total >= 0 else { return [] }
        return (0...total).map { i in
            day(DayKit.add(start, days: i), index: i, isToday: i == total, plan: plan)
        }
    }

    private static func day(_ key: String, index i: Int, isToday: Bool, plan: PersonalPlan) -> DayLog {
        var d = DayLog(date: key)
        if isToday || i % 9 != 4 {
            // At the plan’s own pace, so Progress reads on track.
            let pace = plan.setup?.timeline.pace ?? 0.45
            let kg = answers.about.weightKg - pace * Double(i) / 7 + wobble[i % wobble.count]
            d.weight = (kg * 10).rounded() / 10
        }
        if DayKit.mondayIndex(key) == 0 { d.waist = ((88 - 0.5 * Double(i / 7)) * 10).rounded() / 10 }
        let slots = plan.meals?.slots ?? []
        for (n, slot) in slots.enumerated() where !(isToday && slot.id == "dinner") {
            let pick = (i + n) % 3
            guard slot.options.indices.contains(pick) else { continue }
            d.meals[slot.id] = MealEntry(opt: ["A", "B", "C"][pick], portion: 1, meal: slot.options[pick].snapshot)
        }
        // Today shows a strength session even on a rest or cardio day, as if picked in the session picker.
        func hasExercises(_ key: String) -> Bool {
            key != "rest" && !TrainingBuilder.session(key, in: plan.trainingPlan).exercises.isEmpty
        }
        let planned = plan.plannedSession(key)
        let firstStrength = plan.trainingPlan.week.first(where: hasExercises) ?? planned
        let session = isToday && !hasExercises(planned) ? firstStrength : planned
        if session != "rest" {
            let shown = TrainingBuilder.session(session, in: plan.trainingPlan)
            if shown.exercises.isEmpty && !isToday { d.workout.cardioMin = 25 }
            let phase = plan.phases.phase(plan.week(key))
            let week = Double(plan.week(key) - 1)
            let logged = isToday ? (shown.exercises.count + 1) / 2 : shown.exercises.count
            d.workout.session = session
            for (j, exercise) in shown.exercises.prefix(logged).enumerated() {
                let count = DayKit.setCount(exercise.sets, index: j, phase: phase)
                let weight = exercise.load && !exercise.timed ? loads[j % loads.count] + 5 * week : nil
                let reps = Double(exercise.reps.prefix { $0.isNumber }) ?? 10
                d.workout.sets[exercise.id] = Array(repeating: SetEntry(w: weight, r: reps), count: max(1, count))
            }
            d.workout.done = !isToday
            if !isToday && i % 2 == 0 && !shown.exercises.isEmpty { d.workout.cardioMin = 15 }
            d.workout.mobility = !isToday && i % 3 == 0
        }
        d.steps = isToday ? 4200 : steps[i % steps.count]
        d.water = isToday ? 4 : water[i % water.count]
        d.sleep = sleep[i % sleep.count]
        d.notes = isToday ? "" : notes[i] ?? ""
        return d
    }
}
#endif
