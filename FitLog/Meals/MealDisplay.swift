import Foundation

// What the Food tab shows for meals. Pure rules: no views, no store.

nonisolated struct ShownMealOption: Equatable, Sendable, Identifiable {
    var letter: String
    var name: String
    var short: String
    var macros: Macros
    /// The numbers a log of this option keeps. Nil for a legacy preset.
    var snapshot: MealSnapshot?
    var meal: PlannedMeal?
    var id: String { letter }
}

nonisolated struct ShownMealSlot: Equatable, Sendable, Identifiable {
    var id: String
    var label: String
    var options: [ShownMealOption]
    var wanted: Int
    var replacing: Bool
    var failed: Bool
    var isPersonal: Bool
}

nonisolated enum MealStatus: Equatable, Sendable {
    case writing, waitingOnline, notSetUp, failed, ready

    var text: String? {
        switch self {
        case .writing: return "Writing your meals… This can take a minute or two."
        case .waitingOnline: return "Your meals will be written when you’re online."
        case .notSetUp: return "Meal writing isn’t set up in this build."
        case .failed: return "Couldn’t write your meals right now."
        case .ready: return nil
        }
    }
}

nonisolated enum MealDisplay {
    static let letters = ["A", "B", "C"]

    /// The meals written for the plan whenever there are some, else the built-in presets (legacy plan)
    /// or empty personal slots (a personal plan whose meals are missing).
    static func slots(_ plan: PersonalPlan) -> [ShownMealSlot] {
        if let meals = plan.meals {
            return meals.slots.map { slot in
                let options = slot.options.prefix(letters.count).enumerated().map { i, meal in
                    ShownMealOption(letter: letters[i], name: meal.name, short: meal.name,
                                    macros: meal.macros, snapshot: meal.snapshot, meal: meal)
                }
                return ShownMealSlot(id: slot.id, label: MealSlots.label(slot.id), options: options, wanted: slot.wanted,
                                     replacing: slot.replacing, failed: slot.failed, isPersonal: true)
            }
        }
        if plan.isLegacy {
            return legacyMealSlots.map { slot in
                let options = slot.options.map {
                    ShownMealOption(letter: $0.id, name: $0.name, short: $0.short, macros: $0.macros, snapshot: nil, meal: nil)
                }
                return ShownMealSlot(id: slot.id, label: slot.label, options: options, wanted: 0,
                                     replacing: false, failed: false, isPersonal: false)
            }
        }
        let n = plan.numbers
        let snack = plan.setup?.answers.food.snack ?? false
        return MealSlots.targets(kcal: n.kcal, protein: n.protein, snack: snack).map {
            ShownMealSlot(id: $0.id, label: MealSlots.label($0.id), options: [], wanted: 0,
                          replacing: false, failed: false, isPersonal: true)
        }
    }

    /// The plan's slots, plus each slot the day logged that the plan no longer has (a snack after the snack was
    /// dropped), so a past day still shows what it counts. Such a slot has no options: it shows its logged row,
    /// Something else or Skipped. The owner's legacy days use only breakfast, lunch and dinner, which every plan has.
    static func slots(_ plan: PersonalPlan, day: DayLog) -> [ShownMealSlot] {
        var shown = slots(plan)
        let rank = { (id: String) in MealSlots.ids.firstIndex(of: id) ?? MealSlots.ids.count }
        for id in MealSlots.ids where !shown.contains(where: { $0.id == id }) {
            guard let opt = day.meals[id]?.opt, !opt.isEmpty else { continue }
            let dropped = ShownMealSlot(id: id, label: MealSlots.label(id), options: [], wanted: 0,
                                        replacing: false, failed: false, isPersonal: true)
            let at = shown.firstIndex { rank($0.id) > rank(id) } ?? shown.endIndex
            shown.insert(dropped, at: at)
        }
        return shown
    }

    /// The option the day's entry points at, if one is still on offer.
    static func chosenIndex(_ entry: MealEntry, in slot: ShownMealSlot) -> Int? {
        if let snapshot = entry.meal {
            return slot.options.firstIndex { $0.snapshot?.id == snapshot.id }
        }
        guard !slot.isPersonal, let opt = entry.opt else { return nil }
        guard let i = letters.firstIndex(of: opt), i < slot.options.count else { return nil }
        return i
    }

    /// A logged meal that is no longer an option: the day's own snapshot, or the legacy preset an old day used.
    static func loggedRow(_ entry: MealEntry, in slot: ShownMealSlot) -> MealSnapshot? {
        if let snapshot = entry.meal {
            return slot.options.contains { $0.snapshot?.id == snapshot.id } ? nil : snapshot
        }
        guard slot.isPersonal, let opt = entry.opt, letters.contains(opt),
              let preset = legacyMealSlots.first(where: { $0.id == slot.id })?.options.first(where: { $0.id == opt })
        else { return nil }
        let m = preset.macros
        return MealSnapshot(id: "legacy-\(slot.id)-\(opt)", name: preset.name, kcal: m.kcal, p: m.p, c: m.c, f: m.f)
    }

    /// Picks the option, or clears the entry when it is already the one logged.
    static func choosing(_ option: ShownMealOption, _ entry: MealEntry) -> MealEntry {
        var e = entry
        if e.opt == option.letter && e.meal?.id == option.snapshot?.id {
            e.opt = nil
            e.meal = nil
        } else {
            e.opt = option.letter
            e.meal = option.snapshot
        }
        return e
    }

    /// "Something else" or "skip": toggles, and never keeps a snapshot. The custom meal stays.
    static func choosingOther(_ opt: String, _ entry: MealEntry) -> MealEntry {
        var e = entry
        e.opt = (e.opt == opt) ? nil : opt
        e.meal = nil
        return e
    }

    /// A legacy preset chip, or Something else or Skipped on a legacy slot: toggles, and never keeps a snapshot, or
    /// a written meal logged on the day would count instead of the preset. The owner's legacy picks never had one.
    static func choosingPreset(_ opt: String, _ entry: MealEntry) -> MealEntry {
        var e = entry
        e.opt = (e.opt == opt) ? nil : opt
        e.meal = nil
        return e
    }

    static func status(_ meals: MealPlan?, online: Bool, configured: Bool) -> MealStatus? {
        guard let meals else { return nil }
        if meals.hasPending {
            if !configured { return .notSetUp }
            return online ? .writing : .waitingOnline
        }
        if meals.slots.allSatisfy({ $0.options.isEmpty }) && meals.slots.contains(where: { $0.failed }) { return .failed }
        return .ready
    }

    /// True when the target moved more than 10% from what the meals were written for, and it isn't the one kept.
    static func targetChanged(_ plan: PersonalPlan) -> Bool {
        guard let meals = plan.meals, meals.dailyKcal > 0 else { return false }
        let kcal = plan.numbers.kcal
        return abs(kcal - meals.dailyKcal) > 0.10 * meals.dailyKcal && meals.keptKcal != kcal
    }
}

