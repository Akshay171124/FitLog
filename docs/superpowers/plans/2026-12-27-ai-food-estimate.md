# AI Food Estimate Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An "Estimate" button in "Something else" and "Add your own extra" that uses Apple’s on-device model, grounded by a built-in food table, to fill in calories, protein, carbs and fat from a plain description.

**Architecture:** `FoodReference.swift` holds about 50 common foods and renders them as instruction text. `FoodEstimate.swift` holds the pure rules (clean, sum, compute calories, summary), a runner that retries once on a safety block under a 20 s deadline, and the on-device estimator behind availability guards. `FoodEstimateView.swift` holds one shared control that both food screens use; it hands `Macros` back to its parent, which writes them the way typing would.

**Tech Stack:** SwiftUI (iOS 17+), Foundation Models (iOS 26+, guarded), Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-27-ai-food-estimate-design.md`

## Global Constraints

- Deployment target stays iOS 17.0. Every use of Foundation Models sits inside `#if canImport(FoundationModels)` and `@available(iOS 26.0, *)` / `if #available(iOS 26.0, *)`. No third-party packages.
- Builds with no warnings in Swift 5, `SWIFT_VERSION=6`, and `SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor` (in zsh, expand a variable holding both as `${=m}`).
- No JSON or persisted-format change. Only the existing `CustomMeal` and `Extra` fields are written, through `store.update` (via `CustomMealFields.edit`) or "Add extra".
- Stored values are the rounded ones shown: kcal to the nearest 5, grams to whole numbers.
- Text: trimmed, cut to 200 characters. Items: at most 8. Item dropped if any of p, c, f is negative, NaN, infinite or above 300 g. Estimate fails if no items remain or kcal < 1 or kcal > 6,000. kcal = 4p + 4c + 9f from the unrounded sums, rounded to the nearest 5.
- Copy, exact: button "Estimate" (accessibility label "Estimate calories with AI"); note "AI estimate. Check it and change anything that looks off."; failure "Couldn’t estimate this one. Try rewording it, or type the numbers in."; summary items "Name, amount" joined with " · ".
- Colours from `Theme` and `TabTheme.food` only. Sentence case, ’ apostrophes, no em dashes. Views with parameters and `@State private var` get an explicit `init`. No non-Sendable `static let`.
- Work on branch `ai-food-estimate`. Merge to `main` and push only after the user says so.

## Review Focus

1. The day changes, or the user leaves the tab, while an estimate runs: the result is dropped and never written to any day. (Task 3 test `cancelledRunThrowsCancellation`; Task 5 cancels the task on disappear.)
2. The user edits the text after an estimate: the item list and note disappear, the numbers stay. (Task 5 UI test `editingTextClearsTheSummary`.)
3. Text that is only spaces or new lines: Estimate stays disabled and the model is never called. (Task 3 test `blankTextFailsWithoutCallingTheModel`; Task 5 UI test `blankTextKeepsEstimateDisabled`.)
4. A double tap on Estimate: only one request runs; the button is disabled while running. (Task 5 UI test `estimateDisablesWhileRunning`.)
5. Largest accessibility text size: the item list wraps and the button isn’t clipped. (Task 5 simulator screenshot at accessibility XXXL in light and dark.)

---

### Task 1: Food reference table

**Files:**
- Create: `FitLog/FoodReference.swift`
- Test: `FitLogTests/FoodReferenceTests.swift`
- Also commit the spec and this plan in this task’s commit.

**Interfaces:**
- Produces:
  - `nonisolated struct FoodRef: Equatable, Sendable { let name: String; let aliases: [String]; let serving: String; let kcal: Double; let p: Double; let c: Double; let f: Double }`
  - `let foodReference: [FoodRef]`
  - `nonisolated func renderFoodReference(_ refs: [FoodRef] = foodReference) -> String`, one line per food: `roti (also chapati, phulka), 1 medium 40 g: 120 kcal, 3 g protein, 18 g carbs, 3.5 g fat` (no "also" part when aliases are empty).

- [ ] **Step 1: Branch, then write the failing tests** in `FitLogTests/FoodReferenceTests.swift`:

