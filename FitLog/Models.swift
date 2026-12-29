import Foundation

// One saved day. Field names match the web tracker, so its data can be restored here.

// Keeps a decoded number only if it’s finite and inside a generous range. Anything
// outside can only come from a damaged or hand-edited file, and would otherwise crash
// number formatting or skew every total.
nonisolated func sane(_ v: Double?, _ range: ClosedRange<Double>) -> Double? {
    guard let v, v.isFinite, range.contains(v) else { return nil }
    return v
}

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
        kcal = sane(try x.decodeIfPresent(Double.self, forKey: .kcal), 0...20_000)
        p = sane(try x.decodeIfPresent(Double.self, forKey: .p), 0...2_000)
        c = sane(try x.decodeIfPresent(Double.self, forKey: .c), 0...2_000)
        f = sane(try x.decodeIfPresent(Double.self, forKey: .f), 0...2_000)
    }

    /// True once there is something to log: a name or some calories.
    var isFilled: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (kcal ?? 0) > 0
    }
}

/// A logged meal's numbers at portion 1, kept with the day so its totals never move when the plan's meals change.
nonisolated struct MealSnapshot: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var kcal: Double
    var p: Double
    var c: Double
    var f: Double

    var macros: Macros { Macros(kcal: kcal, p: p, c: c, f: f) }

    enum CodingKeys: String, CodingKey { case id, name, kcal, p, c, f }
}

nonisolated extension MealSnapshot {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        let id = clampText(try x.decode(String.self, forKey: .id), 64)
        guard !id.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: x, debugDescription: "empty id")
        }
        self.init(id: id,
                  name: x.lenientText(.name, limit: 120),
                  kcal: x.lenientNumber(.kcal, 0...5_000, default: 0),
                  p: x.lenientNumber(.p, 0...500, default: 0),
                  c: x.lenientNumber(.c, 0...500, default: 0),
                  f: x.lenientNumber(.f, 0...500, default: 0))
    }
}

nonisolated extension PlannedMeal {
    /// The numbers a day keeps when this meal is logged.
    var snapshot: MealSnapshot {
        let m = macros
        return MealSnapshot(id: id, name: name, kcal: m.kcal, p: m.p, c: m.c, f: m.f)
    }
}

struct MealEntry: Codable, Equatable {
    var opt: String? = nil          // "A", "B", "C", "other" or "skip"
    var portion: Double = 1
    var custom: CustomMeal? = nil
    /// The numbers of a plan meal at portion 1. Left out of the JSON when nil.
    var meal: MealSnapshot? = nil

    enum CodingKeys: String, CodingKey { case opt, portion, custom, meal }
}

extension MealEntry {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        opt = try x.decodeIfPresent(String.self, forKey: .opt)
        portion = sane(try x.decodeIfPresent(Double.self, forKey: .portion), 0...10) ?? 1
        custom = try x.decodeIfPresent(CustomMeal.self, forKey: .custom)
        meal = x.lenient(.meal)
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
        kcal = sane(try x.decodeIfPresent(Double.self, forKey: .kcal), 0...20_000) ?? 0
        p = sane(try x.decodeIfPresent(Double.self, forKey: .p), 0...2_000) ?? 0
        c = sane(try x.decodeIfPresent(Double.self, forKey: .c), 0...2_000) ?? 0
        f = sane(try x.decodeIfPresent(Double.self, forKey: .f), 0...2_000) ?? 0
    }
}

struct SetEntry: Codable, Equatable {
    var w: Double? = nil
    var r: Double? = nil

    enum CodingKeys: String, CodingKey { case w, r }
}

extension SetEntry {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        w = sane(try x.decodeIfPresent(Double.self, forKey: .w), 0...2_000)
        r = sane(try x.decodeIfPresent(Double.self, forKey: .r), 0...1_000)
    }
}

/// One exercise as a logged day showed it, recorded the first time the day got training data, so a later
/// plan change never rewrites the day. Not in the web tracker's format; the web tracker leaves it alone.
nonisolated struct LoggedExercise: Codable, Equatable, Sendable {
    var id: String
    /// The sets planned that day.
    var sets: Int
    var reps: String
    var rest: String
    /// The plan slot it came from, so Swap still finds today's slot.
    var slot: String?
}

