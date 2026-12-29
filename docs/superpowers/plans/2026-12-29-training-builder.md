# Training builder implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build each person’s weekly training from their training answers by rules, keep every logged day’s workout as it was, and add Swap and Change training.

**Architecture:** A tagged exercise library and seven session templates feed a pure `TrainingBuilder` that turns `TrainingAnswers` into a stored `TrainingPlan` (the week, the filled slots, the swaps). `PersonalPlan` gains `training`, synced as `trainingJson` next to plan 1’s `setupJson`. A logged day records the exercises it showed (`workout.exercises`) the first time it gets training data, and every day without that record is stamped before a plan change takes effect, so history never moves. A legacy plan resolves through the same builder with the owner-like answers, which a test pins to today’s four sessions and week.

**Tech Stack:** Swift 5 and 6, SwiftUI (iOS 17+), Swift Testing, XcodeGen. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-28-setup-and-plan-builder-design.md`: sections “Training”, “Each logged day keeps its workout”, “Flow” (Change training), “The personal plan value”, “Storage and sync”, “Tests”, and Build order step 2. Plan 1 (`docs/superpowers/plans/2026-12-28-plan-foundation.md`) is merged on `main`; this plan builds on its code.

## Global Constraints

- iOS 17.0+, SwiftUI. Builds with no warnings in Swift 5, `SWIFT_VERSION=6`, and `SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`; the Swift 6 test build (`build-for-testing SWIFT_VERSION=6`) has no warnings. (Known and not ours: `build-for-testing` with MainActor default isolation fails in `FitLogTests/FirebaseAuthTests.swift`; don’t run it.)
- Persisted identifiers are a public contract: exercise ids and session keys are never renamed. New session keys: `fullA`, `fullB`, `fullC`. New exercise ids: the 33 in Task 1’s table.
- The day JSON stays compatible with the web tracker. New fields decode with `decodeIfPresent` (or the lenient helpers) and a default; numbers go through `sane(_:_:)` with a range before any `Int` conversion. `workout.exercises`: sets 0 to 10, text fields capped at 40 characters.
- “Every exercise needs an entry in `exerciseGuides`” and “an entry in `exerciseVisuals` (a RepDB id)”; the unit tests fail otherwise. Never commit RepDB images or its catalogue (`exercises.json`).
- Tests use made-up people (`FitLogTests/TestPeople.swift`) and never call `ActivePlan.shared.set`. Pure functions take the plan as a parameter.
- `PlanRules`, the setup types, the exercise library, the templates and `TrainingBuilder` are `nonisolated` and `Sendable`, and call only DayKit’s nonisolated date helpers.
- Day changes reach the account only through `Store` (`update`, `setWeight`, `setReps`, `applyRemote`, `adopt`); its edit hook marks the day pending.
- A legacy plan (no setup answers) keeps 26 weeks, the single deload in week 13, and the 0.35 to 0.5 kg a week band, and the owner’s training doesn’t change until they Swap, Change training or start a new plan.
- Colours come from `Theme` and `TabTheme` only. New text colours pass `ThemeTests` (4.5:1) in light and dark.
- Views that take parameters and also have `@State private var` properties get an explicit `init`.
- No non-Sendable `static let`.
- Writing style for UI text and docs: no em dashes, ’ in UI strings, sentence case, plain wording. Lifts in lb.
- The simulator is signed in to the owner’s real account: build, install over the existing app, launch and screenshot only. Never tap, never press Start, Save or Start new plan, never uninstall, erase or reset. Never read, print or edit `Config/Personal.xcconfig`.

## Review Focus

1. **Swap in the middle of today’s workout** (sets already logged for the old exercise): today’s card shows the swapped exercise with the slot’s sets, reps and rest; sets logged for exercises still shown stay. Test: `restampedTodayShowsTheSwap` (Task 4).
2. **Change training moves today’s session** after sets are logged today (today’s weekday becomes a free day in the new week): today keeps the session and exercises it was logged with. Test: `restampLeavesASessionTheNewPlanLacks` (Task 4).
3. **A day or plan naming an exercise id or session key this build doesn’t know** (a newer build, damaged data): the id shows as the name, an unknown session reads “Training session”, nothing crashes, and Swap is hidden. Tests: `unknownIdsShowSafely` (Task 4), `unknownExerciseInAPlanShowsItsId` (Task 2).
4. **Damaged `trainingJson`** (not JSON, a week of the wrong length, slots missing fields): the numbers and setup survive and the training rebuilds from the answers. Tests: `unusableStoredTrainingRebuilds` (Task 3), `damagedTrainingJsonKeepsThePlan` (Task 3).
5. **Sore spots that rule out most exercises** (all four at bodyweight only): every lift session keeps at least one exercise and the week keeps its training days. Test: `soreSpotsNeverLoadThatJoint` (Task 2).

## Decisions this plan makes (the spec leaves them to the builder)

- **The legacy plan resolves through the builder** with `TrainingAnswers.legacy` (4 days, Mon Tue Thu Fri, 60 minutes, basic gym, new, no sore spots). `ownerLikeAnswersReproduceTodaysSessions` pins the result to today’s constants, which move into `FitLogTests/LegacyTrainingFixture.swift`. One code path, and the spec’s reproduction test guards it.
- **33 new exercises** (the spec says about 30). Bodyweight-only needs four pulling exercises in one upper session and RepDB has no bodyweight back exercises besides the inverted row and the superman, so `fevrow`, `widerow` and `uhrow` are inverted-row variants sharing its picture, and `superman` (“Superman pull”) fills the bodyweight vertical pull.
- **Barbell exercises need experience:** an exercise needing a barbell is picked or offered only to people who lifted regularly for 6 months or more (the spec: “barbell main lifts for experienced full-gym users”).
- **Timed exercises carry their own hold time** (`holdTime`), shown instead of the slot’s reps, so a plank swapped into a “3 × 8” slot reads “30-45 sec”.
- **One-sided text** is per exercise: “each leg”, “each side” or “each” (`dbrow` reads “10 each” today, and the reproduction must be exact).
- **The superset partner’s rest** reads “Superset with the ” plus the partner’s short noun (“curl”, “extension”), worked out at display time so a swap keeps it right; the second half reads the slot’s rest plus “ after both”.
- **The 75-minute extra slot goes just before the last slot**, so core or arms stay last. 45 minutes drops the last slot.
- **Filling never repeats an exercise within a session** (the spec’s swap rule, applied to filling too).
- **Free days:** the rest day is the nearest free day before the week’s first training day, wrapping round the week (the spec’s “just before” when that day is free).
- **Intervals only in the Push phase**, so deload weeks 26 and 39 keep the easy finisher (plan 1’s final review left this to plan 2). For a legacy plan this is today’s rule (week 14 on).
- **`LoggedExercise` also records its slot id**, so Swap still works on today after a set is logged. After any plan change, today’s record is rewritten from the new plan when today’s session is in it.
- **Change training is offered for a legacy plan too**, prefilled with `TrainingAnswers.legacy`; it sets `training` and leaves the plan legacy (no setup).

## Files

| File | Change |
|---|---|
| `FitLog/ExerciseLibrary.swift` | New: `Movement`, `Gear`, `Equipment.gear`, `LibraryExercise`, `ExerciseLibrary` (59 exercises) |
| `FitLog/TrainingTemplates.swift` | New: `SlotRole`, `SlotPart`, `SlotTemplate`, `SessionTemplate`, `TrainingTemplates` (7 templates, splits, names, kinds) |
| `FitLog/TrainingPlan.swift` | New: `PlannedSlot`, `PlannedSession`, `TrainingPlan` (Codable, lenient), `TrainingAnswers.legacy` |
| `FitLog/TrainingBuilder.swift` | New: `TrainingBuilder` (build, fill, week, session, swap options, swapped, intervals, finisher) |
| `FitLog/DayTraining.swift` | New: `LoggedExercise`, `ShownExercise`, `ShownWorkout`, `Finisher`, `DayTraining` |
| `FitLog/SwapSheet.swift` | New: the Swap sheet |
| `FitLog/Account/ChangeTrainingView.swift` | New: Change training |
| `FitLog/ExerciseGuides.swift`, `FitLog/ExerciseVisuals.swift` | 33 guides, 33 RepDB ids |
| `FitLog/Plan.swift` | `Exercise` gains `slot`; `Exercise`, `TrainingSession`, `SessionKind` become nonisolated and Sendable; `sessionList`, `weekdayPlan`, `sessionFor` removed (Task 5); `DayKit.plannedSession` reads the plan; `Copy.trainingHeadline` for the new keys |
| `FitLog/PersonalPlan.swift` | `training`, `trainingAnswers`, `trainingPlan`, `plannedSession`, `session`, `intervalSessions`, `withNumbers`, `withTraining`; phases learn from the training answers |
| `FitLog/PlanRules.swift` | `makePlan` builds the training |
| `FitLog/Models.swift` | `Workout.exercises` |
| `FitLog/Store.swift` | `planProvider`, stamping in `update`, `freezeTraining(with:)`, `restamp(from:plan:)`; stats forward the plan |
| `FitLog/Stats.swift` | `workoutsDone`, `exercisesDone`, `isLiftDay` take the plan and use what each day showed |
| `FitLog/Sync/Firestore.swift`, `FitLog/Sync/SyncEngine.swift` | `RemoteProfile.training`, `trainingJson` |
| `FitLog/Account/Session.swift` | wires `planProvider`; `savePlan` freezes and restamps; `swapExercise`, `changeTraining`; `newPlanStart` prefills training |
| `FitLog/TrainingAndBody.swift`, `FitLog/Setup/PlanReviewView.swift`, `FitLog/Setup/TrainingQuestionsView.swift`, `FitLog/Account/PlanSheet.swift`, `FitLog/ProgressScreen.swift` | read the plan’s training; Swap button; Change training row; `buttonTitle`; Adjust numbers keeps training |
| `FitLogTests/` | `ExerciseLibraryTests`, `LegacyTrainingFixture`, `TrainingBuilderTests`, `DayTrainingTests`; updates to guide, visual, plan, Firestore, sync, store, session and stats tests |
| `CLAUDE.md`, `docs/PROJECT.md` | Task 7 |

Commands used below:

- **TEST:** `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' 2>&1 | tail -5` → `** TEST SUCCEEDED **`
- **ONE:** the TEST command with `-only-testing:FitLogTests/<Suite>` (or `<Suite>/<test>`) added
- **BUILDS:** each of these, one at a time, piped through `grep -E "\*\* BUILD|FitLog/.*\.swift:[0-9]+:[0-9]+: (warning|error)"` → `** BUILD SUCCEEDED **` and no warning lines:
  `xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' build`, the same with `SWIFT_VERSION=6`, the same with `SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`, and `xcodebuild build-for-testing -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6`
