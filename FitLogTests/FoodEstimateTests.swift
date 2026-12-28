import Testing
import Foundation
@testable import FitLog

struct FoodEstimateTests {
    // MARK: Rules

    @Test func sumsItemsAndComputesCalories() throws {
        let e = try #require(FoodEstimateRules.make(from: [
            EstimatedItem(name: "Roti", amount: "2 medium", p: 6, c: 36, f: 7),
            EstimatedItem(name: "Dal", amount: "1 cup", p: 12, c: 30, f: 7)
        ]))
        #expect(e.totals == Macros(kcal: 460, p: 18, c: 66, f: 14))   // 462 rounds to 460
        #expect(e.summary == "Roti, 2 medium · Dal, 1 cup")
    }

    @Test func caloriesComeFromUnroundedSums() throws {
        let e = try #require(FoodEstimateRules.make(from: [EstimatedItem(name: "x", amount: "", p: 10.3, c: 20.2, f: 5.1)]))
        #expect(e.totals == Macros(kcal: 170, p: 10, c: 20, f: 5))     // 167.9 rounds to 170
        #expect(e.summary == "x")
    }

    @Test func badItemsAreDropped() throws {
        let good = EstimatedItem(name: "ok", amount: "1", p: 5, c: 5, f: 5)
        let e = try #require(FoodEstimateRules.make(from: [
            good,
            EstimatedItem(name: "neg", amount: "", p: -1, c: 5, f: 5),
            EstimatedItem(name: "nan", amount: "", p: 5, c: .nan, f: 5),
            EstimatedItem(name: "inf", amount: "", p: 5, c: 5, f: .infinity),
            EstimatedItem(name: "big", amount: "", p: 5, c: 5, f: 301)
        ]))
        #expect(e.items == [good])
    }

    @Test func noItemsFails() {
        #expect(FoodEstimateRules.make(from: []) == nil)
    }

    @Test func zeroCaloriesFails() {
        #expect(FoodEstimateRules.make(from: [EstimatedItem(name: "water", amount: "1 glass", p: 0, c: 0, f: 0)]) == nil)
    }

    @Test func overSixThousandFails() {
        let huge = EstimatedItem(name: "feast", amount: "", p: 300, c: 300, f: 300)
        #expect(FoodEstimateRules.make(from: [huge, huge]) == nil)   // 10,200 kcal
    }

    @Test func onlyEightItemsCount() throws {
        let items = (1...10).map { EstimatedItem(name: "item \($0)", amount: "", p: 1, c: 1, f: 1) }
        let e = try #require(FoodEstimateRules.make(from: items))
        #expect(e.items.count == 8)
    }

    @Test func textIsTrimmedAndCut() {
        #expect(FoodEstimateRules.cleanText("  dal rice \n") == "dal rice")
        #expect(FoodEstimateRules.cleanText(String(repeating: "a", count: 250)).count == 200)
    }

    @Test func namesAndAmountsAreTrimmed() throws {
        let e = try #require(FoodEstimateRules.make(from: [EstimatedItem(name: " Roti ", amount: " 2 ", p: 6, c: 36, f: 7)]))
        #expect(e.summary == "Roti, 2")
    }

    @Test func namelessItemsAreDropped() throws {
        let e = try #require(FoodEstimateRules.make(from: [
            EstimatedItem(name: "  ", amount: "1 cup", p: 10, c: 10, f: 10),
            EstimatedItem(name: "Roti", amount: "2", p: 6, c: 36, f: 7)
        ]))
        #expect(e.summary == "Roti, 2")
        #expect(e.totals == Macros(kcal: 230, p: 6, c: 36, f: 7))
    }

    @Test func onlyNamelessItemsFail() {
        #expect(FoodEstimateRules.make(from: [EstimatedItem(name: "", amount: "1 cup", p: 10, c: 10, f: 10)]) == nil)
    }

    // MARK: Runner

    private nonisolated static let roti = [EstimatedItem(name: "Roti", amount: "2", p: 6, c: 36, f: 7)]

    @Test func blockedThenSuccessRetriesOnce() async throws {
        let calls = CallLog()
        let e = try await EstimateRunner.run("roti", deadline: .seconds(5)) { text, attempt in
            await calls.add(text, attempt)
            if attempt == 0 { throw ModelCallError.blocked }
            return Self.roti
        }
        #expect(await calls.attempts == [0, 1])
        #expect(e.totals == Macros(kcal: 230, p: 6, c: 36, f: 7))   // 231 rounds to 230
    }

    @Test func blockedTwiceFails() async {
        let calls = CallLog()
        await #expect(throws: FoodEstimateError.couldNotEstimate) {
            try await EstimateRunner.run("roti", deadline: .seconds(5)) { text, attempt in
                await calls.add(text, attempt)
                throw ModelCallError.blocked
            }
        }
        #expect(await calls.attempts == [0, 1])
    }

    @Test func otherErrorDoesNotRetry() async {
        let calls = CallLog()
        await #expect(throws: FoodEstimateError.couldNotEstimate) {
            try await EstimateRunner.run("roti", deadline: .seconds(5)) { text, attempt in
                await calls.add(text, attempt)
                throw ModelCallError.failed
            }
        }
        #expect(await calls.attempts == [0])
    }

    @Test func emptyItemsFail() async {
        await #expect(throws: FoodEstimateError.couldNotEstimate) {
            try await EstimateRunner.run("roti", deadline: .seconds(5)) { _, _ in [] }
        }
    }

    @Test func blankTextFailsWithoutCallingTheModel() async {
        let calls = CallLog()
        await #expect(throws: FoodEstimateError.couldNotEstimate) {
            try await EstimateRunner.run("  \n ", deadline: .seconds(5)) { text, attempt in
                await calls.add(text, attempt)
                return Self.roti
            }
        }
        #expect(await calls.attempts == [])
    }

    @Test func slowCallStopsAtTheDeadline() async {
        let start = ContinuousClock.now
        await #expect(throws: FoodEstimateError.couldNotEstimate) {
            try await EstimateRunner.run("roti", deadline: .milliseconds(300)) { _, _ in
                try await Task.sleep(for: .seconds(5))
                return Self.roti
            }
        }
        #expect(ContinuousClock.now - start < .seconds(2))
    }

    @Test func cancelledRunThrowsCancellation() async {
        let task = Task {
            try await EstimateRunner.run("roti", deadline: .seconds(10)) { _, _ in
                try await Task.sleep(for: .seconds(5))
                return Self.roti
            }
        }
        try? await Task.sleep(for: .milliseconds(100))
        task.cancel()
        let result = await task.result
        switch result {
        case .success: Issue.record("a cancelled run returned a result")
        case .failure(let error): #expect(error is CancellationError, "got \(error)")
        }
    }

    // MARK: Handing the result over

    @MainActor @Test func resultArrivingAfterCancelIsDropped() async throws {
        let gate = Gate()
        let applied = AppliedCount()
        let task = Task { @MainActor in
            await EstimateFlow.run("roti", with: GatedEstimator(gate: gate)) { _ in applied.count += 1 }
        }
        while !(await gate.isWaiting) { try await Task.sleep(for: .milliseconds(10)) }
        task.cancel()          // the user left while the model was finishing
        await gate.open()      // the answer arrives anyway
        #expect(await task.value == .dropped)
        #expect(applied.count == 0)
    }

    @MainActor @Test func flowHandsOverTheTotals() async {
        let gate = Gate()
        await gate.open()
        let applied = AppliedCount()
        let outcome = await EstimateFlow.run("roti", with: GatedEstimator(gate: gate)) { _ in applied.count += 1 }
        guard case .done(let e) = outcome else { Issue.record("got \(outcome)"); return }
        #expect(e.summary == "Roti, 2")
        #expect(applied.count == 1)
    }

    @MainActor @Test func flowRejectsTotalsOutsideTheLimits() async {
        let bad = [Macros(kcal: .nan, p: 1, c: 1, f: 1),
                   Macros(kcal: 1e20, p: 1, c: 1, f: 1),     // would crash Int(kcal) in the extras form
                   Macros(kcal: 6_005, p: 1, c: 1, f: 1),
                   Macros(kcal: 100, p: -5, c: 1, f: 1),
                   Macros(kcal: 100, p: 1, c: .infinity, f: 1)]
        for totals in bad {
            let applied = AppliedCount()
            let estimator = FixedEstimator(result: FoodEstimate(items: [], totals: totals, summary: "x"))
            let outcome = await EstimateFlow.run("roti", with: estimator) { _ in applied.count += 1 }
            #expect(outcome == .failed, "\(totals)")
            #expect(applied.count == 0, "\(totals)")
        }
    }

    // MARK: The Estimate button's state

    @MainActor @Test func secondStartWhileRunningIsIgnored() async throws {
        let gate = Gate()
        let run = EstimateRun()
        run.start("roti", with: GatedEstimator(gate: gate)) { _ in }
        run.start("roti", with: GatedEstimator(gate: gate)) { _ in }   // a double tap before the button greys out
        try await waitUntil { await gate.isWaiting }
        try await Task.sleep(for: .milliseconds(100))                    // room for a second call to arrive
        #expect(await gate.calls == 1)
        await gate.open()
    }

    @MainActor @Test func clearingTheTextStopsARunningEstimate() async throws {
        let gate = Gate()
        let run = EstimateRun()
        let applied = AppliedCount()
        run.start("roti", with: GatedEstimator(gate: gate)) { _ in applied.count += 1 }
        try await waitUntil { await gate.isWaiting }
        run.textChanged(to: "")          // "Add extra" clears the form
        await gate.open()                // the old answer arrives anyway
        try await Task.sleep(for: .milliseconds(100))
        #expect(applied.count == 0)
        #expect(run.phase == .idle)
    }

    @MainActor @Test func stoppedEstimateDoesNotUndoTheNextOne() async throws {
        let first = Gate()
        let second = Gate()
        let run = EstimateRun()
        run.start("roti", with: GatedEstimator(gate: first)) { _ in }
        try await waitUntil { await first.isWaiting }
        run.textChanged(to: "")
        run.start("dal", with: GatedEstimator(gate: second)) { _ in }
        await first.open()               // the stopped run finishes late
        try await Task.sleep(for: .milliseconds(100))
        #expect(run.phase == .running)
        await second.open()
    }

    @MainActor @Test func leavingForgetsTheItemList() async throws {
        let gate = Gate()
        await gate.open()
        let run = EstimateRun()
        run.start("roti", with: GatedEstimator(gate: gate)) { _ in }
        try await waitUntil { run.phase != .running }
        #expect(run.phase == .done("Roti, 2"))
        run.leave()                      // another tab, or the extra form folded away
        #expect(run.phase == .idle)
    }

    @MainActor @Test func leavingWhileRunningDropsTheEstimate() async throws {
        let gate = Gate()
        let run = EstimateRun()
        let applied = AppliedCount()
        run.start("roti", with: GatedEstimator(gate: gate)) { _ in applied.count += 1 }
        try await waitUntil { await gate.isWaiting }
        run.leave()
        await gate.open()
        try await Task.sleep(for: .milliseconds(100))
        #expect(applied.count == 0)
        #expect(run.phase == .idle)      // the button works again on return
    }

    // MARK: Instructions

    @Test func instructionsIncludeTheTable() {
        #expect(foodEstimateInstructions().contains(renderFoodReference()))
    }

    @Test func instructionsFitTheBudget() {
        #expect(foodEstimateInstructions().count < 8000)
    }

    @Test func modelSeesTheCleanedText() async throws {
        let calls = CallLog()
        _ = try await EstimateRunner.run("  dal  ", deadline: .seconds(5)) { text, attempt in
            await calls.add(text, attempt)
            return Self.roti
        }
        #expect(await calls.texts == ["dal"])
    }
}

