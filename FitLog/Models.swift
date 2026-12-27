import Foundation

// One saved day. Field names match the web tracker, so its data can be restored here.

struct CustomMeal: Codable, Equatable {
    var name: String = ""
    var kcal: Double? = nil
    var p: Double? = nil
    var c: Double? = nil
    var f: Double? = nil

    enum CodingKeys: String, CodingKey { case name, kcal, p, c, f }
}

extension CustomMeal {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        name = try x.decodeIfPresent(String.self, forKey: .name) ?? ""
        kcal = try x.decodeIfPresent(Double.self, forKey: .kcal)
        p = try x.decodeIfPresent(Double.self, forKey: .p)
        c = try x.decodeIfPresent(Double.self, forKey: .c)
        f = try x.decodeIfPresent(Double.self, forKey: .f)
    }
}

struct MealEntry: Codable, Equatable {
    var opt: String? = nil          // "A", "B", "C", "other" or "skip"
    var portion: Double = 1
    var custom: CustomMeal? = nil

    enum CodingKeys: String, CodingKey { case opt, portion, custom }
}

extension MealEntry {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        opt = try x.decodeIfPresent(String.self, forKey: .opt)
        portion = try x.decodeIfPresent(Double.self, forKey: .portion) ?? 1
        custom = try x.decodeIfPresent(CustomMeal.self, forKey: .custom)
    }
}

struct Extra: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var name: String = "Extra"
    var kcal: Double = 0
    var p: Double = 0
    var c: Double = 0
    var f: Double = 0

    enum CodingKeys: String, CodingKey { case id, name, kcal, p, c, f }
}

extension Extra {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        id = try x.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try x.decodeIfPresent(String.self, forKey: .name) ?? "Extra"
        kcal = try x.decodeIfPresent(Double.self, forKey: .kcal) ?? 0
        p = try x.decodeIfPresent(Double.self, forKey: .p) ?? 0
        c = try x.decodeIfPresent(Double.self, forKey: .c) ?? 0
        f = try x.decodeIfPresent(Double.self, forKey: .f) ?? 0
    }
}

struct SetEntry: Codable, Equatable {
    var w: Double? = nil
    var r: Double? = nil
}

struct Workout: Codable, Equatable {
    var session: String? = nil
    var sets: [String: [SetEntry]] = [:]
    var cardioMin: Double? = nil
    var cardioType: String? = nil
    var mobility: Bool = false
    var done: Bool = false

    enum CodingKeys: String, CodingKey { case session, sets, cardioMin, cardioType, mobility, done }
}

extension Workout {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        session = try x.decodeIfPresent(String.self, forKey: .session)
        sets = try x.decodeIfPresent([String: [SetEntry]].self, forKey: .sets) ?? [:]
        cardioMin = try x.decodeIfPresent(Double.self, forKey: .cardioMin)
        cardioType = try x.decodeIfPresent(String.self, forKey: .cardioType)
        mobility = try x.decodeIfPresent(Bool.self, forKey: .mobility) ?? false
        done = try x.decodeIfPresent(Bool.self, forKey: .done) ?? false
    }
}

struct DayLog: Codable, Equatable {
    var date: String
    var weight: Double? = nil
    var waist: Double? = nil
    var steps: Double? = nil
    var water: Int = 0
    var sleep: Double? = nil
    var meals: [String: MealEntry] = [:]
    var extras: [Extra] = []
    var workout: Workout = Workout()
    var notes: String = ""

    enum CodingKeys: String, CodingKey {
        case date, weight, waist, steps, water, sleep, meals, extras, workout, notes
    }

    func meal(_ id: String) -> MealEntry { meals[id] ?? MealEntry() }
}

extension DayLog {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        date = try x.decode(String.self, forKey: .date)
        weight = try x.decodeIfPresent(Double.self, forKey: .weight)
        waist = try x.decodeIfPresent(Double.self, forKey: .waist)
        steps = try x.decodeIfPresent(Double.self, forKey: .steps)
        let waterValue = try x.decodeIfPresent(Double.self, forKey: .water) ?? 0
        water = Int(waterValue)
        sleep = try x.decodeIfPresent(Double.self, forKey: .sleep)
        meals = try x.decodeIfPresent([String: MealEntry].self, forKey: .meals) ?? [:]
        extras = try x.decodeIfPresent([Extra].self, forKey: .extras) ?? []
        workout = try x.decodeIfPresent(Workout.self, forKey: .workout) ?? Workout()
        notes = try x.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }

    func macros(for slot: MealSlot) -> Macros? {
        let e = meal(slot.id)
        guard let opt = e.opt, opt != "skip" else { return nil }
        if opt == "other" {
            let c = e.custom ?? CustomMeal()
            return Macros(kcal: c.kcal ?? 0, p: c.p ?? 0, c: c.c ?? 0, f: c.f ?? 0)
        }
        guard let option = slot.options.first(where: { $0.id == opt }) else { return nil }
        return option.macros.scaled(e.portion)
    }

    var totals: Macros {
        var t = Macros()
        for slot in mealSlots {
            if let m = macros(for: slot) { t = t + m }
        }
        for x in extras {
            t = t + Macros(kcal: x.kcal, p: x.p, c: x.c, f: x.f)
        }
        return t
    }

    var hasFood: Bool {
        mealSlots.contains { slot in
            if let o = meal(slot.id).opt { return o != "skip" }
            return false
        }
    }
}
