# Plan Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new account answers setup questions after sign-in and gets its own targets, goal and timeline from established formulas. The owner's existing plan carries over as a "legacy plan". The build stops carrying plan numbers.

**Architecture:**
- Tasks 1 and 2 add pure, tested values: the setup answers, the personal plan and its phases, and `PlanRules` (the formulas).
- Task 3 makes the app-wide active plan a `PersonalPlan` and removes `PlanSetting` and the eight build keys. Behaviour stays the same.
- Task 4 makes the progress numbers per person.
- Task 5 stores the setup answers in the account and downloads plan changes when the app returns to the foreground.
- Tasks 6 to 8 add the screens and wire them into `Session`, Account and Progress. Task 9 updates the docs.
- Training stays today's four sessions for everyone, and meals stay today's presets. Those are plans 2 and 3.

**Tech Stack:** SwiftUI (iOS 17), Swift Testing, Foundation, `os` (`OSAllocatedUnfairLock`), the Firestore REST client from part 1. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-28-setup-and-plan-builder-design.md` (sections Flow, Setup questions, Numbers, Phases, The personal plan value, Storage and sync, Removing the build prefill, Build order item 1).

## Global Constraints

- **Branch.** Work on `plan-builder` (it holds the spec commit). Never push, merge or open a PR without the owner's yes.
- **Platform and builds.** iOS 17.0+, SwiftUI. No warnings in Swift 5, `SWIFT_VERSION=6`, and `SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`. Ignore Xcode's `appintentsmetadataprocessor` line.
- **No new packages in this plan.** Firebase AI Logic arrives in plan 3.
- **Never read, print, edit or commit `Config/Personal.xcconfig`.** Never change the bundle ID or team.
- **Public repo.** Tests use only the made-up people in `FitLogTests/TestPeople.swift`. No real weights, targets, ages or heights anywhere. Firebase values never appear in code, tests or docs.
- **Day JSON unchanged.** This plan adds no day fields. Persisted identifiers (`A`, `B`, `C`, `other`, `skip`, slot ids, exercise ids, session keys) stay as they are.
- **Day data changes** only through `store.update`, `setWeight`, `setReps`, `applyRemote`, `adopt`.
- **Isolation.**
  - New value types, `PlanRules` and decoding helpers are `nonisolated` and `Sendable`.
  - They may call only DayKit's nonisolated date helpers: `calendar`, `keyFor`, `dateFor`, `add`, `diff`, `isValidKey`.
  - Any function that takes a `PersonalPlan` computes plan weeks with `plan.week(_:)`, never `DayKit.week` (which reads the active plan).
  - A custom `init(from:)` goes in an extension, so the memberwise init survives.
- **Tests never call `ActivePlan.shared.set`.** Pure functions take the plan as a parameter. Session tests use their own `PlanBox`.
- **Colours** from `Theme` and `TabTheme` only. **Views** that take parameters and have `@State private var` get an explicit `init`. No non-Sendable `static let`.
- **Writing style.** No em dashes; `’` in UI strings; sentence case; plain wording. UI copy in this plan is exact: use it verbatim.
- **XcodeGen.** `project.yml` includes all of `FitLog/` and `FitLogTests/`, subfolders too. Run `xcodegen generate` after adding files.
- **Commands:**
  - Generate: `xcodegen generate`
  - One suite: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/<Suite> 2>&1 | tail -30`
  - Full suite: the same without `-only-testing`. Run xcodebuild commands one at a time, never in parallel.
  - Three-mode build (zsh):
    ```zsh
    for m in "" "SWIFT_VERSION=6" "SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor"; do
      xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' ${=m} build 2>&1 \
        | grep -E "warning:|error:|BUILD (SUCCEEDED|FAILED)" | grep -v appintents
    done
    ```
    Expected: `BUILD SUCCEEDED` three times, and no `warning:` or `error:` lines.
  - Tests under Swift 6: `xcodebuild build-for-testing -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 2>&1 | grep -E "warning:|error:|SUCCEEDED|FAILED"`. Expected: `TEST BUILD SUCCEEDED`, no warnings.
- **Commit trailer:** every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **The simulator is signed in to the owner's real account.** Never press Start, Save or Start new plan there: it would change the owner's plan on the iPhone too. Walk through screens and Cancel.

## Review Focus

1. **A damaged or newer `setupJson`.** Unknown enum values, missing fields, wrong types and out-of-range numbers must decode to a usable personal plan. They must never crash, and never silently turn the plan into a legacy plan. Pinned by Task 1 `damagedSetupDecodesWithDefaults` and Task 5 `unreadableSetupJsonKeepsThePlanNumbers`.
2. **Extreme but valid answers** (250 kg, 220 cm, age 18, physical work, 5 days) must give numbers inside every `PlanField` range. Otherwise `sanitized()` would quietly swap in the 2,000 kcal placeholders. Pinned by Task 2 `extremeAnswersStayInsideEveryRange`.
3. **The owner's legacy plan after the update** keeps these exactly: its targets, the single week-13 deload with the stored diet-break number, the 0.35 to 0.5 kg trend band and 26 weeks. One thing changes on purpose: the start weight is now the first weigh-in on or after the plan start. Pinned by Task 1 `legacyPhasesMatchToday`, Task 4 `legacyTrendKeepsTheFixedBand`, `legacyDietBreakUsesTheStoredNumber` and `weighInsBeforeTheStartAreIgnored`.
4. **Two devices.** A plan saved on one phone must reach the other when it returns to the foreground. A newer plan on this phone that hasn't uploaded yet must never be replaced by an older one from the account. Pinned by Task 5 `refreshKeepsANewerPendingLocalPlan` and `appBecameActiveAppliesANewerAccountPlan`.
5. **Killed during setup.** The app must resume at the same screen with the same answers. A draft file that won't decode must start setup fresh, not block it. Pinned by Task 7 `setupDraftResumesAfterRelaunch` and `unreadableDraftStartsFresh`.

---

### Task 1: Setup answers, the personal plan and its phases

**Files:**
- Create: `FitLog/SetupAnswers.swift`, `FitLog/PersonalPlan.swift`
- Create: `FitLogTests/TestPeople.swift`, `FitLogTests/PersonalPlanTests.swift`

**Interfaces:**
- Consumes: `PlanNumbers` (`FitLog/PlanNumbers.swift`), `sane(_:_:)` (`FitLog/Models.swift`), `DayKit.diff`.
- Produces (all `nonisolated`, `Sendable`, `Equatable`; the answer types are `Codable`):
  - Enums, `String` raw values, `CaseIterable`:
    - `Sex { male, female }`
    - `DailyLife { sitting, someOnFeet, mostlyOnFeet, physicalWork }` with `var level: Int` (0 to 3)
    - `Experience { new, experienced }`
    - `Equipment { fullGym, basicGym, home, bodyweight }`
    - `SoreSpot { knees, lowerBack, shoulders, wrists }`
    - `Diet { vegetarianNoEggs, vegetarianEggs, vegan, pescatarian, meat }`
    - `Allergy { peanuts, treeNuts, milk, eggs, gluten, soy, fish, shellfish, sesame }`
    - `Appliance { pressureCooker, oven, microwave, blender, airFryer }`
    - `CookingSkill { beginner, comfortable, confident }`
    - `Budget { tight, moderate, noLimit }`
  - `struct AboutYou { var sex: Sex; var age: Int; var heightCm: Double; var weightKg: Double; var dailyLife: DailyLife }`
  - `struct TrainingAnswers { var days: Int; var weekdays: [Int]; var minutes: Int; var equipment: Equipment; var experience: Experience; var soreSpots: [SoreSpot] }`
    - Weekdays run 1 (Monday) to 7 (Sunday).
    - `static func defaultWeekdays(_ days: Int) -> [Int]`: 2 → `[1, 4]`, 3 → `[1, 3, 5]`, 4 → `[1, 2, 4, 5]`, 5 → `[1, 2, 3, 5, 6]`.
  - `struct FoodAnswers { var diet: Diet?; var rules: String; var allergies: [Allergy]; var otherAllergies: String; var dislikes: String; var cuisines: [String]; var otherCuisines: String; var place: String; var kitchen: [Appliance]; var skill: CookingSkill; var cookMinutes: Int?; var budget: Budget; var snack: Bool; var loves: String }`
    - `cookMinutes == nil` means no limit. `func cleaned() -> FoodAnswers` trims every string and caps it at 200 characters.
  - `struct SetupAnswers { var about: AboutYou; var goalWeight: Double; var training: TrainingAnswers; var food: FoodAnswers }`
  - `struct PlanTimeline: Codable { var startWeight: Double; var pace: Double; var weeks: Int }` (pace in kg a week)
  - `struct PlanSetup: Codable { var version: Int; var answers: SetupAnswers; var timeline: PlanTimeline }` (`version` is 1)
  - `enum SetupStep: String, Codable, CaseIterable { about, goal, training, food, review }`
  - `struct SetupDraft: Codable`:
    - fields `var step: SetupStep = .about; var about: AboutYou?; var goalWeight: Double?; var training: TrainingAnswers?; var food: FoodAnswers?; var startKey: String?`;
    - `var answers: SetupAnswers?` is nil unless all four parts are present and `food.diet` is set.
  - `struct SetupStart { var draft: SetupDraft; let startChoices: [String]; let defaultStart: String; let weightHint: Double? }`
  - `enum Phase { learn, build, deload, push }`
  - `struct PhaseRules { let weeks: Int; let learns: Bool; let isLegacy: Bool; static let legacy: PhaseRules; func phase(_ week: Int) -> Phase; func isDeload(_ week: Int) -> Bool }`
  - `struct PersonalPlan`:
    - `var numbers: PlanNumbers; var setup: PlanSetup?` (nil for a legacy plan);
    - `static func legacy(_ numbers: PlanNumbers) -> PersonalPlan` and `static let signedOut = PersonalPlan.legacy(.placeholders)`;
    - `var isLegacy: Bool`, `var weeks: Int`, `var phases: PhaseRules`, `var trendBand: ClosedRange<Double>`;
    - `func week(_ key: String) -> Int` and `func sanitized() -> PersonalPlan`.

Decoding rules for every answer type and `PlanTimeline`:
- Each field decodes leniently and falls back to its default when it's missing or the wrong type. An unknown enum raw value counts as wrong. Enum arrays drop unknown values.
- Numbers go through `sane(_:_:)` with their range, then fall back to the default.
- Strings trim and cap at 200 characters. `cuisines` keeps at most 20 items of at most 40 characters each.
- `TrainingAnswers.weekdays` keeps values 1 to 7, unique and sorted. If the count isn't `days`, it becomes `defaultWeekdays(days)`.
- `minutes` must be 45, 60 or 75. A present `cookMinutes` must be 15, 30 or 45.

