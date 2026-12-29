import Foundation

// MARK: - Types

nonisolated struct MealIngredient: Codable, Equatable, Sendable {
    var name: String
    var grams: Double
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
}

nonisolated struct PlannedMeal: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var prepMinutes: Int
    var planAhead: String?
    var ingredients: [MealIngredient]
    var steps: [String]

    /// The sum of the ingredient lines.
    var macros: Macros {
        ingredients.reduce(Macros()) { $0 + Macros(kcal: $1.kcal, p: $1.protein, c: $1.carbs, f: $1.fat) }
    }
}

nonisolated struct MealSlotPlan: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var kcal: Double
    var protein: Double
    var options: [PlannedMeal]
    /// How many options the writing job still has to write.
    var wanted: Int
    /// True while new options are being written and the old ones are still shown.
    var replacing: Bool
    var failed: Bool
}

nonisolated struct MealPlan: Codable, Equatable, Sendable {
    var version: Int
    var generation: String
    var food: FoodAnswers
    var dailyKcal: Double
    var dailyProtein: Double
    var slots: [MealSlotPlan]
    var reasons: [String]
    var keptKcal: Double?
}

nonisolated struct SlotTarget: Equatable, Sendable {
    let id: String
    let kcal: Double
    let protein: Double
}

// MARK: - Slots

nonisolated enum MealSlots {
    static let ids = ["breakfast", "lunch", "snack", "dinner"]

    static func label(_ id: String) -> String {
        switch id {
        case "breakfast": return "Breakfast"
        case "lunch": return "Lunch"
        case "snack": return "Snack"
        case "dinner": return "Dinner"
        default: return id
        }
    }

    static func targets(kcal: Double, protein: Double, snack: Bool) -> [SlotTarget] {
        let shares: [(String, Double)] = snack
            ? [("breakfast", 0.25), ("lunch", 0.30), ("snack", 0.15), ("dinner", 0.30)]
            : [("breakfast", 0.30), ("lunch", 0.35), ("dinner", 0.35)]
        return shares.map { SlotTarget(id: $0.0, kcal: (kcal * $0.1).rounded(), protein: (protein * $0.1).rounded()) }
    }
}

// MARK: - Changes

nonisolated extension MealPlan {
    static let maxReasons = 20

    static func fresh(food: FoodAnswers, kcal: Double, protein: Double, reasons: [String], generation: String) -> MealPlan {
        let slots = MealSlots.targets(kcal: kcal, protein: protein, snack: food.snack).map {
            MealSlotPlan(id: $0.id, kcal: $0.kcal, protein: $0.protein, options: [], wanted: 3, replacing: false, failed: false)
        }
        return MealPlan(version: 1, generation: generation, food: food, dailyKcal: kcal, dailyProtein: protein,
                        slots: slots, reasons: reasons, keptKcal: nil)
    }

    func rewritten(kcal: Double, protein: Double, keepingOld: Bool, generation: String) -> MealPlan {
        var plan = self
        plan.slots = MealSlots.targets(kcal: kcal, protein: protein, snack: food.snack).map { t in
            let old = keepingOld ? (slot(t.id)?.options ?? []) : []
            return MealSlotPlan(id: t.id, kcal: t.kcal, protein: t.protein, options: old, wanted: 3,
                                replacing: !old.isEmpty, failed: false)
        }
        plan.dailyKcal = kcal
        plan.dailyProtein = protein
        plan.generation = generation
        plan.keptKcal = nil
        return plan
    }

    /// Write more, or Try again. After a failed rewrite (`replacing` and `failed`) it asks for three new options
    /// again, with the old ones shown until they arrive; otherwise for the missing ones.
    func requestingMore(_ slotId: String) -> MealPlan {
        var plan = self
        guard let i = plan.slots.firstIndex(where: { $0.id == slotId }) else { return self }
        let slot = plan.slots[i]
        plan.slots[i].wanted = slot.replacing && slot.failed ? 3 : max(0, 3 - slot.options.count)
        plan.slots[i].failed = false
        return plan
    }

    /// The plan without one option, asking for one more and saving the reason. A meal that's no longer in the
    /// slot (a download replaced the options while Not for me was open) changes nothing.
    func removing(_ mealId: String, from slotId: String, reason: String) -> MealPlan {
        var plan = self
        guard let i = plan.slots.firstIndex(where: { $0.id == slotId }),
              plan.slots[i].options.contains(where: { $0.id == mealId }) else { return self }
        plan.slots[i].options.removeAll { $0.id == mealId }
        let room = max(0, 3 - plan.slots[i].options.count)
        plan.slots[i].wanted = min(plan.slots[i].wanted + 1, room)
        plan.slots[i].failed = false
        let text = clampText(reason)
        if !text.isEmpty {
            plan.reasons.append(text)
            plan.reasons = Array(plan.reasons.suffix(MealPlan.maxReasons))
        }
        return plan
    }

    func keeping(kcal: Double) -> MealPlan {
        var plan = self
        plan.keptKcal = kcal
        return plan
    }

    func slot(_ id: String) -> MealSlotPlan? {
        slots.first { $0.id == id }
    }

    var hasPending: Bool {
        slots.contains { $0.wanted > 0 }
    }
}