private actor CallLog {
    var attempts: [Int] = []
    var texts: [String] = []
    func add(_ text: String, _ attempt: Int) {
        attempts.append(attempt)
        texts.append(text)
    }
}

/// Holds the fake model's answers until the test opens it. Ignores cancellation,
/// like a run that is already past its last check.
private actor Gate {
    private var opened = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var calls = 0
    var isWaiting: Bool { !waiters.isEmpty }

    func wait() async {
        calls += 1
        if opened { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        opened = true
        for waiter in waiters { waiter.resume() }
        waiters = []
    }
}

/// Checks the condition every 10 ms; records a failure after 2 seconds.
@MainActor private func waitUntil(_ condition: () async -> Bool) async throws {
    for _ in 0..<200 {
        if await condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("timed out waiting")
}

private struct GatedEstimator: FoodEstimator {
    let gate: Gate
    func estimate(_ text: String) async throws -> FoodEstimate {
        await gate.wait()
        return FoodEstimateRules.make(from: [EstimatedItem(name: "Roti", amount: "2", p: 6, c: 36, f: 7)])!
    }
}

/// An estimator that answers with whatever it was given, checked or not.
private struct FixedEstimator: FoodEstimator {
    let result: FoodEstimate
    func estimate(_ text: String) async throws -> FoodEstimate { result }
}

@MainActor private final class AppliedCount {
    var count = 0
}