```swift
@Test func tableHasAboutFiftyFoods() { #expect((45...60).contains(foodReference.count)) }
@Test func namesAndAliasesAreUnique()   // all names + aliases, lowercased: no duplicates
@Test func servingsAreFilledIn()        // every serving non-empty after trimming
@Test func valuesAreInRange()           // kcal in 1...2000; p, c, f in 0...300
@Test func kcalMatchesMacros() {
    for r in foodReference {
        let m = 4 * r.p + 4 * r.c + 9 * r.f
        #expect(abs(r.kcal - m) <= max(0.15 * r.kcal, 15), "\(r.name)")
    }
}
@Test func renderedTableFitsTheBudget() { #expect(renderFoodReference().count < 6000) }
@Test func everyFoodIsRendered()        // each name appears in renderFoodReference()
@Test func renderedLineFormat() {
    let r = FoodRef(name: "roti", aliases: ["chapati", "phulka"], serving: "1 medium 40 g", kcal: 120, p: 3, c: 18, f: 3.5)
    #expect(renderFoodReference([r]) == "roti (also chapati, phulka), 1 medium 40 g: 120 kcal, 3 g protein, 18 g carbs, 3.5 g fat")
}
@Test func coversThePlanFoods() {
    let names = Set(foodReference.flatMap { [$0.name] + $0.aliases }.map { $0.lowercased() })
    for n in ["roti", "dal", "rice", "moong dal chilla", "sprouts", "hung curd", "oats", "soya chunks",
              "rajma", "khichdi", "kadhi", "tofu", "palak paneer", "raita", "chai", "banana",
              "roasted chana", "whey"] {
        #expect(names.contains(n), "\(n)")
    }
}
```

Run: `git checkout -b ai-food-estimate && xcodegen generate && xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/FoodReferenceTests`
Expected: build fails, `FoodRef` / `foodReference` not found.

- [ ] **Step 2: Write `FoodReference.swift`** with the types, renderer (its own formatting, not `fmt`/`fmt1`, which may be MainActor-isolated: whole numbers without decimals, others with one decimal) and about 50 entries covering the spec’s four groups (plan foods, Indian meals, snacks, street food and sweets, eggs, chicken, dairy and fruit, fast food and drinks). Values from IFCT 2017, USDA FoodData Central or chain nutrition pages; top comment says they are approximate per-serving figures. Must NOT contain these names or aliases, which the accuracy check uses as unseen foods: pav bhaji, aloo paratha, chole bhature, vada pav, maggi, dhokla, mango lassi.

- [ ] **Step 3: Run the tests**

Run: same as Step 1.
Expected: all 9 pass. Fix table values (not the tolerance) when `kcalMatchesMacros` fails.

- [ ] **Step 4: Commit**

```bash
git add FitLog/FoodReference.swift FitLogTests/FoodReferenceTests.swift project.yml docs/superpowers/specs/2026-12-27-ai-food-estimate-design.md docs/superpowers/plans/2026-12-27-ai-food-estimate.md
git commit -m "Add food reference table for AI estimates"
```

---

### Task 2: Estimate rules

**Files:**
- Create: `FitLog/FoodEstimate.swift`
- Modify: `FitLog/Plan.swift:14` (make `Macros` `nonisolated struct Macros: Equatable, Sendable`)
- Test: `FitLogTests/FoodEstimateTests.swift`

**Interfaces:**
- Produces:
  - `nonisolated struct EstimatedItem: Equatable, Sendable { var name: String; var amount: String; var p: Double; var c: Double; var f: Double }`
  - `nonisolated struct FoodEstimate: Equatable, Sendable { let items: [EstimatedItem]; let totals: Macros; let summary: String }`
  - `nonisolated enum FoodEstimateRules` with `static let maxTextLength = 200`, `static let maxItems = 8`, `static func cleanText(_ s: String) -> String`, `static func make(from items: [EstimatedItem]) -> FoodEstimate?`

- [ ] **Step 1: Write the failing tests**

