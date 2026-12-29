import Testing
import Foundation
@testable import FitLog

struct MealDayTests {
    func planned(_ id: String, _ name: String, kcal: Double = 500) -> PlannedMeal {
        PlannedMeal(id: id, name: name, prepMinutes: 10, planAhead: nil,
                    ingredients: [MealIngredient(name: "Base", grams: 200, kcal: kcal, protein: 30, carbs: 60, fat: 12)],
                    steps: ["Cook"])
    }

    func mealPlan(snack: Bool = true, lunch: [PlannedMeal]? = nil, wanted: Int = 0) -> MealPlan {
        var food = FoodAnswers.defaults
        food.snack = snack
        var plan = MealPlan.fresh(food: food, kcal: 2000, protein: 120, reasons: [], generation: "g1")
        for i in plan.slots.indices {
            plan.slots[i].options = [planned("\(plan.slots[i].id)-1", "Option one"), planned("\(plan.slots[i].id)-2", "Option two")]
            plan.slots[i].wanted = wanted
        }
        if let lunch, let i = plan.slots.firstIndex(where: { $0.id == "lunch" }) { plan.slots[i].options = lunch }
        return plan
    }

    func personal(_ meals: MealPlan?) -> PersonalPlan { People.planA().withMeals(meals) }

    func decodeDay(_ meal: String) throws -> DayLog {
        let json = #"{"date": "2027-01-05", "meals": {"lunch": {"opt": "A", "portion": 1, "meal": \#(meal)}}}"#
        return try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
    }

    @Test func macrosComeFromTheSnapshot() {
        var day = DayLog(date: "2027-01-05")
        day.meals["lunch"] = MealEntry(opt: "B", portion: 1.5, custom: nil,
                                       meal: MealSnapshot(id: "m1", name: "Dal bowl", kcal: 500, p: 30, c: 60, f: 12))
        #expect(day.macros(for: "lunch") == Macros(kcal: 750, p: 45, c: 90, f: 18))
    }

    @Test func oldDaysFallBackToTheLegacyTable() {
        var day = DayLog(date: "2026-12-30")
        day.meals["breakfast"] = MealEntry(opt: "A", portion: 1)
        #expect(day.macros(for: "breakfast") == legacyMealSlots[0].options[0].macros)
    }

    @Test func aDroppedSnackStillCounts() {
        var day = DayLog(date: "2027-01-05")
        day.meals["snack"] = MealEntry(opt: "A", portion: 1, custom: nil,
                                       meal: MealSnapshot(id: "s1", name: "Chana", kcal: 200, p: 12, c: 25, f: 5))
        #expect(day.totals.kcal == 200)
        #expect(day.hasFood)
    }