// MARK: - Lenient decoding

nonisolated extension MealIngredient {
    enum CodingKeys: String, CodingKey { case name, grams, kcal, protein, carbs, fat }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = clampText(try c.decode(String.self, forKey: .name), 120)
        guard !name.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .name, in: c, debugDescription: "empty name")
        }
        self.init(name: name,
                  grams: c.lenientNumber(.grams, 0...5_000, default: 0),
                  kcal: c.lenientNumber(.kcal, 0...10_000, default: 0),
                  protein: c.lenientNumber(.protein, 0...1_000, default: 0),
                  carbs: c.lenientNumber(.carbs, 0...1_000, default: 0),
                  fat: c.lenientNumber(.fat, 0...1_000, default: 0))
    }
}

nonisolated extension PlannedMeal {
    enum CodingKeys: String, CodingKey { case id, name, prepMinutes, planAhead, ingredients, steps }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = clampText(try c.decode(String.self, forKey: .id), 64)
        guard !id.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "empty id")
        }
        let ahead = c.lenientText(.planAhead, limit: 400)
        let ingredients: [MealIngredient] = c.lenientList(.ingredients)
        let steps: [String] = c.lenientList(.steps)
        self.init(id: id,
                  name: c.lenientText(.name, limit: 120),
                  prepMinutes: c.lenientInt(.prepMinutes, 0...1_440, default: 0),
                  planAhead: ahead.isEmpty ? nil : ahead,
                  ingredients: Array(ingredients.prefix(20)),
                  steps: Array(steps.map { clampText($0, 400) }.filter { !$0.isEmpty }.prefix(12)))
    }
}

nonisolated extension MealSlotPlan {
    enum CodingKeys: String, CodingKey { case id, kcal, protein, options, wanted, replacing, failed }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .id)
        guard MealSlots.ids.contains(id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "unknown slot")
        }
        let options: [PlannedMeal] = c.lenientList(.options)
        self.init(id: id,
                  kcal: c.lenientNumber(.kcal, 0...5_000, default: 0),
                  protein: c.lenientNumber(.protein, 0...500, default: 0),
                  options: Array(options.prefix(3)),
                  wanted: c.lenientInt(.wanted, 0...3, default: 0),
                  replacing: c.lenient(.replacing) ?? false,
                  failed: c.lenient(.failed) ?? false)
    }
}

nonisolated extension MealPlan {
    enum CodingKeys: String, CodingKey {
        case version, generation, food, dailyKcal, dailyProtein, slots, reasons, keptKcal
    }

    /// Meals with no usable slot throw, so they read as no meals: the Food tab shows the plan's empty state, and the
    /// plan sheet offers Write my meals.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let slots: [MealSlotPlan] = c.lenientList(.slots)
        var seen = Set<String>()
        let unique = slots.filter { seen.insert($0.id).inserted }
        guard !unique.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .slots, in: c, debugDescription: "no usable slot")
        }
        let reasons: [String] = c.lenientList(.reasons)
        let food: FoodAnswers = c.lenient(.food) ?? FoodAnswers.defaults
        self.init(version: c.lenientInt(.version, 1...1_000_000, default: 1),
                  generation: c.lenientText(.generation, limit: 64),
                  food: food,
                  dailyKcal: c.lenientNumber(.dailyKcal, 0...10_000, default: 0),
                  dailyProtein: c.lenientNumber(.dailyProtein, 0...1_000, default: 0),
                  slots: unique,
                  reasons: Array(reasons.map { clampText($0, 200) }.suffix(MealPlan.maxReasons)),
                  keptKcal: sane(c.lenient(.keptKcal), 0...10_000))
    }
}
