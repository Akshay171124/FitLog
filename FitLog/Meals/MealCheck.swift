import Foundation

// MARK: - What Gemini wrote

nonisolated struct WrittenIngredient: Equatable, Sendable {
    var name: String
    var grams, kcal, protein, carbs, fat: Double?
}

nonisolated struct WrittenMeal: Equatable, Sendable {
    var name: String
    var prepMinutes: Double?
    var planAhead: String?
    var ingredients: [WrittenIngredient]
    var steps: [String]

    var kcal: Double { ingredients.reduce(0) { $0 + ($1.kcal ?? 0) } }
    var protein: Double { ingredients.reduce(0) { $0 + ($1.protein ?? 0) } }
    var carbs: Double { ingredients.reduce(0) { $0 + ($1.carbs ?? 0) } }
    var fat: Double { ingredients.reduce(0) { $0 + ($1.fat ?? 0) } }
}

/// Reads Gemini's JSON answer, `{"options":[...]}`, into plain values. Missing or odd fields never throw.
nonisolated enum MealResponse {
    enum Key: String, CaseIterable {
        case options, name, prepMinutes, planAhead, ingredients, grams, kcal, protein, carbs, fat, steps
    }

    static func decode(_ text: String) -> [WrittenMeal]? {
        guard let data = unfenced(text).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let options = root[Key.options.rawValue] as? [Any] else { return nil }
        return options.compactMap { meal($0) }
    }

    /// The text without a surrounding Markdown code fence.
    private static func unfenced(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix("```") else { return s }
        if let newline = s.firstIndex(of: "\n") {
            s = String(s[s.index(after: newline)...])
        } else {
            s = String(s.dropFirst(3))
        }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasSuffix("```") { s = String(s.dropLast(3)) }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func meal(_ value: Any) -> WrittenMeal? {
        guard let o = value as? [String: Any],
              let name = o[Key.name.rawValue] as? String,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let list = o[Key.ingredients.rawValue] as? [Any] else { return nil }
        let steps = (o[Key.steps.rawValue] as? [Any])?.compactMap { $0 as? String } ?? []
        return WrittenMeal(name: name, prepMinutes: number(o[Key.prepMinutes.rawValue]),
                           planAhead: o[Key.planAhead.rawValue] as? String,
                           ingredients: list.compactMap { ingredient($0) }, steps: steps)
    }

    private static func ingredient(_ value: Any) -> WrittenIngredient? {
        guard let o = value as? [String: Any],
              let name = o[Key.name.rawValue] as? String,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return WrittenIngredient(name: name, grams: number(o[Key.grams.rawValue]), kcal: number(o[Key.kcal.rawValue]),
                                 protein: number(o[Key.protein.rawValue]), carbs: number(o[Key.carbs.rawValue]),
                                 fat: number(o[Key.fat.rawValue]))
    }

    /// A JSON number as a Double (an integer counts); nil for anything else, including true and false.
    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let d = n.doubleValue
        return d.isFinite ? d : nil
    }
}

// MARK: - The checks

nonisolated struct MealCheckContext: Equatable, Sendable {
    var food: FoodAnswers
    var kcal: Double
    var protein: Double
    var takenNames: [String]
}

nonisolated enum MealProblem: Equatable, Sendable {
    case noName
    case calories(Int, low: Int, high: Int)
    case protein(Int, minimum: Int)
    case macrosDontAddUp
    case ingredientCount(Int)
    case grams(String)
    case badNumber(String)
    case tooLong(minutes: Int, limit: Int)
    case sameName
    case noSteps
    case blocked(ingredient: String, because: String)

    var text: String {
        switch self {
        case .noName: return "it has no name"
        case .calories(let kcal, let low, let high): return "\(kcal) kcal; it needs \(low) to \(high)"
        case .protein(let g, let minimum): return "\(g) g protein; it needs at least \(minimum)"
        case .macrosDontAddUp: return "the protein, carbs and fat don’t add up to the calories"
        case .ingredientCount(let n): return "\(n) ingredients; it needs 2 to 15"
        case .grams(let name): return "\(name): the amount in grams is out of range"
        case .badNumber(let name): return "\(name): a number is missing or out of range"
        case .tooLong(let minutes, let limit): return "takes \(minutes) minutes; the limit is \(limit)"
        case .sameName: return "it has the same name as another meal"
        case .noSteps: return "it has no steps"
        case .blocked(let ingredient, let because): return "\(ingredient): \(because)"
        }
    }
}