```swift
@Test func sumsItemsAndComputesCalories() {
    let e = FoodEstimateRules.make(from: [
        EstimatedItem(name: "Roti", amount: "2 medium", p: 6, c: 36, f: 7),
        EstimatedItem(name: "Dal", amount: "1 cup", p: 12, c: 30, f: 7)])!
    #expect(e.totals == Macros(kcal: 460, p: 18, c: 66, f: 14))   // 462 → 460
    #expect(e.summary == "Roti, 2 medium · Dal, 1 cup")
}
@Test func caloriesComeFromUnroundedSums() {
    let e = FoodEstimateRules.make(from: [EstimatedItem(name: "x", amount: "", p: 10.3, c: 20.2, f: 5.1)])!
    #expect(e.totals == Macros(kcal: 170, p: 10, c: 20, f: 5))     // 167.9 → 170
    #expect(e.summary == "x")                                       // empty amount: name only
}
@Test func badItemsAreDropped() {
    let good = EstimatedItem(name: "ok", amount: "1", p: 5, c: 5, f: 5)
    let e = FoodEstimateRules.make(from: [good,
        EstimatedItem(name: "neg", amount: "", p: -1, c: 5, f: 5),
        EstimatedItem(name: "nan", amount: "", p: 5, c: .nan, f: 5),
        EstimatedItem(name: "inf", amount: "", p: 5, c: 5, f: .infinity),
        EstimatedItem(name: "big", amount: "", p: 5, c: 5, f: 301)])!
    #expect(e.items == [good])
}
@Test func noItemsFails()            { #expect(FoodEstimateRules.make(from: []) == nil) }
@Test func zeroCaloriesFails()       // one item with p, c, f all 0 → nil
@Test func overSixThousandFails()    // two items each p 300, c 300, f 300 → 10,200 kcal → nil
@Test func onlyEightItemsCount()     // ten items of p 1, c 1, f 1 → e.items.count == 8
@Test func textIsTrimmedAndCut() {
    #expect(FoodEstimateRules.cleanText("  dal rice \n") == "dal rice")
    #expect(FoodEstimateRules.cleanText(String(repeating: "a", count: 250)).count == 200)
}
@Test func namesAndAmountsAreTrimmed()   // " Roti " / " 2 " → summary "Roti, 2"
```

Run: `xcodegen generate && xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/FoodEstimateTests`
Expected: build fails, types not found.

- [ ] **Step 2: Implement** the types and rules in `FoodEstimate.swift` (Foundation only) and make `Macros` `nonisolated` and `Sendable`.

- [ ] **Step 3: Run the tests**, then the MainActor build:

Run: Step 1 command, then `xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor build 2>&1 | grep -E "\*\* BUILD|\.swift:[0-9]+:[0-9]+: (warning|error)"`
Expected: 9 pass; `** BUILD SUCCEEDED **` with no warnings.

- [ ] **Step 4: Commit** `git commit -m "Add food estimate rules"` (the three files).

---

### Task 3: Estimate runner (retry and deadline)

**Files:**
- Modify: `FitLog/FoodEstimate.swift`
- Test: `FitLogTests/FoodEstimateTests.swift`

**Interfaces:**
- Consumes: `FoodEstimateRules.cleanText`, `FoodEstimateRules.make(from:)`
- Produces:
  - `nonisolated enum ModelCallError: Error, Equatable, Sendable { case blocked, failed }`
  - `nonisolated enum FoodEstimateError: Error, Equatable, Sendable { case couldNotEstimate }`
  - `protocol FoodEstimator: Sendable { func estimate(_ text: String) async throws -> FoodEstimate }`
  - `nonisolated enum EstimateRunner` with `typealias Call = @Sendable (_ text: String, _ attempt: Int) async throws -> [EstimatedItem]` and `static func run(_ text: String, deadline: Duration, call: @escaping Call) async throws -> FoodEstimate`

Behaviour: clean the text; empty → `couldNotEstimate` without calling. Call with attempt 0; `ModelCallError.blocked` → call again with attempt 1; a second block, any other error, a `nil` from `make`, or passing the deadline → `couldNotEstimate`. If the calling task is cancelled, throw `CancellationError`. Deadline as in `FrameLoader.load`: a task group racing the call against a sleeping child, then `cancelAll()`.

