import Foundation
import Testing
@testable import FitLog

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.withLock { n += 1; return n } }
}

private final class SleepLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Duration] = []
    var all: [Duration] { lock.withLock { items } }
    func add(_ d: Duration) { lock.withLock { items.append(d) } }
}

private func ids() -> @Sendable () -> String {
    let counter = Counter()
    return { "id\(counter.next())" }
}

private func renamed(_ json: String, _ name: String) -> [String: Any] {
    let root = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
    var option = (root["options"] as! [[String: Any]])[0]
    option["name"] = name
    return option
}

private func congee(_ name: String) -> [String: Any] { renamed(MealFixtures.congee, name) }
private func kimchi(_ name: String) -> [String: Any] { renamed(MealFixtures.kimchiScramble, name) }

private func answer(of options: [[String: Any]]) throws -> String {
    let data = try JSONSerialization.data(withJSONObject: ["options": options])
    return String(decoding: data, as: UTF8.self)
}

private func veganBreakfast(count: Int) -> MealRequest {
    let c = MealFixtures.vegan
    return MealRequest(food: c.food, slotId: "breakfast", kcal: c.kcal, protein: c.protein, count: count,
                       slotNames: [], otherNames: [], reasons: [])
}

private func run(_ request: MealRequest, _ writer: FakeMealWriter, sleeps: SleepLog = SleepLog()) async -> MealJobResult {
    await MealJob.write(request, writer: writer, models: MealModels.chain,
                        sleep: { sleeps.add($0) }, newID: ids())
}

@Suite struct MealJobTests {
    @Test func threePassingOptionsInOneAnswer() async throws {
        let writer = FakeMealWriter()
        writer.queue(.success(try answer(of: [congee("A"), congee("B"), congee("C")])))
        let result = await MealJob.write(veganBreakfast(count: 3), writer: writer, models: MealModels.chain,
                                         sleep: { _ in }, newID: ids())
        #expect(result.error == nil)
        #expect(result.meals.map(\.name) == ["A", "B", "C"])
        #expect(result.meals.map(\.id) == ["id1", "id2", "id3"])
        #expect(writer.calls.map(\.model) == ["gemini-3.6-flash"])
    }