nonisolated enum MealCheck {
    static func problems(_ meal: WrittenMeal, _ context: MealCheckContext) -> [MealProblem] {
        var found: [MealProblem] = []
        let name = meal.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { found.append(.noName) }

        let kcal = meal.kcal
        let low = context.kcal * 0.9, high = context.kcal * 1.1
        if kcal < low || kcal > high {
            found.append(.calories(Int(kcal.rounded()), low: Int(low.rounded()), high: Int(high.rounded())))
        }
        let minimumProtein = context.protein - 5
        if meal.protein + 0.001 < minimumProtein {
            found.append(.protein(Int(meal.protein.rounded()), minimum: Int(minimumProtein.rounded())))
        }
        if abs(4 * meal.protein + 4 * meal.carbs + 9 * meal.fat - kcal) > 0.15 * kcal {
            found.append(.macrosDontAddUp)
        }
        if meal.ingredients.count < 2 || meal.ingredients.count > 15 {
            found.append(.ingredientCount(meal.ingredients.count))
        }
        for i in meal.ingredients {
            if let g = i.grams, g < 1 || g > 1000 { found.append(.grams(i.name)) }
        }
        for i in meal.ingredients where !numbersAreSane(i) { found.append(.badNumber(i.name)) }
        if let p = meal.prepMinutes {
            if p < 0 || p > 1440 { found.append(.badNumber("prep time")) }
        } else {
            found.append(.badNumber("prep time"))
        }
        if let limit = context.food.cookMinutes, let p = meal.prepMinutes, p >= 0, p <= 1440, p > Double(limit) {
            found.append(.tooLong(minutes: Int(p.rounded()), limit: limit))
        }
        if context.takenNames.contains(where: { normal($0) == normal(meal.name) }) { found.append(.sameName) }
        if !meal.steps.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            found.append(.noSteps)
        }
        for i in meal.ingredients {
            if let why = BlockedWords.reason(i.name, food: context.food) {
                found.append(.blocked(ingredient: i.name, because: why))
            }
        }
        return found
    }

    private static func normal(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func numbersAreSane(_ i: WrittenIngredient) -> Bool {
        func within(_ v: Double?, _ max: Double) -> Bool {
            guard let v else { return false }
            return v >= 0 && v <= max
        }
        return i.grams != nil && within(i.kcal, 3000) && within(i.protein, 300) && within(i.carbs, 300) && within(i.fat, 300)
    }
}

// MARK: - Blocked ingredients

nonisolated extension Allergy {
    /// The allergy in a sentence ("you’re allergic to tree nuts"), also used by the meal prompt.
    var checkText: String {
        switch self {
        case .peanuts: return "peanuts"
        case .treeNuts: return "tree nuts"
        case .milk: return "milk"
        case .eggs: return "eggs"
        case .gluten: return "gluten"
        case .soy: return "soy"
        case .fish: return "fish"
        case .shellfish: return "shellfish"
        case .sesame: return "sesame"
        }
    }
}