- [ ] **Step 1: Write the failing tests** (record attempts in a small test actor):

```swift
@Test func blockedThenSuccessRetriesOnce() async throws  // attempts == [0, 1]; result totals from the second call
@Test func blockedTwiceFails() async                     // throws .couldNotEstimate; attempts == [0, 1]
@Test func otherErrorDoesNotRetry() async                // .failed → .couldNotEstimate; attempts == [0]
@Test func emptyItemsFail() async                        // call returns [] → .couldNotEstimate
@Test func blankTextFailsWithoutCallingTheModel() async  // "  \n " → .couldNotEstimate; attempts == []
@Test func slowCallStopsAtTheDeadline() async {
    // call sleeps 5 s; deadline .milliseconds(300) → .couldNotEstimate in under 2 s
}
@Test func cancelledRunThrowsCancellation() async {
    // start run in a Task with a call that sleeps 5 s, cancel after 100 ms → CancellationError, not a result
}
@Test func modelSeesTheCleanedText() async throws         // "  dal  " → call receives "dal"
```

Run: Task 2 Step 1 command.
Expected: build fails, `EstimateRunner` not found.

- [ ] **Step 2: Implement** the types and `EstimateRunner.run`.

- [ ] **Step 3: Run the tests**

Run: Task 2 Step 1 command.
Expected: all 17 tests in `FoodEstimateTests` pass.

- [ ] **Step 4: Commit** `git commit -m "Retry once on a safety block and stop at a deadline"`.

---

### Task 4: On-device estimator, instructions and accuracy check

**Files:**
- Modify: `FitLog/FoodEstimate.swift`
- Test: `FitLogTests/FoodEstimateTests.swift`, Create: `FitLogTests/FoodAccuracyCheck.swift`

**Interfaces:**
- Consumes: `renderFoodReference()`, `EstimateRunner.run`, `EstimatedItem`, `FoodEstimator`
- Produces:
  - `nonisolated func foodEstimateInstructions(reference: String = renderFoodReference()) -> String`
  - `@available(iOS 26.0, *) struct OnDeviceFoodEstimator: FoodEstimator` (inside `#if canImport(FoundationModels)`)
  - `func availableFoodEstimator() -> (any FoodEstimator)?`: returns `OnDeviceFoodEstimator()` only on iOS 26+ with `SystemLanguageModel.default.isAvailable`; `nil` otherwise and when Foundation Models can’t be imported.

Estimator details: `@Generable` item (name, amount like "2 rotis", grams, protein, carbs, fat, each with a `@Guide` description) and meal (`items`, `.maximumCount(8)`), mark `nonisolated` if the MainActor build needs it. A new `LanguageModelSession(instructions:)` per attempt. Prompt on attempt 0: `Meal: <text>`; on attempt 1: `Foods and drinks eaten: <text>`. Map `LanguageModelSession.GenerationError.guardrailViolation` to `.blocked` and every other error to `.failed`. Deadline `.seconds(20)`. The builder writes the instructions, starting from the spike wording in the spec (split into foods and drinks, typical Indian home or restaurant serving unless an amount is given, estimate weight then protein, carbohydrate and fat, use the reference servings when they fit and scale by amount), then the table.

- [ ] **Step 1: Write the failing tests** in `FoodEstimateTests`:

```swift
@Test func instructionsIncludeTheTable() { #expect(foodEstimateInstructions().contains(renderFoodReference())) }
@Test func instructionsFitTheBudget()   { #expect(foodEstimateInstructions().count < 8000) }
```

Run: Task 2 Step 1 command. Expected: build fails, `foodEstimateInstructions` not found.

- [ ] **Step 2: Implement** the instructions, the estimator and `availableFoodEstimator()`.

- [ ] **Step 3: Run the tests and all three builds**

Run: Task 2 Step 1 command, then
```bash
for m in "" "SWIFT_VERSION=6" "SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor"; do
  xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' ${=m} build 2>&1 | grep -E "\*\* BUILD|\.swift:[0-9]+:[0-9]+: (warning|error)"; done
```
Expected: 19 pass; three `** BUILD SUCCEEDED **`, no warnings.