| Field | Range or rule | Default |
|---|---|---|
| sex, dailyLife | enum | `.female`, `.sitting` |
| age | 18...80 | 30 |
| heightCm | 130...220 | 170 |
| weightKg, goalWeight, startWeight | 35...250 (goal 30...250) | 70 (goal 69) |
| days | 2...5 | 3 |
| minutes | 45, 60, 75 | 60 |
| equipment, experience | enum | `.basicGym`, `.new` |
| diet | enum | nil |
| skill, budget | enum | `.comfortable`, `.moderate` |
| cookMinutes | 15, 30, 45 or absent | 30 when present but invalid |
| snack | Bool | false |
| pace | 0.05...1.5 | 0.45 |
| weeks | 8...52 | 26 |
| version | Int | 1 |

The rules for `PhaseRules.phase(w)`, `PersonalPlan` and the legacy plan:
- **Learn:** `learns && w <= 2`.
- **Deload:**
  - Legacy: `w == 13`.
  - Otherwise: `w % 13 == 0 && w < weeks`, so the plan's last week and anything past the end never deload.
- **Push:** `w >= 14`. **Build:** anything else.
- `PhaseRules.legacy` is `(weeks: 26, learns: true, isLegacy: true)`.
- **`PersonalPlan` with a setup:**
  - `weeks` is `timeline.weeks`.
  - `phases` is `PhaseRules(weeks: timeline.weeks, learns: answers.training.experience == .new, isLegacy: false)`.
  - `trendBand` is `0.8 * pace ... 1.2 * pace`.
- **Legacy plan:** 26 weeks, `.legacy` phases, band `0.35...0.5`.
- `week(key)` is `floor(DayKit.diff(numbers.startKey, key) / 7) + 1`, the same formula as `DayKit.week`.
- `sanitized()` sanitizes `numbers` and keeps `setup`.

- [ ] **Step 1: Write `FitLogTests/TestPeople.swift`** (made-up people, used by later tasks too)

```swift
import Foundation
@testable import FitLog

/// Made-up people for plan tests. Never real data.
enum People {
    static func about(_ sex: Sex, _ age: Int, _ cm: Double, _ kg: Double, _ life: DailyLife = .sitting) -> AboutYou {
        AboutYou(sex: sex, age: age, heightCm: cm, weightKg: kg, dailyLife: life)
    }
    static func training(days: Int, experience: Experience = .new) -> TrainingAnswers {
        TrainingAnswers(days: days, weekdays: TrainingAnswers.defaultWeekdays(days), minutes: 60,
                        equipment: .basicGym, experience: experience, soreSpots: [])
    }
    static var food: FoodAnswers {
        FoodAnswers(diet: .vegetarianEggs, rules: "", allergies: [.peanuts], otherAllergies: "", dislikes: "okra",
                    cuisines: ["Indian"], otherCuisines: "", place: "Pune, India", kitchen: [.pressureCooker],
                    skill: .comfortable, cookMinutes: 30, budget: .moderate, snack: false, loves: "")
    }
    static func answers(_ a: AboutYou, days: Int, goal: Double, experience: Experience = .new) -> SetupAnswers {
        SetupAnswers(about: a, goalWeight: goal, training: training(days: days, experience: experience), food: food)
    }
    static var a: AboutYou { about(.male, 33, 180, 93) }             // the main example
    static var b: AboutYou { about(.female, 60, 158, 62) }           // target at the 1,200 floor
    static var c: AboutYou { about(.female, 70, 150, 58) }           // too little room above the floor
    static var d: AboutYou { about(.male, 25, 180, 64) }             // BMI under 20
    static var e: AboutYou { about(.male, 25, 180, 72) }             // BMI 23 or less
    static var f: AboutYou { about(.female, 60, 160, 80) }           // protein ceiling
    static var g: AboutYou { about(.female, 45, 160, 75) }           // 75% of maintenance
    static var h: AboutYou { about(.male, 18, 220, 250, .physicalWork) } // extreme but valid
}
```

- [ ] **Step 2: Write the failing tests in `FitLogTests/PersonalPlanTests.swift`**

```swift
struct PersonalPlanTests {
    func setup(weeks: Int, pace: Double = 0.45, experience: Experience = .new) -> PlanSetup {
        PlanSetup(version: 1, answers: People.answers(People.a, days: 4, goal: 80, experience: experience),
                  timeline: PlanTimeline(startWeight: 93, pace: pace, weeks: weeks))
    }

    @Test func phasesForABeginnerWithDeloadsEvery13Weeks() {
        let r = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29)).phases
        let expected: [Int: Phase] = [1: .learn, 2: .learn, 3: .build, 12: .build, 13: .deload,
                                      14: .push, 25: .push, 26: .deload, 27: .push, 29: .push]
        for (w, p) in expected { #expect(r.phase(w) == p, "week \(w)") }
    }

    @Test func experiencedSkipsLearn() {
        let r = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29, experience: .experienced)).phases
        #expect(r.phase(1) == .build)
        #expect(r.phase(2) == .build)
    }

    @Test func noDeloadInThePlansLastWeekOrAfterIt() {
        #expect(PhaseRules(weeks: 26, learns: true, isLegacy: false).phase(26) == .push)
        #expect(PhaseRules(weeks: 13, learns: true, isLegacy: false).phase(13) == .build)
        #expect(PhaseRules(weeks: 10, learns: true, isLegacy: false).phase(13) == .build)
        #expect(PhaseRules(weeks: 10, learns: true, isLegacy: false).phase(14) == .push)
    }

    @Test func legacyPhasesMatchToday() {
        let r = PersonalPlan.legacy(.placeholders).phases
        #expect(r == .legacy)
        let expected: [Int: Phase] = [1: .learn, 2: .learn, 3: .build, 12: .build, 13: .deload, 14: .push, 26: .push, 39: .push]
        for (w, p) in expected { #expect(r.phase(w) == p, "week \(w)") }
    }

    @Test func legacyAndPersonalPlanValues() {
        let legacy = PersonalPlan.legacy(.placeholders)
        #expect(legacy.isLegacy && legacy.weeks == 26 && legacy.trendBand == 0.35...0.5)
        let personal = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29, pace: 0.5))
        #expect(!personal.isLegacy && personal.weeks == 29)
        #expect(abs(personal.trendBand.lowerBound - 0.4) < 1e-9 && abs(personal.trendBand.upperBound - 0.6) < 1e-9)
        #expect(PersonalPlan.signedOut == .legacy(.placeholders))
    }

    @Test func weekCountsFromThePlansOwnStart() {
        var n = PlanNumbers.placeholders
        n.startKey = "2027-01-04"
        let plan = PersonalPlan.legacy(n)
        #expect(plan.week("2027-01-04") == 1)
        #expect(plan.week("2027-01-10") == 1)
        #expect(plan.week("2027-01-11") == 2)
        #expect(plan.week("2027-01-03") == 0)
    }

    @Test func setupRoundTripsThroughJSON() throws {
        let s = setup(weeks: 29)
        #expect(try JSONDecoder().decode(PlanSetup.self, from: JSONEncoder().encode(s)) == s)
    }

    @Test func damagedSetupDecodesWithDefaults() throws {
        let long = String(repeating: "x", count: 250)
        let json = """
        {"answers":{"about":{"sex":"other","age":"old","heightCm":9999,"weightKg":80},
          "goalWeight":75,
          "training":{"days":9,"weekdays":[1,9,"x"],"minutes":50,"soreSpots":["knees","elbows"]},
          "food":{"diet":"carnivore","rules":"\(long)","cookMinutes":20,"allergies":["peanuts","kiwi"]}},
         "timeline":{"startWeight":80,"pace":-1,"weeks":99}}
        """
        let s = try JSONDecoder().decode(PlanSetup.self, from: Data(json.utf8))
        #expect(s.version == 1)
        #expect(s.answers.about == AboutYou(sex: .female, age: 30, heightCm: 170, weightKg: 80, dailyLife: .sitting))
        #expect(s.answers.goalWeight == 75)
        #expect(s.answers.training.days == 3)
        #expect(s.answers.training.weekdays == [1, 3, 5])
        #expect(s.answers.training.minutes == 60)
        #expect(s.answers.training.soreSpots == [.knees])
        #expect(s.answers.food.diet == nil)
        #expect(s.answers.food.rules.count == 200)
        #expect(s.answers.food.cookMinutes == 30)
        #expect(s.answers.food.allergies == [.peanuts])
        #expect(s.timeline == PlanTimeline(startWeight: 80, pace: 0.45, weeks: 26))
    }

    @Test func missingCookMinutesMeansNoLimit() throws {
        let s = try JSONDecoder().decode(FoodAnswers.self, from: Data(#"{"diet":"vegan"}"#.utf8))
        #expect(s.diet == .vegan && s.cookMinutes == nil && s.skill == .comfortable && s.budget == .moderate)
    }

    @Test func cleanedTrimsAndCaps() {
        var f = People.food
        f.place = "  Pune  "
        f.dislikes = String(repeating: "y", count: 300)
        let c = f.cleaned()
        #expect(c.place == "Pune")
        #expect(c.dislikes.count == 200)
    }

    @Test func draftAnswersNeedEveryPartAndADiet() {
        var d = SetupDraft(step: .review, about: People.a, goalWeight: 80, training: People.training(days: 4), food: People.food)
        #expect(d.answers == People.answers(People.a, days: 4, goal: 80))
        d.food?.diet = nil
        #expect(d.answers == nil)
        #expect(SetupDraft().answers == nil)
    }
}
```

- [ ] **Step 3: Run them to make sure they fail**

Run: `xcodegen generate`, then the one-suite command with `PersonalPlanTests`.
Expected: build fails with "cannot find 'Sex' in scope" (or similar missing types).

- [ ] **Step 4: Implement `FitLog/SetupAnswers.swift` and `FitLog/PersonalPlan.swift`** to the Interfaces block, the decoding table and the phase rules above.
- Write one small `nonisolated` lenient-decode helper on `KeyedDecodingContainer` in `SetupAnswers.swift`, and use it in every decoder.
- `SetupDraft` and `SetupStart` use synthesized conformances.

- [ ] **Step 5: Run the tests and make sure they pass**