- After adding files: `xcodegen generate`

---

### Task 1: The exercise library

**Files:**
- Create: `FitLog/ExerciseLibrary.swift`, `FitLogTests/ExerciseLibraryTests.swift`
- Modify: `FitLog/ExerciseGuides.swift`, `FitLog/ExerciseVisuals.swift`, `FitLogTests/ExerciseGuideTests.swift`, `FitLogTests/ExerciseVisualTests.swift`

**Interfaces:**
- Consumes: `Equipment`, `SoreSpot` (`FitLog/SetupAnswers.swift`); `exerciseGuides`, `exerciseVisuals`, `mobilityStretches`.
- Produces:
  ```swift
  nonisolated enum Movement: String, Codable, CaseIterable, Equatable, Sendable {
      case squat, hinge, lunge, horizontalPush, horizontalPull, verticalPush, verticalPull
      case hamstring, quad, glute, calf, rearDelt, lateralRaise, biceps, triceps, core
  }
  nonisolated enum Gear: String, CaseIterable, Hashable, Sendable { case barbell, machine, cable, dumbbell, bench, bodyweight }
  nonisolated extension Equipment { var gear: Set<Gear> { get } }
  nonisolated struct LibraryExercise: Equatable, Sendable {
      let id: String
      let name: String
      let movement: Movement
      let gear: Set<Gear>
      let joints: Set<SoreSpot>
      /// The noun in "Superset with the …": "curl", "extension".
      let short: String
      var load: Bool = true
      var timed: Bool = false
      /// Timed exercises only: shown in place of the slot's reps, such as "30-45 sec".
      var holdTime: String? = nil
      /// "each leg", "each side" or "each"; nil when both sides work together.
      var perSide: String? = nil
      var needsExperience: Bool { get }   // gear.contains(.barbell)
  }
  nonisolated enum ExerciseLibrary {
      static let all: [LibraryExercise]       // in the table's order: fallbacks pick in this order
      static func exercise(_ id: String) -> LibraryExercise?
  }
  ```

Equipment levels: `.bodyweight` = {bodyweight}; `.home` = {bodyweight, dumbbell, bench}; `.basicGym` = home + {machine, cable}; `.fullGym` = basic gym + {barbell}.

The library, in this order. Columns: id · name · movement · gear · joints · short · flags (load is true unless “no load”). Names and flags of today’s 26 must match `FitLog/Plan.swift` exactly.

| id | name | movement | gear | joints | short | flags |
|---|---|---|---|---|---|---|
| gsq | Goblet squat | squat | dumbbell | knees | squat | |
| drdl | Dumbbell Romanian deadlift | hinge | dumbbell | lowerBack | deadlift | |
| rlunge | Reverse lunge | lunge | dumbbell | knees | lunge | each leg |
| lcurl | Leg curl machine | hamstring | machine | | curl | |
| calf | Standing calf raise | calf | bodyweight | | raise | |
| deadbug | Dead bug | core | bodyweight | | dead bug | no load, each side |
| dbbench | Dumbbell bench press | horizontalPush | dumbbell, bench | shoulders | press | |
| cablerow | Seated cable row | horizontalPull | cable | | row | |
| incdb | Incline dumbbell press | horizontalPush | dumbbell, bench | shoulders | press | |
| dbrow | One-arm dumbbell row | horizontalPull | dumbbell, bench | | row | each |
| facepull | Cable face pull | rearDelt | cable | | face pull | |
| pushdown | Triceps pushdown | triceps | cable | | pushdown | |
| dbcurl | Dumbbell curl | biceps | dumbbell | | curl | |
| legpress | Leg press | squat | machine | knees | press | |
| hipthrust | Hip thrust | glute | dumbbell, bench | | thrust | |
| backext | 45° back extension | hinge | machine | lowerBack | extension | |
| stepup | Dumbbell step-up | lunge | dumbbell, bench | knees | step-up | each leg |
| legext | Leg extension | quad | machine | knees | extension | |
| sideplank | Side plank | core | bodyweight | | plank | no load, timed 20-30 sec, each side |
| pulldown | Lat pulldown | verticalPull | cable | | pulldown | |
| dbohp | Seated dumbbell shoulder press | verticalPush | dumbbell, bench | shoulders | press | |
| chestpress | Machine chest press | horizontalPush | machine | | press | |
| csrow | Chest-supported row | horizontalPull | dumbbell, bench | | row | |
| latraise | Dumbbell lateral raise | lateralRaise | dumbbell | shoulders | raise | |
| hammer | Hammer curl | biceps | dumbbell | | curl | |
| ohext | Overhead dumbbell triceps extension | triceps | dumbbell, bench | shoulders | extension | |
| bbsquat | Barbell back squat | squat | barbell | knees, lowerBack | squat | |
| bbbench | Barbell bench press | horizontalPush | barbell, bench | shoulders | press | |
| bbohp | Barbell overhead press | verticalPush | barbell | shoulders, lowerBack | press | |
| bbrdl | Barbell Romanian deadlift | hinge | barbell | lowerBack | deadlift | |
| bwsquat | Bodyweight squat | squat | bodyweight | knees | squat | no load |
| splitsq | Split squat | lunge | bodyweight | knees | split squat | each leg |
| bss | Bulgarian split squat | lunge | dumbbell, bench | knees | split squat | each leg |
| bwlunge | Bodyweight reverse lunge | lunge | bodyweight | knees | lunge | no load, each leg |
| bwgm | Bodyweight good morning | hinge | bodyweight | lowerBack | good morning | no load |
| slrdl | Single-leg Romanian deadlift | hamstring | bodyweight | lowerBack | deadlift | each leg |
| glutebridge | Glute bridge | glute | bodyweight | | bridge | no load |
| slbridge | Single-leg glute bridge | glute | bodyweight | | bridge | no load, each leg |
| wallsit | Wall sit | quad | bodyweight | knees | wall sit | no load, timed 30-45 sec |
| pushup | Push-up | horizontalPush | bodyweight | wrists | push-up | no load |
| inclinepu | Incline push-up | horizontalPush | bodyweight | wrists | push-up | no load |
| invrow | Inverted row | horizontalPull | bodyweight | | row | no load |
| fevrow | Feet-elevated inverted row | horizontalPull | bodyweight | | row | no load |
| widerow | Wide-grip inverted row | rearDelt | bodyweight | | row | no load |
| uhrow | Underhand inverted row | biceps | bodyweight | | row | no load |
| pikepu | Pike push-up | verticalPush | bodyweight | shoulders, wrists | push-up | no load |
| superman | Superman pull | verticalPull | bodyweight | lowerBack | pull | no load |
| dbpullover | Dumbbell pullover | verticalPull | dumbbell, bench | shoulders | pullover | |
| dbrevfly | Dumbbell reverse fly | rearDelt | dumbbell | | fly | |
| machrevfly | Machine reverse fly | rearDelt | machine | | fly | |
| bwlatraise | Bodyweight lateral raise | lateralRaise | bodyweight | shoulders | raise | no load |
| cablelat | Cable lateral raise | lateralRaise | cable | shoulders | raise | each side |
| diamondpu | Diamond push-up | triceps | bodyweight | wrists | push-up | no load |
| benchdip | Bench dip | triceps | bench | shoulders, wrists | dip | no load |
| cablecurl | Cable curl | biceps | cable | | curl | |
| machrow | Chest-supported machine row | horizontalPull | machine | | row | |
| plank | Plank | core | bodyweight | | plank | no load, timed 30-45 sec |
| birddog | Bird dog | core | bodyweight | | bird dog | no load, each side |
| pallof | Cable Pallof press | core | cable | | press | each side |

RepDB ids for the 33 new exercises (all checked: every image URL answers 200). Two-frame unless marked one frame:

`bbsquat` squat · `bbbench` bench-press · `bbohp` ohp · `bbrdl` romanian-deadlift · `bwsquat` bodyweight-squat · `splitsq` split-squat · `bss` bulgarian-split-squat · `bwlunge` bodyweight-reverse-lunge · `bwgm` bodyweight-good-morning · `slrdl` single-leg-romanian-deadlift · `glutebridge` glute-bridge · `slbridge` single-leg-glute-bridge · `wallsit` wall-sit (one frame) · `pushup` push-up · `inclinepu` incline-push-ups · `invrow`, `fevrow`, `widerow`, `uhrow` inverted-row · `pikepu` pike-push-ups · `superman` superman · `dbpullover` db-pullover · `dbrevfly` dumbbell-reverse-fly · `machrevfly` machine-reverse-fly · `bwlatraise` bodyweight-lateral-raise · `cablelat` cable-lateral-raise · `diamondpu` diamond-push-ups · `benchdip` bench-dips · `cablecurl` cable-curl · `machrow` chest-supported-machine-row · `plank` plank (one frame) · `birddog` bird-dog · `pallof` cable-pallof-press

- [ ] **Step 1: Write the failing tests** in `FitLogTests/ExerciseLibraryTests.swift`

