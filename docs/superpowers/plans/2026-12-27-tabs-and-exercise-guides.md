# Tabs and exercise guides Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Split the Today tab into Food, Training and Body tabs that share one selected day, and add a how-to sheet (written steps plus a YouTube demo search) for every exercise and mobility stretch.

**Architecture:** `RootView` owns the selected day key and passes a `Binding<String>` to three tab views, each wrapped in a shared `DayScreen` that supplies the navigation stack, day toolbar, notices and the `.id` reset. Guide content lives in a new `ExerciseGuides.swift` as a dictionary keyed by the existing exercise ids; a `GuideButton` on each card presents `ExerciseGuideSheet` with medium and large detents.

**Tech Stack:** Swift, SwiftUI (iOS 17+), Swift Testing for a new unit test target, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-26-tabs-and-exercise-guides-design.md`

## Global Constraints

- iOS 17.0+. Must build with no errors or new warnings in Swift 5, Swift 6 (`SWIFT_VERSION=6`), and Swift 6 with `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`.
- No change to `DayLog` or any Codable type, JSON field name, or persisted id. Stretch ids are guide-only and never saved.
- Mutate data only through `store.update(key) { ... }`, `setWeight` or `setReps`.
- Views that take parameters and have `@State private var` get an explicit `init`.
- No non-Sendable `static let`.
- UI text: no em dashes, ’ for apostrophes, sentence case, plain wording.
- Not a git repository: there are no commit steps. Each task ends with a build and test run instead.

## Review Focus

1. Typing in a field, then changing the day from another tab: the first tab must show the new day’s values, not the half-typed text. (Task 3, simulator step.)
2. App opened on a new calendar day while on any tab: every tab jumps to today. (Task 3, simulator step.)
3. Restoring a backup from Progress: Food, Training and Body fields all reload. (Task 3, simulator step.)
4. Switching to a session other than the planned one: every exercise in it still has a guide. (Task 1, coverage test over all `sessionList` sessions.)
5. Exercise names with symbols (`45° back extension`, `Rajma-soya`-style hyphens): the demo URL is valid and encoded. (Task 2, unit test.)

---

### Task 1: Guide data and test target

**Files:**
- Create: `FitLog/ExerciseGuides.swift`
- Create: `FitLogTests/ExerciseGuideTests.swift`
- Modify: `project.yml` (add test target and scheme test entry)

**Interfaces:**
- Produces:
  - `struct ExerciseGuide { let steps: [String]; let muscles: String; let tip: String? }`
  - `struct Stretch: Identifiable { let id: String; let name: String }`
  - `let mobilityStretches: [Stretch]` with ids and names exactly: `hipflexor` “Hip flexor stretch”, `hamstring` “Hamstring stretch”, `tspine` “Thoracic rotation”, `childpose` “Child’s pose”
  - `let exerciseGuides: [String: ExerciseGuide]` keyed by every exercise id in `sessionList` plus the four stretch ids

- [ ] **Step 1: Add the test target to `project.yml`**

Add target `FitLogTests`: `type: bundle.unit-test`, `platform: iOS`, `sources: [FitLogTests]`, `dependencies: [{ target: FitLog }]`, `settings.base.GENERATE_INFOPLIST_FILE: YES`. Change the `FitLog` target’s `scheme: {}` to `scheme: { testTargets: [FitLogTests] }`. Run `xcodegen generate`.

- [ ] **Step 2: Write the failing tests in `FitLogTests/ExerciseGuideTests.swift`**

```swift
import Testing
@testable import FitLog