Run: the `PersonalPlanTests` suite, then the Swift 6 `build-for-testing` command.
Expected: all pass. `TEST BUILD SUCCEEDED` with no warnings.

- [ ] **Step 6: Commit**

```bash
git add FitLog/SetupAnswers.swift FitLog/PersonalPlan.swift FitLogTests/TestPeople.swift FitLogTests/PersonalPlanTests.swift
git commit -m "Add setup answers, the personal plan and its phases"
```

---

### Task 2: PlanRules, the formulas

**Files:**
- Create: `FitLog/PlanRules.swift`, `FitLogTests/PlanRulesTests.swift`
- Modify: `FitLogTests/TestPeople.swift` (add `planA`, `planB`)

**Interfaces:**
- Consumes: Task 1 types, `PlanField.range`, `PlanNumbers`.
- Produces (`nonisolated enum PlanRules`, all static and pure):
  - `restingBurn(_ a: AboutYou, weightKg: Double? = nil) -> Double`
  - `activityFactor(_ life: DailyLife, trainingDays: Int) -> Double`
  - `maintenance(_ a: AboutYou, trainingDays: Int, weightKg: Double? = nil) -> Double`
  - `floor(_ sex: Sex) -> Double`
  - `targetKcal(maintenance: Double, sex: Sex) -> Double`
  - `macros(kcal: Double, goalWeight: Double) -> (protein: Double, carbs: Double, fat: Double)`
  - `pace(maintenance: Double, target: Double) -> Double`
  - `bmi(weightKg: Double, heightCm: Double) -> Double`
  - `suggestedGoal(_ a: AboutYou) -> Double` and `goalRange(_ a: AboutYou) -> ClosedRange<Double>`
  - `weeksNeeded(weightKg: Double, goal: Double, pace: Double) -> Int` (not clamped) and `planWeeks(weightKg: Double, goal: Double, pace: Double) -> Int`
  - `reachableIn52Weeks(weightKg: Double, pace: Double) -> Double`
  - `problem(_ a: AboutYou, pregnant: Bool) -> SetupProblem?`
  - `makePlan(_ answers: SetupAnswers, startKey: String) -> PersonalPlan`
  - `withKcal(_ numbers: PlanNumbers, kcal: Double) -> PlanNumbers`
  - `expectedWeight(_ plan: PersonalPlan, atStartOfWeek week: Int) -> Double?` (nil for a legacy plan)
  - `dietBreakKcal(_ setup: PlanSetup, weightKg: Double) -> Double`
  - `nextMilestone(_ plan: PersonalPlan, asOf key: String) -> Milestone?`
- Also produces:
  - `nonisolated struct Milestone: Equatable, Sendable { let weight: Double; let dateKey: String }`
  - `nonisolated enum SetupProblem: Equatable, Sendable { case under18, pregnant, lowBMI, noRoom, ageRange, heightRange, weightRange }` with `var message: String` and `var isIneligible: Bool` (true for the first four).

The rules (spec, Numbers). `round10(x)` is `(x / 10).rounded() * 10`, and `.rounded()` is schoolbook rounding:
- **Resting burn:** `10 × kg + 6.25 × cm − 5 × age`, plus 5 (male) or minus 161 (female).
- **Activity factor:** `[1.2, 1.375, 1.55, 1.725][min(3, life.level + bump)]`. The bump is 2 for 5 or more training days, 1 for 2 to 4, and 0 otherwise.
- **Target:** `round10(max(maintenance − 500, 0.75 × maintenance, floor(sex)))`, clamped into `PlanField.kcal.range`. The floor is 1,500 (male) or 1,200 (female).
- **Macros:**
  - protein is `round(min(1.8 × goal, 0.35 × kcal ÷ 4))`;
  - fat is `round(0.25 × kcal ÷ 9)`;
  - carbs are `round((kcal − 4 × protein − 9 × fat) ÷ 4)` from the rounded protein and fat;
  - each is clamped into its `PlanField` range.
- **Pace:** `(maintenance − target) × 7 ÷ 7700`.
- **Suggested goal:**
  - If BMI is over 23: `max(floor(23 × m²), ceil(0.85 × kg))`.
  - Otherwise: `max(floor(0.95 × kg), ceil(20 × m²))`.
  - Then `min(that, kg − 1)`.
- **Goal range:** `ceil(18.5 × m²) ... kg − 1`.
- **Weeks:**
  - `weeksNeeded` is `max(1, ceil((kg − goal) ÷ pace))`, or 52 when pace ≤ 0.
  - `planWeeks` clamps it to 8...52.
  - `reachableIn52Weeks` is `ceil(kg − 52 × pace)`.
- **Problems, in order:** age under 18 → `.under18`; age over 80 → `.ageRange`; height outside 130...220 → `.heightRange`; weight outside 35...250 → `.weightRange`; `pregnant` → `.pregnant`; BMI under 20 → `.lowBMI`; `maintenance(a, trainingDays: 2) − floor < 250` → `.noRoom`.
  - Ruling: the room check runs on About you, before the training days are known. It uses 2 days, the smallest allowed. More days only add room, so nobody passes here and fails later.
- **Messages:**
  - `.under18`: "FitLog is for adults 18 and over."
  - `.pregnant`: "FitLog’s plans aren’t made for pregnancy or breastfeeding. A doctor or midwife can help you plan."
  - `.lowBMI`: "FitLog makes fat-loss plans, and losing more at your weight isn’t advised."
  - `.noRoom`: "At your numbers, eating less isn’t advised. A doctor or dietitian can help you plan."
  - `.ageRange`: "Enter an age from 18 to 80."
  - `.heightRange`: "Enter a height from 130 to 220 cm."
  - `.weightRange`: "Enter a weight from 35 to 250 kg."
- **`makePlan`:**
  - numbers:
    - `startKey`, kcal from the target, the macros, and `goalWeight` from the answers;
    - `dietBreakKcal` is `dietBreakKcal(setup, weightKg: expected weight at the start of week 13)`;
    - `reducedKcalWeight` is `(startWeight + goal) ÷ 2` rounded to 0.1, and `reducedKcal` is the target at that weight;
    - every number is clamped into its `PlanField` range.
  - The timeline is `(startWeight: about.weightKg, pace, weeks: planWeeks)`, and `setup.version` is 1.
- **`expectedWeight`:** `max(goalWeight, startWeight − pace × (week − 1))`.
- **`dietBreakKcal`:** `round10(maintenance at weightKg)` with the setup's training days, clamped into `PlanField.dietBreakKcal.range`.
- **`withKcal`:** sets kcal and recomputes the three macros with `macros(kcal:goalWeight: numbers.goalWeight)`.
- **Milestones:**
  - They sit at weeks 4, 8, 12 and so on below `weeks`, plus the final week `weeks`.
  - Each is dated on the Sunday that ends its week: `DayKit.add(startKey, 7 × w − 1)`.
  - Its weight is `max(goal, startWeight − pace × w)`, rounded to 0.1.
  - `nextMilestone` returns the first one whose date is on or after `key`: nil for a legacy plan, and nil after the last one.

- [ ] **Step 1: Add to `People` in `FitLogTests/TestPeople.swift`**

```swift
    static func planA(start: String = "2027-01-04") -> PersonalPlan {
        PlanRules.makePlan(answers(a, days: 4, goal: 80), startKey: start)
    }
    static func planB(start: String = "2027-01-04") -> PersonalPlan {
        PlanRules.makePlan(answers(b, days: 2, goal: 57), startKey: start)
    }
```

- [ ] **Step 2: Write the failing tests in `FitLogTests/PlanRulesTests.swift`**

