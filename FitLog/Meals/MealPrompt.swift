import Foundation

/// Everything the writer needs to ask for one slot's options.
nonisolated struct MealRequest: Equatable, Sendable {
    var food: FoodAnswers
    var slotId: String
    var kcal: Double
    var protein: Double
    var count: Int
    var slotNames: [String]
    var otherNames: [String]
    var reasons: [String]

    /// The request for a slot's missing options, from the numbers recorded on the slot. Nil when the slot is
    /// missing or wants nothing.
    static func make(_ plan: MealPlan, slotId: String) -> MealRequest? {
        guard let slot = plan.slot(slotId), slot.wanted > 0 else { return nil }
        return MealRequest(food: plan.food, slotId: slotId, kcal: slot.kcal, protein: slot.protein, count: slot.wanted,
                           slotNames: slot.options.map(\.name),
                           otherNames: plan.slots.filter { $0.id != slotId }.flatMap { $0.options.map(\.name) },
                           reasons: plan.reasons)
    }
}

nonisolated extension Diet {
    var promptText: String {
        switch self {
        case .vegetarianNoEggs: return "vegetarian, no eggs (dairy is fine)"
        case .vegetarianEggs: return "vegetarian, eggs are fine"
        case .vegan: return "vegan (no meat, fish, eggs, dairy or honey)"
        case .pescatarian: return "pescatarian (fish and seafood, no other meat)"
        case .meat: return "eats meat"
        }
    }
}

nonisolated extension Appliance {
    var promptText: String {
        switch self {
        case .pressureCooker: return "pressure cooker"
        case .oven: return "oven"
        case .microwave: return "microwave"
        case .blender: return "blender"
        case .airFryer: return "air fryer"
        }
    }
}

nonisolated extension CookingSkill {
    var promptText: String {
        switch self {
        case .beginner: return "beginner"
        case .comfortable: return "comfortable"
        case .confident: return "confident"
        }
    }
}

nonisolated extension Budget {
    var promptText: String {
        switch self {
        case .tight: return "tight"
        case .moderate: return "moderate"
        case .noLimit: return "no limit"
        }
    }
}

nonisolated enum MealPrompt {
    static let system = "You are a registered dietitian writing meal options for a fat-loss app. Be accurate with nutrition numbers."

    private static func whole(_ x: Double) -> String {
        String(Int(min(max(x, -1e9), 1e9).rounded()))
    }

    private static func listed(_ items: [String], empty: String) -> String {
        let clean = items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return clean.isEmpty ? empty : clean.joined(separator: ", ")
    }

    private static func section(_ title: String, _ lines: [String]) -> String? {
        let clean = lines.filter { !$0.isEmpty }
        guard !clean.isEmpty else { return nil }
        return ([title] + clean.map { "- \($0)" }).joined(separator: "\n")
    }

    static func text(_ request: MealRequest, count: Int, taken: [String], failures: [String]) -> String {
        let food = request.food
        let kcal = whole(request.kcal)
        let minimumProtein = whole(max(0, request.protein - 5))
        let minutes = food.cookMinutes.map { "\($0) minutes" } ?? "no limit"
        let answers = [
            "Their food answers:",
            "- Diet: \(food.diet?.promptText ?? "no restrictions")",
            "- Other food rules: \(listed([food.rules], empty: "none"))",
            "- Allergies and intolerances: \(listed(food.allergies.map(\.checkText) + [food.otherAllergies], empty: "none"))",
            "- Dislikes: \(listed([food.dislikes], empty: "none"))",
            "- Cuisines they like: \(listed(food.cuisines + [food.otherCuisines], empty: "any"))",
            "- Where they live: \(listed([food.place], empty: "not given"))",
            "- Kitchen: a stove, plus \(listed(food.kitchen.map(\.promptText), empty: "nothing else"))",
            "- Cooking skill: \(food.skill.promptText)",
            "- Active cooking time per meal: \(minutes)",
            "- Budget: \(food.budget.promptText)",
            "- Foods or dishes they love: \(listed([food.loves], empty: "not given"))",
        ].joined(separator: "\n")

        var blocks: [String] = [
            "Write \(count) meal options for \(MealSlots.label(request.slotId).lowercased()) for one person on a fat-loss plan.",
            answers,
            "Each option: about \(kcal) kcal and at least \(whole(request.protein)) g protein.",
        ]
        if let b = section("Options they already have for this meal (write different ones):", request.slotNames + taken) { blocks.append(b) }
        if let b = section("Their other meals (don’t repeat them):", request.otherNames) { blocks.append(b) }
        if let b = section("Meals they turned down, and why:", request.reasons) { blocks.append(b) }
        if let b = section("Your last answer had options that didn’t pass:", failures) { blocks.append(b) }
        blocks.append("""
            Rules:
            - Each option’s calories within 5% of \(kcal) kcal, and protein at least \(minimumProtein) g.
            - Give every ingredient in grams as bought: raw or dry weight (dry lentils, raw rice, raw meat), and measure cooking oil, ghee and butter.
            - Name each ingredient the way the person would buy it where they live, and give its calories, protein, carbs and fat for the grams used. Never swap in a different food under another name (for example cottage cheese for paneer).
            - 3 to 6 short steps.
            - prepMinutes is active cooking time. Soaking, marinating or chilling ahead goes in planAhead and in the first step, and doesn’t count toward prepMinutes.
            - Follow the diet, the food rules, the allergies and the dislikes strictly. Leave out anything that might break them (for example kimchi, which usually has fish sauce, for a vegan).
            - Prefer their cuisines and the foods they love, and stay within their budget, kitchen and skill.
            """)
        return blocks.joined(separator: "\n\n")
    }
}