- [ ] **Step 4: Write `FoodAccuracyCheck.swift`**, one Swift Testing test `accuracyReport`, enabled only when `ProcessInfo.processInfo.environment["FITLOG_ACCURACY"] != nil`. It runs `availableFoodEstimator()` on the cases below, prints one line per case (text, estimate kcal, reference, percent off, summary) and a closing line with the count within ±25% and the lowest ratio. It asserts only that the estimator is available and that the seven unseen names are absent from `foodReference` names and aliases; accuracy is a report.

| Text | Reference kcal |
|---|---|
| 2 rotis with dal and a bowl of rice | 680 |
| masala dosa with sambar | 530 |
| 1 samosa | 260 |
| chicken biryani, restaurant plate | 750 |
| a banana and a glass of milk | 255 |
| 2 thepla with curd | 360 |
| paneer butter masala with 2 naan | 1050 |
| Big Mac, medium fries and a medium coke | 1100 |
| pav bhaji | 600 |
| aloo paratha with butter | 400 |
| chole bhature | 850 |
| vada pav | 300 |
| a bowl of maggi noodles | 350 |
| dhokla, 4 pieces | 160 |
| mango lassi, one glass | 300 |

- [ ] **Step 5: Run the accuracy check**

Run: `TEST_RUNNER_FITLOG_ACCURACY=1 xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/FoodAccuracyCheck 2>&1 | tee <workspace>/accuracy-1.txt | grep -E "kcal|within|passed|failed"`
Expected: the test passes (model available in the simulator on this Mac) and prints 15 lines. Target: at least 10 within ±25% and no ratio below 0.6. If missed: one tuning round (instructions, table entries, or both; never the seven unseen foods), rerun to `accuracy-2.txt`, and record both summaries in the ledger. If the simulator reports the model unavailable, ledger a ruling and run the same cases from a macOS script in the scratchpad that compiles `FoodReference.swift`, `FoodEstimate.swift` and a copy of `Macros`.

- [ ] **Step 6: Commit** `git commit -m "Estimate food with Apple's on-device model"` (FoodEstimate.swift, both test files, any table changes).

---

### Task 5: Estimate control on both food screens

**Files:**
- Create: `FitLog/FoodEstimateView.swift`
- Modify: `FitLog/TodayView.swift` (`CustomMealFields` at about line 235, `ExtrasSection` at about line 274)
- UI test (scratch, not committed): `/private/tmp/claude-501/s/447598375171/scratchpad/uitest/UITests/EstimateTests.swift`, run through that project (`run-ill.sh`-style script; regenerate the scratch project so it picks up the new app files).

**Interfaces:**
- Consumes: `FoodEstimator`, `availableFoodEstimator()`, `FoodEstimateError`, `FoodEstimate.totals` / `.summary`, `FoodEstimateRules.cleanText`
- Produces: `struct EstimateControl: View` with `init(text: String, estimator: any FoodEstimator, onEstimate: @escaping (Macros) -> Void)`

Behaviour:
- Button "Estimate" with a sparkles symbol, food tab accent, disabled while `cleanText(text)` is empty or an estimate runs; while running a `ProgressView` (label "Estimating") replaces the symbol.
- Success: call `onEstimate(totals)`, then show the summary line (secondary text) and the note (caption, secondary text). Failure (`FoodEstimateError`): show the failure line (caption, `Theme.over`), numbers untouched. `CancellationError`: show nothing.
- `onChange(of: text)` clears the summary, note and failure line. The running `Task` is cancelled in `onDisappear`.
- Parents show the control only when `@State private var estimator: (any FoodEstimator)?`, set in `.onAppear` from `availableFoodEstimator()`, is non-nil. Both parents get explicit `init`s.
- `CustomMealFields`: control under "What you ate", text from `store.day(key).meal(slotID).custom?.name ?? ""`. `onEstimate` writes kcal, p, c, f through `edit` and increments `@State private var fieldsID`, which is the `.id` of the number-field `HStack`; those fields take their `initial` from the store’s current custom meal so they come back showing the new numbers.
- `ExtrasSection`: control under "What you had", text from `name`; `onEstimate` sets `kcal`, `protein`, `carbs`, `fat` to whole-number strings. Adding still needs "Add extra".