```swift
struct PlanRulesTests {
    func close(_ x: Double, _ y: Double, _ tol: Double = 1e-4) -> Bool { abs(x - y) < tol }

    @Test func formulasOnTheMainExample() {
        let a = People.a
        #expect(PlanRules.restingBurn(a) == 1895)
        #expect(PlanRules.activityFactor(.sitting, trainingDays: 4) == 1.375)
        let m = PlanRules.maintenance(a, trainingDays: 4)
        #expect(close(m, 2605.625))
        #expect(PlanRules.targetKcal(maintenance: m, sex: .male) == 2110)
        let mac = PlanRules.macros(kcal: 2110, goalWeight: 80)
        #expect(mac.protein == 144 && mac.fat == 59 && mac.carbs == 251)
        #expect(close(PlanRules.pace(maintenance: m, target: 2110), 0.450568))
        #expect(PlanRules.suggestedGoal(a) == 80)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: 80, pace: 0.450568) == 29)
    }

    @Test func activityMapping() {
        #expect(PlanRules.activityFactor(.sitting, trainingDays: 2) == 1.375)
        #expect(PlanRules.activityFactor(.sitting, trainingDays: 5) == 1.55)
        #expect(PlanRules.activityFactor(.someOnFeet, trainingDays: 4) == 1.55)
        #expect(PlanRules.activityFactor(.mostlyOnFeet, trainingDays: 5) == 1.725)
        #expect(PlanRules.activityFactor(.physicalWork, trainingDays: 3) == 1.725)
    }

    @Test func floorCapAndProteinCeiling() {
        let b = PlanRules.maintenance(People.b, trainingDays: 2)
        #expect(PlanRules.targetKcal(maintenance: b, sex: .female) == 1200)          // the floor
        let g = PlanRules.maintenance(People.g, trainingDays: 2)
        #expect(close(g, 1875.5))
        #expect(PlanRules.targetKcal(maintenance: g, sex: .female) == 1410)          // 75% of maintenance
        #expect(PlanRules.macros(kcal: 1380, goalWeight: 68).protein == 121)         // ceiling, not 122
        #expect(PlanRules.floor(.male) == 1500 && PlanRules.floor(.female) == 1200)
    }

    @Test func goalSuggestionAboveAndBelowBMI23() {
        #expect(PlanRules.suggestedGoal(People.a) == 80)   // 15% cap beats BMI 23
        #expect(PlanRules.suggestedGoal(People.e) == 68)   // 5% below
        #expect(PlanRules.goalRange(People.a) == 60...92)
    }

    @Test func planLengthClamps() {
        #expect(PlanRules.weeksNeeded(weightKg: 93, goal: 60, pace: 0.450568) == 74)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: 60, pace: 0.450568) == 52)
        #expect(PlanRules.reachableIn52Weeks(weightKg: 93, pace: 0.450568) == 70)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: 92, pace: 0.450568) == 8)
    }

    @Test func eligibility() {
        #expect(PlanRules.problem(People.a, pregnant: false) == nil)
        #expect(PlanRules.problem(People.about(.male, 17, 180, 93), pregnant: false) == .under18)
        #expect(PlanRules.problem(People.about(.male, 81, 180, 93), pregnant: false) == .ageRange)
        #expect(PlanRules.problem(People.b, pregnant: true) == .pregnant)
        #expect(PlanRules.problem(People.d, pregnant: false) == .lowBMI)
        #expect(PlanRules.problem(People.c, pregnant: false) == .noRoom)
        #expect(PlanRules.problem(People.b, pregnant: false) == nil)
        #expect(SetupProblem.noRoom.isIneligible && !SetupProblem.ageRange.isIneligible)
        #expect(SetupProblem.lowBMI.message == "FitLog makes fat-loss plans, and losing more at your weight isn’t advised.")
    }

    @Test func makePlanFillsNumbersAndTimeline() throws {
        let plan = People.planA()
        let n = plan.numbers
        #expect(n.startKey == "2027-01-04")
        #expect(n.kcal == 2110 && n.protein == 144 && n.carbs == 251 && n.fat == 59 && n.goalWeight == 80)
        #expect(n.reducedKcalWeight == 86.5 && n.reducedKcal == 2020)
        #expect(n.dietBreakKcal == 2530)
        let t = try #require(plan.setup?.timeline)
        #expect(t.startWeight == 93 && t.weeks == 29 && close(t.pace, 0.450568))
        #expect(plan.setup?.version == 1)
    }

    @Test func extremeAnswersStayInsideEveryRange() {
        let plan = PlanRules.makePlan(People.answers(People.h, days: 5, goal: 213), startKey: "2027-01-04")
        #expect(plan.numbers == plan.numbers.sanitized())
        #expect(plan.numbers.kcal == 5000 && plan.numbers.protein == 300)
        for f in PlanField.allCases { #expect(f.range.contains(plan.numbers[f]), "\(f)") }
    }

    @Test func dietBreakFromTheWeightGoingIn() throws {
        let setup = try #require(People.planA().setup)
        #expect(PlanRules.dietBreakKcal(setup, weightKg: 88.0) == 2540)
        #expect(PlanRules.dietBreakKcal(setup, weightKg: 84.0) == 2480)
        #expect(close(try #require(PlanRules.expectedWeight(People.planA(), atStartOfWeek: 13)), 87.5932))
        #expect(PlanRules.expectedWeight(.legacy(.placeholders), atStartOfWeek: 13) == nil)
    }

    @Test func withKcalRecomputesMacros() {
        let n = PlanRules.withKcal(People.planA().numbers, kcal: 2210)
        #expect(n.kcal == 2210 && n.protein == 144 && n.fat == 61 && n.carbs == 271)
    }

    @Test func milestonesEveryFourWeeksThenTheGoal() {
        let plan = People.planA()
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-01-01") == Milestone(weight: 91.2, dateKey: "2027-01-31"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-01-31") == Milestone(weight: 91.2, dateKey: "2027-01-31"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-02-01") == Milestone(weight: 89.4, dateKey: "2027-02-28"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-07-20") == Milestone(weight: 80, dateKey: "2027-07-25"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-07-26") == nil)
        #expect(PlanRules.nextMilestone(.legacy(.placeholders), asOf: "2027-01-01") == nil)
    }
}
```

- [ ] **Step 3: Run them to make sure they fail**

Run: `xcodegen generate`, then the `PlanRulesTests` suite.
Expected: build fails with "cannot find 'PlanRules' in scope".

- [ ] **Step 4: Implement `FitLog/PlanRules.swift`** to the rules above.

- [ ] **Step 5: Run the tests and make sure they pass**

Run: the `PlanRulesTests` and `PersonalPlanTests` suites.
Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add FitLog/PlanRules.swift FitLogTests/PlanRulesTests.swift FitLogTests/TestPeople.swift
git commit -m "Add PlanRules: targets, goal, timeline, eligibility, milestones"
```

---

### Task 3: The active plan becomes a PersonalPlan, and the build prefill goes

Today `ActivePlan.shared` holds `PlanNumbers`, and it starts from build values read by `PlanSetting`. After this task it holds a `PersonalPlan`, which starts as `.signedOut`. The phase helpers take a `Phase`, and the eight build keys are gone. The app behaves as before for every existing account, because each one becomes a legacy plan.

**Files:**
- Modify: `FitLog/PlanNumbers.swift`:
  - delete `buildKey` and `fromBuild`;
  - `PlanBox` holds a `PersonalPlan`;
  - `ActivePlan.shared = PlanBox(.signedOut)`;
  - `PlanField.dietBreakKcal.label` becomes "Diet-break calories".
- Modify: `FitLog/Plan.swift`:
  - delete `PlanSetting`;
  - the `Plan` accessors read `ActivePlan.shared.current.numbers`;
  - add the new `Plan` accessors and change the phase helpers (see Interfaces).
- Modify: `FitLog/TodayView.swift:105`, `FitLog/TrainingAndBody.swift:31,129,159`, `FitLog/Stats.swift:63` and `FitLog/Store.swift:174`: the phase callers.
- Modify: `FitLog/Sync/Firestore.swift`: `RemoteProfile` gains `setup`.
- Modify: `FitLog/Sync/SyncEngine.swift`: `savePlan` takes a `PersonalPlan`.
- Modify: `FitLog/Account/Session.swift`:
  - `currentPlan` returns a `PersonalPlan`;
  - `savePlan(_ plan: PersonalPlan)`;
  - `start` and `finishSignIn` set `profile.personalPlan`;
  - `endAccount` sets `.signedOut`;
  - `newDraft` uses the placeholders with the default start.
- Modify: `FitLog/FitLogApp.swift` (the `.needsPlan` closure saves `.legacy(numbers)`) and `FitLog/Account/AccountView.swift` (the draft uses `currentPlan.numbers`; save keeps `currentPlan.setup`).
- Modify: `Config/Info.plist` (delete the eight `FitLog*` plan keys) and `Config/FitLog.xcconfig` (its comment no longer mentions plan numbers).
- Modify: `Config/Personal.example.xcconfig` (delete the "Your plan" block).
- Modify: `docs/FIREBASE-SETUP.md`: rewrite "Adding a tester". Plan keys no longer exist, so there's nothing to blank. A tester build needs only the signing values and the three Firebase values.
- Test: `FitLogTests/ConfigKeysTests.swift`, `PlanNumbersTests.swift`, `StatsTests.swift`, `SyncTests.swift`, `SessionTests.swift`, `FirestoreTests.swift`

**Interfaces:**
- Consumes: Task 1 `PersonalPlan`, `Phase`, `PhaseRules`, `PlanSetup`.
- Produces:
  - `PlanBox.current: PersonalPlan` and `PlanBox.set(_ plan: PersonalPlan)`, which stores `plan.sanitized()`.
  - `Plan.current: PersonalPlan`, `Plan.weeks: Int` and `Plan.phases: PhaseRules`. All are `nonisolated static var`, read from `ActivePlan.shared.current`.
  - `DayKit.phase(_ week: Int) -> Phase` (uses `Plan.phases`) and `DayKit.setCount(_ base: Int, index: Int, phase: Phase) -> Int`:
    - `.learn` → 2;
    - `.deload` → `max(1, ceil(base / 2))`;
    - `.push` with index 0 → `base + 1`;
    - anything else → `base`.
  - `DayKit.phaseText(_ phase: Phase) -> String` and `Copy.phaseName(_ phase: Phase) -> String`, with today's texts and names for learn, build, deload and push.
  - `RemoteProfile { var plan: PlanNumbers; var setup: PlanSetup? = nil; var updatedAt: Date }` and `var personalPlan: PersonalPlan`:
    - `setup` is declared between `plan` and `updatedAt`, so `RemoteProfile(plan:updatedAt:)` still compiles;
    - an old `profile.json` decodes with `setup == nil`.
  - `SyncEngine.savePlan(_ plan: PersonalPlan, cacheURL: URL) async` writes `RemoteProfile(plan: plan.numbers, setup: plan.setup, updatedAt: now())`.
  - `Session.currentPlan: PersonalPlan` and `Session.savePlan(_ plan: PersonalPlan) async`.

- [ ] **Step 1: Write the failing tests**

In `FitLogTests/ConfigKeysTests.swift`, add:

```swift
    @Test(arguments: ["FitLogKcal", "FitLogProtein", "FitLogCarbs", "FitLogFat", "FitLogGoalWeight",
                      "FitLogDietBreakKcal", "FitLogReducedKcal", "FitLogReducedKcalWeight"])
    func builtAppHasNoPlanKeys(key: String) {
        #expect(Bundle.main.object(forInfoDictionaryKey: key) == nil)
    }
```

In `FitLogTests/PlanNumbersTests.swift`:
- Replace `buildValuesAreTheActivePlanAtLaunch` with the test below.
- In `boxReturnsWhatWasSetAndSanitizes`: start the box at `PlanBox(.signedOut)`, call `box.set(.legacy(p))`, and read `box.current.numbers`.

```swift
    @Test func signedOutPlanIsTheLegacyPlaceholders() {
        #expect(ActivePlan.shared.current == .signedOut)
        #expect(Plan.kcal == PlanNumbers.placeholders.kcal)
        #expect(Plan.weeks == 26 && Plan.phases == .legacy)
    }
```

In `FitLogTests/StatsTests.swift`:
- Delete `planSettingReadsBuildValues` and `planKeysAreInTheAppInfo`.
- Change `phaseNames` to `Copy.phaseName(PhaseRules.legacy.phase(week))`.
- Add:

```swift
    @Test func setCountsByPhase() {
        #expect(DayKit.setCount(3, index: 0, phase: .learn) == 2)
        #expect(DayKit.setCount(3, index: 0, phase: .deload) == 2)
        #expect(DayKit.setCount(4, index: 1, phase: .deload) == 2)
        #expect(DayKit.setCount(1, index: 0, phase: .deload) == 1)
        #expect(DayKit.setCount(3, index: 0, phase: .push) == 4)
        #expect(DayKit.setCount(3, index: 1, phase: .push) == 3)
        #expect(DayKit.setCount(3, index: 0, phase: .build) == 3)
    }
```

In `FitLogTests/FirestoreTests.swift`, add:

```swift
    @Test func partOneProfileJSONDecodesAsALegacyPlan() throws {
        let json = #"{"plan":{"startKey":"2027-01-04","kcal":1800,"protein":120,"carbs":200,"fat":60,"goalWeight":70,"dietBreakKcal":2400,"reducedKcal":1700,"reducedKcalWeight":75},"updatedAt":0}"#
        let p = try JSONDecoder().decode(RemoteProfile.self, from: Data(json.utf8))
        #expect(p.setup == nil)
        #expect(p.personalPlan.isLegacy && p.personalPlan.numbers.kcal == 1800)
    }