```swift
struct ExerciseLibraryTests {
    static let todays = ["gsq", "drdl", "rlunge", "lcurl", "calf", "deadbug", "dbbench", "cablerow", "incdb",
                         "dbrow", "facepull", "pushdown", "dbcurl", "legpress", "hipthrust", "backext", "stepup",
                         "legext", "sideplank", "pulldown", "dbohp", "chestpress", "csrow", "latraise", "hammer", "ohext"]

    @Test func libraryHoldsTodaysExercisesAndTheNewOnes() {
        #expect(ExerciseLibrary.all.count == 59)
        #expect(Set(ExerciseLibrary.all.map(\.id)).count == 59)
        #expect(Array(ExerciseLibrary.all.prefix(26).map(\.id)) == Self.todays)
    }

    @Test func everyExerciseHasAGuideAndAPicture() {
        for ex in ExerciseLibrary.all {
            #expect(exerciseGuides[ex.id] != nil, "missing guide: \(ex.id)")
            #expect(exerciseVisuals[ex.id] != nil, "missing visual: \(ex.id)")
        }
    }

    @Test func timedExercisesHaveAHoldTimeAndNoLoad() {
        for ex in ExerciseLibrary.all {
            #expect(ex.timed == (ex.holdTime != nil), "\(ex.id)")
            if ex.timed { #expect(!ex.load, "\(ex.id)") }
        }
        #expect(ExerciseLibrary.exercise("sideplank")?.holdTime == "20-30 sec")
    }

    @Test func perSideTextIsOneOfThree() {
        for ex in ExerciseLibrary.all {
            #expect([nil, "each leg", "each side", "each"].contains(ex.perSide), "\(ex.id)")
        }
        #expect(ExerciseLibrary.exercise("dbrow")?.perSide == "each")
        #expect(ExerciseLibrary.exercise("deadbug")?.perSide == "each side")
    }

    @Test func equipmentLevelsNest() {
        #expect(Equipment.bodyweight.gear == [.bodyweight])
        #expect(Equipment.home.gear == [.bodyweight, .dumbbell, .bench])
        #expect(Equipment.basicGym.gear == [.bodyweight, .dumbbell, .bench, .machine, .cable])
        #expect(Equipment.fullGym.gear == Set(Gear.allCases))
    }

    @Test func everyMovementHasABodyweightExercise() {
        for m in Movement.allCases {
            #expect(ExerciseLibrary.all.contains { $0.movement == m && $0.gear == [.bodyweight] }, "\(m)")
        }
    }

    @Test func barbellExercisesNeedExperience() {
        let barbell = ExerciseLibrary.all.filter(\.needsExperience).map(\.id)
        #expect(barbell == ["bbsquat", "bbbench", "bbohp", "bbrdl"])
    }

    @Test func todaysExercisesKeepTheirNamesAndFlags() {
        let gsq = ExerciseLibrary.exercise("gsq")
        #expect(gsq?.name == "Goblet squat" && gsq?.load == true && gsq?.timed == false)
        #expect(ExerciseLibrary.exercise("deadbug")?.load == false)
        #expect(ExerciseLibrary.exercise("backext")?.name == "45° back extension")
        #expect(ExerciseLibrary.exercise("dbcurl")?.short == "curl")
        #expect(ExerciseLibrary.exercise("ohext")?.short == "extension")
    }

    @Test func stretchIdsDoNotCollideWithExercises() {
        #expect(Set(ExerciseLibrary.all.map(\.id)).isDisjoint(with: mobilityStretches.map(\.id)))
    }
}
```

In `ExerciseGuideTests`: `everyExerciseHasAGuide` iterates `ExerciseLibrary.all` and expects 59; `stretchIdsDoNotCollideWithExerciseIds` uses the library. Add:

```swift
    @Test func barbellLiftsNameTheSafetyBars() {
        for id in ["bbsquat", "bbbench"] { #expect(text(id).contains("safety"), "\(id) has no safety cue") }
    }
```

In `ExerciseVisualTests`: `everyExerciseAndStretchHasAVisual` uses the library plus the stretches and expects 63; `tableMatchesTheSpec` expects 63 entries, 56 two-frame, `exerciseVisuals["invrow"] == RepDBVisual(id: "inverted-row", twoFrames: true)`, and the one-frame set `["sideplank", "hipflexor", "hamstring", "tspine", "childpose", "wallsit", "plank"]`.

- [ ] **Step 2: Run them to see them fail**

Run: `xcodegen generate`, then ONE with `ExerciseLibraryTests`.
Expected: build failure, `cannot find 'ExerciseLibrary' in scope`.

- [ ] **Step 3: Implement the library, the 33 visuals and the 33 guides**

`FitLog/ExerciseLibrary.swift` as in Interfaces, rows in the table’s order. Visuals as listed. Guides follow the existing ones: 3 to 5 steps, a muscles line, a tip naming the most common mistake, ’ for apostrophes, no em dashes. Write each guide to match its RepDB picture: read that exercise’s description in RepDB’s catalogue, downloaded to the session scratchpad (`gh api repos/RepDB/exercise-dataset/contents/exercises.json` or the raw file), never into the repo. Specifics:
- `bbsquat` and `bbbench`: set the safety bars (or pins) just below the lowest point before the first set, and the word “safety” appears.
- `invrow`, `fevrow`, `widerow`, `uhrow`: under a sturdy table or a bar set about hip height; say how the grip or feet differ (overhand at shoulder width; feet on a chair; wide grip with elbows out; palms facing you).
- `superman`: lie face down, arms overhead; lift chest and arms, pull your elbows down to your ribs while squeezing your shoulder blades, reach back out, lower.
- `benchdip`: hands on a bench or sturdy chair behind you; stop when your upper arms are level with the floor.
- `slrdl`, `splitsq`: no weight at first, dumbbells once it’s steady.

- [ ] **Step 4: Run the tests to see them pass**

Run: ONE with `ExerciseLibraryTests`, then with `ExerciseGuideTests`, then with `ExerciseVisualTests`.
Expected: all pass.

- [ ] **Step 5: Check the new picture URLs**

Run, from the repo root:
```bash
grep -oE 'RepDBVisual\(id: "[a-z0-9-]+", twoFrames: (true|false)\)' FitLog/ExerciseVisuals.swift \
 | sed -E 's/.*id: "([^"]+)", twoFrames: (true|false).*/\1 \2/' | sort -u \
 | while read id two; do for f in $([ "$two" = true ] && echo "start peak" || echo main); do
     curl -s -o /dev/null -w "%{http_code} $id-$f\n" "https://exercise-dataset.com/images/flat/$id-$f.webp"; done; done \
 | grep -v '^200' || echo "all URLs OK"
```
Expected: `all URLs OK`.

- [ ] **Step 6: TEST, then commit**

Expected: `** TEST SUCCEEDED **`.
```bash
git add FitLog/ExerciseLibrary.swift FitLog/ExerciseGuides.swift FitLog/ExerciseVisuals.swift FitLogTests/ExerciseLibraryTests.swift FitLogTests/ExerciseGuideTests.swift FitLogTests/ExerciseVisualTests.swift FitLog.xcodeproj
git commit -m "feat: tagged exercise library with 33 new exercises, guides and pictures"
```

---

### Task 2: Templates and the training builder

**Files:**
- Create: `FitLog/TrainingTemplates.swift`, `FitLog/TrainingPlan.swift`, `FitLog/TrainingBuilder.swift`, `FitLogTests/LegacyTrainingFixture.swift`, `FitLogTests/TrainingBuilderTests.swift`
- Modify: `FitLog/Plan.swift` (`Exercise`, `TrainingSession`, `SessionKind`)

**Interfaces:**
- Consumes: Task 1’s `ExerciseLibrary`, `Movement`, `Equipment.gear`; `TrainingAnswers` (`SetupAnswers.swift`); the lenient decoding helpers (`lenient`, `lenientList`, `lenientInt`, `lenientText`, `clampText`).
- Produces:
  ```swift
  // Plan.swift: these three become nonisolated and Sendable; Exercise and TrainingSession also Equatable.
  nonisolated enum SessionKind: Equatable, Sendable { case lift, walk, cardio, rest }
  nonisolated struct Exercise: Identifiable, Equatable, Sendable {
      let id: String; let name: String; let sets: Int; let reps: String; let rest: String
      var load: Bool = true
      var timed: Bool = false
      /// The plan slot this came from; nil for a frozen day's record without one.
      var slot: String? = nil
  }
  nonisolated struct TrainingSession: Equatable, Sendable { let key: String; let name: String; let kind: SessionKind; var exercises: [Exercise] = [] }

  // TrainingTemplates.swift
  nonisolated enum SlotRole: String, Equatable, Sendable { case main, second, small, core }
  nonisolated struct SlotPart: Equatable, Sendable { let movement: Movement; let preferred: [String] }
  nonisolated struct SlotTemplate: Equatable, Sendable {
      let role: SlotRole
      let parts: [SlotPart]        // two for a superset
      let sets: Int
      let reps: String
      let rest: String
  }
  nonisolated struct SessionTemplate: Equatable, Sendable { let key: String; let name: String; let slots: [SlotTemplate]; let extra: SlotTemplate }
  nonisolated enum TrainingTemplates {
      static let all: [SessionTemplate]                     // lowerA, upperA, lowerB, upperB, fullA, fullB, fullC
      static func template(_ key: String) -> SessionTemplate?
      static func split(days: Int) -> [String]
      /// Template names, plus "Rest day: walk and mobility", "Zone 2 cardio, 30 to 40 min", "Full rest"; unknown keys "Training session".
      static func name(_ key: String) -> String
      /// .walk, .cardio, .rest for those keys; .lift for template keys; nil for unknown keys.
      static func kind(_ key: String) -> SessionKind?
  }

  // TrainingPlan.swift
  nonisolated struct PlannedSlot: Codable, Equatable, Sendable {
      var id: String               // "<session key>-<n>", superset halves "<n>a" and "<n>b"
      var movement: Movement
      var sets: Int
      var reps: String             // without the per-side text
      var rest: String             // the slot's rest; a superset's first half shows the partner line instead
      var suggested: String        // the exercise the rules picked
      var swap: String?            // the person's choice
      var pairedWithNext: Bool     // the first half of a superset
      var exercise: String { get } // swap ?? suggested
  }
  nonisolated struct PlannedSession: Codable, Equatable, Sendable { var key: String; var slots: [PlannedSlot] }
  nonisolated struct TrainingPlan: Codable, Equatable, Sendable {
      var version: Int
      var answers: TrainingAnswers
      /// Monday first: index 0 is Monday, 6 is Sunday.
      var week: [String]
      var sessions: [PlannedSession]
      /// 7 week entries, each a known key, and every lift key in the week has a session.
      var isUsable: Bool { get }
  }
  nonisolated extension TrainingAnswers { static let legacy: TrainingAnswers }  // days 4, weekdays [1, 2, 4, 5], 60, .basicGym, .new, []

  // TrainingBuilder.swift
  nonisolated enum TrainingBuilder {
      static func build(_ answers: TrainingAnswers) -> TrainingPlan
      static func fits(_ exercise: LibraryExercise, _ answers: TrainingAnswers) -> Bool
      static func slots(for template: SessionTemplate, minutes: Int) -> [SlotTemplate]
      static func week(weekdays: [Int], split: [String]) -> [String]
      /// The session as shown. A template key the plan lacks is built from the plan's answers; walk, cardio and rest
      /// have no exercises; an unknown key gives an empty .rest session named "Training session".
      static func session(_ key: String, in plan: TrainingPlan) -> TrainingSession
      static func swapOptions(_ plan: TrainingPlan, sessionKey: String, slotId: String) -> [String]
      static func swapped(_ plan: TrainingPlan, sessionKey: String, slotId: String, to exerciseId: String?) -> TrainingPlan
      /// Keys on the 2nd and 4th training days of the week, in week order.
      static func intervalSessions(_ plan: TrainingPlan) -> [String]
      static func hasFinisher(minutes: Int) -> Bool
  }
  ```

