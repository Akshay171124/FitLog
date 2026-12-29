import Foundation
import Testing
@testable import FitLog

final class MealCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.withLock { n += 1; return n } }
}

/// Made-up meals and writer answers for the meal writing tests. Every option passes `MealCheck` for `People.food`.
enum MealSamples {
    private static let names = MealCounter()

    /// A meal of paneer and brown rice whose macros add up to `kcal`.
    static func meal(id: String, name: String, kcal: Double = 650, protein: Double = 55) -> PlannedMeal {
        let fat = (kcal * 0.25 / 9).rounded()
        let carbs = ((kcal - 4 * protein - 9 * fat) / 4).rounded()
        let paneer = MealIngredient(name: "Paneer", grams: 150, kcal: 4 * (protein * 0.6) + 4 * (carbs * 0.1) + 9 * (fat * 0.7),
                                    protein: protein * 0.6, carbs: carbs * 0.1, fat: fat * 0.7)
        let rice = MealIngredient(name: "Brown rice", grams: 120, kcal: 4 * (protein * 0.4) + 4 * (carbs * 0.9) + 9 * (fat * 0.3),
                                  protein: protein * 0.4, carbs: carbs * 0.9, fat: fat * 0.3)
        return PlannedMeal(id: id, name: name, prepMinutes: 10, planAhead: nil, ingredients: [paneer, rice],
                           steps: ["Cook the rice, then stir in the paneer."])
    }

    /// Meals for 2,000 kcal and 150 g protein with three options in every slot and nothing left to write.
    static func full(generation: String = "g1", reasons: [String] = []) -> MealPlan {
        var plan = MealPlan.fresh(food: People.food, kcal: 2000, protein: 150, reasons: reasons, generation: generation)
        for i in plan.slots.indices {
            let id = plan.slots[i].id
            plan.slots[i].options = ["a", "b", "c"].map { meal(id: "\(id)-\($0)", name: "\(id) option \($0)") }
            plan.slots[i].wanted = 0
        }
        return plan
    }

    /// The writer's JSON answer: one option per name, each `kcal` with `protein` grams.
    static func answer(kcal: Double, protein: Double, names: [String]) -> String {
        let options: [[String: Any]] = names.map { name in
            let m = meal(id: "x", name: name, kcal: kcal, protein: protein)
            return [
                "name": m.name, "prepMinutes": m.prepMinutes, "steps": m.steps,
                "ingredients": m.ingredients.map {
                    ["name": $0.name, "grams": $0.grams, "kcal": $0.kcal, "protein": $0.protein, "carbs": $0.carbs, "fat": $0.fat]
                },
            ]
        }
        let data = try! JSONSerialization.data(withJSONObject: ["options": options])
        return String(decoding: data, as: UTF8.self)
    }

    /// Three options with new names: 650 kcal and 55 g protein, which pass every slot at 2,000 kcal and 150 g.
    static func threeAllRounders(tag: String = "Paneer rice bowl") -> String {
        let n = names.next()
        return answer(kcal: 650, protein: 55, names: (1...3).map { "\(tag) \(n)-\($0)" })
    }

    /// Three options with new names for the targets the prompt asks for.
    static func matching(_ prompt: String, tag: String) -> Result<String, MealWriteError> {
        guard let r = prompt.range(of: "Each option: about ") else { return .failure(.failed) }
        let words = prompt[r.upperBound...].split(separator: " ")
        guard words.count > 5, let kcal = Double(words[0]), let protein = Double(words[5]) else { return .failure(.failed) }
        let n = names.next()
        return .success(answer(kcal: kcal, protein: protein + 5, names: (1...3).map { "\(tag) paneer rice bowl \(n)-\($0)" }))
    }
}

extension MealPlan {
    /// The plan with one slot emptied and waiting for three options.
    func emptied(_ slotId: String) -> MealPlan {
        var plan = self
        guard let i = plan.slots.firstIndex(where: { $0.id == slotId }) else { return self }
        plan.slots[i].options = []
        plan.slots[i].wanted = 3
        plan.slots[i].failed = false
        plan.slots[i].replacing = false
        return plan
    }
}