```

Mechanical updates so the suites compile:
- `PlanBox(.placeholders)` becomes `PlanBox(.signedOut)`.
- `env.planBox.current == x` becomes `== .legacy(x)`.
- `.fromBuild(startKey: "2026-12-28")` becomes `.signedOut`.
- `newDraft` uses `PlanNumbers.placeholders` with `startKey = "2027-03-08"`.
- `session.savePlan(numbers)` becomes `savePlan(.legacy(numbers))`.
- `engine.savePlan(x, cacheURL:)` becomes `savePlan(.legacy(x), cacheURL:)`.

- [ ] **Step 2: Run them to make sure they fail**

Run: the full suite.
Expected: build errors (`'signedOut'`, `phase:` labels, `RemoteProfile.setup` not found). After the build fixes, `builtAppHasNoPlanKeys` still fails until `Info.plist` changes.

- [ ] **Step 3: Implement the changes in the Files list.**
- Callers compute the phase with `DayKit.phase(week)`.
- `Store.kcalTarget` checks `DayKit.phase(DayKit.week(key)) == .deload` instead of `== 13`. Task 4 moves this into `Stats`.

- [ ] **Step 4: Run the tests and the three-mode build**

Run: the full suite, then the three-mode build.
Expected: all tests pass. `BUILD SUCCEEDED` three times, with no warnings.

- [ ] **Step 5: Check that the plan keys are gone from tracked files**

Run: `git grep -n "FITLOG_KCAL\|FITLOG_PROTEIN\|FITLOG_GOAL_WEIGHT\|FitLogKcal\|PlanSetting\|fromBuild" -- ':!docs/superpowers'`
Expected: no output.

- [ ] **Step 6: Commit**

```bash
git add -A FitLog FitLogTests Config/Info.plist Config/FitLog.xcconfig Config/Personal.example.xcconfig docs/FIREBASE-SETUP.md
git status --short   # Config/Personal.xcconfig must not appear
git commit -m "Hold a PersonalPlan as the active plan and remove the build prefill"
```

---

### Task 4: Per-person progress numbers

**Files:**
- Modify: `FitLog/Stats.swift`:
  - `firstWeighIn` gains `from:`;
  - `trend` and `weightProgress` gain `plan:`;
  - add `kcalTarget`, `adjustment` and the `Adjustment` enum.
- Modify: `FitLog/Store.swift`:
  - forwarders pass `Plan.current` and `Plan.startKey`;
  - `kcalTarget` forwards to `Stats`;
  - add `firstWeighIn()`, `adjustment(asOf:)` and `nextMilestone(asOf:)`.
- Modify: `FitLog/ProgressScreen.swift:38` (StatTiles reads `store.firstWeighIn()?.weight`)
- Create: `FitLogTests/PlanStatsTests.swift`
- Modify: `FitLogTests/StatsTests.swift`:
  - the trend and weight-progress tests pass `plan: .signedOut`;
  - move each date one day later (`2026-12-27` to `2026-12-28`, `2027-01-09` to `2027-01-10`, `2027-01-10` to `2027-01-11`, and the `asOf` keys with them), so the first weigh-in is on or after the start.

**Interfaces:**
- Consumes: Task 1 `PersonalPlan.week`, `.phases`, `.trendBand`; Task 2 `PlanRules.floor`, `expectedWeight`, `dietBreakKcal`, `nextMilestone`.
- Produces (`Stats`):
  - `static func firstWeighIn(_ days: [String: DayLog], from startKey: String) -> (date: String, weight: Double)?` (the earliest weigh-in on or after `startKey`)
  - `static func trend(_ days: [String: DayLog], asOf key: String, plan: PersonalPlan) -> Trend`. Same rules as today, with `plan.trendBand` in place of 0.35 and 0.5, and `firstWeighIn(from: plan.numbers.startKey)`.
  - `static func weightProgress(_ days: [String: DayLog], asOf key: String, plan: PersonalPlan) -> WeightProgress?`. The total is the first weigh-in minus `plan.numbers.goalWeight`.
  - `static func kcalTarget(_ days: [String: DayLog], _ key: String, plan: PersonalPlan) -> (value: Double, note: String?)`
  - `nonisolated enum Adjustment: Equatable, Sendable { case eatLess(kcal: Double), eatMore(kcal: Double), moreSteps }`
  - `static func adjustment(_ days: [String: DayLog], asOf key: String, plan: PersonalPlan) -> Adjustment?`

`kcalTarget` rules (copy unchanged from today):
1. If `plan.phases.isDeload(plan.week(key))`, it's a diet-break week:
   - For a legacy plan, the value is `numbers.dietBreakKcal`.
   - Otherwise, the value is `PlanRules.dietBreakKcal(setup, weightKg: w)`. `w` is the 7-day average on the day before the week starts (`rollingAvg(days, DayKit.add(weekStart, days: -1))`), or `PlanRules.expectedWeight` when that's nil.
   - Note: "Diet-break week: eat at maintenance, about \(fmt(value)) kcal."
2. Else, if the 7-day average at `key` is at or below `reducedKcalWeight`, the value is `reducedKcal`. Note: "Target is now \(fmt(reducedKcal)) kcal because your 7-day average is \(fmt1(reducedKcalWeight)) kg or less."
3. Else, the value is `numbers.kcal` and there's no note.

`adjustment` rules:
- It's nil for a legacy plan, and nil unless the current week `c = plan.week(key)` is 5 or more.
- A week's average is the mean of its weigh-ins over the plan week, Monday to Sunday.
- **Fast:** weeks `c−3 ... c−1` all have averages, none is a deload, and both week-to-week drops exceed 1.0 kg. Gives `.eatMore(kcal: kcal + 100)`.
- **Slow:** weeks `c−4 ... c−1` all have averages, none is a deload, and all three drops are under `pace ÷ 2`. Gives `.eatLess(kcal: kcal − 100)`, or `.moreSteps` when `kcal − 100` is below `PlanRules.floor(sex)`.
- Fast is checked first.

- [ ] **Step 1: Write the failing tests in `FitLogTests/PlanStatsTests.swift`**

```swift
struct PlanStatsTests {
    func weighIns(_ pairs: [(String, Double)]) -> [String: DayLog] {
        Dictionary(uniqueKeysWithValues: pairs.map { key, w in
            var d = DayLog(date: key)
            d.weight = w
            return (key, d)
        })
    }

    @Test func trendUsesThePersonsPace() {   // band 0.7209 to 1.0814 kg over two weeks
        func t(_ v: Double) -> Trend {
            Stats.trend(weighIns([("2027-01-04", 93.0), ("2027-01-18", v)]), asOf: "2027-01-18", plan: People.planA())
        }
        #expect(t(92.2) == .onTrack)
        #expect(t(92.3) == .behind)
        #expect(t(91.9) == .ahead)
    }

    @Test func weighInsBeforeTheStartAreIgnored() {
        let days = weighIns([("2027-01-02", 98.0), ("2027-01-04", 93.0), ("2027-01-18", 92.2)])
        #expect(Stats.firstWeighIn(days, from: "2027-01-04")?.weight == 93.0)
        #expect(Stats.trend(days, asOf: "2027-01-18", plan: People.planA()) == .onTrack)
    }

    @Test func legacyTrendKeepsTheFixedBand() {
        var n = PlanNumbers.placeholders
        n.startKey = "2027-01-04"
        let days = weighIns([("2027-01-04", 90.0), ("2027-01-18", 89.3)])  // exactly 0.35 kg a week
        #expect(Stats.trend(days, asOf: "2027-01-18", plan: .legacy(n)) == .onTrack)
    }

    @Test func dietBreakFromTheAverageGoingIntoEachDeload() {
        let plan = People.planA()   // deloads in weeks 13 (from 2027-03-29) and 26 (from 2027-06-28)
        #expect(Stats.kcalTarget([:], "2027-03-31", plan: plan).value == 2530)
        let before13 = weighIns([("2027-03-24", 88.2), ("2027-03-27", 87.8)])
        #expect(Stats.kcalTarget(before13, "2027-03-31", plan: plan).value == 2540)
        #expect(Stats.kcalTarget(weighIns([("2027-06-25", 84.0)]), "2027-06-30", plan: plan).value == 2480)
        let note = Stats.kcalTarget(before13, "2027-03-31", plan: plan).note
        #expect(note == "Diet-break week: eat at maintenance, about \(fmt(2540)) kcal.")
    }

    @Test func reducedAndPlainTargets() {
        let plan = People.planA()
        let plain = Stats.kcalTarget([:], "2027-03-22", plan: plan)
        #expect(plain.value == 2110 && plain.note == nil)
        let low = Stats.kcalTarget(weighIns([("2027-03-22", 86.4)]), "2027-03-22", plan: plan)
        #expect(low.value == 2020)
        #expect(low.note == "Target is now \(fmt(2020)) kcal because your 7-day average is \(fmt1(86.5)) kg or less.")
    }

    @Test func legacyDietBreakUsesTheStoredNumber() {
        var n = PlanNumbers.placeholders
        n.startKey = "2027-01-04"
        #expect(Stats.kcalTarget([:], "2027-03-31", plan: .legacy(n)).value == n.dietBreakKcal)
        #expect(Stats.kcalTarget([:], "2027-06-30", plan: .legacy(n)).value == n.kcal)   // week 26: no deload
    }

    @Test func slowWeeksSuggestEatingLess() {
        let slow = weighIns([("2027-01-06", 92.0), ("2027-01-13", 91.9), ("2027-01-20", 91.8), ("2027-01-27", 91.7)])
        #expect(Stats.adjustment(slow, asOf: "2027-02-01", plan: People.planA()) == .eatLess(kcal: 2010))
        #expect(Stats.adjustment(slow, asOf: "2027-01-31", plan: People.planA()) == nil)   // week 4
    }

    @Test func atTheFloorItSuggestsSteps() {
        let slow = weighIns([("2027-01-06", 62.0), ("2027-01-13", 61.9), ("2027-01-20", 61.8), ("2027-01-27", 61.7)])
        #expect(Stats.adjustment(slow, asOf: "2027-02-01", plan: People.planB()) == .moreSteps)
    }