**Rules** (`TrainingBuilder`):
- `fits`: `exercise.gear ⊆ answers.equipment.gear`, no joint in `answers.soreSpots`, and `!needsExperience || answers.experience == .experienced`.
- Filling a part: the first `preferred` id that fits and isn’t already in the session; else the first library exercise of the part’s movement, in library order, that fits and isn’t in the session; else the part is dropped. A superset with one part dropped leaves the other as a plain slot with the slot’s rest.
- `slots(for:minutes:)`: 60 is `slots` as written; 45 drops the last; 75 puts `extra` just before the last.
- Slot ids number the positions of `slots(for:minutes:)` from 1, so a dropped slot leaves a gap and ids stay stable.
- Shown exercise: name, load and timed from the library (an id the library lacks shows the id as the name, load true, timed false); sets from the slot; reps are the exercise’s `holdTime` if timed, else the slot’s reps, then `" " + perSide` when set; rest is `"Superset with the \(partner.short)"` on a first half (partner is the next slot’s exercise; an unknown partner reads “the next exercise”), `"\(rest) after both"` on a second half, else the slot’s rest; `slot` is the slot id.
- `week`: training days (weekdays 1 = Monday … 7 = Sunday, sorted) take the split’s keys in order. Of the free days, the nearest free day before the first training day, wrapping round, is `rest`; the latest other free day (Monday to Sunday order) is `cardio`; the rest are `walk`.
- `swapOptions`: library exercises with the slot’s movement that fit the plan’s answers and aren’t shown anywhere in that session, in library order. When the slot has a swap, the suggested exercise is left out (it has its own “Use the suggested exercise” row).
- `swapped`: sets the slot’s `swap`; passing the suggested id or nil clears it.
- `hasFinisher`: minutes 60 or 75.

**Templates** (sets × reps · rest · preferred). Session names: `lowerA` “Lower A: squat focus”, `upperA` “Upper A: horizontal push and pull”, `lowerB` “Lower B: hip and glute focus”, `upperB` “Upper B: vertical push and pull”, `fullA` “Full body A: squat and push”, `fullB` “Full body B: hinge and press”, `fullC` “Full body C: legs and pull”. Splits: 2 days fullA fullB; 3 fullA fullB fullC; 4 lowerA upperA lowerB upperB; 5 lowerA upperA lowerB upperB fullA.

```
lowerA  1 main   squat           3 × 8-10      Rest 2 min    bbsquat, gsq, bwsquat
        2 second hinge           3 × 10-12     Rest 90 sec   drdl, bwgm
        3 small  lunge           2 × 8         Rest 90 sec   rlunge, bwlunge
        4 small  hamstring       2 × 12-15     Rest 60 sec   lcurl, slrdl
        5 small  calf            2 × 12-15     Rest 60 sec   calf
        6 core   core            3 × 8         Rest 45 sec   deadbug
        extra    quad            2 × 12-15     Rest 60 sec   legext, wallsit
upperA  1 main   horizontalPush  3 × 8-10      Rest 2 min    bbbench, dbbench, pushup
        2 second horizontalPull  3 × 10-12     Rest 90 sec   cablerow, csrow, invrow
        3 small  horizontalPush  2 × 10-12     Rest 90 sec   incdb, inclinepu
        4 small  horizontalPull  2 × 10        Rest 60 sec   dbrow, fevrow
        5 small  rearDelt        2 × 15        Rest 60 sec   facepull, dbrevfly, widerow
        6 small  triceps + biceps 2 × 12       Rest 60 sec   pushdown, ohext, diamondpu + dbcurl, cablecurl, uhrow
        extra    lateralRaise    2 × 12-15     Rest 60 sec   latraise, bwlatraise
lowerB  1 main   squat           3 × 10-12     Rest 2 min    legpress, gsq, bwsquat
        2 second glute           3 × 10-12     Rest 90 sec   hipthrust, slbridge, glutebridge
        3 second hinge           3 × 12        Rest 90 sec   backext, drdl, bwgm
        4 small  lunge           2 × 10        Rest 90 sec   stepup, bss, splitsq
        5 small  quad            2 × 12-15     Rest 60 sec   legext, wallsit
        6 core   core            3 × 20-30 sec Rest 45 sec   sideplank
        extra    hamstring       2 × 12-15     Rest 60 sec   lcurl, slrdl
upperB  1 main   verticalPull    3 × 8-10      Rest 2 min    pulldown, dbpullover, superman
        2 second verticalPush    3 × 8-10      Rest 2 min    bbohp, dbohp, pikepu
        3 small  horizontalPush  2 × 10-12     Rest 90 sec   chestpress, pushup
        4 small  horizontalPull  2 × 10-12     Rest 90 sec   csrow, invrow
        5 small  lateralRaise    2 × 12-15     Rest 60 sec   latraise, bwlatraise
        6 small  biceps + triceps 2 × 12       Rest 60 sec   hammer, cablecurl, uhrow + ohext, pushdown, diamondpu
        extra    rearDelt        2 × 15        Rest 60 sec   facepull, dbrevfly, widerow
fullA   1 main   squat           3 × 8-10      Rest 2 min    bbsquat, gsq, bwsquat
        2 second horizontalPush  3 × 8-10      Rest 2 min    bbbench, dbbench, pushup
        3 second horizontalPull  3 × 10-12     Rest 90 sec   cablerow, csrow, invrow
        4 small  hinge           2 × 10-12     Rest 90 sec   drdl, bwgm
        5 small  calf            2 × 12-15     Rest 60 sec   calf
        6 core   core            3 × 8         Rest 45 sec   deadbug
        extra    lateralRaise    2 × 12-15     Rest 60 sec   latraise, bwlatraise
fullB   1 main   hinge           3 × 8-10      Rest 2 min    bbrdl, drdl, bwgm
        2 second verticalPush    3 × 8-10      Rest 2 min    bbohp, dbohp, pikepu
        3 second verticalPull    3 × 10-12     Rest 90 sec   pulldown, dbpullover, superman
        4 small  lunge           2 × 8         Rest 90 sec   rlunge, bwlunge
        5 small  glute           2 × 10-12     Rest 90 sec   hipthrust, glutebridge
        6 core   core            3 × 20-30 sec Rest 45 sec   sideplank
        extra    biceps + triceps 2 × 12       Rest 60 sec   dbcurl, cablecurl, uhrow + pushdown, ohext, diamondpu
fullC   1 main   squat           3 × 10-12     Rest 2 min    legpress, gsq, bwsquat
        2 second horizontalPush  3 × 10-12     Rest 90 sec   chestpress, incdb, inclinepu
        3 second horizontalPull  3 × 10-12     Rest 90 sec   machrow, dbrow, invrow
        4 small  hamstring       2 × 12-15     Rest 60 sec   lcurl, slrdl
        5 small  rearDelt        2 × 15        Rest 60 sec   facepull, dbrevfly, widerow
        6 core   core            3 × 30-45 sec Rest 45 sec   plank
        extra    calf            2 × 12-15     Rest 60 sec   calf
```

**`TrainingPlan` decoding** (lenient, like `PlanSetup`): `version` 1…1,000,000, default 1; `answers` default `.legacy`; `week` a list of strings (kept as read; `isUsable` judges it); `sessions` via `lenientList`. `PlannedSession`: `key` required, `slots` via `lenientList`. `PlannedSlot` throws (and so is dropped) without a non-empty `id`, a known `movement` or a non-empty `suggested`; `sets` 1…10, default 2; `reps`, `rest`, `id`, `suggested`, `swap` capped at 40 characters; `pairedWithNext` default false.

- [ ] **Step 1: Write the fixture and the failing tests**

`FitLogTests/LegacyTrainingFixture.swift`: `enum LegacyTraining` with `static let sessions: [TrainingSession]`, the four lift entries copied verbatim from `FitLog/Plan.swift:129-162` (the reference the builder must reproduce), and `static let weekMondayFirst = ["lowerA", "upperA", "walk", "lowerB", "upperB", "cardio", "rest"]`.

`FitLogTests/TrainingBuilderTests.swift`:

```swift
private struct Row: Equatable {
    let id, name: String; let sets: Int; let reps, rest: String; let load, timed: Bool
    init(_ e: Exercise) { id = e.id; name = e.name; sets = e.sets; reps = e.reps; rest = e.rest; load = e.load; timed = e.timed }
}

private func answers(_ days: Int, _ eq: Equipment = .basicGym, _ exp: Experience = .new,
                     minutes: Int = 60, sore: [SoreSpot] = []) -> TrainingAnswers {
    TrainingAnswers(days: days, weekdays: TrainingAnswers.defaultWeekdays(days), minutes: minutes,
                    equipment: eq, experience: exp, soreSpots: sore)
}

private func ids(_ key: String, _ plan: TrainingPlan) -> [String] { TrainingBuilder.session(key, in: plan).exercises.map(\.id) }

struct TrainingBuilderTests {
    @Test func legacyAnswersAreTheOwnerLikeOnes() {
        #expect(TrainingAnswers.legacy == answers(4))
        #expect(TrainingAnswers.legacy.weekdays == [1, 2, 4, 5])
    }

    @Test func ownerLikeAnswersReproduceTodaysSessions() {
        let plan = TrainingBuilder.build(.legacy)
        for legacy in LegacyTraining.sessions {
            let built = TrainingBuilder.session(legacy.key, in: plan)
            #expect(built.name == legacy.name)
            #expect(built.kind == .lift)
            #expect(built.exercises.map(Row.init) == legacy.exercises.map(Row.init), "\(legacy.key)")
        }
    }

    @Test func ownerLikeAnswersReproduceTodaysWeek() {
        #expect(TrainingBuilder.build(.legacy).week == LegacyTraining.weekMondayFirst)
    }

    @Test func splitsByDays() {
        #expect(TrainingTemplates.split(days: 2) == ["fullA", "fullB"])
        #expect(TrainingTemplates.split(days: 3) == ["fullA", "fullB", "fullC"])
        #expect(TrainingTemplates.split(days: 4) == ["lowerA", "upperA", "lowerB", "upperB"])
        #expect(TrainingTemplates.split(days: 5) == ["lowerA", "upperA", "lowerB", "upperB", "fullA"])
    }

    @Test func everyEquipmentLevelFillsEverySlot() throws {
        for eq in Equipment.allCases { for exp in Experience.allCases { for days in 2...5 { for minutes in [45, 60, 75] {
            let plan = TrainingBuilder.build(answers(days, eq, exp, minutes: minutes))
            for key in TrainingTemplates.split(days: days) {
                let template = try #require(TrainingTemplates.template(key))
                let expected = TrainingBuilder.slots(for: template, minutes: minutes).reduce(0) { $0 + $1.parts.count }
                let shown = ids(key, plan)
                #expect(shown.count == expected, "\(eq) \(exp) \(days) days \(minutes) min \(key): \(shown)")
                #expect(Set(shown).count == shown.count, "repeat in \(key)")
            }
        } } } }
    }

    @Test func soreSpotsNeverLoadThatJoint() throws {
        let subsets = (0..<16).map { mask in SoreSpot.allCases.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element) }
        for sore in subsets { for eq in Equipment.allCases { for days in 2...5 {
            let a = answers(days, eq, .experienced, sore: sore)
            let plan = TrainingBuilder.build(a)
            #expect(plan.week.filter { TrainingTemplates.kind($0) == .lift }.count == days)
            for key in TrainingTemplates.split(days: days) {
                let shown = TrainingBuilder.session(key, in: plan).exercises
                #expect(!shown.isEmpty, "\(sore) \(eq) \(key) is empty")
                for e in shown {
                    let ex = try #require(ExerciseLibrary.exercise(e.id))
                    #expect(ex.joints.isDisjoint(with: sore), "\(e.id) loads \(sore)")
                }
            }
        } } }
    }

    @Test func barbellLiftsOnlyForExperiencedFullGym() {
        let exp = TrainingBuilder.build(answers(4, .fullGym, .experienced))
        #expect(ids("lowerA", exp).first == "bbsquat")
        #expect(ids("upperA", exp).first == "bbbench")
        #expect(ids("upperB", exp)[1] == "bbohp")
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, .fullGym, .new))).first == "gsq")
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, .basicGym, .experienced))).first == "gsq")
    }

    @Test func minutesChangeTheSlotCount() {
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, minutes: 45))) == ["gsq", "drdl", "rlunge", "lcurl", "calf"])
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, minutes: 75))) == ["gsq", "drdl", "rlunge", "lcurl", "calf", "legext", "deadbug"])
        #expect(ids("upperA", TrainingBuilder.build(answers(4, minutes: 45))) == ["dbbench", "cablerow", "incdb", "dbrow", "facepull"])
        #expect(ids("upperA", TrainingBuilder.build(answers(4, minutes: 75))) ==
                ["dbbench", "cablerow", "incdb", "dbrow", "facepull", "latraise", "pushdown", "dbcurl"])
    }

    @Test func weekPutsSessionsOnThePickedDays() {
        let full3 = TrainingTemplates.split(days: 3)
        #expect(TrainingBuilder.week(weekdays: [1, 3, 5], split: full3) == ["fullA", "walk", "fullB", "walk", "fullC", "cardio", "rest"])
        #expect(TrainingBuilder.week(weekdays: [1, 4], split: ["fullA", "fullB"]) == ["fullA", "walk", "walk", "fullB", "walk", "cardio", "rest"])
        #expect(TrainingBuilder.week(weekdays: [2, 4], split: ["fullA", "fullB"]) == ["rest", "fullA", "walk", "fullB", "walk", "walk", "cardio"])
        let five = TrainingTemplates.split(days: 5)
        #expect(TrainingBuilder.week(weekdays: [1, 2, 3, 5, 6], split: five) == ["lowerA", "upperA", "lowerB", "cardio", "upperB", "fullA", "rest"])
        // Sunday trains, so the rest day wraps back to Thursday.
        #expect(TrainingBuilder.week(weekdays: [1, 3, 5, 6, 7], split: five) == ["lowerA", "cardio", "upperA", "rest", "lowerB", "upperB", "fullA"])
    }

    @Test func intervalsOnTheSecondAndFourthTrainingDays() {
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(.legacy)) == ["upperA", "upperB"])
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(answers(2))) == ["fullB"])
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(answers(3))) == ["fullB"])
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(answers(5))) == ["upperA", "upperB"])
    }

    @Test func finisherOnlyOnSixtyAndSeventyFiveMinuteDays() {
        #expect(!TrainingBuilder.hasFinisher(minutes: 45))
        #expect(TrainingBuilder.hasFinisher(minutes: 60))
        #expect(TrainingBuilder.hasFinisher(minutes: 75))
    }

    @Test func swapOptionsShareTheMovementAndFit() {
        let plan = TrainingBuilder.build(.legacy)
        #expect(TrainingBuilder.swapOptions(plan, sessionKey: "lowerA", slotId: "lowerA-1") == ["legpress", "bwsquat"])
        var sore = TrainingAnswers.legacy
        sore.soreSpots = [.wrists]
        #expect(TrainingBuilder.swapOptions(TrainingBuilder.build(sore), sessionKey: "upperB", slotId: "upperB-3") == ["dbbench", "incdb"])
    }

    @Test func swapKeepsTheSlotsPrescription() {
        let plan = TrainingBuilder.swapped(TrainingBuilder.build(.legacy), sessionKey: "lowerA", slotId: "lowerA-3", to: "bwlunge")
        let e = TrainingBuilder.session("lowerA", in: plan).exercises[2]
        #expect(Row(e) == Row(Exercise(id: "bwlunge", name: "Bodyweight reverse lunge", sets: 2, reps: "8 each leg",
                                       rest: "Rest 90 sec", load: false)))
        #expect(e.slot == "lowerA-3")
        #expect(TrainingBuilder.swapOptions(plan, sessionKey: "lowerA", slotId: "lowerA-3").contains("rlunge") == false)
        let back = TrainingBuilder.swapped(plan, sessionKey: "lowerA", slotId: "lowerA-3", to: "rlunge")
        #expect(back == TrainingBuilder.build(.legacy))
    }

    @Test func supersetRestNamesThePartner() {
        let plan = TrainingBuilder.build(.legacy)
        #expect(TrainingBuilder.session("upperA", in: plan).exercises[5].rest == "Superset with the curl")
        let rowed = TrainingBuilder.swapped(plan, sessionKey: "upperA", slotId: "upperA-6b", to: "uhrow")
        #expect(TrainingBuilder.session("upperA", in: rowed).exercises[5].rest == "Superset with the row")
        #expect(TrainingBuilder.session("upperA", in: rowed).exercises[6].rest == "Rest 60 sec after both")
    }

    @Test func timedExercisesShowTheirHoldTime() {
        let plan = TrainingBuilder.swapped(TrainingBuilder.build(.legacy), sessionKey: "lowerA", slotId: "lowerA-6", to: "plank")
        let e = TrainingBuilder.session("lowerA", in: plan).exercises[5]
        #expect(e.reps == "30-45 sec" && e.timed && !e.load)
    }

    @Test func unknownExerciseInAPlanShowsItsId() {
        var plan = TrainingBuilder.build(.legacy)
        plan.sessions[0].slots[0].suggested = "zz-future"
        let e = TrainingBuilder.session("lowerA", in: plan).exercises[0]
        #expect(e.name == "zz-future" && e.load && !e.timed)
        #expect(TrainingBuilder.session("zzKey", in: plan) == TrainingSession(key: "zzKey", name: "Training session", kind: .rest))
    }

    @Test func aTemplateKeyThePlanLacksIsBuiltFromItsAnswers() {
        let plan = TrainingBuilder.build(answers(3))
        #expect(ids("lowerA", plan) == ids("lowerA", TrainingBuilder.build(.legacy)))
    }

    @Test func trainingPlanRoundTripsAndDecodesLeniently() throws {
        let plan = TrainingBuilder.build(.legacy)
        #expect(try JSONDecoder().decode(TrainingPlan.self, from: JSONEncoder().encode(plan)) == plan)
        let json = #"{"version":"x","week":["lowerA"],"sessions":[{"key":"lowerA","slots":[{"id":"s1","movement":"squat","suggested":"gsq","sets":99,"reps":"\#(String(repeating: "r", count: 60))"},{"id":"s2","movement":"nope","suggested":"gsq"},{"movement":"squat","suggested":"gsq"},7]}]}"#
        let damaged = try JSONDecoder().decode(TrainingPlan.self, from: Data(json.utf8))
        #expect(damaged.version == 1 && damaged.answers == .legacy)
        #expect(damaged.sessions[0].slots.map(\.id) == ["s1"])
        #expect(damaged.sessions[0].slots[0].sets == 2)
        #expect(damaged.sessions[0].slots[0].reps.count == 40)
        #expect(!damaged.isUsable)
        #expect(plan.isUsable)
    }
}
```

- [ ] **Step 2: Run them to see them fail**

Run: `xcodegen generate`, then ONE with `TrainingBuilderTests`.
Expected: build failure, `cannot find 'TrainingBuilder' in scope`.

- [ ] **Step 3: Implement** `TrainingTemplates.swift`, `TrainingPlan.swift`, `TrainingBuilder.swift` and the `Plan.swift` type changes, following the rules and templates above. Nothing else reads them yet.

- [ ] **Step 4: Run the tests to see them pass**

Run: ONE with `TrainingBuilderTests`.
Expected: all pass. If `ownerLikeAnswersReproduceTodaysSessions` fails, fix the library or templates, never the fixture.

- [ ] **Step 5: TEST, BUILDS, commit**

```bash
git add FitLog/TrainingTemplates.swift FitLog/TrainingPlan.swift FitLog/TrainingBuilder.swift FitLog/Plan.swift FitLogTests/LegacyTrainingFixture.swift FitLogTests/TrainingBuilderTests.swift FitLog.xcodeproj
git commit -m "feat: session templates and the rules-based training builder"
```

---

### Task 3: The plan holds its training, and it syncs

**Files:**
- Modify: `FitLog/PersonalPlan.swift`, `FitLog/PlanRules.swift`, `FitLog/Plan.swift` (`DayKit.phase` unchanged; nothing else yet), `FitLog/Sync/Firestore.swift`, `FitLog/Sync/SyncEngine.swift`, `FitLog/Account/PlanSheet.swift:49`, `FitLog/ProgressScreen.swift:52,166,221`
- Test: `FitLogTests/PersonalPlanTests.swift`, `FitLogTests/FirestoreTests.swift`, `FitLogTests/SyncTests.swift`, `FitLogTests/TestPeople.swift`