    @Test func twoMoreTriesPerModelThenTheNextModel() async throws {
        let writer = FakeMealWriter()
        for _ in 0..<6 { writer.queue(.success(try answer(of: [kimchi("K")]))) }
        let result = await MealJob.write(veganBreakfast(count: 3), writer: writer, models: MealModels.chain,
                                         sleep: { _ in }, newID: ids())
        #expect(writer.calls.map(\.model) == Array(repeating: "gemini-3.6-flash", count: 3)
                                             + Array(repeating: "gemini-3-flash-preview", count: 3))
        #expect(result.meals.isEmpty)
        #expect(result.error == .failed)
    }

    @Test func failedChecksAskAgainNamingTheFailures() async throws {
        let writer = FakeMealWriter()
        writer.queue(.success(try answer(of: [congee("A"), kimchi("K"), kimchi("K2")])))
        writer.queue(.success(try answer(of: [congee("B"), congee("C")])))
        let result = await run(veganBreakfast(count: 3), writer)
        #expect(result.error == nil)
        #expect(result.meals.map(\.name) == ["A", "B", "C"])
        let second = writer.calls[1].prompt
        #expect(second.contains("Write 2 meal options"))
        #expect(second.contains("Options they already have for this meal (write different ones):\n- A"))
        #expect(second.contains("K: Kimchi: it isn’t vegan"))
        #expect(!writer.calls[0].prompt.contains("didn’t pass"))
    }

    @Test func busyBacksOffOnceThenMovesOn() async throws {
        let writer = FakeMealWriter()
        writer.queue(.failure(.busy))
        writer.queue(.failure(.busy))
        writer.queue(.success(try answer(of: [congee("A"), congee("B"), congee("C")])))
        let sleeps = SleepLog()
        let result = await run(veganBreakfast(count: 3), writer, sleeps: sleeps)
        #expect(sleeps.all == [.seconds(10)])
        #expect(writer.calls.map(\.model) == ["gemini-3.6-flash", "gemini-3.6-flash", "gemini-3-flash-preview"])
        #expect(result.meals.count == 3)
        #expect(result.error == nil)
    }

    @Test func timeoutMovesToTheNextModel() async throws {
        let writer = FakeMealWriter()
        writer.queue(.failure(.timedOut))
        writer.queue(.success(try answer(of: [congee("A"), congee("B"), congee("C")])))
        let sleeps = SleepLog()
        let result = await run(veganBreakfast(count: 3), writer, sleeps: sleeps)
        #expect(writer.calls.map(\.model) == ["gemini-3.6-flash", "gemini-3-flash-preview"])
        #expect(sleeps.all.isEmpty)
        #expect(result.meals.count == 3)
    }

    @Test func offlineStopsAndKeepsWhatPassed() async throws {
        let writer = FakeMealWriter()
        writer.queue(.success(try answer(of: [congee("A")])))
        writer.queue(.failure(.offline))
        let result = await run(veganBreakfast(count: 3), writer)
        #expect(result.meals.count == 1)
        #expect(result.error == .offline)
        #expect(writer.calls.count == 2)
    }

    @Test func notSetUpWritesNothing() async {
        let writer = FakeMealWriter()
        writer.isConfigured = false
        let result = await run(veganBreakfast(count: 3), writer)
        #expect(writer.calls.isEmpty)
        #expect(result == MealJobResult(meals: [], error: .notSetUp))
    }

    @Test func unreadableAnswerCountsAsAnAttempt() async throws {
        let writer = FakeMealWriter()
        writer.queue(.success("not json"))
        writer.queue(.success(try answer(of: [congee("A"), congee("B"), congee("C")])))
        let result = await run(veganBreakfast(count: 3), writer)
        #expect(writer.calls.map(\.model) == ["gemini-3.6-flash", "gemini-3.6-flash"])
        #expect(writer.calls[1].prompt.contains("The last answer wasn’t the JSON asked for."))
        #expect(result.meals.count == 3)
    }

    @Test func cancellationReturnsCancelled() async throws {
        let writer = FakeMealWriter()
        writer.holdNext()
        let request = veganBreakfast(count: 3)
        let task = Task { await run(request, writer) }
        await Task.yield()
        task.cancel()
        let result = await task.value
        #expect(result == MealJobResult(meals: [], error: .cancelled))
    }

    @Test func aFailureAfterCancellationOnTheLastModelIsCancelled() async throws {
        let writer = FakeMealWriter()
        writer.queue(.failure(.failed))        // the first model gives up
        writer.holdNext(skipping: 1)           // the last model's request is out when the task is cancelled
        writer.keepWaitingWhenCancelled = true
        let request = veganBreakfast(count: 3)
        let task = Task { await run(request, writer) }
        for _ in 0..<400 where writer.calls.count < 2 { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(writer.calls.map(\.model) == MealModels.chain)
        task.cancel()
        writer.releaseHeld()                   // the queue is empty: the cancelled request fails
        let result = await task.value
        #expect(result == MealJobResult(meals: [], error: .cancelled))
    }

    @Test func aReleaseBeforeTheWriteLetsItPass() async throws {
        let writer = FakeMealWriter()
        writer.queue(.success(try answer(of: [congee("A"), congee("B"), congee("C")])))
        writer.holdNext()
        writer.releaseHeld()
        let result = await run(veganBreakfast(count: 3), writer)
        #expect(result.meals.count == 3)
    }

    @Test func requestUsesTheSlotsRecordedTargets() {
        var food = FoodAnswers.defaults
        food.snack = false
        var plan = MealPlan.fresh(food: food, kcal: 2_000, protein: 150, reasons: ["too spicy"], generation: "g")
        plan = plan.keeping(kcal: 1_500)
        let meal = { (n: String) in PlannedMeal(id: n, name: n, prepMinutes: 5, planAhead: nil, ingredients: [], steps: ["x"]) }
        let l = plan.slots.firstIndex { $0.id == "lunch" }!
        plan.slots[l].kcal = 700
        plan.slots[l].protein = 53
        plan.slots[l].options = [meal("Soup")]
        plan.slots[l].wanted = 2
        let b = plan.slots.firstIndex { $0.id == "breakfast" }!
        plan.slots[b].options = [meal("Porridge")]
        let request = MealRequest.make(plan, slotId: "lunch")
        #expect(request?.kcal == 700)
        #expect(request?.protein == 53)
        #expect(request?.count == 2)
        #expect(request?.slotNames == ["Soup"])
        #expect(request?.otherNames == ["Porridge"])
        #expect(request?.reasons == ["too spicy"])
        #expect(MealRequest.make(plan, slotId: "snack") == nil)
        #expect(MealRequest.make(plan, slotId: "breakfast")?.count == 3)
        plan.slots[l].wanted = 0
        #expect(MealRequest.make(plan, slotId: "lunch") == nil)
    }

    @Test func promptIncludesEveryAnswerAndReason() {
        let food = FoodAnswers(diet: .vegan, rules: "no onion or garlic", allergies: [.peanuts, .sesame],
                               otherAllergies: "kiwi", dislikes: "okra", cuisines: ["Thai", "Korean"],
                               otherCuisines: "Ethiopian", place: "Testville", kitchen: [.oven, .airFryer],
                               skill: .confident, cookMinutes: 25, budget: .tight, snack: true, loves: "dal and noodles")
        let request = MealRequest(food: food, slotId: "breakfast", kcal: 375, protein: 34, count: 3,
                                  slotNames: ["Oats"], otherNames: ["Lunch bowl"], reasons: ["too sweet"])
        let text = MealPrompt.text(request, count: 3, taken: ["Pancakes"], failures: ["X: it has no steps"])
        let wanted = [Diet.vegan.promptText, "no onion or garlic", "peanuts", "sesame", "kiwi", "okra", "Thai", "Korean",
                      "Ethiopian", "Testville", Appliance.oven.promptText, Appliance.airFryer.promptText, "confident",
                      "25 minutes", "tight", "dal and noodles", "too sweet", "Lunch bowl", "Oats", "Pancakes",
                      "X: it has no steps", "375 kcal", "at least 34 g protein", "within 5% of 375 kcal",
                      "protein at least 29 g", "grams as bought", "where they live", "cottage cheese for paneer",
                      "planAhead", "Soaking", "strictly", "Write 3 meal options for breakfast"]
        for item in wanted { #expect(text.contains(item), "missing: \(item)") }
        #expect(!text.contains("@"))
        #expect(!text.contains(".0 "))
    }

    // MARK: Merging

    private func slotPlan(options: [String], wanted: Int, replacing: Bool = false, failed: Bool = false) -> MealPlan {
        var plan = MealPlan.fresh(food: .defaults, kcal: 2_000, protein: 150, reasons: [], generation: "g")
        let i = plan.slots.firstIndex { $0.id == "lunch" }!
        plan.slots[i].options = options.map { PlannedMeal(id: $0, name: $0, prepMinutes: 5, planAhead: nil, ingredients: [], steps: ["x"]) }
        plan.slots[i].wanted = wanted
        plan.slots[i].replacing = replacing
        plan.slots[i].failed = failed
        return plan
    }

    private func meals(_ names: [String]) -> [PlannedMeal] {
        names.map { PlannedMeal(id: "n-\($0)", name: $0, prepMinutes: 5, planAhead: nil, ingredients: [], steps: ["x"]) }
    }

    @Test func mergeAppendsAndCountsDown() {
        let plan = slotPlan(options: ["A"], wanted: 2, failed: true)
        let merged = plan.merging(MealJobResult(meals: meals(["B", "C"]), error: nil), into: "lunch")
        let slot = merged.slot("lunch")!
        #expect(slot.options.map(\.name) == ["A", "B", "C"])
        #expect(slot.wanted == 0)
        #expect(!slot.failed)
    }

    @Test func mergeOfAFailureStopsTheSlot() {
        let plan = slotPlan(options: [], wanted: 3)
        let slot = plan.merging(MealJobResult(meals: meals(["A"]), error: .failed), into: "lunch").slot("lunch")!
        #expect(slot.options.map(\.name) == ["A"])
        #expect(slot.wanted == 0)
        #expect(slot.failed)
    }

    @Test func offlineOrCancelledKeepsTheSlotPending() {
        let plan = slotPlan(options: [], wanted: 3)
        let offline = plan.merging(MealJobResult(meals: meals(["A"]), error: .offline), into: "lunch").slot("lunch")!
        #expect(offline.options.count == 1)
        #expect(offline.wanted == 2)
        #expect(!offline.failed)
        for error in [MealWriteError.cancelled, .notSetUp] {
            #expect(plan.merging(MealJobResult(meals: [], error: error), into: "lunch") == plan)
        }
    }

    @Test func replacingSwapsOnlyWhenNewOnesArrive() {
        let plan = slotPlan(options: ["O1", "O2", "O3"], wanted: 3, replacing: true)
        let slot = plan.merging(MealJobResult(meals: meals(["N1", "N2", "N3"]), error: nil), into: "lunch").slot("lunch")!
        #expect(slot.options.map(\.name) == ["N1", "N2", "N3"])
        #expect(!slot.replacing)
        #expect(slot.wanted == 0)
    }

    @Test func replacingThatFailsKeepsTheOldOptions() {
        let plan = slotPlan(options: ["O1", "O2", "O3"], wanted: 3, replacing: true)
        let slot = plan.merging(MealJobResult(meals: [], error: .failed), into: "lunch").slot("lunch")!
        #expect(slot.options.map(\.name) == ["O1", "O2", "O3"])
        // The slot still wants its replacement, so Try again writes new ideas rather than adding to the old ones.
        #expect(slot.replacing)
        #expect(slot.wanted == 0)
        #expect(slot.failed)
        #expect(plan.merging(MealJobResult(meals: [], error: .offline), into: "lunch") == plan)
    }

    @Test func mergeIgnoresDuplicateNamesAndCapsAtThree() {
        let plan = slotPlan(options: ["Soup"], wanted: 3)
        let result = MealJobResult(meals: meals([" soup ", "B", "b", "C", "D"]), error: nil)
        let slot = plan.merging(result, into: "lunch").slot("lunch")!
        #expect(slot.options.map(\.name) == ["Soup", "B", "C"])
        #expect(slot.wanted == 0)
    }

    @Test func mergeIntoAnUnknownSlotChangesNothing() {
        let plan = slotPlan(options: ["A"], wanted: 2)
        #expect(plan.merging(MealJobResult(meals: meals(["B"]), error: nil), into: "snack") == plan)
        #expect(plan.merging(MealJobResult(meals: meals(["B"]), error: nil), into: "nope") == plan)
    }
}