    @Test func fastWeeksSuggestEatingMore() {
        let fast = weighIns([("2027-01-13", 92.0), ("2027-01-20", 90.8), ("2027-01-27", 89.6)])
        #expect(Stats.adjustment(fast, asOf: "2027-02-01", plan: People.planA()) == .eatMore(kcal: 2210))
    }

    @Test func noSuggestionWhenAStreakBreaksAWeekIsMissingOrADeloadIsInside() {
        let plan = People.planA()
        let broken = weighIns([("2027-01-06", 92.0), ("2027-01-13", 91.9), ("2027-01-20", 91.4), ("2027-01-27", 91.3)])
        #expect(Stats.adjustment(broken, asOf: "2027-02-01", plan: plan) == nil)
        let gap = weighIns([("2027-01-06", 92.0), ("2027-01-13", 91.9), ("2027-01-27", 91.7)])
        #expect(Stats.adjustment(gap, asOf: "2027-02-01", plan: plan) == nil)
        let deload = weighIns([("2027-03-17", 88.0), ("2027-03-24", 87.9), ("2027-03-31", 87.8), ("2027-04-07", 87.7)])
        #expect(Stats.adjustment(deload, asOf: "2027-04-12", plan: plan) == nil)
        #expect(Stats.adjustment(broken, asOf: "2027-02-01", plan: .legacy(.placeholders)) == nil)
    }
}
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `xcodegen generate`, then the `PlanStatsTests` suite.
Expected: build fails with "extra argument 'plan'" and "no member 'adjustment'".