**Interfaces:**
- Consumes: Task 2’s `TrainingPlan`, `TrainingBuilder`, `TrainingAnswers.legacy`.
- Produces:
  ```swift
  nonisolated struct PersonalPlan: Equatable, Sendable {
      var numbers: PlanNumbers
      var setup: PlanSetup?
      /// nil: built from the answers when read (a legacy plan uses TrainingAnswers.legacy).
      var training: TrainingPlan?
      // memberwise init(numbers:setup:training:) with NO default for training, so every call site chooses
      var trainingAnswers: TrainingAnswers { get }   // setup?.answers.training ?? training?.answers ?? .legacy
      var trainingPlan: TrainingPlan { get }         // training when usable, else TrainingBuilder.build(trainingAnswers)
      func plannedSession(_ key: String) -> String   // the week entry for key's weekday
      func session(_ key: String) -> TrainingSession // TrainingBuilder.session(key, in: trainingPlan)
      var intervalSessions: [String] { get }
      func withNumbers(_ numbers: PlanNumbers) -> PersonalPlan   // keeps setup and training
      func withTraining(_ answers: TrainingAnswers) -> PersonalPlan // new training built; setup.answers.training updated when present
  }
  nonisolated struct RemoteProfile { var plan: PlanNumbers; var setup: PlanSetup? = nil; var training: TrainingPlan? = nil; var updatedAt: Date }
  ```
  `phases`: a legacy plan is `PhaseRules(weeks: 26, learns: trainingAnswers.experience == .new, isLegacy: true)`; a personal plan learns from `trainingAnswers.experience`. `makePlan` sets `training: TrainingBuilder.build(answers.training)`. `RemoteProfile.personalPlan` carries `training`; `training` decodes leniently like `setup` and is in the cache’s coding keys. Firestore: `saveProfile` writes `trainingJson` (a JSON string) when `training` is set; `fetchProfile` reads it like `setupJson` (a failure logs without content and leaves `training` nil). `SyncEngine.savePlan` puts `plan.training` in the profile. Adjust numbers in `PlanSheet` and the adjustment card’s sheet in `ProgressScreen` save `currentPlan.withNumbers(numbers)`, so a swap or a built week is never dropped (the card’s sheet value keeps the whole plan instead of `setup`).

- [ ] **Step 1: Write the failing tests**

In `TestPeople.swift` add:
```swift
    static func legacy(start: String = "2027-01-04") -> PersonalPlan {
        var n = PlanNumbers.placeholders
        n.startKey = start
        return .legacy(n)
    }
```

In `PersonalPlanTests` (the three existing `PersonalPlan(numbers:setup:)` calls gain `training: nil`):
```swift
    @Test func legacyPlanResolvesTheOwnerLikeTraining() {
        #expect(People.legacy().training == nil)
        #expect(People.legacy().trainingPlan == TrainingBuilder.build(.legacy))
    }

    @Test func makePlanBuildsTheTrainingFromTheAnswers() {
        #expect(People.planA().training == TrainingBuilder.build(People.training(days: 4)))
        #expect(People.planB().trainingPlan.week.filter { TrainingTemplates.kind($0) == .lift }.count == 2)
    }

    @Test func aPlanWithoutStoredTrainingBuildsItFromTheAnswers() {
        var p = People.planB()
        p.training = nil
        #expect(p.trainingPlan == TrainingBuilder.build(p.setup!.answers.training))
    }

    @Test func unusableStoredTrainingRebuilds() {
        var p = People.planA()
        p.training = TrainingPlan(version: 1, answers: .legacy, week: ["lowerA"], sessions: [])
        #expect(p.trainingPlan == TrainingBuilder.build(p.trainingAnswers))
    }

    @Test func plannedSessionFollowsTheWeek() {
        #expect(People.legacy().plannedSession("2027-01-04") == "lowerA")   // a Monday
        #expect(People.legacy().plannedSession("2027-01-06") == "walk")     // Wednesday
        #expect(People.legacy().plannedSession("2027-01-10") == "rest")     // Sunday
        #expect(People.planB().plannedSession("2027-01-04") == "fullA")
    }

    @Test func phasesLearnFromTheTrainingAnswers() {
        var exp = TrainingAnswers.legacy
        exp.experience = .experienced
        let legacy = People.legacy().withTraining(exp)
        #expect(legacy.isLegacy)
        #expect(legacy.phases.phase(1) == .build)
        #expect(legacy.phases.isDeload(13) && !legacy.phases.isDeload(26))
        #expect(People.legacy().phases.phase(1) == .learn)
    }

    @Test func withNumbersKeepsSetupAndTraining() {
        let p = People.planA().withTraining(People.training(days: 3))
        var n = p.numbers
        n.kcal -= 100
        let q = p.withNumbers(n)
        #expect(q.numbers.kcal == p.numbers.kcal - 100 && q.setup == p.setup && q.training == p.training)
    }

    @Test func withTrainingRebuildsTrainingOnly() {
        let p = People.planA()
        let q = p.withTraining(People.training(days: 2))
        #expect(q.numbers == p.numbers && q.setup?.timeline == p.setup?.timeline)
        #expect(q.setup?.answers.training == People.training(days: 2))
        #expect(q.training == TrainingBuilder.build(People.training(days: 2)))
    }
```

In `FirestoreTests`, mirror the `setupJson` tests (`profileDoc(setupJson:)` and the save test near line 199):
- `savesTrainingAsAJsonString`: `saveProfile` with `training: TrainingBuilder.build(.legacy)` writes `fields["trainingJson"]["stringValue"]` that decodes back to the same plan; without training, no `trainingJson` field.
- `readsTrainingJson`: a profile document with a valid `trainingJson` gives that training.
- `damagedTrainingJsonKeepsThePlan`: `trainingJson` of `"not json"` gives `training == nil` with `plan` and `setup` as stored.

In `SyncTests`: `profileCacheKeepsTraining` (a saved plan with training reads back from the cache file with the same training), and a `RemoteProfile` JSON whose `"training"` is `7` decodes with `training == nil` and the plan numbers intact.

- [ ] **Step 2: Run them to see them fail**

Run: ONE with `PersonalPlanTests`.
Expected: build failure on `training` / `trainingPlan`.

- [ ] **Step 3: Implement** as in Interfaces. Removing the default from the memberwise `training` makes the compiler list every call site: app sites pass `training` through (or use `withNumbers`); test sites pass `training: nil` unless the test is about training.

- [ ] **Step 4: Run the tests to see them pass**

Run: ONE with `PersonalPlanTests`, `FirestoreTests`, `SyncTests`.
Expected: all pass.

- [ ] **Step 5: TEST, BUILDS, commit**

```bash
git add FitLog/PersonalPlan.swift FitLog/PlanRules.swift FitLog/Sync/Firestore.swift FitLog/Sync/SyncEngine.swift FitLog/Account/PlanSheet.swift FitLog/ProgressScreen.swift FitLogTests/PersonalPlanTests.swift FitLogTests/FirestoreTests.swift FitLogTests/SyncTests.swift FitLogTests/TestPeople.swift
git commit -m "feat: the personal plan holds its training and syncs it as trainingJson"
```

---

### Task 4: Each logged day keeps its workout

**Files:**
- Create: `FitLog/DayTraining.swift`, `FitLogTests/DayTrainingTests.swift`
- Modify: `FitLog/Models.swift` (`Workout`), `FitLog/Store.swift`, `FitLog/Stats.swift`, `FitLog/Account/Session.swift` (store wiring, `savePlan`)
- Test: `FitLogTests/StoreTests.swift`, `FitLogTests/SessionTests.swift`, `FitLogTests/StatsTests.swift`

**Interfaces:**
- Consumes: Task 3’s `PersonalPlan.trainingPlan`, `plannedSession`, `session`, `phases`, `week(_:)`; `DayKit.setCount`.
- Produces:
  ```swift
  nonisolated struct LoggedExercise: Codable, Equatable, Sendable {
      var id: String; var sets: Int; var reps: String; var rest: String
      var slot: String?
  }
  // Workout gains: var exercises: [LoggedExercise]? = nil   (key "exercises")

  struct ShownExercise: Equatable { let exercise: Exercise; let setCount: Int }   // exercise.slot carries the slot id
  struct ShownWorkout: Equatable { let sessionKey: String; let name: String; let kind: SessionKind; let exercises: [ShownExercise]; let frozen: Bool }

  enum DayTraining {   // plain enum, like Stats
      static func hasTrainingData(_ w: Workout) -> Bool
      static func shown(_ day: DayLog, plan: PersonalPlan) -> ShownWorkout
      static func shown(_ day: DayLog, plan: PersonalPlan, training: TrainingPlan) -> ShownWorkout  // loops pass trainingPlan once
      static func stamped(_ day: DayLog, plan: PersonalPlan) -> DayLog
      static func restamped(_ day: DayLog, plan: PersonalPlan) -> DayLog
  }

  // Store
  var planProvider: () -> PersonalPlan          // default { Plan.current }; Session sets { planBox.current }
  func freezeTraining(with plan: PersonalPlan)  // stamps, through update, every day with training data and no record
  func restamp(from key: String, plan: PersonalPlan) // DayTraining.restamped on days >= key that have a record, through update

  // Stats: these take the plan
  static func workoutsDone(_ days: [String: DayLog], through key: String, plan: PersonalPlan) -> Int
  static func exercisesDone(_ day: DayLog, plan: PersonalPlan) -> (done: Int, total: Int)
  static func isLiftDay(_ day: DayLog, plan: PersonalPlan, training: TrainingPlan) -> Bool
  ```

**Rules:**
- `hasTrainingData`: any set entry with a weight or reps, `done`, `cardioMin` set, or `mobility`.
- `Workout.exercises` decoding: a present list decodes element by element (`LenientValue`), dropping elements without a non-empty `id`; a missing, null or wrong-typed value is nil. `sets` through `sane(_, 0...10)`, default 0; `reps`, `rest`, `id`, `slot` capped at 40 characters (wrong types read as empty, `slot` as nil). Encoding leaves the key out when nil.
- `shown`: the session key is `day.workout.session ?? plan.plannedSession(day.date)`.
  - With a record (`frozen: true`): one `ShownExercise` per entry. Name, load and timed come from the library; an unknown id shows the id as the name, load true, timed false. `sets` and `setCount` are the entry’s sets; reps, rest and slot as recorded. `name` and `kind` come from `TrainingTemplates`; an unknown key reads “Training session”, kind `.lift` when the record has entries, else `.rest`.
  - Without one (`frozen: false`): `plan.session(key)`. Its exercises have `setCount = DayKit.setCount(sets, index:, phase: plan.phases.phase(plan.week(day.date)))`.