/// A `MealWriting` with a fake writer, a temporary account folder, an online switch and the plan's meals kept here.
@MainActor
private final class TestBed {
    let folder = StoreTests.Folder()
    let writer = FakeMealWriter()
    /// What the path monitor says.
    var online = true
    var planMeals: MealPlan?
    var mergeCalls = 0
    /// The jobs in flight when `mergeIntoPlan` last ran.
    var inFlightAtMerge: Set<String> = []
    var replaceCalls = 0
    /// Runs inside `replacePlanMeals`, before the plan takes the meals, like the wait for Session's save.
    var replaceHook: (@MainActor () async -> Void)?
    private let ids = MealCounter()
    private(set) var writing: MealWriting!

    var files: AccountFiles { AccountFiles(root: folder.url, uid: "u1") }

    init() {
        try? files.create()
        writing = make()
    }

    /// A new `MealWriting` on the same folder, as after the app was killed.
    func relaunch() {
        writing.pause()
        writing = make()
    }

    private func make() -> MealWriting {
        MealWriting(
            writer: writer, models: MealModels.chain, setupURL: files.setupMeals,
            isOnline: { [weak self] in self?.online ?? false },
            sleep: { _ in },
            newID: { [ids] in "g\(ids.next())" },
            planMeals: { [weak self] in self?.planMeals },
            mergeIntoPlan: { [weak self] generation, slotId, result in
                guard let self else { return }
                mergeCalls += 1
                inFlightAtMerge = writing.inFlight
                if let meals = planMeals, meals.generation == generation {
                    planMeals = meals.merging(result, into: slotId)
                }
            },
            replacePlanMeals: { [weak self] meals in
                guard let self else { return }
                replaceCalls += 1
                await replaceHook?()
                planMeals = meals
            })
    }

    nonisolated func threeAllRounders() -> String { MealSamples.threeAllRounders() }

    func waitUntil(_ what: String, _ condition: () -> Bool) async {
        for _ in 0..<400 where !condition() {
            try? await Task.sleep(for: .milliseconds(5))
        }
        if !condition() { Issue.record("Timed out waiting for \(what)") }
    }

    func waitUntilIdle() async {
        await waitUntil("nothing in flight") { writing.inFlight.isEmpty }
    }

    var setupFileExists: Bool { FileManager.default.fileExists(atPath: files.setupMeals.path(percentEncoded: false)) }
}