- [ ] **Step 3: Implement the Stats functions and Store forwarders.**
- Store forwards `Stats.trend(days, asOf: key, plan: Plan.current)` and the others the same way.
- `firstWeighIn()` forwards `Stats.firstWeighIn(days, from: Plan.startKey)`.
- `nextMilestone(asOf:)` forwards `PlanRules.nextMilestone(Plan.current, asOf:)`.

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `PlanStatsTests`, `StatsTests`, `StoreTests`.
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add FitLog/Stats.swift FitLog/Store.swift FitLog/ProgressScreen.swift FitLogTests/PlanStatsTests.swift FitLogTests/StatsTests.swift
git commit -m "Per-person trend, diet-break target and adjustment suggestion"
```

---

### Task 5: The setup answers in the account, and plan downloads on foreground

Ruling on storage: the spec names a local `plan.json`. This plan uses the existing `profile.json` instead, which gains `setup`. That keeps one file for the whole plan, leaves the sync cache where it is, and needs no migration on the owner's phone.

**Files:**
- Modify: `FitLog/Sync/Firestore.swift`:
  - `saveProfile` writes `setupJson` when `setup != nil`;
  - `fetchProfile` reads it.
- Modify: `FitLog/Sync/SyncRules.swift`: add `newerProfile`.
- Modify: `FitLog/Sync/SyncEngine.swift`: add `refreshProfile()`.
- Modify: `FitLog/Account/Session.swift`:
  - add `syncAndRefreshPlan()`;
  - `appBecameActive` and `start()`'s launch task call it.
- Test: `FitLogTests/FirestoreTests.swift`, `SyncTests.swift`, `SessionTests.swift`

**Interfaces:**
- Consumes: Task 3 `RemoteProfile.setup`, `personalPlan`; Task 1 `PlanSetup`.
- Produces:
  - **Firestore:** `setupJson` is a `stringValue` holding the `JSONEncoder` text of `PlanSetup`.
    - It's absent for a legacy plan. The write still replaces the whole document, as today.
    - On read, a `setupJson` that doesn't decode gives `setup: nil`, logs `Logger(subsystem: "FitLog", category: "Sync")` with no content, and still returns the numbers.
  - `SyncRules.newerProfile(remote: Date, local: Date?) -> Bool` is `local == nil || remote > local`.
  - `SyncEngine.refreshProfile() async -> RemoteProfile?`:
    - Returns nil when rejected, stopped, offline, failing, or when the account has no profile.
    - The local stamp is the `updatedAt` of `latestProfile ?? readProfile()`.
    - When the remote stamp is newer, it writes the cache (`profileCacheURL ?? profileURL`), clears `latestProfile` and `profilePending`, persists, and returns the profile.
    - Otherwise it returns nil and changes nothing.
    - A failed fetch leaves `status` alone: the days sync already reported the connection.
  - `Session.appBecameActive()` (phase `.ready`):
    - runs `syncNow()`, then `refreshProfile()`;
    - a returned profile goes through `planBox.set(profile.personalPlan)` and `store?.refreshAll()`, but only if the sync engine is still the same and the phase is still `.ready`.
    - `start()`'s background task does the same once the phase is `.ready`.

- [ ] **Step 1: Write the failing tests**

`FirestoreTests` (follow the existing `saveProfileWritesThePlanMap` and `profileDecodesIntegerOrDoubleNumbers` patterns):
- `saveProfileWritesSetupJson`: saves `RemoteProfile(plan:setup:updatedAt:)` with `People.planA().setup`. Decoding `fields.setupJson.stringValue` from the request body gives back the same `PlanSetup`.
- `legacySaveHasNoSetupJson`: the `fields` of a save with `setup: nil` has no `setupJson` key.
- `fetchProfileReadsSetupJson`: a served document with `setupJson` set to the encoded setup gives `profile.setup == People.planA().setup`.
- `unreadableSetupJsonKeepsThePlanNumbers`: `setupJson` of `"not json"` gives `setup == nil`, with the numbers as served.

`SyncTests` (use `makeEngine(profileURL: cacheURL)`, the test clock and `FakeRemote.profile`):
- `refreshAppliesANewerAccountPlan`:
  - The cache holds a profile at `clock.now`. The remote has one 60 s later with kcal 1750 and a setup.
  - `refreshProfile()` returns the remote one, the cache file now decodes to it, and `hasPendingChanges` is false.
- `refreshIgnoresAnOlderOrEqualAccountPlan`: a remote stamp equal to the cache's gives nil, and the cache is unchanged.
- `refreshKeepsANewerPendingLocalPlan`:
  - `savePlan` runs at `clock.now + 120` with the remote offline, so it stays pending. Then the remote comes online with a profile at `+60`.
  - `refreshProfile()` returns nil and it's still pending.
  - The next `uploadPending()` sends the local plan.
- `refreshReplacesAnOlderPendingLocalPlan`: the local pending plan is at `+60` and the remote at `+120`. It returns the remote one, pending is cleared, and the remote profile is unchanged afterwards (`profileSaves` unchanged).
- `refreshOfflineReturnsNil`.

`SessionTests`:
- `appBecameActiveAppliesANewerAccountPlan`:
  - Start from a stored session with a cached profile at `t0`. The remote serves a profile at `t0 + 60` with `setup: People.planA().setup`.
  - After `await session.appBecameActive()`: `env.planBox.current == remoteProfile.personalPlan.sanitized()`, `store.revision` went up by 1, and the cache holds the remote profile.
- `appBecameActiveKeepsTheSamePlan`: with the remote at `t0`, the plan box and revision are unchanged.

- [ ] **Step 2: Run them to make sure they fail**

Run: the `FirestoreTests`, `SyncTests` and `SessionTests` suites.
Expected: build fails on `refreshProfile`. Once stubbed, the setupJson tests fail.

- [ ] **Step 3: Implement** to the Interfaces block.

- [ ] **Step 4: Run the tests and make sure they pass**

Run: the full suite.
Expected: all pass. Existing session tests that count remote calls may need their counts updated for the extra `fetchProfile`. Update a count only after checking that the extra call is that fetch.

- [ ] **Step 5: Commit**

```bash
git add FitLog/Sync FitLog/Account/Session.swift FitLogTests/FirestoreTests.swift FitLogTests/SyncTests.swift FitLogTests/SessionTests.swift
git commit -m "Store the setup answers in the account and download plan changes on foreground"
```

---

### Task 6: The setup screens and the review screen

The screens are built against callbacks only. Task 7 wires them in. Pure rules come from Task 2, so this task's check is the three-mode build. The screens are exercised in Task 7, Step 6.

**Files:**
- Create: `FitLog/Setup/SetupFlowView.swift`, `AboutYouView.swift`, `GoalView.swift`, `TrainingQuestionsView.swift`, `FoodQuestionsView.swift`, `PlanReviewView.swift`
- Modify: `FitLog/Account/PlanNumbersView.swift`: add a `fields: [PlanField] = PlanField.allCases` init parameter. Only those rows show. The title is "Your plan" when `isNew` and "Adjust your plan" otherwise.

**Interfaces:**
- Consumes: Task 1 `SetupStart`, `SetupDraft`, `SetupStep`, the answer types; Task 2 `PlanRules.problem`, `suggestedGoal`, `goalRange`, `maintenance`, `targetKcal`, `pace`, `weeksNeeded`, `planWeeks`, `reachableIn52Weeks`, `makePlan`; `PlanNumbersView`; `Components` (`OptionChip`, `NumberField`, `TextInput`, `NoticeView`, `card()`, `Labeled`, `hideKeyboard()`).
- Produces:
  - `enum SetupMode: Equatable { case firstPlan, newPlan }`
  - `SetupFlowView`, with this init:
    ```swift
    init(start: SetupStart, mode: SetupMode,
         onDraft: @escaping (SetupDraft) -> Void,
         onStart: @escaping (PersonalPlan) async -> Void,
         onSignOut: ((Bool) async -> SignOutResult)? = nil,
         onCancel: (() -> Void)? = nil)
    ```
  - `PlanSummaryCards(plan: PersonalPlan)`: the goal and timeline card (personal plans only), the daily targets card, the training week card and the meals card. Task 7 reuses it on the Account plan sheet.

Behaviour:
- **Flow.**
  - The views form a `NavigationStack` with a path of `SetupStep` and About you as the root. On appear, the path is rebuilt up to `start.draft.step`.
  - Each screen's Continue merges its answers into the draft, sets `step` to the next screen, calls `onDraft`, and pushes the next screen.
  - The draft's `startKey` defaults to `start.defaultStart`.
  - Text fields commit cleaned values (trimmed, at most 200 characters).
  - Toolbar:
    - `.firstPlan`: About you has "Sign out". It calls `onSignOut(false)`. On `.unsentChanges` it shows AccountView's alert text and buttons, and the alert's Sign out calls `onSignOut(true)`. On `.failed` it shows "Couldn’t sign out. Try again."
    - `.newPlan`: every screen has "Cancel", which calls `onCancel`.
  - The tint is `TabTheme.progress`, and the background is `Theme.background`.
- **About you** (title "About you"):
  - Sex: a segmented "Male" or "Female", captioned "The calorie formula uses this."
  - Age, Height (cm) and Weight (kg) use `NumberField`. Weight prefills from `start.weightHint ?? draft.about?.weightKg`.
  - "Daily life": four `OptionChip`s: "Mostly sitting", "On your feet some of the day", "On your feet most of the day", "Physical work".
  - "Pregnant or breastfeeding" toggle, only for Female. Caption: "Only used to check FitLog is right for you. Not saved."
  - When `PlanRules.problem` returns a problem, its message shows in a `NoticeView` and Continue is disabled.
  - Continue is also disabled until every field has a value.
- **Your goal** (title "Your goal"):
  - "Goal weight" uses a `NumberField`. It starts at `draft.goalWeight` if that's inside `goalRange`, else `suggestedGoal`. Caption: "A healthy target for your height. You can change it."
  - Lines below:
    - "About \(pace, 2 decimals) kg a week";
    - "\(weeks) weeks, done by \(DayKit.longDate(end))", where `end = add(startKey, 7 × weeks − 1)` and the maintenance uses `draft.training?.days ?? 2`.
  - If `weeksNeeded > 52`: "That’s more than a year away. In 52 weeks you can reach \(fmt1(r)) kg.", with the button "Use \(fmt1(r)) kg".
  - Outside the range: "Pick a goal from \(fmt1(lo)) to \(fmt1(hi)) kg.", and Continue is disabled.
- **Training** (title "Training"):
  - "Days a week": 2, 3, 4, 5. Changing it resets the weekdays to `defaultWeekdays`.
  - "Which days": Mon to Sun chips. "Pick \(n) days." shows, and Continue is disabled, while the count is wrong.
  - "Minutes a workout": 45, 60, 75.
  - "Equipment": "Full gym" (subtitle "Barbells, machines and more"), "Basic gym" ("Dumbbells, cables, common machines"), "Home" ("Dumbbells and a bench or sturdy chair"), "Bodyweight only".
  - "Experience": "New to lifting", "Lifted regularly for 6 months or more".
  - "Sore spots", optional, multiple choice: "Knees", "Lower back", "Shoulders", "Wrists".
  - New-draft defaults: 3 days, 60 minutes, basic gym, new to lifting.
- **Food** (title "Food"):
  - "Diet": "Vegetarian, no eggs", "Vegetarian, eggs are fine", "Vegan", "Pescatarian", "Eats meat". There's no default: Continue is disabled with "Pick a diet to continue." until one is picked.
  - "Other food rules", placeholder "For example halal, kosher, Jain, no beef".
  - "Allergies and intolerances" chips: "Peanuts", "Tree nuts", "Milk or lactose", "Eggs", "Gluten (celiac)", "Soy", "Fish", "Shellfish", "Sesame". Text field "Anything else".
  - "Dislikes" (text).
  - "Cuisines you like" chips: Indian, Chinese, Italian, Mexican, Middle Eastern, Thai, Japanese, Korean, Mediterranean, American. Text field "Others".
  - "Where you live", placeholder "City, country".
  - "Kitchen": "Pressure cooker", "Oven", "Microwave", "Blender", "Air fryer".
  - "Cooking skill": "Beginner", "Comfortable", "Confident".
  - "Cooking time per meal": "15 min", "30 min", "45 min", "No limit".
  - "Budget": "Tight", "Moderate", "No limit".
  - "Meals a day": "3 meals", "3 meals and a snack".
  - "Foods you love (optional)" (text).
  - At the bottom, a `NoticeView`: "Your food answers go to Google’s Gemini to write your meals. On its free tier, Google may use them to improve its products."
  - New-draft defaults: comfortable, 30 min, moderate, 3 meals.
- **Your plan** (the review screen, title "Your plan"):
  - The plan is `PlanRules.makePlan(draft.answers!, startKey:)`. Numbers edited with Adjust numbers are kept in `@State` until the answers change.
  - It shows `PlanSummaryCards`, then a "Start date" card.
    - The picker lists `start.startChoices`, with the current key prepended when it's missing, labelled with `DayKit.longDate`.
    - Picking a date calls `onDraft` with the new `startKey`.
  - Buttons:
    - "Adjust numbers" opens `PlanNumbersView` in a sheet with `isNew: false`. A personal plan's fields leave out `.dietBreakKcal`, which is computed live. Saving there updates only the pending numbers.
    - "Start" (`.firstPlan`): shows "Starting…" while `onStart` runs.
    - "Start new plan" (`.newPlan`): first asks "Start a new plan? Your targets and timeline start over from the weight you entered. Your log stays.", with the buttons "Start new plan" and "Cancel".
- **`PlanSummaryCards` copy:**
  - Goal card (personal only): "Goal: \(fmt1(goal)) kg", "\(weeks) weeks, done by \(longDate)", "About \(pace, 2 decimals) kg a week".
  - Legacy plans show "Started \(longDate(startKey))" and "26-week plan" instead.
  - "Daily targets": "Calories" "\(fmt(kcal)) kcal", then "Protein", "Carbs" and "Fat" in g.
  - "Your week": Monday to Sunday with `sessionFor(weekdayPlan[i]).name`, plus the caption "Coming soon: a week built from your training answers."
  - "Meals": "Coming soon: meal ideas with recipes, written for your answers."

- [ ] **Step 1: Write the screens and the `PlanNumbersView` change** to the behaviour above, in the existing card style.

- [ ] **Step 2: Run the three-mode build**

Run: `xcodegen generate`, then the three-mode build.
Expected: `BUILD SUCCEEDED` three times, with no warnings.

- [ ] **Step 3: Run the full suite** (nothing should change)

Expected: all pass.

- [ ] **Step 4: Commit**

```bash
git add FitLog/Setup FitLog/Account/PlanNumbersView.swift
git commit -m "Add the setup screens and the plan review screen"
```

---

### Task 7: The setup phase in Session, and the Account plan sheet

**Files:**
- Modify: `FitLog/Account/Session.swift`:
  - `SessionPhase.needsPlan(PlanDraft)` becomes `.setup(SetupStart)`, and `PlanDraft` is deleted;
  - add `saveSetupDraft`, `newPlanStart` and `newSetupStart(adopted:files:)`;
  - `savePlan` also runs from `.setup` and removes the draft.
- Modify: `FitLog/Account/AccountFiles.swift`: add `setupDraft` (`setup-draft.json`) with `readSetupDraft()`, `writeSetupDraft(_:)` and `removeSetupDraft()`.
- Modify: `FitLog/PlanNumbers.swift`: add `newPlanStartChoices(today:)`.
- Modify: `FitLog/FitLogApp.swift`: `.setup(let start)` shows `SetupFlowView(mode: .firstPlan)`, with `onSignOut` calling `session.signOut(force:)`.
- Modify: `FitLog/Account/PlanNumbersView.swift`:
  - the init becomes `init(numbers: PlanNumbers, fields: [PlanField] = PlanField.allCases, onCancel: (() -> Void)? = nil, onSave: @escaping (PlanNumbers) async -> Void)`;
  - the start card, `isNew` and `startChoices` go away;
  - the title is always "Adjust your plan".
- Modify: `FitLog/Setup/PlanReviewView.swift`: use the new `PlanNumbersView` init.
- Create: `FitLog/Account/PlanSheet.swift`.
- Modify: `FitLog/Account/AccountView.swift`: the "Your plan" row opens `PlanSheet`.
- Test: `FitLogTests/SessionTests.swift`, `FitLogTests/PlanNumbersTests.swift`

**Interfaces:**
- Consumes: Task 6 `SetupFlowView`, `SetupMode`, `PlanSummaryCards`; Task 1 `SetupStart`, `SetupDraft`; Task 3 `Session.savePlan(_ plan: PersonalPlan)`.
- Produces:
  - `SessionPhase.setup(SetupStart)`.
  - `Session.saveSetupDraft(_ draft: SetupDraft)`: writes the draft file. Only in `.setup`; errors are ignored.
  - `Session.savePlan(_ plan: PersonalPlan) async` works in `.setup` and `.ready`:
    1. `planBox.set(plan)`;
    2. `await sync.savePlan(planBox.current, cacheURL: files.profile)`;
    3. remove the draft file;
    4. `store?.refreshAll()`;
    5. `.setup` becomes `.ready`.
  - `Session.newPlanStart() -> SetupStart`:
    - the draft holds the current plan's answers (empty for a legacy plan), with `step: .about` and `startKey: nil`;
    - `startChoices` is `PlanNumbers.newPlanStartChoices(today:)`;
    - `defaultStart` is `PlanNumbers.defaultStart(today:, adoptedLog: false)`;
    - `weightHint` is `store?.latestAvg(asOf: today)`.
  - A new account, or a stored session without a profile, gets `.setup(SetupStart(...))`:
    - the draft is `files.readSetupDraft() ?? SetupDraft()`;
    - the start choices and default start follow part 1's rules (`adoptedLog` as today);
    - `weightHint` is the store's latest average.
  - `PlanNumbers.newPlanStartChoices(today: String) -> [String]`: the Mondays from this week's Monday to 4 weeks ahead (5 keys).
  - `PlanSheet` (title "Your plan", toolbar "Done"):
    - shows `PlanSummaryCards(plan: session.currentPlan)`;
    - "Adjust numbers" opens `PlanNumbersView` with `session.currentPlan.numbers`. For a personal plan, the fields leave out `.dietBreakKcal`. Save calls `session.savePlan(PersonalPlan(numbers: n, setup: currentPlan.setup))`.
    - "Start a new plan" opens `SetupFlowView(start: session.newPlanStart(), mode: .newPlan, onDraft: { _ in }, onStart: { await session.savePlan($0); close }, onCancel: close)` in a `fullScreenCover`.

- [ ] **Step 1: Write the failing tests**

In `SessionTests`:
- Replace `newDraft` with the helper below. Every `.needsPlan(newDraft)` becomes `.setup(newSetupStart)`, and `guard case .needsPlan` becomes `guard case .setup(let start)`.
- In `storedSessionAfterAdoptKeepsTheOriginalStart`, expect `start.defaultStart == "2026-12-28"` and `start.startChoices.first == "2026-12-28"`.
- Rename `storedSessionWithoutProfileNeedsPlan` to `storedSessionWithoutProfileGoesToSetup`, and `newAccountGoesToPlanWithBuildPrefill` to `newAccountGoesToSetup`.
- Add the new tests below.

```swift
    var newSetupStart: SetupStart {
        SetupStart(draft: SetupDraft(), startChoices: PlanNumbers.startChoices(today: "2027-03-10", adoptedLog: false),
                   defaultStart: "2027-03-08", weightHint: nil)
    }

    @Test func setupDraftResumesAfterRelaunch() async throws {
        let env = Env()
        let first = makeSession(env)
        await signIn(first, env)
        let draft = SetupDraft(step: .training, about: People.a, goalWeight: 80)
        first.saveSetupDraft(draft)
        let relaunched = makeSession(env)
        guard case .setup(let start) = relaunched.phase else { Issue.record("\(relaunched.phase)"); return }
        #expect(start.draft == draft)
        await waitForLaunchSync(relaunched)
    }

    @Test func unreadableDraftStartsFresh() async throws {
        let env = Env()
        let first = makeSession(env)
        await signIn(first, env)
        try Data("garbage".utf8).write(to: env.files("u1").setupDraft)
        let relaunched = makeSession(env)
        #expect(relaunched.phase == .setup(newSetupStart))
        await waitForLaunchSync(relaunched)
    }

    @Test func savePlanFromSetupGoesReadyAndKeepsTheAnswers() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.saveSetupDraft(SetupDraft(step: .review))
        let plan = People.planA(start: "2027-03-08")
        await session.savePlan(plan)
        #expect(session.phase == .ready)
        #expect(env.planBox.current == plan)
        #expect(env.remote("u1").profile?.setup == plan.setup)
        #expect(env.files("u1").readProfile()?.personalPlan == plan)
        #expect(!exists(env.files("u1").setupDraft))
    }

    @Test func newPlanStartPrefillsAnswersAndTheLatestWeight() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        await session.savePlan(People.planA(start: "2027-03-08"))
        session.store?.update("2027-03-09") { $0.weight = 91.0 }
        let start = session.newPlanStart()
        #expect(start.draft.about == People.a && start.draft.goalWeight == 80 && start.draft.step == .about)
        #expect(start.draft.startKey == nil)
        #expect(start.weightHint == 91.0)
        #expect(start.startChoices == ["2027-03-08", "2027-03-15", "2027-03-22", "2027-03-29", "2027-04-05"])
        #expect(start.defaultStart == "2027-03-08")
    }