nonisolated extension LoggedExercise {
    enum CodingKeys: String, CodingKey { case id, sets, reps, rest, slot }

    /// Throws without an id, so a list drops the entry. Other damaged values take their defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = c.lenientText(.id, limit: 40)
        guard !id.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "A logged exercise needs an id.")
        }
        let slot = c.lenientText(.slot, limit: 40)
        self.init(id: id,
                  sets: c.lenientInt(.sets, 0...10, default: 0),
                  reps: c.lenientText(.reps, limit: 40),
                  rest: c.lenientText(.rest, limit: 40),
                  slot: slot.isEmpty ? nil : slot)
    }
}

struct Workout: Codable, Equatable {
    var session: String? = nil
    var sets: [String: [SetEntry]] = [:]
    var cardioMin: Double? = nil
    var cardioType: String? = nil
    var mobility: Bool = false
    var done: Bool = false
    /// What the day showed, recorded by `DayTraining.stamped`. nil until the day has training data; the key is
    /// left out of the JSON while it's nil.
    var exercises: [LoggedExercise]? = nil

    enum CodingKeys: String, CodingKey { case session, sets, cardioMin, cardioType, mobility, done, exercises }
}

extension Workout {
    init(from decoder: Decoder) throws {
        let x = try decoder.container(keyedBy: CodingKeys.self)
        session = try x.decodeIfPresent(String.self, forKey: .session)
        sets = try x.decodeIfPresent([String: [SetEntry]].self, forKey: .sets) ?? [:]
        cardioMin = sane(try x.decodeIfPresent(Double.self, forKey: .cardioMin), 0...1_440)
        cardioType = try x.decodeIfPresent(String.self, forKey: .cardioType)
        mobility = try x.decodeIfPresent(Bool.self, forKey: .mobility) ?? false
        done = try x.decodeIfPresent(Bool.self, forKey: .done) ?? false
        // Element by element, so one damaged entry doesn't lose the rest. Missing, null or wrong-typed is nil.
        let items: [LenientValue<LoggedExercise>]? = x.lenient(.exercises)
        exercises = items.map { $0.compactMap { $0.value } }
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
        weight = sane(try x.decodeIfPresent(Double.self, forKey: .weight), 20...400)
        waist = sane(try x.decodeIfPresent(Double.self, forKey: .waist), 30...300)
        steps = sane(try x.decodeIfPresent(Double.self, forKey: .steps), 0...200_000)
        // Bounded first, so the conversion to Int can’t overflow.
        water = sane(try x.decodeIfPresent(Double.self, forKey: .water), 0...50).map { Int($0) } ?? 0
        sleep = sane(try x.decodeIfPresent(Double.self, forKey: .sleep), 0...24)
        meals = try x.decodeIfPresent([String: MealEntry].self, forKey: .meals) ?? [:]
        extras = try x.decodeIfPresent([Extra].self, forKey: .extras) ?? []
        workout = try x.decodeIfPresent(Workout.self, forKey: .workout) ?? Workout()
        notes = try x.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }

    func macros(for slotId: String) -> Macros? {
        let e = meal(slotId)
        guard let opt = e.opt, opt != "skip" else { return nil }
        if opt == "other" {
            let c = e.custom ?? CustomMeal()
            return Macros(kcal: c.kcal ?? 0, p: c.p ?? 0, c: c.c ?? 0, f: c.f ?? 0)
        }
        if let snapshot = e.meal { return snapshot.macros.scaled(e.portion) }
        guard let option = legacyMealSlots.first(where: { $0.id == slotId })?.options.first(where: { $0.id == opt }) else { return nil }
        return option.macros.scaled(e.portion)
    }

    var totals: Macros {
        var t = Macros()
        for id in MealSlots.ids {
            if let m = macros(for: id) { t = t + m }
        }
        for x in extras {
            t = t + Macros(kcal: x.kcal, p: x.p, c: x.c, f: x.f)
        }
        return t
    }

    var hasFood: Bool {
        MealSlots.ids.contains { id in
            if let o = meal(id).opt { return o != "skip" }
            return false
        }
    }
}