@MainActor
struct MealWritingTests {
    @Test func prepareSetupWritesEverySlot() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 3)
        #expect(t.writing.setupMeals?.slots.allSatisfy { $0.options.count == 3 && $0.wanted == 0 } == true)
        #expect(t.files.readSetupMeals() == t.writing.setupMeals)
    }

    @Test func resultsDuringStartReachThePlan() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writer.holdNext()
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        t.planMeals = t.writing.setupMeals          // Start saved the plan with the meals so far
        t.writer.releaseHeld()
        await t.waitUntilIdle()
        await t.writing.finishSetup()
        #expect(t.writing.setupMeals == nil)
        #expect(t.planMeals?.slots.allSatisfy { $0.options.count == 3 } == true)
        #expect(!FileManager.default.fileExists(atPath: t.files.setupMeals.path(percentEncoded: false)))
    }

    @Test func sameInputsKeepTheSetupMeals() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        await t.waitUntilIdle()
        let first = try #require(t.writing.setupMeals)
        // The food is cleaned first, so stray spaces are the same answers.
        var spaced = People.food
        spaced.dislikes = "  okra "
        t.writing.prepareSetup(food: spaced, kcal: 2000, protein: 150)
        #expect(t.writing.inFlight.isEmpty)
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 3)
        #expect(t.writing.setupMeals == first)
    }

    @Test func changedTargetsRewriteBeforeStart() async throws {
        let t = TestBed()
        // Answers to the 2,000 kcal prompts (600 and 700 kcal a meal) are named "Old".
        t.writer.answerWith = { prompt in
            let old = prompt.contains("about 600 kcal") || prompt.contains("about 700 kcal")
            return MealSamples.matching(prompt, tag: old ? "Old" : "New")
        }
        t.writer.holdNext()
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        let old = try #require(t.writing.setupMeals)
        await t.waitUntil("two slots written and one held") { t.writer.calls.count == 3 && t.writing.inFlight.count == 1 }

        t.writing.prepareSetup(food: People.food, kcal: 1800, protein: 150)
        let rewritten = try #require(t.writing.setupMeals)
        #expect(rewritten.generation != old.generation)
        #expect(rewritten.dailyKcal == 1800)
        #expect(rewritten.slots.allSatisfy { $0.wanted == 3 && $0.options.isEmpty })
        #expect(t.files.readSetupMeals() == rewritten)

        t.writer.releaseHeld()
        await t.waitUntilIdle()
        let meals = try #require(t.writing.setupMeals)
        #expect(meals.generation == rewritten.generation)
        let names = meals.slots.flatMap { $0.options.map(\.name) }
        #expect(!names.contains { $0.hasPrefix("Old") })
        #expect(meals.slots.allSatisfy { $0.options.count == 3 && $0.options.allSatisfy { $0.name.hasPrefix("New") } })
    }

    @Test func aResultForAnOldGenerationIsDropped() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.planMeals = MealSamples.full(generation: "p1").emptied("lunch")
        t.writer.holdNext()
        t.writing.kick()
        #expect(t.writing.isWriting("lunch", generation: "p1"))
        await t.waitUntil("the held write") { t.writer.calls.count == 1 }
        // A plan downloaded from the other phone replaces the meals while the write is out. Its lunch has room
        // for the result but wants nothing.
        var replaced = MealSamples.full(generation: "p2")
        let l = try #require(replaced.slots.firstIndex { $0.id == "lunch" })
        replaced.slots[l].options.removeLast(2)
        t.planMeals = replaced
        t.writer.releaseHeld()
        await t.waitUntilIdle()
        #expect(t.mergeCalls == 0)
        #expect(t.planMeals == replaced)
        #expect(t.writer.calls.count == 1)
    }

    @Test func aNewGenerationCancelsTheOldOnesJobs() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.planMeals = MealSamples.full(generation: "p1").emptied("lunch")
        t.writer.holdNext()
        t.writing.kick()
        await t.waitUntil("the held write") { t.writer.calls.count == 1 }
        // New meal ideas, Change food or a downloaded plan gives the meals a new generation, then kicks.
        t.planMeals = MealSamples.full(generation: "p2").emptied("dinner")
        t.writing.kick()
        await t.waitUntilIdle()
        #expect(t.writer.cancellations == 1)
        #expect(t.writer.calls.count == 2)
        #expect(t.mergeCalls == 1)
        #expect(t.planMeals?.generation == "p2")
        #expect(t.planMeals?.slot("dinner")?.options.count == 3)
        #expect(t.planMeals?.slots.allSatisfy { $0.wanted == 0 && !$0.failed } == true)
    }

    @Test func aSlotStaysInFlightUntilItsResultIsSaved() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.planMeals = MealSamples.full(generation: "p1").emptied("lunch")
        t.writing.kick()
        await t.waitUntilIdle()
        #expect(t.mergeCalls == 1)
        // So nothing in flight means every result has been saved, which is what screens and tests wait on.
        #expect(t.inFlightAtMerge == ["p1/lunch"])
        #expect(t.planMeals?.slot("lunch")?.options.count == 3)
        #expect(t.writing.revision == 1)
    }

    @Test func setupMealsResumeAfterRelaunch() async throws {
        let t = TestBed()
        let saved = MealSamples.full(generation: "s1").emptied("lunch")
        try t.files.writeSetupMeals(saved)
        t.relaunch()
        #expect(t.writing.setupMeals == saved)
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 1)
        #expect(t.writer.calls.first?.prompt.contains("for lunch") == true)
        #expect(t.writing.setupMeals?.generation == "s1")
        #expect(t.writing.setupMeals?.slot("lunch")?.options.count == 3)
        #expect(t.files.readSetupMeals() == t.writing.setupMeals)
    }

    @Test func unreadableSetupMealsStartFresh() async throws {
        let t = TestBed()
        try Data("garbage".utf8).write(to: t.files.setupMeals)
        t.relaunch()
        #expect(t.writing.setupMeals == nil)
    }

    @Test func offlineWaitsAndReconnectWrites() async throws {
        let t = TestBed()
        t.online = false
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        t.writing.kick()
        #expect(t.writing.inFlight.isEmpty)
        #expect(t.writer.calls.isEmpty)
        #expect(!t.writing.online)
        t.online = true
        t.writing.resume()
        #expect(t.writing.online)
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 3)
        #expect(t.writing.setupMeals?.slots.allSatisfy { $0.options.count == 3 } == true)
    }

    @Test func anOfflineAnswerKeepsTheSlotPendingAndSaysOffline() async throws {
        let t = TestBed()
        let planned = MealSamples.full(generation: "p1").emptied("lunch")
        t.planMeals = planned
        // The path monitor still says online: the request fails anyway, and it isn't tried again on its own.
        t.writer.answerWith = { _ in .failure(.offline) }
        t.writing.kick()
        await t.waitUntilIdle()
        #expect(!t.writing.online)
        #expect(t.writer.calls.count == 1)
        #expect(t.planMeals == planned)
        #expect(t.mergeCalls == 0)
    }

    @Test func anOfflineResultWaitsForResumeEvenWhileTheMonitorSaysOnline() async throws {
        let t = TestBed()
        // Captive-portal Wi-Fi or a DNS outage: the path monitor says online while every request fails offline.
        t.writer.answerWith = { _ in .failure(.offline) }
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 3)
        #expect(!t.writing.online)
        #expect(t.writing.setupMeals?.slots.allSatisfy { $0.wanted == 3 && !$0.failed } == true)
        // A reconnect or a return to the app tries each slot once more.
        t.writing.resume()
        #expect(t.writing.online)
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 6)
        #expect(!t.writing.online)
        #expect(t.writing.setupMeals?.slots.allSatisfy { $0.wanted == 3 && !$0.failed } == true)
    }

    @Test func backgroundCancelsAndActiveResumes() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        let planned = MealSamples.full(generation: "p1").emptied("lunch")
        t.planMeals = planned
        t.writer.holdNext()
        t.writing.kick()
        await t.waitUntil("the held write") { t.writer.calls.count == 1 }

        t.writing.pause()
        await t.waitUntilIdle()
        #expect(t.mergeCalls == 0)
        #expect(t.planMeals == planned)
        #expect(t.planMeals?.slot("lunch")?.wanted == 3)
        t.writing.kick()
        #expect(t.writing.inFlight.isEmpty)

        // Back on screen: the slot is written again. A second trip to the background right away, before the
        // cancelled write has ended, still leaves it written once the app is back.
        t.writer.holdNext()
        t.writing.resume()
        await t.waitUntil("the held write") { t.writer.calls.count == 2 }
        t.writing.pause()
        t.writing.resume()
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 3)
        #expect(t.mergeCalls == 1)
        #expect(t.planMeals?.slot("lunch")?.options.count == 3)
        #expect(t.planMeals?.slot("lunch")?.wanted == 0)
    }

    @Test func aRequestThatFailsAfterPauseKeepsTheSlotPending() async throws {
        let t = TestBed()
        let planned = MealSamples.full(generation: "p1").emptied("lunch")
        t.planMeals = planned
        t.writer.queue(.failure(.failed))           // the first model gives up
        t.writer.holdNext(skipping: 1)              // the last model's request is out when the app leaves the screen
        t.writer.keepWaitingWhenCancelled = true
        t.writing.kick()
        await t.waitUntil("the last model's write") { t.writer.calls.count == 2 }
        t.writing.pause()
        t.writer.releaseHeld()                      // the cancelled request fails: the queue is empty
        await t.waitUntilIdle()
        #expect(t.planMeals == planned)
        #expect(t.planMeals?.slot("lunch")?.failed == false)
        #expect(t.planMeals?.slot("lunch")?.wanted == 3)
        #expect(t.mergeCalls == 0)

        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writing.resume()
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 3)
        #expect(t.planMeals?.slot("lunch")?.options.count == 3)
        #expect(t.planMeals?.slot("lunch")?.failed == false)
    }

    @Test func aLateAnswerForOldSetupMealsLandsNowhere() async throws {
        let t = TestBed()
        // Answers to the 2,000 kcal prompts (600 and 700 kcal a meal) are named "Old". The new meals' requests fail
        // offline, so their slots still have room when the old answer arrives.
        t.writer.answerWith = { prompt in
            let old = prompt.contains("about 600 kcal") || prompt.contains("about 700 kcal")
            return old ? MealSamples.matching(prompt, tag: "Old") : .failure(.offline)
        }
        t.writer.holdNext()
        t.writer.keepWaitingWhenCancelled = true    // the old request answers after its job was cancelled
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        await t.waitUntil("two slots written and one held") { t.writer.calls.count == 3 && t.writing.inFlight.count == 1 }

        t.writing.prepareSetup(food: People.food, kcal: 1800, protein: 150)
        let rewritten = try #require(t.writing.setupMeals)
        await t.waitUntil("the new requests offline") { t.writer.calls.count == 6 && t.writing.inFlight.count == 1 }
        t.writer.releaseHeld()
        await t.waitUntilIdle()
        let waiting = try #require(t.writing.setupMeals)
        #expect(waiting.generation == rewritten.generation)
        #expect(waiting.slots.allSatisfy { $0.options.isEmpty && $0.wanted == 3 && !$0.failed })

        t.writer.answerWith = { MealSamples.matching($0, tag: "New") }
        t.writing.resume()
        await t.waitUntilIdle()
        let meals = try #require(t.writing.setupMeals)
        #expect(meals.generation == rewritten.generation)
        #expect(meals.slots.allSatisfy { slot in
            slot.options.count == 3 && slot.wanted == 0 && !slot.failed && slot.options.allSatisfy { $0.name.hasPrefix("New") }
        })
        #expect(t.files.readSetupMeals() == meals)
    }

    @Test func anOfflineAnswerAfterPauseAndResumeTriesOnceMore() async throws {
        let t = TestBed()
        t.planMeals = MealSamples.full(generation: "p1").emptied("lunch")
        t.writer.queue(.failure(.offline))          // the held request fails offline
        t.writer.queue(.success(t.threeAllRounders()))
        t.writer.holdNext()
        t.writer.keepWaitingWhenCancelled = true
        t.writing.kick()
        await t.waitUntil("the held write") { t.writer.calls.count == 1 }
        // Off the screen and back before the request ends: resume passes the running job by.
        t.writing.pause()
        t.writing.resume()
        #expect(t.writing.inFlight == ["p1/lunch"])
        t.writer.releaseHeld()
        await t.waitUntil("lunch written") { t.planMeals?.slot("lunch")?.options.count == 3 }
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 2)
        #expect(t.writing.online)
    }

    @Test func notSetUpWritesNothing() async throws {
        let t = TestBed()
        t.writer.isConfigured = false
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        t.writing.kick()
        #expect(!t.writing.configured)
        #expect(t.writing.inFlight.isEmpty)
        #expect(t.writer.calls.isEmpty)
        #expect(t.writing.setupMeals?.hasPending == true)
    }

    @Test func mealsWithNoDietAreNotWritten() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        // A legacy plan's meals whose food lost its diet, with no setup food to take: writing them would ignore the
        // person's diet and allergies.
        var meals = MealSamples.full(generation: "p1").emptied("lunch")
        meals.food = .defaults
        t.planMeals = meals
        t.writing.kick()
        #expect(t.writing.inFlight.isEmpty)
        await t.waitUntilIdle()
        #expect(t.writer.calls.isEmpty)
        #expect(t.planMeals == meals)
    }

    @Test func discardSetupDropsItsResults() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writer.holdNext()
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        await t.waitUntil("two slots written and one held") { t.writer.calls.count == 3 && t.writing.inFlight.count == 1 }
        t.writing.discardSetup()
        #expect(t.writing.setupMeals == nil)
        #expect(!t.setupFileExists)
        t.writer.releaseHeld()
        await t.waitUntilIdle()
        #expect(t.writing.setupMeals == nil)
        #expect(!t.setupFileExists)
        #expect(t.planMeals == nil)
        #expect(t.mergeCalls == 0)
    }

    @Test func writeMoreSetupAsksForTheMissingOnes() async throws {
        let t = TestBed()
        var saved = MealSamples.full(generation: "s1")
        let b = try #require(saved.slots.firstIndex { $0.id == "breakfast" })
        saved.slots[b].options.removeLast(2)
        saved.slots[b].failed = true
        try t.files.writeSetupMeals(saved)
        t.relaunch()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writing.writeMoreSetup("breakfast")
        #expect(t.writing.setupMeals?.slot("breakfast")?.wanted == 2)
        #expect(t.writing.setupMeals?.slot("breakfast")?.failed == false)
        #expect(t.files.readSetupMeals() == t.writing.setupMeals)
        await t.waitUntilIdle()
        #expect(t.writer.calls.count == 1)
        #expect(t.writer.calls.first?.prompt.contains("Write 2 meal options for breakfast") == true)
        #expect(t.writing.setupMeals?.slot("breakfast")?.options.count == 3)
        #expect(t.writing.setupMeals?.slot("breakfast")?.wanted == 0)
    }

    @Test func aRelaunchAfterStartHandsSetupMealsToThePlan() async throws {
        let t = TestBed()
        // Start saved the plan with breakfast written, then lunch landed in setup's meals before the app was killed.
        let setup = MealSamples.full(generation: "s1").emptied("dinner")
        try t.files.writeSetupMeals(setup)
        t.planMeals = setup.emptied("lunch")
        t.relaunch()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writing.kick()
        await t.waitUntil("the hand-over") { t.writing.setupMeals == nil }
        await t.waitUntilIdle()
        #expect(!t.setupFileExists)
        #expect(t.writing.setupMeals == nil)
        let plan = try #require(t.planMeals)
        #expect(plan.slot("breakfast") == setup.slot("breakfast"))
        #expect(plan.slot("lunch") == setup.slot("lunch"))
        #expect(plan.slot("dinner")?.options.count == 3)
        // Only dinner was still to write: lunch, already in setup's meals, isn't written again.
        #expect(t.writer.calls.count == 1)
        #expect(t.writer.calls.first?.prompt.contains("for dinner") == true)
    }

    @Test func finishSetupCarriesResultsThatLandWhileItSaves() async throws {
        let t = TestBed()
        t.writer.answerWith = { _ in .success(t.threeAllRounders()) }
        t.writer.holdNext()
        t.writing.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        let atStart = try #require(t.writing.setupMeals)
        await t.waitUntil("two slots written and one held") { t.writer.calls.count == 3 && t.writing.inFlight.count == 1 }
        // Start saved the plan before anything landed. The last result lands while the meals are being saved.
        t.planMeals = atStart
        t.replaceHook = {
            t.replaceHook = nil
            t.writer.releaseHeld()
            await t.waitUntilIdle()
        }
        let writing: MealWriting = t.writing
        let first = Task { await writing.finishSetup() }
        let second = Task { await writing.finishSetup() }
        await first.value
        await second.value
        #expect(t.replaceCalls == 2)
        #expect(t.writing.setupMeals == nil)
        #expect(!t.setupFileExists)
        #expect(t.planMeals?.slots.allSatisfy { $0.options.count == 3 && $0.wanted == 0 } == true)
        #expect(t.mergeCalls == 0)
    }
}
