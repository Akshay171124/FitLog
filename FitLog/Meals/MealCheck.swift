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
        return d.isFinite && abs(d) <= 1_000_000 ? d : nil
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
            found.append(.calories(whole(kcal), low: whole(low), high: whole(high)))
        }
        let minimumProtein = context.protein - 5
        if meal.protein + 0.001 < minimumProtein {
            found.append(.protein(whole(meal.protein), minimum: whole(minimumProtein)))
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
            found.append(.tooLong(minutes: whole(p), limit: limit))
        }
        if context.takenNames.contains(where: { normal($0) == normal(meal.name) }) { found.append(.sameName) }
        if !meal.steps.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            found.append(.noSteps)
        }
        // The rules are built once for the whole meal: each holds its safe phrases sorted.
        let rules = BlockedWords.rules(for: context.food)
        for i in meal.ingredients {
            if let why = BlockedWords.reason(i.name, rules: rules) {
                found.append(.blocked(ingredient: i.name, because: why))
            }
        }
        let lines = meal.ingredients.map(\.name)
        var texts: [(label: String, text: String, instructions: Bool)] = [(meal.name, meal.name, false)]
        if let note = meal.planAhead { texts.append(("plan ahead", note, true)) }
        for (n, step) in meal.steps.enumerated() { texts.append(("step \(n + 1)", step, true)) }
        for t in texts {
            for why in BlockedWords.reasons(inText: t.text, beyond: lines, rules: rules, instructions: t.instructions) {
                found.append(.blocked(ingredient: t.label, because: why))
            }
        }
        return found
    }

    /// A rounded Int, bounded first so a huge value can't trap.
    private static func whole(_ x: Double) -> Int {
        Int(min(max(x, -1e9), 1e9).rounded())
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
    fileprivate nonisolated struct Rule {
        let words: [String]
        let safe: [String]
        let reason: String
        /// The safe phrases that describe their whole part ("vegan", "gluten free", "rice paper"), as words.
        let qualifiers: [[String]]
        /// The safe phrases that name a food holding one of the blocked words ("peanut butter", "salmon steak"), as
        /// words. One covers only the blocked words inside it, so "Peanut butter milk" still has milk.
        let foodNames: [[String]]

        init(words: [String], safe: [String], reason: String) {
            self.words = words
            self.safe = safe
            self.reason = reason
            let blocked = words.map(BlockedWords.words)
            let split = safe.map(BlockedWords.words)
            func isQualifier(_ s: [String]) -> Bool {
                s.last == "free" || !blocked.contains { BlockedWords.matches($0, inWords: s) }
            }
            qualifiers = split.filter(isQualifier)
            foodNames = split.filter { !isQualifier($0) }
        }
    }

    static let meat = ["chicken", "beef", "pork", "lamb", "mutton", "goat", "turkey", "bacon", "ham", "sausage", "chorizo",
                       "salami", "pepperoni", "prosciutto", "veal", "duck", "venison", "gelatin", "gelatine", "lard", "suet",
                       "meat", "mince", "keema", "steak", "pancetta", "jerky"]
    /// The fish steaks keep the meat rule off a pescatarian's tuna steak; the seafood rule still blocks them for a
    /// vegetarian. The plant steaks are vegetarian dishes.
    static let meatSafe = ["vegan", "vegetarian", "plant based", "meatless", "meat free", "soy mince", "soya mince",
                           "veggie mince", "soya keema", "mushroom jerky", "tuna steak", "salmon steak", "swordfish steak",
                           "halibut steak", "cod steak", "fish steak", "cauliflower steak", "tofu steak", "mushroom steak",
                           "paneer steak"]

    /// Words that are also cooking verbs or kitchen nouns ("Mince the garlic", "Wrap in foil"). They count in a meal's
    /// name and ingredient lines, never in its steps or plan-ahead note.
    static let cookingWords: Set<String> = ["mince", "wrap"]

    static let seafood = ["fish", "salmon", "tuna", "cod", "tilapia", "sardine", "anchovy", "anchovies", "mackerel", "trout",
                          "halibut", "haddock", "pollock", "snapper", "swordfish", "herring", "catfish", "bass", "prawn",
                          "shrimp", "crab", "lobster", "mussel", "clam", "oyster", "scallop", "squid", "calamari", "octopus",
                          "crayfish", "seafood", "shellfish", "bonito", "dashi", "worcestershire", "surimi", "caviar", "roe"]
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
                         "croissant", "muesli", "granola", "pav", "dalia", "vermicelli", "sevai", "khakhra", "rusk",
                         "biscuit", "pastry", "pizza", "wrap", "ramen", "udon", "dumpling"]
    static let glutenSafe = ["gluten free", "rice flour", "almond flour", "chickpea flour", "gram flour", "soy flour",
                             "coconut flour", "corn flour", "tapioca flour", "buckwheat", "sorghum", "jowar", "bajra", "ragi",
                             "millet", "cassava flour", "potato flour", "rice noodle", "glass noodle", "rice cracker",
                             "corn tortilla", "tamari", "rice rava", "lettuce wrap", "rice paper", "rice noodles",
                             "chickpea pasta", "lentil pasta", "rice pasta", "zucchini noodles", "shirataki",
                             "rice vermicelli", "rice sevai"]

    static let peanuts = ["peanut", "groundnut"]
    static let treeNuts = ["almond", "cashew", "walnut", "pecan", "pistachio", "hazelnut", "macadamia", "brazil nut", "pine nut",
                           "chestnut", "praline", "marzipan", "nut"]
    static let soy = ["soy", "soya", "soybean", "tofu", "tempeh", "edamame", "miso", "tamari", "natto", "bean curd", "tvp",
                      "textured vegetable protein", "yuba"]
    static let fish = ["fish", "salmon", "tuna", "cod", "tilapia", "sardine", "anchovy", "anchovies", "mackerel", "trout",
                       "halibut", "haddock", "pollock", "snapper", "swordfish", "herring", "catfish", "bass", "seafood", "bonito", "dashi",
                       "worcestershire", "surimi", "caviar", "roe"]
    static let shellfish = ["prawn", "shrimp", "crab", "lobster", "mussel", "clam", "oyster", "scallop", "squid", "calamari",
                            "octopus", "crayfish", "crawfish", "langoustine", "seafood", "shellfish"]
    static let sesame = ["sesame", "tahini", "tahina", "gomasio", "zaatar", "halvah"]

    /// The listed allergies a word typed under "Anything else" names. Such a word covers the allergy's foods too
    /// ("nuts" blocks almonds), with its safe phrases ("lactose" still allows almond milk).
    private static let allergyNames: [String: [Allergy]] = [
        "nut": [.treeNuts], "nuts": [.treeNuts], "tree nut": [.treeNuts], "tree nuts": [.treeNuts],
        "peanut": [.peanuts], "peanuts": [.peanuts], "groundnut": [.peanuts], "groundnuts": [.peanuts],
        "dairy": [.milk], "milk": [.milk], "lactose": [.milk],
        "egg": [.eggs], "eggs": [.eggs],
        "gluten": [.gluten], "wheat": [.gluten], "celiac": [.gluten], "coeliac": [.gluten],
        "soy": [.soy], "soya": [.soy],
        "fish": [.fish], "shellfish": [.shellfish], "seafood": [.fish, .shellfish],
        "sesame": [.sesame],
    ]

    /// Words that say how a person reacts to an allergen, not which one ("lactose intolerance", "dairy products").
    private static let allergyFiller: Set<String> = ["allergies", "intolerance", "intolerances", "disease", "sensitive",
                                                     "sensitivity", "product", "products", "free", "severe"]

    /// The allergen a free-text term names, as its key in `allergyNames`, with its filler words aside ("lactose
    /// intolerance" gives "lactose") and a name split in two joined up ("sea food" gives "seafood").
    private static func allergyName(_ term: String) -> String? {
        var w = words(term)
        var i = 0
        while i + 1 < w.count {
            guard allergyNames[w[i] + w[i + 1]] != nil else { i += 1; continue }
            let second = w.remove(at: i + 1)
            w[i] += second
        }
        let name = w.filter { !filler.contains($0) && !allergyFiller.contains($0) }.joined(separator: " ")
        return allergyNames[name] == nil ? nil : name
    }

    /// The allergies a free-text term names, its filler words aside ("lactose intolerant" names milk).
    static func namedAllergies(_ term: String) -> [Allergy] {
        allergyName(term).flatMap { allergyNames[$0] } ?? []
    }

    /// The words and safe phrases of a listed allergy.
    private static func allergyRule(_ allergy: Allergy) -> (words: [String], safe: [String]) {
        switch allergy {
        case .peanuts: return (peanuts, ["peanut free"])
        case .treeNuts: return (treeNuts, ["nut free", "water chestnut"])
        case .milk: return (dairy, dairySafe)
        case .eggs: return (egg, eggSafe)
        case .gluten: return (gluten, glutenSafe)
        case .soy: return (soy, ["soy free"])
        case .fish: return (fish, ["fish free", "vegan"])
        case .shellfish: return (shellfish, ["shellfish free", "vegan", "vegetarian", "oyster mushroom"])
        case .sesame: return (sesame, ["sesame free"])
        }
    }

    /// Why the person can’t eat this ingredient, or nil when it’s fine. The first rule that applies wins.
    static func reason(_ ingredient: String, food: FoodAnswers) -> String? {
        reason(ingredient, rules: rules(for: food))
    }

    fileprivate static func reason(_ ingredient: String, rules: [Rule]) -> String? {
        rules.first { flags(ingredient, $0) }?.reason
    }

    private static let filler: Set<String> = ["i", "im", "am", "really", "very", "allergic", "allergy", "intolerant", "to", "of",
                                              "no", "not", "avoid", "dont", "do", "like", "eat", "any", "all", "anything", "containing", "contains",
                                              "with", "food", "foods", "made", "from"]
    private static let segmentWords: Set<String> = ["and", "or", "with", "plus", "in", "into", "on", "onto", "over", "then"]

    /// The separate items in a free-text answer such as "kiwi, mustard or none", lowercased. Filler words, text in
    /// brackets count as separators, "none" and anything longer than 3 words or shorter than 3 letters are dropped.
    static func terms(_ freeText: String) -> [String] {
        var s = freeText.lowercased().replacingOccurrences(of: "n/a", with: ",")
        s = s.replacingOccurrences(of: "(", with: ",").replacingOccurrences(of: ")", with: ",")
        for joiner in [" and ", " or ", ";", "/", "\n", "&", "+"] { s = s.replacingOccurrences(of: joiner, with: ",") }
        let nothing: Set<String> = ["none", "nothing", "nil", "-"]
        return s.split(separator: ",").compactMap { piece -> String? in
            var tokens = piece.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            while let first = tokens.first, filler.contains(words(first).joined()) || words(first).isEmpty { tokens.removeFirst() }
            let term = tokens.joined(separator: " ").trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
            let w = words(term)
            guard !nothing.contains(term), (1...3).contains(w.count), w.joined().count >= 3 else { return nil }
            return term
        }
    }

    /// True when the phrase’s words appear one after another in the name. A word matches its own plural.
    static func matches(_ phrase: String, in name: String) -> Bool {
        matches(words(phrase), inWords: words(name))
    }

    /// The reasons that apply to words in this text (a meal name, note or step) that no ingredient line names. In
    /// `instructions` (a step or the plan-ahead note) the cooking words don't count.
    static func reasons(inText text: String, beyond ingredients: [String], food: FoodAnswers,
                        instructions: Bool = false) -> [String] {
        reasons(inText: text, beyond: ingredients, rules: rules(for: food), instructions: instructions)
    }

    fileprivate static func reasons(inText text: String, beyond ingredients: [String], rules: [Rule],
                                    instructions: Bool) -> [String] {
        var out: [String] = []
        for rule in rules {
            let hit = rule.words.contains { word in
                !(instructions && cookingWords.contains(word))
                    && blockedSegment(text, word: word, rule: rule) && !ingredients.contains { matches(word, in: $0) }
            }
            if hit && !out.contains(rule.reason) { out.append(rule.reason) }
        }
        return out
    }

    private static func matches(_ p: [String], inWords n: [String]) -> Bool {
        guard !p.isEmpty, n.count >= p.count else { return false }
        for start in 0...(n.count - p.count) where (0..<p.count).allSatisfy({ sameWord(p[$0], n[start + $0]) }) {
            return true
        }
        return false
    }

    /// Where the phrase’s words start in the list, one after another.
    private static func starts(_ p: [String], inWords n: [String]) -> [Int] {
        guard !p.isEmpty, n.count >= p.count else { return [] }
        return (0...(n.count - p.count)).filter { start in (0..<p.count).allSatisfy { sameWord(p[$0], n[start + $0]) } }
    }

    private static func words(_ s: String) -> [String] {
        let cleaned = s.lowercased().replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
        return cleaned.split(whereSeparator: { !$0.isLetter }).map(String.init)
    }

    private struct Part {
        var words: [String] = []
        /// The bracketed groups that follow this part directly.
        var groups: [Int] = []
    }

    private static let harmless: Set<String> = ["certified", "labelled", "labeled", "brand", "organic", "unsweetened", "plain",
                                                 "homemade", "store", "bought", "low", "reduced", "fat", "sodium", "light"]

    /// The text as parts split on punctuation, dashes with spaces and words such as "and", "or", "with", "over" and
    /// "then", plus the words of each bracketed group.
    private static func parts(_ s: String) -> (parts: [Part], groups: [[String]]) {
        var cleaned = s.lowercased().replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
        for dash in [" - ", " – ", " — "] { cleaned = cleaned.replacingOccurrences(of: dash, with: ",") }
        let breaks: Set<Character> = [",", ";", "/", "&", "+", ".", ":", "!", "?", "\n"]
        var result: [Part] = [Part()]
        var groups: [[String]] = []
        var current: Int?
        var word = ""
        func endWord() {
            guard !word.isEmpty else { return }
            if let g = current { groups[g].append(word) }
            if segmentWords.contains(word) { result.append(Part()) } else { result[result.count - 1].words.append(word) }
            word = ""
        }
        for c in cleaned {
            if c.isLetter { word.append(c); continue }
            endWord()
            if c == "(" {
                if current == nil {
                    current = groups.count
                    groups.append([])
                    if !result[result.count - 1].words.isEmpty { result[result.count - 1].groups.append(current!) }
                }
                result.append(Part())
            } else if c == ")" {
                current = nil
                result.append(Part())
            } else if breaks.contains(c) {
                result.append(Part())
            }
        }
        endWord()
        return (result.filter { !$0.words.isEmpty }, groups)
    }

    private static func sameWord(_ a: String, _ b: String) -> Bool {
        if a == b || a + "s" == b || b + "s" == a || a + "es" == b || b + "es" == a { return true }
        func ies(_ x: String, _ y: String) -> Bool {
            x.hasSuffix("ies") && y.hasSuffix("y") && x.dropLast(3) == y.dropLast(1) && x.count > 3
        }
        return ies(a, b) || ies(b, a)
    }

    /// Whether some part of the text has this blocked word where no safe phrase of the rule covers it: a qualifier
    /// anywhere in the part ("vegan cheese"), a food name around the word ("peanut butter" around "butter") or a plainly
    /// safe bracket after the part ("Oats (gluten-free)").
    private static func blockedSegment(_ text: String, word: String, rule: Rule) -> Bool {
        let w = words(word)
        // A rule with no safe phrases has nothing to split for: its words match across the whole text.
        if rule.safe.isEmpty { return matches(w, inWords: words(text)) }
        let (list, groups) = parts(text)
        func qualified(_ ws: [String]) -> Bool { rule.qualifiers.contains { matches($0, inWords: ws) } }
        func covered(_ start: Int, in ws: [String]) -> Bool {
            rule.foodNames.contains { name in
                starts(name, inWords: ws).contains { $0 <= start && start + w.count <= $0 + name.count }
            }
        }
        func clears(_ g: Int) -> Bool {
            let gw = groups[g]
            let covering = rule.safe.map(words).filter { matches($0, inWords: gw) }
            guard !covering.isEmpty, !rule.words.contains(where: { matches(words($0), inWords: gw) }) else { return false }
            let allowed = Set(covering.flatMap { $0 }).union(harmless)
            return gw.allSatisfy { w in allowed.contains { sameWord($0, w) } }
        }
        return list.contains { part in
            matches(w, inWords: part.words) && starts(w, inWords: part.words).contains { !covered($0, in: part.words) }
                && !qualified(part.words) && !part.groups.contains(where: clears)
        }
    }

    private static func flags(_ ingredient: String, _ rule: Rule) -> Bool {
        rule.words.contains { blockedSegment(ingredient, word: $0, rule: rule) }
    }

    fileprivate static func rules(for food: FoodAnswers) -> [Rule] {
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
            let rule = allergyRule(a)
            list.append(Rule(words: rule.words, safe: rule.safe, reason: "you’re allergic to \(a.checkText)"))
        }
        for t in terms(food.otherAllergies) {
            guard let name = allergyName(t), let named = allergyNames[name] else {
                list.append(Rule(words: [t], safe: [], reason: "you listed \(t)"))
                continue
            }
            // The allergen's own name blocks too ("lactose"), under the same safe phrases.
            for a in named {
                let rule = allergyRule(a)
                list.append(Rule(words: rule.words + [name], safe: rule.safe, reason: "you listed \(t)"))
            }
        }
        for t in terms(food.dislikes) { list.append(Rule(words: [t], safe: [], reason: "you don’t like \(t)")) }
        return list
    }
}