/// The line under a slot's options, and its button. Shared by the Food tab and the review screen.
nonisolated enum MealSlotLine: Equatable, Sendable {
    case writing, writingNewIdeas, waitingOnline, notSetUp, failed, writeMore

    var text: String? {
        switch self {
        case .writingNewIdeas: return "Writing new ideas…"
        case .writing: return "Writing…"
        case .waitingOnline: return "Your meals will be written when you’re online."
        case .notSetUp: return "Meal writing isn’t set up in this build."
        case .failed: return "Couldn’t write your meals right now."
        case .writeMore: return nil
        }
    }

    var button: String? {
        switch self {
        case .failed: return "Try again"
        case .writeMore: return "Write more"
        default: return nil
        }
    }
}

nonisolated extension MealDisplay {
    /// First match wins. `pending` is a slot still waiting for options (`wanted > 0`); the not-set-up check comes
    /// before the offline one, as in `status`. A failed slot says so whatever its options, so a rewrite that failed
    /// (the old options still shown) gets Try again too.
    static func slotLine(_ slot: MealSlotPlan, writing: Bool, online: Bool, configured: Bool) -> MealSlotLine? {
        if writing { return slot.replacing ? .writingNewIdeas : .writing }
        if slot.wanted > 0 {
            if !configured { return .notSetUp }
            return online ? .writing : .waitingOnline
        }
        if slot.failed { return .failed }
        if slot.options.count == 1 || slot.options.count == 2 { return .writeMore }
        return nil
    }

    /// The text of a slot's row on the review screen and Your plan's Meals card: the option names, else "Writing…"
    /// while it's written, else the failed line. Offline or not set up it says nothing, because the card's caption
    /// already explains.
    static func reviewText(_ slot: MealSlotPlan, line: MealSlotLine?) -> String? {
        if !slot.options.isEmpty { return slot.options.map(\.name).joined(separator: ", ") }
        switch line {
        case .writing, .writingNewIdeas: return MealSlotLine.writing.text
        case .failed: return line?.text
        default: return nil
        }
    }
}