nonisolated enum BlockedWords {
    private struct Rule {
        var words: [String]
        var safe: [String]
        var reason: String
    }

    static let meat = ["chicken", "beef", "pork", "lamb", "mutton", "goat", "turkey", "bacon", "ham", "sausage", "chorizo",
                       "salami", "pepperoni", "prosciutto", "veal", "duck", "venison", "gelatin", "gelatine", "lard", "suet"]
    static let meatSafe = ["vegan", "vegetarian", "plant based", "meatless", "meat free"]

    static let seafood = ["fish", "salmon", "tuna", "cod", "tilapia", "sardine", "anchovy", "anchovies", "mackerel", "trout",
                          "halibut", "haddock", "pollock", "snapper", "swordfish", "herring", "catfish", "bass", "prawn",
                          "shrimp", "crab", "lobster", "mussel", "clam", "oyster", "scallop", "squid", "calamari", "octopus",
                          "crayfish", "seafood", "bonito", "dashi", "worcestershire", "surimi", "caviar", "roe"]
    static let seafoodSafe = ["vegan", "vegetarian", "plant based", "oyster mushroom"]

    static let egg = ["egg", "mayonnaise", "mayo", "meringue"]
    static let eggSafe = ["eggless", "egg free", "vegan"]

    static let dairy = ["milk", "cheese", "paneer", "yogurt", "yoghurt", "curd", "dahi", "butter", "ghee", "cream", "whey",
                        "casein", "kefir", "buttermilk", "chaas", "lassi", "raita", "khoa", "khoya", "ricotta", "mozzarella",
                        "feta", "parmesan", "cheddar", "halloumi", "labneh", "tzatziki", "custard"]
    static let dairySafe = ["soy milk", "soya milk", "almond milk", "oat milk", "coconut milk", "coconut cream", "coconut yogurt",
                            "rice milk", "cashew milk", "pea milk", "nut milk", "hemp milk", "plant milk", "bean curd",
                            "peanut butter", "almond butter", "cashew butter", "nut butter", "seed butter", "sunflower butter",
                            "cocoa butter", "butter beans", "cream of tartar", "dairy free", "vegan", "plant based"]

    static let gluten = ["wheat", "flour", "bread", "pasta", "spaghetti", "macaroni", "noodle", "couscous", "bulgur", "barley",
                         "rye", "farro", "spelt", "semolina", "sooji", "suji", "rava", "maida", "atta", "seitan", "soy sauce",
                         "pita", "naan", "roti", "chapati", "paratha", "phulka", "thepla", "puri", "orzo", "freekeh", "oat",
                         "oats", "oatmeal", "tortilla", "cracker", "breadcrumb", "panko", "malt", "beer", "bun", "bagel",
                         "croissant", "muesli", "granola"]
    static let glutenSafe = ["gluten free", "rice flour", "almond flour", "chickpea flour", "gram flour", "soy flour",
                             "coconut flour", "corn flour", "tapioca flour", "buckwheat", "sorghum", "jowar", "bajra", "ragi",
                             "millet", "cassava flour", "potato flour", "rice noodle", "glass noodle", "rice cracker",
                             "corn tortilla", "tamari", "rice rava"]

    static let peanuts = ["peanut", "groundnut"]
    static let treeNuts = ["almond", "cashew", "walnut", "pecan", "pistachio", "hazelnut", "macadamia", "brazil nut", "pine nut",
                           "chestnut", "praline", "marzipan", "nut"]
    static let soy = ["soy", "soya", "tofu", "tempeh", "edamame", "miso", "tamari", "natto", "bean curd", "tvp",
                      "textured vegetable protein", "yuba"]
    static let fish = ["fish", "salmon", "tuna", "cod", "tilapia", "sardine", "anchovy", "anchovies", "mackerel", "trout",
                       "halibut", "haddock", "pollock", "snapper", "swordfish", "herring", "catfish", "bass", "bonito", "dashi",
                       "worcestershire", "surimi", "caviar", "roe"]
    static let shellfish = ["prawn", "shrimp", "crab", "lobster", "mussel", "clam", "oyster", "scallop", "squid", "calamari",
                            "octopus", "crayfish", "crawfish", "langoustine"]
    static let sesame = ["sesame", "tahini", "tahina", "gomasio", "zaatar", "halvah"]

    /// Why the person can’t eat this ingredient, or nil when it’s fine. The first rule that applies wins.
    static func reason(_ ingredient: String, food: FoodAnswers) -> String? {
        rules(for: food).first { flags(ingredient, $0) }?.reason
    }

    /// The separate items in a free-text answer such as "kiwi, mustard or none", lowercased, without "none".
    static func terms(_ freeText: String) -> [String] {
        var s = freeText.lowercased()
        for joiner in [" and ", " or ", ";", "/", "\n", "&", "+"] { s = s.replacingOccurrences(of: joiner, with: ",") }
        let nothing: Set<String> = ["none", "no", "nothing", "n/a", "na", "nil", "-"]
        return s.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) }
            .filter { !$0.isEmpty && !nothing.contains($0) }
    }

    /// True when the phrase’s words appear one after another in the name. A word matches its own plural.
    static func matches(_ phrase: String, in name: String) -> Bool {
        let p = words(phrase), n = words(name)
        guard !p.isEmpty, n.count >= p.count else { return false }
        for start in 0...(n.count - p.count) where (0..<p.count).allSatisfy({ sameWord(p[$0], n[start + $0]) }) {
            return true
        }
        return false
    }

    private static func words(_ s: String) -> [String] {
        let cleaned = s.lowercased().replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
        return cleaned.split(whereSeparator: { !$0.isLetter }).map(String.init)
    }

    private static func sameWord(_ a: String, _ b: String) -> Bool {
        a == b || a + "s" == b || b + "s" == a || a + "es" == b || b + "es" == a
    }

    private static func flags(_ ingredient: String, _ rule: Rule) -> Bool {
        rule.words.contains { matches($0, in: ingredient) } && !rule.safe.contains { matches($0, in: ingredient) }
    }

    private static func rules(for food: FoodAnswers) -> [Rule] {
        var list: [Rule] = []
        let meatRule = { (why: String) in Rule(words: meat, safe: meatSafe, reason: why) }
        let seafoodRule = { (why: String) in Rule(words: seafood, safe: seafoodSafe, reason: why) }
        let eggRule = { (why: String) in Rule(words: egg, safe: eggSafe, reason: why) }
        switch food.diet {
        case .vegetarianNoEggs:
            let why = "it isn’t vegetarian"
            list = [meatRule(why), seafoodRule(why), eggRule("it has eggs")]
        case .vegetarianEggs:
            let why = "it isn’t vegetarian"
            list = [meatRule(why), seafoodRule(why)]
        case .vegan:
            let why = "it isn’t vegan"
            list = [meatRule(why), seafoodRule(why), eggRule(why), Rule(words: dairy, safe: dairySafe, reason: why),
                    Rule(words: ["honey"], safe: [], reason: why), Rule(words: ["kimchi"], safe: ["vegan"], reason: why)]
        case .pescatarian:
            list = [meatRule("it isn’t pescatarian")]
        case .meat, nil:
            break
        }
        for a in food.allergies {
            let why = "you’re allergic to \(a.checkText)"
            switch a {
            case .peanuts: list.append(Rule(words: peanuts, safe: ["peanut free"], reason: why))
            case .treeNuts: list.append(Rule(words: treeNuts, safe: ["nut free", "water chestnut"], reason: why))
            case .milk: list.append(Rule(words: dairy, safe: dairySafe, reason: why))
            case .eggs: list.append(Rule(words: egg, safe: eggSafe, reason: why))
            case .gluten: list.append(Rule(words: gluten, safe: glutenSafe, reason: why))
            case .soy: list.append(Rule(words: soy, safe: ["soy free"], reason: why))
            case .fish: list.append(Rule(words: fish, safe: ["fish free", "vegan"], reason: why))
            case .shellfish:
                list.append(Rule(words: shellfish, safe: ["shellfish free", "vegan", "vegetarian", "oyster mushroom"], reason: why))
            case .sesame: list.append(Rule(words: sesame, safe: ["sesame free"], reason: why))
            }
        }
        for t in terms(food.otherAllergies) { list.append(Rule(words: [t], safe: [], reason: "you listed \(t)")) }
        for t in terms(food.dislikes) { list.append(Rule(words: [t], safe: [], reason: "you don’t like \(t)")) }
        return list
    }
}