```

In `PlanNumbersTests`, add:

```swift
    @Test func newPlanStartChoicesRunFromThisWeekToFourWeeksAhead() {
        #expect(PlanNumbers.newPlanStartChoices(today: "2027-03-10") ==
            ["2027-03-08", "2027-03-15", "2027-03-22", "2027-03-29", "2027-04-05"])
        #expect(PlanNumbers.newPlanStartChoices(today: "2027-03-08").first == "2027-03-08")
    }
```

- [ ] **Step 2: Run them to make sure they fail**

Run: the `SessionTests` and `PlanNumbersTests` suites.
Expected: build fails with "no member 'setup'" and "no member 'saveSetupDraft'".

- [ ] **Step 3: Implement** to the Interfaces block. Then delete `PlanDraft` and fix its remaining users.

- [ ] **Step 4: Run the full suite and the three-mode build**

Expected: all pass. `BUILD SUCCEEDED` three times, with no warnings.

- [ ] **Step 5: Commit**

```bash
git add FitLog FitLogTests
git commit -m "Run setup after sign-in and add the Account plan sheet"
```

- [ ] **Step 6: Simulator walk-through** (signed in to the owner's account: never press Start new plan or Save)

1. Run: `xcrun simctl boot "iPhone 18 Pro"`, build and install the app (`xcodebuild ... -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build`, then `xcrun simctl install` and `launch`).
2. Check: the app opens on the tabs as before. The legacy plan is unchanged: Food targets match the previous build, and Progress says "Week N of 26".
3. Account, then Your plan: the sheet shows "Started …", "26-week plan", the targets and the week. Close it with Done.
4. Adjust numbers: the title is "Adjust your plan" and all 8 rows show. Close it with Cancel.
5. Start a new plan: go through About you, Your goal, Training, Food and Your plan.
   - On About you, check that age 17 shows the adults message, and that Female shows the pregnancy toggle.
   - On Your goal, check the out-of-range message.
   - On Training, check that changing the days resets the weekdays.
   - On Food, check that Continue stays disabled until a diet is picked.
   - The review screen shows the goal card and "Coming soon" cards.
6. Press Cancel on the review screen. The plan sheet still shows the legacy plan.
7. Take a screenshot of each screen with `xcrun simctl io booted screenshot` into the scratchpad, and look at each one: no clipped text, and light and dark both readable.

---

### Task 8: Progress shows the plan length, the next milestone and the adjustment suggestion

**Files:**
- Modify: `FitLog/ProgressScreen.swift`

**Interfaces:**
- Consumes:
  - `Plan.weeks`, `Plan.current`, `Plan.startKey`;
  - `store.nextMilestone(asOf:)` and `store.adjustment(asOf:)` (Task 4);
  - `PlanRules.withKcal` (Task 2);
  - `Session.savePlan` (Task 3);
  - `PlanNumbersView` (Task 7); `NoticeView`.
- Produces: no new API.

Behaviour:
- **Week count:** `let weeks = Plan.weeks`, `week = min(weeks, max(1, DayKit.week(today)))`. The header progress is `Double(week) / Double(weeks)`, and the bar title is "Week \(week) of \(weeks)".
- **Milestone:** above the stat tiles, when there's one, a `NoticeView(text: "Next milestone: \(fmt1(m.weight)) kg by \(DayKit.shortDate(m.dateKey))", tab: .progress)`.
- **Adjustment card:** below the milestone. Hidden when `@AppStorage("fitlog.adjustmentDismissed")` equals `"\(Plan.startKey)-\(week)"`.
  - `.eatLess`: "Your weight has moved slowly for 3 weeks. Try eating 100 kcal less a day."
  - `.eatMore`: "You’ve lost more than 1 kg a week for 2 weeks. Try eating 100 kcal more a day."
  - `.moreSteps`: "Your weight has moved slowly for 3 weeks. Your calories are already at the floor, so try adding 2,000 steps a day."
  - Buttons:
    - "Adjust your plan" (not shown for `.moreSteps`) opens `PlanNumbersView(numbers: PlanRules.withKcal(Plan.current.numbers, kcal: suggested), fields: <personal fields>)`. Save calls `session.savePlan(PersonalPlan(numbers: n, setup: Plan.current.setup))`. Cancel changes nothing.
    - "Not now" stores the dismissal key.

- [ ] **Step 1: Implement** the behaviour above. `Session` comes from `@EnvironmentObject`: `ScreenForPhase`'s root already injects it.

- [ ] **Step 2: Run the three-mode build and the full suite**

Expected: `BUILD SUCCEEDED` three times, no warnings, and all tests pass.

- [ ] **Step 3: Simulator check**

Expected:
- Progress shows "Week N of 26" for the owner's legacy plan.
- There's no milestone line, because legacy plans have none.
- There's no adjustment card, because legacy plans get none.
- Take a screenshot in light and in dark.

- [ ] **Step 4: Commit**

```bash
git add FitLog/ProgressScreen.swift
git commit -m "Show the plan length, next milestone and adjustment suggestion on Progress"
```

---

### Task 9: Docs

**Files:**
- Modify: `CLAUDE.md`, `docs/PROJECT.md`

- [ ] **Step 1: Update `CLAUDE.md`**
- **Current status:** add a December 28, 2026 entry: "Part 2, plan 1 (plan foundation): setup questions after sign-in, targets from formulas, the legacy plan, foreground plan download. Built on branch `plan-builder`."
- **Next:** plans 2 (training builder) and 3 (meals).
- **Files table:**
  - add `SetupAnswers.swift`, `PersonalPlan.swift`, `PlanRules.swift`, `Setup/` (each screen) and `Account/PlanSheet.swift`;
  - update `PlanNumbers.swift` (no build values; `PlanBox` holds a `PersonalPlan`) and `Plan.swift` (no `PlanSetting`; phases from `Plan.phases`);
  - update `Stats.swift` (per-person trend, `kcalTarget`, `adjustment`).
- **Rules for changes:**
  - Delete the tester-build bullet about blanking the eight plan keys.
  - Rewrite the "Personal numbers never go in the repo" bullet: plan numbers come from the account's plan, built by `PlanRules` or set with Adjust numbers. There are no build keys.
  - Add: functions that take a `PersonalPlan` use `plan.week(_:)`, never `DayKit.week`.
  - Add: a legacy plan (no setup) keeps 26 weeks, the single week-13 deload and the 0.35 to 0.5 band.
  - Add: setup answers decode leniently, with defaults.
  - Add: `setupJson` is the only new profile field so far.
- **Manual checklist:**
  - First sign-in on a new account goes through setup (needs a throwaway account).
  - A kill mid-setup resumes on the same screen.
  - Ineligible answers show their message.
  - Your goal: the out-of-range and over-a-year messages.
  - Start shows "Starting…".
  - Account, Your plan: the sheet, Adjust numbers, and Start a new plan with Cancel.
  - Two devices: Adjust numbers on one reaches the other after returning to the app.
  - Progress "Week X of N", the milestone, and the adjustment card.

- [ ] **Step 2: Update `docs/PROJECT.md`**
- Where it describes the fixed plan, explain that targets now come from `PlanRules`: Mifflin-St Jeor, the activity mapping, the deficit with floors, the macro rules, pace, the goal suggestion and the 8 to 52 week length.
- Explain the phases (Learn for beginners, deloads every 13th week, Push from week 14) and the legacy plan.
- Under data format, add the profile's `setupJson`, a JSON `PlanSetup`.
- Day JSON is unchanged.

- [ ] **Step 3: Scan for personal data and style**

Run:
- `git diff main --stat`
- `git diff main -- . ':!scripts' | grep -nE "—" || echo "no em dashes"`
- `git grep -nE "FITLOG_(KCAL|PROTEIN|CARBS|FAT|GOAL_WEIGHT|DIET_BREAK_KCAL|REDUCED_KCAL)" -- ':!docs/superpowers' || echo "no plan keys"`

Expected: "no em dashes" and "no plan keys". `Config/Personal.xcconfig` isn't in the diff.

- [ ] **Step 4: Commit**

```bash
git add CLAUDE.md docs/PROJECT.md
git commit -m "Document the plan foundation"
```

- [ ] **Step 5: Tell the owner**
- Delete the eight `FITLOG_*` plan lines from `Config/Personal.xcconfig` by hand. They do nothing now.
- The manual checks that need a throwaway Google account are listed in the checklist.
- Merge and push wait for their yes.