- `stamped`: only when `hasTrainingData` and no record. It sets `session` to the shown key and `exercises` to the shown exercises (id, setCount, reps, rest, slot). Other days are returned unchanged.
- `restamped`: for a day with a record whose session key is a lift session in `plan.trainingPlan.week`, the record becomes the new plan’s shown exercises (logged sets are kept in `sets`). Any other day is unchanged.
- `Store.update` applies `DayTraining.stamped(_, plan: planProvider())` after the change, so the first set, the done toggle, cardio minutes or mobility stamps the day.
- `Session` sets `store.planProvider = { [box] in box.current }` when it makes the store. `savePlan(_:)`:
  1. If `plan.trainingPlan != currentPlan.trainingPlan`, call `store.freezeTraining(with: currentPlan)` before `planBox.set`.
  2. After `planBox.set`, call `store.restamp(from: deps.today(), plan:)`.
- `Stats.workoutsDone`, `exercisesDone` and the weekly table’s lifts column (`Store.weeklyRows`) use `shown`. A lift day is one whose shown kind is `.lift`. Store forwards `Plan.current`, like the other stats.

- [ ] **Step 1: Write the failing tests** in `FitLogTests/DayTrainingTests.swift`

```swift
struct DayTrainingTests {
    let legacy = People.legacy()   // starts Monday 2027-01-04
    func day(_ key: String, _ change: (inout DayLog) -> Void = { _ in }) -> DayLog {
        var d = DayLog(date: key)
        change(&d)
        return d
    }

    @Test func trainingDataIsSetsDoneCardioOrMobility() {
        #expect(!DayTraining.hasTrainingData(Workout()))
        #expect(!DayTraining.hasTrainingData(Workout(sets: ["gsq": [SetEntry()]])))
        #expect(DayTraining.hasTrainingData(Workout(sets: ["gsq": [SetEntry(w: nil, r: 8)]])))
        #expect(DayTraining.hasTrainingData(Workout(done: true)))
        #expect(DayTraining.hasTrainingData(Workout(cardioMin: 10)))
        #expect(DayTraining.hasTrainingData(Workout(mobility: true)))
    }

    @Test func firstSetStampsTheSessionAndExercises() throws {
        let d = DayTraining.stamped(day("2027-01-04") { $0.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)] }, plan: legacy)
        #expect(d.workout.session == "lowerA")
        let list = try #require(d.workout.exercises)
        #expect(list.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        #expect(list[0] == LoggedExercise(id: "gsq", sets: 2, reps: "8-10", rest: "Rest 2 min", slot: "lowerA-1"))  // week 1 is Learn
    }

    @Test func noTrainingDataNoStamp() {
        let d = day("2027-01-04") { $0.meals["breakfast"] = MealEntry(opt: "A") }
        #expect(DayTraining.stamped(d, plan: legacy) == d)
    }

    @Test func stampKeepsAChosenSession() {
        let d = DayTraining.stamped(day("2027-01-04") { $0.workout.session = "upperB"; $0.workout.done = true }, plan: legacy)
        #expect(d.workout.exercises?.first?.id == "pulldown")
    }

    @Test func frozenDayKeepsItsExercisesAfterThePlanChanges() {
        let d = DayTraining.stamped(day("2027-01-04") { $0.workout.done = true }, plan: legacy)
        let shown = DayTraining.shown(d, plan: People.planB())
        #expect(shown.frozen && shown.sessionKey == "lowerA" && shown.name == "Lower A: squat focus")
        #expect(shown.exercises.map(\.exercise.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        #expect(shown.exercises.map(\.setCount) == [2, 2, 2, 2, 2, 2])
    }

    @Test func anUnstampedDayShowsThePlan() {
        let shown = DayTraining.shown(day("2027-01-25"), plan: legacy)   // week 4, a Monday
        #expect(!shown.frozen && shown.kind == .lift)
        #expect(shown.exercises.first?.setCount == 3 && shown.exercises.first?.exercise.slot == "lowerA-1")
    }

    @Test func unknownIdsShowSafely() {
        let d = day("2027-01-04") {
            $0.workout.session = "zzKey"
            $0.workout.exercises = [LoggedExercise(id: "zz-new", sets: 3, reps: "8", rest: "Rest 60 sec", slot: nil)]
        }
        let shown = DayTraining.shown(d, plan: legacy)
        #expect(shown.name == "Training session" && shown.kind == .lift)
        #expect(shown.exercises[0].exercise.name == "zz-new" && shown.exercises[0].exercise.load)
    }

    @Test func damagedExercisesDecodeSafely() throws {
        let long = String(repeating: "x", count: 80)
        let json = #"{"date":"2027-01-04","workout":{"exercises":[{"id":"gsq","sets":99,"reps":"\#(long)","rest":5},{"sets":2},"junk"]}}"#
        let d = try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
        #expect(d.workout.exercises == [LoggedExercise(id: "gsq", sets: 0, reps: String(repeating: "x", count: 40), rest: "", slot: nil)])
        let wrong = try JSONDecoder().decode(DayLog.self, from: Data(#"{"date":"2027-01-04","workout":{"exercises":"junk"}}"#.utf8))
        #expect(wrong.workout.exercises == nil)
    }

    @Test func restampedTodayShowsTheSwap() {
        let today = DayTraining.stamped(day("2027-01-04") { $0.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)] }, plan: legacy)
        var swapped = legacy
        swapped.training = TrainingBuilder.swapped(legacy.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        let d = DayTraining.restamped(today, plan: swapped)
        #expect(d.workout.exercises?.first?.id == "legpress")
        #expect(d.workout.sets["gsq"] != nil)
    }

    @Test func restampLeavesASessionTheNewPlanLacks() {
        let today = DayTraining.stamped(day("2027-01-05") { $0.workout.done = true }, plan: legacy)   // Tuesday, upperA
        #expect(DayTraining.restamped(today, plan: People.planB()) == today)
    }
}
```

In `StoreTests`:
- `updateStampsWithTheProvidedPlan`: a store with `planProvider = { People.legacy() }`; `setReps` on 2027-01-04 gives a record whose ids are lowerA’s.
- `freezeStampsOnlyUnrecordedTrainingDays`: three days (sets and no record; a record already; food only). `freezeTraining(with: People.legacy())` stamps the first. It leaves the other two equal. `onEdit` fires for the first.

In `SessionTests`, using the existing ready-session helpers and their own `PlanBox`:
- `savingNewTrainingFreezesPastDaysFirst`: legacy plan active; a past day has sets and no record. `savePlan(People.planB())` leaves that day with lowerA’s record.
- `savingTheSameTrainingLeavesDaysAlone`: `savePlan(currentPlan.withNumbers(...))` leaves an unrecorded day unrecorded.

Update `StatsTests` to pass `plan: People.legacy()` (and its `plannedSession` instead of `DayKit.plannedSession`). Add `workoutsDoneUsesTheRecordedSession`: a done day recorded as `walk` doesn’t count, even though the plan says lowerA that weekday.

- [ ] **Step 2: Run them to see them fail**

Run: `xcodegen generate`, then ONE with `DayTrainingTests`.
Expected: build failure, `cannot find 'DayTraining' in scope`.

- [ ] **Step 3: Implement** as in Interfaces and Rules.

- [ ] **Step 4: Run the tests to see them pass**

Run: ONE with `DayTrainingTests`, `StoreTests`, `SessionTests`, `StatsTests`.
Expected: all pass.

- [ ] **Step 5: TEST, BUILDS, commit**

```bash
git add FitLog/DayTraining.swift FitLog/Models.swift FitLog/Store.swift FitLog/Stats.swift FitLog/Account/Session.swift FitLogTests/DayTrainingTests.swift FitLogTests/StoreTests.swift FitLogTests/SessionTests.swift FitLogTests/StatsTests.swift FitLog.xcodeproj
git commit -m "feat: each logged day keeps its workout, frozen before the training changes"
```

---

### Task 5: The Training tab and Your plan read the plan’s training

**Files:**
- Modify: `FitLog/TrainingAndBody.swift`, `FitLog/Plan.swift`, `FitLog/Setup/PlanReviewView.swift`, `FitLog/DayTraining.swift`
- Test: `FitLogTests/DayTrainingTests.swift`, `FitLogTests/StatsTests.swift`

**Interfaces:**
- Consumes: Tasks 2 to 4.
- Produces:
  ```swift
  enum Finisher: Equatable { case zone2, intervals }
  extension DayTraining {
      /// The plan's lift sessions in week order, then walk, cardio, rest; `current` added at the end if missing.
      static func sessionChoices(_ plan: PersonalPlan, current: String) -> [String]
      /// nil on 45-minute plans; intervals in the Push phase on the plan's interval sessions; else zone 2.
      static func finisher(_ plan: PersonalPlan, sessionKey: String, dayKey: String) -> Finisher?
  }
  ```
  `DayKit.plannedSession(_:)` returns `Plan.current.plannedSession(key)`. `sessionList`, `weekdayPlan` and `sessionFor` are deleted. `Copy.trainingHeadline` adds `fullA` “Full body A. Squat and push!”, `fullB` “Full body B. Hinge and press!”, `fullC` “Full body C. Legs and pull!”.

**Behaviour:**
- `TrainingTab` and `TrainingSection` show `DayTraining.shown(store.day(key), plan: Plan.current)`: the headline, pills and progress from it, the exercise cards with each `setCount`, and the record on a frozen day.
- The session picker lists `sessionChoices`, with names from `TrainingTemplates.name`. Choosing one runs `store.update(key) { $0.workout.session = v; $0.workout.exercises = nil }`, so the next stamp records the new session. “Planned for today” names `TrainingTemplates.name(plan.plannedSession(key))`.
- The finisher card shows only when `finisher` isn’t nil. With `.intervals` the text and default type are today’s interval ones; with `.zone2` today’s zone 2 ones.
- `PlanSummaryCards.weekCard` lists Monday to Sunday from `plan.trainingPlan.week` with `TrainingTemplates.name`. Under each lift day, a caption gives its exercise names, comma-separated, from `plan.session(key)`. The “Coming soon” week caption goes; the Meals card stays as it is.

- [ ] **Step 1: Write the failing tests** (add to `DayTrainingTests`)