struct ExerciseGuideTests {
    @Test func everyExerciseHasAGuide() {
        let ids = sessionList.flatMap(\.exercises).map(\.id)
        #expect(ids.count == 26)
        for id in ids { #expect(exerciseGuides[id] != nil, "missing guide: \(id)") }
    }

    @Test func everyStretchHasAGuide() {
        #expect(mobilityStretches.map(\.id) == ["hipflexor", "hamstring", "tspine", "childpose"])
        for s in mobilityStretches { #expect(exerciseGuides[s.id] != nil, "missing guide: \(s.id)") }
    }

    @Test func stretchIdsDoNotCollideWithExerciseIds() {
        let exerciseIds = Set(sessionList.flatMap(\.exercises).map(\.id))
        #expect(exerciseIds.isDisjoint(with: mobilityStretches.map(\.id)))
    }

    @Test func guidesHaveThreeToFiveStepsAndMuscles() {
        for (id, g) in exerciseGuides {
            #expect((3...5).contains(g.steps.count), "\(id) has \(g.steps.count) steps")
            #expect(!g.muscles.isEmpty, "\(id) has no muscles")
        }
    }

    @Test func guideTextFollowsStyleRules() {
        for (id, g) in exerciseGuides {
            for text in g.steps + [g.muscles] + [g.tip].compactMap({ $0 }) {
                #expect(!text.contains("—"), "\(id): em dash in \(text)")
                #expect(!text.contains("'"), "\(id): straight apostrophe in \(text)")
            }
        }
    }
}
```

- [ ] **Step 3: Run the tests and confirm they fail to compile**

Run: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'id=F331747A-C51F-4118-883A-C0EC19D91A37'`
Expected: build failure, “cannot find 'exerciseGuides' in scope”.

- [ ] **Step 4: Implement the types and data in `FitLog/ExerciseGuides.swift`**

One guide per id. Steps are short imperative form cues for a beginner using dumbbells, cables and machines; `muscles` is a short list (“Quads, glutes, core”); `tip` names one common mistake, or `nil`. Timed holds (`sideplank`, stretches) describe the hold and breathing.

- [ ] **Step 5: Run the tests and confirm they pass**

Same command as Step 3. Expected: `** TEST SUCCEEDED **`, 5 tests passed.

---

### Task 2: Guide sheet and buttons

**Files:**
- Modify: `FitLog/ExerciseGuides.swift` (add URL helper and views)
- Modify: `FitLog/TrainingAndBody.swift` (`ExerciseCard` header; `.walk` case in `TrainingSection`)
- Modify: `FitLogTests/ExerciseGuideTests.swift`

**Interfaces:**
- Consumes: `exerciseGuides`, `mobilityStretches`, `ExerciseGuide` from Task 1.
- Produces:
  - `func demoSearchURL(for name: String) -> URL?` returning `https://www.youtube.com/results?search_query=<name> proper form`, percent-encoded
  - `struct ExerciseGuideSheet: View` with `init(name: String, guide: ExerciseGuide)`
  - `struct GuideButton: View` with `init(id: String, name: String)`; renders nothing when `exerciseGuides[id]` is nil

- [ ] **Step 1: Write the failing URL tests**

```swift
@Test func demoURLSearchesForProperForm() throws {
    let url = try #require(demoSearchURL(for: "Goblet squat"))
    let comps = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    #expect(comps.host == "www.youtube.com")
    #expect(comps.path == "/results")
    #expect(comps.queryItems?.first { $0.name == "search_query" }?.value == "Goblet squat proper form")
}

@Test func demoURLHandlesSymbols() throws {
    for name in ["45° back extension", "Child’s pose", "Dumbbell step-up"] {
        let url = try #require(demoSearchURL(for: name))
        #expect(url.absoluteString.hasPrefix("https://www.youtube.com/results?search_query="))
        let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
        #expect(value == "\(name) proper form")
    }
}
```

- [ ] **Step 2: Run tests, confirm failure** (“cannot find 'demoSearchURL' in scope”).

- [ ] **Step 3: Implement `demoSearchURL(for:)`** with `URLComponents` and a `URLQueryItem`, not string concatenation.

- [ ] **Step 4: Implement `ExerciseGuideSheet`**

Inside a `ScrollView`: name as title, numbered steps, “Works:” muscles line, tip (labeled “Common mistake”) when present, and a full-width “Watch a demo” button using `@Environment(\.openURL)`. Apply `.presentationDetents([.medium, .large])` and `.presentationDragIndicator(.visible)`. Use `Palette.methi` for the button, matching the “Mark session done” button shape.

- [ ] **Step 5: Implement `GuideButton`**

`@State private var shown = false`, explicit `init(id:name:)`. An `info.circle` icon button, `.accessibilityLabel("How to do \(name)")`, presenting `ExerciseGuideSheet` with `.sheet(isPresented:)`. Empty view when there’s no guide.

- [ ] **Step 6: Wire it in**

In `ExerciseCard`, put `GuideButton(id: exercise.id, name: exercise.name)` right after the exercise name in the header `HStack`. In the `.walk` case, replace the mobility sentence’s stretch list with one row per `mobilityStretches` entry (name plus `GuideButton`), keeping “Easy walk plus 10 minutes of mobility:” as the lead-in and the “Mobility done” toggle below.

- [ ] **Step 7: Run tests and build**

Run the Task 1 test command. Expected: `** TEST SUCCEEDED **`, 7 tests passed.

---

### Task 3: Tabs with a shared day

**Files:**
- Modify: `FitLog/FitLogApp.swift`
- Modify: `FitLog/TodayView.swift` (replace `TodayView` with `DayScreen` and `FoodTab`)
- Modify: `FitLog/TrainingAndBody.swift` (add `TrainingTab`, `BodyTab`, `StepsField`; remove steps from `BodySection`)
- Modify: `CLAUDE.md` (files table, test command), `docs/PROJECT.md` (section 3 screens, section 7 files, section 8 drop “No exercise demo videos or images”, section 9 mark demos done)

**Interfaces:**
- Consumes: `GuideButton` from Task 2 (already inside `ExerciseCard`).
- Produces:
  - `struct DayScreen<Content: View>: View` with `init(key: Binding<String>, @ViewBuilder content: @escaping () -> Content)`
  - `struct FoodTab: View`, `struct TrainingTab: View`, `struct BodyTab: View`, each `init(key: Binding<String>)`
  - `struct StepsField: View` with `init(key: String)`

- [ ] **Step 1: Move day state into `RootView`**

`@State private var key = DayKit.latest` and `@State private var seenToday = DayKit.today`. The existing `onChange(of: scenePhase)` keeps `store.saveNow()` when not active and gains the jump from `TodayView`: when active and `DayKit.today != seenToday`, set both. Tabs in order: `FoodTab` (“Food”, `fork.knife`), `TrainingTab` (“Training”, `dumbbell`), `BodyTab` (“Body”, `figure.stand`), `ProgressScreen` unchanged.

- [ ] **Step 2: Build `DayScreen` from `TodayView`’s shell**

Everything `TodayView` has outside its section list moves here: `NavigationStack`, `ScrollView`, store notice, start-date notice and `startText`, “Jump to today”, the toolbar (‹, Day N title, ›, keyboard Done), `.scrollDismissesKeyboard(.interactively)`, horizontal and bottom padding, and `.id("\(key)-\(store.revision)")` on the content. The week and phase line does not go here.

- [ ] **Step 3: Build the three tabs**

- `FoodTab`: `SummaryCard`, `SectionTitle("Food")`, three `MealRow`s, `ExtrasSection`.
- `TrainingTab`: week and phase line, `StepsField`, `SectionTitle("Workout")`, `TrainingSection`.
- `BodyTab`: `SectionTitle("Body and habits")`, `BodySection`, `SectionTitle("Notes")`, `NotesField`.

`StepsField` uses the same label, hint (“Goal 8,000 to 10,000”) and `NumberField` commit as the old body field. `BodySection`’s grid becomes weight and waist in the first row, sleep alone in the second. Delete `TodayView`.

- [ ] **Step 4: Run tests and the three compiler modes**

```bash
xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'id=F331747A-C51F-4118-883A-C0EC19D91A37'
xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 clean build
xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor clean build
```

Expected: `** TEST SUCCEEDED **` (7 tests), then `** BUILD SUCCEEDED **` twice, with no `.swift:` warnings in any log.

- [ ] **Step 5: Simulator check**

Install and launch on the iPhone 18 Pro simulator, then confirm with screenshots:
- Four tabs in order; each day tab shows “Day N” and the date.
- Press ‹ on Food, switch to Training and Body: same day shown.
- Type a weight on Body, switch to Food, press ›, return to Body: the field shows the new day’s value (Review Focus 1).
- Every exercise in Lower A, Upper A, Lower B and Upper B opens a guide sheet; it swipes down and the list hasn’t scrolled. Walk day lists four stretches, each opening a guide.
- “Watch a demo” opens a YouTube search.
- Steps appear on Training, not on Body.
- Export a backup on Progress, change a value, restore: Food, Training and Body show the restored values (Review Focus 3).

Review Focus 2 (new calendar day) can’t be checked in one session; confirm by reading that the jump logic is in `RootView` and that each tab reads `key` from the binding.