    @Test func damagedSnapshotNumbersDecodeSafely() throws {
        let day = try decodeDay(#"{"id": "m1", "name": "Dal", "kcal": 99999, "p": -3, "c": "x", "f": 4}"#)
        let m = try #require(day.meals["lunch"]?.meal)
        #expect(m.name == "Dal")
        #expect(m.kcal == 0 && m.p == 0 && m.c == 0)
        #expect(m.f == 4)
        let noId = try decodeDay(#"{"name": "Dal", "kcal": 100}"#)
        #expect(noId.meals["lunch"]?.meal == nil)
        #expect(noId.meals["lunch"]?.opt == "A")
    }

    @Test func aMealEntryWithoutASnapshotKeepsItsJSON() throws {
        let data = try JSONEncoder().encode(MealEntry(opt: "A", portion: 1))
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("\"meal\""))
    }

    @Test func aReplacedOptionStillShowsTheLoggedRow() throws {
        let m1 = planned("m1", "Old"), m2 = planned("m2", "Two"), m3 = planned("m3", "Three")
        let plan = personal(mealPlan(lunch: [m2, m3]))
        let slot = try #require(MealDisplay.slots(plan).first { $0.id == "lunch" })

        var day = DayLog(date: "2027-01-05")
        day.meals["lunch"] = MealEntry(opt: "A", portion: 1, custom: nil, meal: m1.snapshot)
        let entry = day.meal("lunch")
        #expect(MealDisplay.chosenIndex(entry, in: slot) == nil)
        #expect(MealDisplay.loggedRow(entry, in: slot) == m1.snapshot)
        #expect(day.totals == m1.snapshot.macros)

        day.meals["lunch"] = MealEntry(opt: "C", portion: 1, custom: nil, meal: m3.snapshot)
        let moved = day.meal("lunch")
        #expect(MealDisplay.chosenIndex(moved, in: slot) == 1)
        #expect(MealDisplay.loggedRow(moved, in: slot) == nil)
    }

    @Test func aDroppedSnackStillShowsItsRow() throws {
        let plan = personal(mealPlan(snack: false))
        let chana = MealSnapshot(id: "s1", name: "Chana", kcal: 200, p: 12, c: 25, f: 5)
        var day = DayLog(date: "2027-01-05")
        day.meals["snack"] = MealEntry(opt: "A", portion: 1, custom: nil, meal: chana)
        let slots = MealDisplay.slots(plan, day: day)
        #expect(slots.map(\.id) == ["breakfast", "lunch", "snack", "dinner"])
        let snack = try #require(slots.first { $0.id == "snack" })
        #expect(snack.label == "Snack")
        #expect(snack.options.isEmpty && snack.isPersonal && snack.wanted == 0 && !snack.failed && !snack.replacing)
        #expect(MealDisplay.loggedRow(day.meal("snack"), in: snack) == chana)
        #expect(MealDisplay.chosenIndex(day.meal("snack"), in: snack) == nil)
    }

    @Test func aDroppedSlotLoggedAsSomethingElseOrSkippedStillShows() {
        let plan = personal(mealPlan(snack: false))
        for opt in ["other", "skip"] {
            var day = DayLog(date: "2027-01-05")
            day.meals["snack"] = MealEntry(opt: opt, portion: 1, custom: CustomMeal(name: "Fruit", kcal: 90, p: nil, c: nil, f: nil))
            #expect(MealDisplay.slots(plan, day: day).map(\.id) == ["breakfast", "lunch", "snack", "dinner"], "\(opt)")
        }
    }

    @Test func onlyAChosenKnownSlotIsAdded() {
        let plan = personal(mealPlan(snack: false))
        let ids = MealDisplay.slots(plan).map(\.id)
        var day = DayLog(date: "2027-01-05")
        day.meals["brunch"] = MealEntry(opt: "A", portion: 1)
        day.meals["snack"] = MealEntry(opt: nil, portion: 1)
        #expect(MealDisplay.slots(plan, day: day).map(\.id) == ids)
        day.meals["snack"] = MealEntry(opt: "", portion: 1)
        #expect(MealDisplay.slots(plan, day: day).map(\.id) == ids)
        // A slot the plan has is never added twice.
        day.meals["lunch"] = MealEntry(opt: "B", portion: 1)
        #expect(MealDisplay.slots(plan, day: day).map(\.id) == ids)
        // The owner's legacy days have only the three slots the legacy table always has.
        var legacyDay = DayLog(date: "2027-01-05")
        for id in ["breakfast", "lunch", "dinner"] { legacyDay.meals[id] = MealEntry(opt: "A", portion: 1) }
        #expect(MealDisplay.slots(People.legacy(), day: legacyDay) == MealDisplay.slots(People.legacy()))
    }

    @Test func anOldDayOnAPersonalPlanShowsTheLegacyRow() throws {
        let slots = MealDisplay.slots(personal(mealPlan()))
        let breakfast = try #require(slots.first { $0.id == "breakfast" })
        let snack = try #require(slots.first { $0.id == "snack" })
        let entry = MealEntry(opt: "B", portion: 1)
        let preset = legacyMealSlots[0].options[1]
        let row = try #require(MealDisplay.loggedRow(entry, in: breakfast))
        #expect(row.name == preset.name)
        #expect(row.macros == preset.macros)
        #expect(row.id == "legacy-breakfast-B")
        #expect(MealDisplay.loggedRow(entry, in: snack) == nil)
        #expect(MealDisplay.chosenIndex(entry, in: breakfast) == nil)
    }

    @Test func choosingAPersonalOptionWritesTheSnapshot() throws {
        let slot = try #require(MealDisplay.slots(personal(mealPlan())).first { $0.id == "lunch" })
        let option = slot.options[1]
        let chosen = MealDisplay.choosing(option, MealEntry())
        #expect(chosen.opt == "B")
        #expect(chosen.meal == option.meal!.snapshot)
        let cleared = MealDisplay.choosing(option, chosen)
        #expect(cleared.opt == nil)
        #expect(cleared.meal == nil)

        let legacy = try #require(MealDisplay.slots(People.legacy()).first)
        let l = MealDisplay.choosing(legacy.options[2], MealEntry(opt: "A", portion: 1, custom: nil, meal: option.meal!.snapshot))
        #expect(l.opt == "C")
        #expect(l.meal == nil)

        let custom = CustomMeal(name: "Soup", kcal: 100, p: nil, c: nil, f: nil)
        let other = MealDisplay.choosingOther("other", MealEntry(opt: "B", portion: 1, custom: custom, meal: option.meal!.snapshot))
        #expect(other.opt == "other")
        #expect(other.meal == nil)
        #expect(other.custom == custom)
    }

    @Test func choosingALegacyChipClearsTheSnapshot() {
        // A day logged with a written meal, now shown on a legacy plan's chips: the chip's preset is what counts.
        let written = MealSnapshot(id: "m1", name: "Dal bowl", kcal: 500, p: 30, c: 60, f: 12)
        let logged = MealEntry(opt: "B", portion: 1.5, custom: nil, meal: written)
        let picked = MealDisplay.choosingPreset("A", logged)
        #expect(picked.opt == "A")
        #expect(picked.meal == nil)
        #expect(picked.portion == 1.5)
        var day = DayLog(date: "2027-01-05")
        day.meals["breakfast"] = picked
        #expect(day.macros(for: "breakfast") == legacyMealSlots[0].options[0].macros.scaled(1.5))
        let cleared = MealDisplay.choosingPreset("B", logged)
        #expect(cleared.opt == nil && cleared.meal == nil)
        // The owner's legacy picks never had a snapshot: the same toggle as before.
        #expect(MealDisplay.choosingPreset("A", MealEntry(opt: "A", portion: 1)) == MealEntry(opt: nil, portion: 1))
        #expect(MealDisplay.choosingPreset("C", MealEntry(opt: "A", portion: 1)) == MealEntry(opt: "C", portion: 1))
        #expect(MealDisplay.choosingPreset("skip", MealEntry(opt: "A", portion: 1)) == MealEntry(opt: "skip", portion: 1))
    }

    @Test func slotsForEachKindOfPlan() throws {
        let legacy = MealDisplay.slots(People.legacy())
        #expect(legacy.map(\.id) == ["breakfast", "lunch", "dinner"])
        for (shown, preset) in zip(legacy, legacyMealSlots) {
            #expect(shown.options.map(\.name) == preset.options.map(\.name))
            #expect(shown.options.map(\.short) == preset.options.map(\.short))
            #expect(shown.options.allSatisfy { $0.snapshot == nil && $0.meal == nil })
            #expect(!shown.isPersonal)
        }

        let four = MealDisplay.slots(personal(mealPlan(snack: true)))
        #expect(four.map(\.id) == ["breakfast", "lunch", "snack", "dinner"])
        #expect(four.map(\.label) == ["Breakfast", "Lunch", "Snack", "Dinner"])
        for slot in four {
            #expect(slot.options.map(\.letter) == ["A", "B"])
            #expect(slot.options.allSatisfy { $0.short == $0.name && $0.snapshot != nil && $0.meal != nil })
            #expect(slot.isPersonal)
        }

        let legacyWithMeals = MealDisplay.slots(People.legacy().withMeals(mealPlan(snack: true)))
        #expect(legacyWithMeals.map(\.id) == ["breakfast", "lunch", "snack", "dinner"])
        #expect(legacyWithMeals.allSatisfy { $0.isPersonal })

        let none = MealDisplay.slots(personal(nil))
        let expected = MealSlots.targets(kcal: 1, protein: 1, snack: People.food.snack).map(\.id)
        #expect(none.map(\.id) == expected)
        #expect(none.allSatisfy { $0.options.isEmpty && $0.wanted == 0 && $0.isPersonal })
    }

    @Test func statusMessages() {
        #expect(MealDisplay.status(nil, online: true, configured: true) == nil)
        let pending = mealPlan(wanted: 3)
        #expect(MealDisplay.status(pending, online: true, configured: false) == .notSetUp)
        #expect(MealDisplay.status(pending, online: false, configured: true) == .waitingOnline)
        #expect(MealDisplay.status(pending, online: true, configured: true) == .writing)

        var failed = mealPlan()
        for i in failed.slots.indices { failed.slots[i].options = [] }
        failed.slots[0].failed = true
        #expect(MealDisplay.status(failed, online: true, configured: true) == .failed)
        #expect(MealDisplay.status(mealPlan(), online: true, configured: true) == .ready)
        var someFailed = mealPlan()
        someFailed.slots[0].failed = true
        #expect(MealDisplay.status(someFailed, online: true, configured: true) == .ready)

        #expect(MealStatus.writing.text == "Writing your meals… This can take a minute or two.")
        #expect(MealStatus.waitingOnline.text == "Your meals will be written when you’re online.")
        #expect(MealStatus.notSetUp.text == "Meal writing isn’t set up in this build.")
        #expect(MealStatus.failed.text == "Couldn’t write your meals right now.")
        #expect(MealStatus.ready.text == nil)
    }

    @Test func targetChangeRule() {
        func plan(_ kcal: Double, kept: Double? = nil, meals: Bool = true) -> PersonalPlan {
            var base = People.planA()
            base.numbers.kcal = kcal
            var m = mealPlan()
            m.dailyKcal = 2000
            m.keptKcal = kept
            return base.withMeals(meals ? m : nil)
        }
        #expect(!MealDisplay.targetChanged(plan(1850)))
        #expect(MealDisplay.targetChanged(plan(2250)))
        #expect(MealDisplay.targetChanged(plan(1790)))
        #expect(!MealDisplay.targetChanged(plan(1790, kept: 1790)))
        #expect(!MealDisplay.targetChanged(plan(1790, meals: false)))
    }

    @Test func reviewRowTextMatchesTheCaption() {
        var s = mealPlan().slots[0]
        s.options = []
        s.wanted = 3
        func text(writing: Bool = false, online: Bool = true, configured: Bool = true) -> String? {
            MealDisplay.reviewText(s, line: MealDisplay.slotLine(s, writing: writing, online: online, configured: configured))
        }
        #expect(text(writing: true) == "Writing…")
        #expect(text() == "Writing…")
        // Offline or not set up, the card's caption says so: the row says nothing rather than "Writing…".
        #expect(text(online: false) == nil)
        #expect(text(configured: false) == nil)
        s.wanted = 0
        s.failed = true
        #expect(text() == "Couldn’t write your meals right now.")
        s.failed = false
        #expect(text() == nil)
        s.options = [planned("o1", "Dal bowl"), planned("o2", "Poha")]
        s.wanted = 1
        #expect(text(online: false) == "Dal bowl, Poha")
        s.wanted = 0
        s.failed = true
        #expect(text() == "Dal bowl, Poha")
        s.replacing = true
        s.wanted = 3
        s.failed = false
        #expect(text(writing: true) == "Dal bowl, Poha")
    }

    @Test func slotLineRules() {
        func slot(options: Int = 2, wanted: Int = 0, replacing: Bool = false, failed: Bool = false) -> MealSlotPlan {
            var s = mealPlan().slots[0]
            s.options = Array(s.options.prefix(options))
            while s.options.count < options { s.options.append(planned("extra\(s.options.count)", "Extra")) }
            s.wanted = wanted
            s.replacing = replacing
            s.failed = failed
            return s
        }
        func line(_ s: MealSlotPlan, writing: Bool = false, online: Bool = true, configured: Bool = true) -> MealSlotLine? {
            MealDisplay.slotLine(s, writing: writing, online: online, configured: configured)
        }
        #expect(line(slot(wanted: 1, replacing: true), writing: true) == .writingNewIdeas)
        #expect(line(slot(), writing: true) == .writing)
        #expect(line(slot(wanted: 1), writing: true, online: false, configured: false) == .writing)
        #expect(line(slot(options: 0, wanted: 3), configured: false) == .notSetUp)
        #expect(line(slot(options: 0, wanted: 3), online: false, configured: false) == .notSetUp)
        #expect(line(slot(options: 0, wanted: 3), online: false) == .waitingOnline)
        #expect(line(slot(options: 0, wanted: 3)) == .writing)
        #expect(line(slot(wanted: 1, replacing: true), online: false) == .waitingOnline)
        // A failed slot says so whatever its options: it failed while empty, during Write more or during a rewrite.
        #expect(line(slot(options: 0, failed: true)) == .failed)
        #expect(line(slot(options: 1, failed: true)) == .failed)
        #expect(line(slot(options: 2, failed: true)) == .failed)
        #expect(line(slot(options: 3, failed: true)) == .failed)
        #expect(line(slot(options: 3, replacing: true, failed: true)) == .failed)
        #expect(line(slot(options: 2, wanted: 1, failed: true), online: false) == .waitingOnline)
        #expect(line(slot(options: 1)) == .writeMore)
        #expect(line(slot(options: 2)) == .writeMore)
        #expect(line(slot(options: 3)) == nil)
        #expect(line(slot(options: 0)) == nil)

        #expect(MealSlotLine.writingNewIdeas.text == "Writing new ideas…")
        #expect(MealSlotLine.writing.text == "Writing…")
        #expect(MealSlotLine.waitingOnline.text == "Your meals will be written when you’re online.")
        #expect(MealSlotLine.notSetUp.text == "Meal writing isn’t set up in this build.")
        #expect(MealSlotLine.failed.text == "Couldn’t write your meals right now.")
        #expect(MealSlotLine.failed.button == "Try again")
        #expect(MealSlotLine.writeMore.text == nil)
        #expect(MealSlotLine.writeMore.button == "Write more")
        #expect(MealSlotLine.writing.button == nil)
    }
}