```swift
    @Test func sessionChoicesFollowTheWeek() {
        #expect(DayTraining.sessionChoices(legacy, current: "lowerA") == ["lowerA", "upperA", "lowerB", "upperB", "walk", "cardio", "rest"])
        #expect(DayTraining.sessionChoices(People.planB(), current: "upperA") == ["fullA", "fullB", "walk", "cardio", "rest", "upperA"])
    }

    @Test func finisherFollowsMinutesPhaseAndDay() {
        #expect(DayTraining.finisher(legacy, sessionKey: "upperA", dayKey: "2027-04-06") == .intervals)   // week 14
        #expect(DayTraining.finisher(legacy, sessionKey: "upperA", dayKey: "2027-03-30") == .zone2)       // week 13, deload
        #expect(DayTraining.finisher(legacy, sessionKey: "lowerA", dayKey: "2027-04-05") == .zone2)
        var short = TrainingAnswers.legacy
        short.minutes = 45
        #expect(DayTraining.finisher(legacy.withTraining(short), sessionKey: "upperA", dayKey: "2027-04-06") == nil)
    }

    @Test func personalPlanDeloadsKeepTheEasyFinisher() {
        var long = People.planA()
        long.setup?.timeline.weeks = 52
        let deload = DayKit.add(long.numbers.startKey, days: 7 * 25 + 1)   // week 26, the Tuesday
        #expect(long.phases.isDeload(26))
        #expect(DayTraining.finisher(long, sessionKey: "upperA", dayKey: deload) == .zone2)
        #expect(DayTraining.finisher(long, sessionKey: "upperA", dayKey: DayKit.add(deload, days: 7)) == .intervals)
    }

    @Test func newSessionsHaveHeadlines() {
        #expect(Copy.trainingHeadline("fullA") == "Full body A. Squat and push!")
        #expect(Copy.trainingHeadline("fullC") == "Full body C. Legs and pull!")
    }
```

- [ ] **Step 2: Run them to see them fail**

Run: ONE with `DayTrainingTests`.
Expected: build failure, `sessionChoices` not found.

- [ ] **Step 3: Implement** the helpers, the views and the removals. After deleting the three globals, the build lists every reader; each reads the plan through `DayTraining`, `PersonalPlan` or `TrainingTemplates`.

- [ ] **Step 4: Run the tests to see them pass**

Run: ONE with `DayTrainingTests`, then TEST.
Expected: all pass.

- [ ] **Step 5: BUILDS, then a look in the simulator** (install over the existing app, launch, screenshot only; never tap)

`xcrun simctl install booted <the built FitLog.app>`, `xcrun simctl launch booted <bundle id from the built app's Info.plist>`, `xcrun simctl io booted screenshot <scratchpad path>`. Expected: the app opens on the owner’s legacy plan, and the screenshot matches today’s layout. Don’t switch tabs.

- [ ] **Step 6: Commit**

```bash
git add FitLog/TrainingAndBody.swift FitLog/Plan.swift FitLog/Setup/PlanReviewView.swift FitLog/DayTraining.swift FitLogTests/DayTrainingTests.swift FitLogTests/StatsTests.swift
git commit -m "feat: the Training tab and Your plan read the plan's own week and sessions"
```

---

### Task 6: Swap and Change training

**Files:**
- Create: `FitLog/SwapSheet.swift`, `FitLog/Account/ChangeTrainingView.swift`
- Modify: `FitLog/TrainingAndBody.swift` (`ExerciseCard`), `FitLog/Account/Session.swift`, `FitLog/Account/PlanSheet.swift`, `FitLog/Setup/TrainingQuestionsView.swift`, `FitLog/DayTraining.swift`
- Test: `FitLogTests/DayTrainingTests.swift`, `FitLogTests/SessionTests.swift`

**Interfaces:**
- Consumes: `TrainingBuilder.swapOptions`, `swapped`; `PersonalPlan.withTraining`; `Session.savePlan` (freezes and restamps, Task 4).
- Produces:
  ```swift
  extension DayTraining {
      /// Swap shows on today or later, for an exercise with a slot that the plan's session still has.
      static func canSwap(_ exercise: Exercise, sessionKey: String, dayKey: String, today: String, plan: PersonalPlan) -> Bool
  }
  // Session
  func swapExercise(sessionKey: String, slotId: String, to exerciseId: String?) async   // savePlan(plan with TrainingBuilder.swapped)
  func changeTraining(_ answers: TrainingAnswers) async                                 // savePlan(currentPlan.withTraining(answers))
  // newPlanStart(): with no setup answers, draft.training = currentPlan.training?.answers
  // TrainingQuestionsView.init(training:buttonTitle: String = "Continue", onContinue:)
  ```

**Behaviour:**
- `ExerciseCard` gets a “Swap” button (SF Symbol `arrow.triangle.2.circlepath`, label “Swap”, `TabTheme.training.accentText`) on the name row. It shows only when `canSwap`, and opens `SwapSheet`.
- `SwapSheet` (navigation title “Swap exercise”, Cancel):
  - one row per `swapOptions` entry: the name, a `GuideButton`, and the one-sided or timed reps it would show;
  - when the slot has a swap, a first row “Use the suggested exercise” naming it;
  - tapping a row calls `session.swapExercise`, shows “Saving…” and closes.
  - With no options it says “No other exercises fit your equipment and sore spots.”
- `PlanSheet` gets “Change training” between Adjust numbers and Start a new plan. It opens a full-screen `ChangeTrainingView`:
  - `TrainingQuestionsView` prefilled with `currentPlan.trainingAnswers` and `buttonTitle: "Save training"`;
  - the caption “Your new week starts now. Days you’ve already logged keep their workouts.”;
  - Cancel writes nothing; Save calls `session.changeTraining` and closes;
  - while saving, the button reads “Saving…” and Cancel is disabled.

- [ ] **Step 1: Write the failing tests**

In `DayTrainingTests`:
```swift
    @Test func swapShowsOnTodayForAPlanSlot() {
        let e = legacy.session("lowerA").exercises[0]
        #expect(DayTraining.canSwap(e, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: legacy))
        #expect(!DayTraining.canSwap(e, sessionKey: "lowerA", dayKey: "2027-01-03", today: "2027-01-04", plan: legacy))
        var noSlot = e
        noSlot.slot = nil
        #expect(!DayTraining.canSwap(noSlot, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: legacy))
        #expect(!DayTraining.canSwap(e, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: People.planB()))
    }
```

In `SessionTests`:
- `swapSavesTheChoiceAndFreezesFirst`: legacy plan; a past day has sets and no record. `swapExercise(sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")`:
  - gives `currentPlan.session("lowerA").exercises[0].id == "legpress"`;
  - the past day keeps a record with `gsq`;
  - the profile upload carries `training`.
- `useTheSuggestedExerciseClearsTheSwap`: `swapExercise(..., to: nil)` after a swap gives `currentPlan.trainingPlan == TrainingBuilder.build(.legacy)`.
- `changeTrainingRebuildsTrainingOnly`: personal plan. `changeTraining(People.training(days: 3))` keeps `numbers`, `setup.timeline` and `startKey`. The week now has three lift days.
- `newPlanStartPrefillsALegacyPlansTraining`: a legacy plan that has stored training has `newPlanStart().draft.training == thatTraining.answers`.

- [ ] **Step 2: Run them to see them fail**

Run: `xcodegen generate`, then ONE with `DayTrainingTests` and `SessionTests`.
Expected: build failure, `canSwap` / `swapExercise` not found.

- [ ] **Step 3: Implement** as in Interfaces and Behaviour.

- [ ] **Step 4: Run the tests to see them pass, then TEST and BUILDS**

Expected: all pass, no warnings.

- [ ] **Step 5: A look in the simulator** (as in Task 5 Step 5; install, launch, screenshot only, no taps). Expected: the app opens with no crash.

- [ ] **Step 6: Commit**

```bash
git add FitLog/SwapSheet.swift FitLog/Account/ChangeTrainingView.swift FitLog/TrainingAndBody.swift FitLog/Account/Session.swift FitLog/Account/PlanSheet.swift FitLog/Setup/TrainingQuestionsView.swift FitLog/DayTraining.swift FitLogTests/DayTrainingTests.swift FitLogTests/SessionTests.swift FitLog.xcodeproj
git commit -m "feat: swap an exercise and change training from Your plan"
```

---

### Task 7: Docs

**Files:**
- Modify: `CLAUDE.md`, `docs/PROJECT.md`

- [ ] **Step 1: Update `CLAUDE.md`**
  - **Current status:** a December 29, 2026 line for plan 2: the training builder, frozen days, Swap, Change training, built on branch `training-builder`. Update the Next line to name plan 3.
  - **Files table:** rows for the six new files; `Plan.swift` without `sessionList` and `weekdayPlan`; `Models.swift` with `workout.exercises`; `PersonalPlan.swift` with `training`; `Account/` with `ChangeTrainingView`.
  - **Rules:**
    - Every exercise needs an `ExerciseLibrary` entry (movement, gear, joints, short), a guide and a RepDB id. Timed exercises need a `holdTime`.
    - The owner-like answers must reproduce `LegacyTrainingFixture`. Fix the library or templates, never the fixture.
    - Days record what they showed in `workout.exercises`. Anything that changes the training goes through `Session.savePlan`, which freezes days first.
    - `trainingJson` sits beside `setupJson`.
  - **Manual checklist:**
    - Owner’s legacy account: the Training tab and Your plan’s week match today’s. Swap on today shows options and Cancel writes nothing. Never save a swap or a training change on the owner’s account.
    - Throwaway account:
      - each equipment level’s week;
      - Swap mid-workout keeps logged sets;
      - Change training, then yesterday still shows its old exercises;
      - a 45-minute plan has no finisher;
      - two devices: a swap on one reaches the other after returning to the app.
- [ ] **Step 2: Update `docs/PROJECT.md`**
  - **Training:** the library tags, equipment levels, splits, templates, filling rules, minutes, the week and free days, cardio and intervals, and Swap.
  - **Data format:** `workout.exercises`, `LoggedExercise`, the session keys `fullA` `fullB` `fullC`, and `trainingJson`.
  - Remove “Coming soon” for training.
- [ ] **Step 3: Check the writing**

Run: `grep -n "—" CLAUDE.md docs/PROJECT.md | head`
Expected: no new lines from this task.
- [ ] **Step 4: TEST, then commit**

```bash
git add CLAUDE.md docs/PROJECT.md
git commit -m "docs: the training builder, frozen days, Swap and Change training"
```
