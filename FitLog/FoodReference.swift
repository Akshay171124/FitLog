import Foundation

// Reference servings given to the on-device model so its estimates have
// real numbers to scale from. Values are approximate per-serving figures
// from public references (India's IFCT 2017 tables, USDA FoodData Central,
// chain nutrition pages). Every entry's kcal must agree with
// 4 x protein + 4 x carbs + 9 x fat within 15% or 15 kcal; the tests check.
//
// The accuracy check uses some foods the model has to estimate without help.
// Keep these out of the table: pav bhaji, aloo paratha, chole bhature,
// vada pav, maggi, dhokla, mango lassi.

nonisolated struct FoodRef: Equatable, Sendable {
    let name: String
    let aliases: [String]
    let serving: String
    let kcal: Double
    let p: Double
    let c: Double
    let f: Double
}

nonisolated let foodReference: [FoodRef] = [
    // Foods in the plan's meals and quick extras
    FoodRef(name: "roti", aliases: ["chapati", "phulka", "rotli"], serving: "1 medium 40 g", kcal: 120, p: 3.5, c: 18, f: 3.5),
    FoodRef(name: "dal", aliases: ["toor dal", "dal tadka"], serving: "1 cup cooked 200 g", kcal: 230, p: 12, c: 30, f: 7),
    FoodRef(name: "rice", aliases: ["plain rice", "bhaat"], serving: "1 cup cooked 160 g", kcal: 205, p: 4.2, c: 45, f: 0.4),
    FoodRef(name: "moong dal chilla", aliases: ["chilla"], serving: "1 chilla", kcal: 150, p: 8, c: 18, f: 5),
    FoodRef(name: "sprouts", aliases: ["sprouted moong"], serving: "1 cup 100 g", kcal: 100, p: 7, c: 16, f: 0.5),
    FoodRef(name: "hung curd", aliases: ["greek yogurt"], serving: "100 g", kcal: 100, p: 9, c: 5, f: 5),
    FoodRef(name: "oats", aliases: ["masala oats"], serving: "40 g dry", kcal: 150, p: 5, c: 27, f: 2.8),
    FoodRef(name: "soya chunks", aliases: ["meal maker"], serving: "30 g dry", kcal: 105, p: 15.6, c: 10, f: 0.2),
    FoodRef(name: "rajma", aliases: ["kidney bean curry"], serving: "1 cup 200 g", kcal: 240, p: 12, c: 32, f: 7),
    FoodRef(name: "khichdi", aliases: [], serving: "1 cup 200 g", kcal: 230, p: 8, c: 38, f: 5),
    FoodRef(name: "kadhi", aliases: [], serving: "1 cup 200 g", kcal: 150, p: 5, c: 14, f: 8),
    FoodRef(name: "tofu", aliases: [], serving: "100 g firm", kcal: 150, p: 16, c: 3, f: 8.5),
    FoodRef(name: "palak paneer", aliases: [], serving: "1 cup 200 g", kcal: 300, p: 14, c: 10, f: 23),
    FoodRef(name: "raita", aliases: [], serving: "1 cup 150 g", kcal: 90, p: 5, c: 7, f: 4.5),
    FoodRef(name: "veg pulao", aliases: ["pulao"], serving: "1 cup 200 g", kcal: 280, p: 6, c: 45, f: 8),
    FoodRef(name: "shaak", aliases: ["sabzi", "mixed veg"], serving: "1 cup 150 g", kcal: 150, p: 4, c: 15, f: 8),
    FoodRef(name: "chai", aliases: ["tea", "masala chai"], serving: "1 cup with milk and sugar", kcal: 90, p: 3, c: 15, f: 2),
    FoodRef(name: "banana", aliases: [], serving: "1 medium", kcal: 105, p: 1.3, c: 27, f: 0.4),
    FoodRef(name: "roasted chana", aliases: [], serving: "30 g", kcal: 110, p: 6, c: 17, f: 2),
    FoodRef(name: "whey", aliases: ["protein shake"], serving: "1 scoop 30 g", kcal: 120, p: 24, c: 3, f: 1.5),

    // Dairy, eggs and meat
    FoodRef(name: "paneer", aliases: [], serving: "100 g", kcal: 290, p: 18, c: 4, f: 22),
    FoodRef(name: "curd", aliases: ["dahi", "yogurt"], serving: "1 cup 200 g", kcal: 120, p: 7, c: 9, f: 6),
    FoodRef(name: "milk", aliases: [], serving: "1 glass 250 ml", kcal: 150, p: 8, c: 12, f: 7.5),
    FoodRef(name: "boiled egg", aliases: ["egg"], serving: "1 large", kcal: 75, p: 6.3, c: 0.6, f: 5),
    FoodRef(name: "omelette", aliases: [], serving: "2 eggs with oil", kcal: 200, p: 13, c: 2, f: 15.5),
    FoodRef(name: "chicken curry", aliases: [], serving: "1 cup 200 g", kcal: 300, p: 25, c: 8, f: 19),
    FoodRef(name: "grilled chicken", aliases: ["chicken breast"], serving: "100 g cooked", kcal: 165, p: 31, c: 0, f: 3.6),
    FoodRef(name: "chicken tikka", aliases: [], serving: "6 pieces 150 g", kcal: 230, p: 35, c: 4, f: 8),
    FoodRef(name: "chicken biryani", aliases: ["biryani"], serving: "1 restaurant plate 400 g", kcal: 750, p: 35, c: 85, f: 29),

    // Indian meals, snacks and sweets
    FoodRef(name: "masala dosa", aliases: [], serving: "1 with potato filling", kcal: 390, p: 8, c: 55, f: 15),
    FoodRef(name: "plain dosa", aliases: [], serving: "1 medium", kcal: 170, p: 4, c: 28, f: 4.5),
    FoodRef(name: "sambar", aliases: [], serving: "1 cup 200 g", kcal: 140, p: 6, c: 20, f: 4),
    FoodRef(name: "idli", aliases: [], serving: "1 piece", kcal: 60, p: 2, c: 12, f: 0.4),
    FoodRef(name: "coconut chutney", aliases: [], serving: "2 tbsp", kcal: 70, p: 1, c: 3, f: 6.5),
    FoodRef(name: "poha", aliases: [], serving: "1 plate 200 g", kcal: 270, p: 5, c: 45, f: 8),
    FoodRef(name: "upma", aliases: [], serving: "1 plate 200 g", kcal: 250, p: 6, c: 36, f: 9),
    FoodRef(name: "plain paratha", aliases: [], serving: "1 medium with oil", kcal: 230, p: 5, c: 30, f: 10),
    FoodRef(name: "thepla", aliases: [], serving: "1 piece", kcal: 120, p: 3, c: 16, f: 5),
    FoodRef(name: "samosa", aliases: [], serving: "1 large", kcal: 260, p: 4, c: 30, f: 14),
    FoodRef(name: "pakora", aliases: ["bhajiya", "pakoda"], serving: "5 pieces 100 g", kcal: 300, p: 7, c: 28, f: 18),
    FoodRef(name: "butter naan", aliases: ["naan"], serving: "1 piece", kcal: 300, p: 8, c: 48, f: 9),
    FoodRef(name: "paneer butter masala", aliases: [], serving: "1 cup 200 g", kcal: 450, p: 16, c: 14, f: 36),
    FoodRef(name: "dal makhani", aliases: [], serving: "1 cup 200 g", kcal: 330, p: 12, c: 30, f: 18),
    FoodRef(name: "chole", aliases: ["chana masala"], serving: "1 cup 200 g", kcal: 280, p: 12, c: 35, f: 10),
    FoodRef(name: "puri", aliases: [], serving: "1 piece", kcal: 100, p: 2, c: 12, f: 5),
    FoodRef(name: "gulab jamun", aliases: [], serving: "1 piece", kcal: 150, p: 2, c: 22, f: 6),
    FoodRef(name: "jalebi", aliases: [], serving: "100 g", kcal: 400, p: 2, c: 65, f: 15),
    FoodRef(name: "kheer", aliases: [], serving: "1 cup 200 g", kcal: 280, p: 8, c: 40, f: 9),

    // Fruit, bread and nuts
    FoodRef(name: "apple", aliases: [], serving: "1 medium", kcal: 95, p: 0.5, c: 25, f: 0.3),
    FoodRef(name: "mango", aliases: [], serving: "1 cup sliced", kcal: 100, p: 1.4, c: 25, f: 0.6),
    FoodRef(name: "white bread", aliases: ["toast"], serving: "2 slices", kcal: 150, p: 5, c: 28, f: 2),
    FoodRef(name: "peanuts", aliases: [], serving: "30 g", kcal: 170, p: 7.5, c: 5, f: 14.5),

    // Fast food and drinks
    FoodRef(name: "big mac", aliases: [], serving: "1 burger", kcal: 560, p: 26, c: 45, f: 31),
    FoodRef(name: "french fries", aliases: ["fries"], serving: "medium 115 g", kcal: 330, p: 4, c: 43, f: 16),
    FoodRef(name: "cola", aliases: ["coke", "soft drink"], serving: "medium 500 ml", kcal: 210, p: 0, c: 54, f: 0),
    FoodRef(name: "pizza", aliases: [], serving: "1 slice of a medium cheese pizza", kcal: 285, p: 12, c: 36, f: 10),
    FoodRef(name: "veg sandwich", aliases: [], serving: "1 grilled", kcal: 300, p: 9, c: 40, f: 11),
    FoodRef(name: "latte", aliases: ["cappuccino"], serving: "1 medium with whole milk", kcal: 190, p: 10, c: 15, f: 10)
]

/// The table as instruction text, one food per line:
/// "roti (also chapati, phulka), 1 medium 40 g: 120 kcal, 3 g protein, 18 g carbs, 3.5 g fat".
nonisolated func renderFoodReference(_ refs: [FoodRef] = foodReference) -> String {
    refs.map { r in
        let also = r.aliases.isEmpty ? "" : " (also \(r.aliases.joined(separator: ", ")))"
        return "\(r.name)\(also), \(r.serving): \(refNumber(r.kcal)) kcal, \(refNumber(r.p)) g protein, "
            + "\(refNumber(r.c)) g carbs, \(refNumber(r.f)) g fat"
    }
    .joined(separator: "\n")
}

/// Whole numbers without decimals, anything else with one decimal.
private nonisolated func refNumber(_ v: Double) -> String {
    v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v)
}