- [ ] **Step 1: Write the failing UI tests** in the scratch project (a launch argument is not needed; the simulator has the model):
  - `mealEstimateFillsTheFields`: pick "Something else" for lunch, type "masala dosa with sambar", tap Estimate; within 30 s the calories field is non-empty and non-zero and the note "AI estimate. Check it and change anything that looks off." exists.
  - `extraEstimateFillsTheFields`: open "Add your own extra", type "1 samosa", tap Estimate; kcal field non-empty within 30 s; extras list unchanged until "Add extra" is tapped.
  - `editingTextClearsTheSummary`: after a meal estimate, type one more character; the note disappears, calories keep their value.
  - `blankTextKeepsEstimateDisabled`: with the text empty or "   ", the Estimate button is not enabled.
  - `estimateDisablesWhileRunning`: right after tapping, the button is not enabled.

Run: the scratch runner on `EstimateTests`.
Expected: all fail, Estimate button not found.

- [ ] **Step 2: Implement** `EstimateControl` and wire both parents.

- [ ] **Step 3: Run the UI tests, then the unit tests**

Run: the scratch runner on `EstimateTests`; then `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: 5 UI tests pass; full unit suite passes.

- [ ] **Step 4: Simulator screenshots** in light and dark (`xcrun simctl ui <udid> appearance light|dark`), at default and accessibility XXXL text (`xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`): a meal estimate with its summary, an extra estimate, and the failure line (temporarily force failure in a scratch run by typing a long string of symbols; if the model still answers, skip and ledger it). Check the summary wraps and nothing clips. Reset content size afterwards. To see the unavailable state, temporarily make `availableFoodEstimator()` return `nil` in a scratch run, confirm both screens look exactly as before, revert and confirm with `git diff`.

- [ ] **Step 5: Commit** `git commit -m "Add Estimate to custom meals and extras"` (FoodEstimateView.swift, TodayView.swift, project.yml if changed).

---

### Task 6: Docs and full verification

**Files:**
- Modify: `CLAUDE.md`, `docs/PROJECT.md`, `README.md`

- [ ] **Step 1: Update docs**
  - `CLAUDE.md`: status entry for December 27 (AI estimate); files table rows for `FoodReference.swift` (food table and its renderer), `FoodEstimate.swift` (rules, runner with one retry and a 20 s deadline, on-device estimator, `availableFoodEstimator`), `FoodEstimateView.swift` (`EstimateControl`); rules: "Every food in `foodReference` needs kcal within 15% or 15 kcal of 4p + 4c + 9f; the tests fail otherwise." and "The AI estimate only fills fields the user can see and edit; it never saves on its own. Foundation Models code stays behind `#if canImport(FoundationModels)` and iOS 26 availability checks."; constraints line noting the estimate needs iOS 26+ with Apple Intelligence and is hidden otherwise; manual checklist item for Estimate in both places, editing after, and failure; how to run the accuracy check (`TEST_RUNNER_FITLOG_ACCURACY=1`).
  - `docs/PROJECT.md`: feature description in the food section, the unit-test list, limitations (estimates are approximate, needs Apple Intelligence, unseen foods rougher), Private Cloud Compute noted as a possible future upgrade.
  - `README.md`: Swift file count 12 → 15.

- [ ] **Step 2: Full verification**

```bash
xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor
for m in "" "SWIFT_VERSION=6" "SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor"; do
  xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' ${=m} clean build 2>&1 | grep -E "\*\* BUILD|\.swift:[0-9]+:[0-9]+: warning"; done
git diff main --stat; git status --short
```
Expected: both test runs pass (accuracy check skipped); three `** BUILD SUCCEEDED **`, no warnings; no personal data, backups or scratch files in the diff.

- [ ] **Step 3: Commit** `git commit -m "Document AI food estimate"`.
