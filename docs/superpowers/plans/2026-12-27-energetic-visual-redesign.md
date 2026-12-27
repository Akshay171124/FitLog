# Energetic visual redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restyle all four tabs in the Electric look (gradient header, cards, one accent per tab, light and dark), and add the derived numbers and headlines the new screens show.

**Architecture:** Colours live in `Theme.swift` as plain `RGB` values wrapped in adaptive `ThemeColor`s, so contrast can be unit tested. Derived numbers are pure static functions in `Stats.swift` over `[String: DayLog]`, which `Store` forwards to, so tests never touch the saved file. Headline text lives in a `Copy` enum in `Plan.swift`. Views are then restyled tab by tab on top of a shared `TabHeader` and `.card()` style.

**Tech Stack:** Swift, SwiftUI, Swift Charts, Swift Testing, XcodeGen. iOS 17+.

**Spec:** `docs/superpowers/specs/2026-12-27-energetic-visual-redesign-design.md`

## Global Constraints

- iOS 17.0+. No errors or warnings in Swift 5, `SWIFT_VERSION=6`, and `SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`.
- No change to `DayLog`, any Codable type, JSON field, or persisted id. `MealOption.short` is display-only.
- Data changes only through `store.update`, `setWeight`, `setReps`.
- Explicit `init` for views with parameters and `@State private var`. No non-Sendable `static let`: theme colours and copy are computed `static var` or functions.
- `NumberField`/`TextInput` keep their own text state; `DayScreen` keeps `.id("\(key)-\(store.revision)")` on its content.
- UI text: sentence case, no em dashes, ’ for apostrophes.
- Small text (under 17 pt bold) must reach 4.5:1 contrast on its background.
- Not a git repository: no commit steps. Tests command throughout:
  `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'id=F331747A-C51F-4118-883A-C0EC19D91A37'`

## Review Focus

1. Light and dark switching while the app is open: every colour updates, nothing stays stuck in the old mode. (Task 7 screenshots in both modes, toggled with `xcrun simctl ui <udid> appearance`.)
2. Keyboard Done button still appears on every day tab after the navigation bar is replaced by `TabHeader`. (Task 3 simulator step.)
3. Long or large values: 5-digit steps, water above 10, a meal tile with the longest short name, Dynamic Type at the largest standard size. Nothing clips or overlaps. (Task 7 simulator step.)
4. A day viewed before the first weigh-in, or with no data at all: Body and Progress headers show their empty states, not zeros or “nan”. (Task 2 tests for `nil`; Task 6 and 7 screenshots on Day 1 with empty data.)
5. Changing the session on Training updates the headline, the X of Y count and the bar at once. (Task 5 simulator step.)

---

### Task 1: Theme colours with tested contrast

**Files:**
- Create: `FitLog/Theme.swift`
- Create: `FitLogTests/ThemeTests.swift`

**Interfaces:**
- Produces:
  - `struct RGB: Equatable, Sendable { let r, g, b: Double; init(hex: UInt32); var luminance: Double; func contrast(with: RGB) -> Double }` (WCAG relative luminance and ratio)
  - `struct ThemeColor: Sendable { let light: RGB; let dark: RGB; var color: Color }`, where `color` is an adaptive `Color(uiColor: UIColor { traits in ... })`
  - `enum Theme` with computed `static var` `background`, `card`, `inset`, `track`, `text`, `secondaryText`, `divider`, `success`, `carbs`, `fat`, `over`: all `ThemeColor`, hex values from the spec’s colour tables (`over` light is the text shade `#E11D48`, dark `#FF3D71`; `fat` light `#EA580C`, dark `#FF8A00`; `carbs` `#FBBF24` both)
  - `enum TabTheme: String, CaseIterable, Hashable, Sendable { case food, training, body, progress }` with `var gradient: (RGB, RGB)`, `var onHeader: RGB`, `var accent: ThemeColor` (fills, rings, large text), `var accentText: ThemeColor` (small text; light values Food `#B45309`, Training `#0E7490`, Body `#4D7C0F`, Progress `#7C3AED`; dark values same as `accent`), `var headerGradient: LinearGradient`

- [ ] **Step 1: Write the failing tests**

```swift
import Testing
@testable import FitLog

struct ThemeTests {
    @Test func hexParsing() {
        #expect(RGB(hex: 0xFFFFFF).luminance == 1)
        #expect(RGB(hex: 0x000000).luminance == 0)
        #expect(abs(RGB(hex: 0xFFFFFF).contrast(with: RGB(hex: 0x000000)) - 21) < 0.01)
    }

    @Test func bodyTextIsReadableInBothModes() {
        for bg in [Theme.background, Theme.card] {
            #expect(Theme.text.light.contrast(with: bg.light) >= 4.5)
            #expect(Theme.text.dark.contrast(with: bg.dark) >= 4.5)
            #expect(Theme.secondaryText.light.contrast(with: bg.light) >= 4.5)
            #expect(Theme.secondaryText.dark.contrast(with: bg.dark) >= 4.5)
        }
    }

    @Test func smallAccentTextIsReadableOnCards() {
        for tab in TabTheme.allCases {
            #expect(tab.accentText.light.contrast(with: Theme.card.light) >= 4.5, "\(tab) light")
            #expect(tab.accentText.dark.contrast(with: Theme.card.dark) >= 4.5, "\(tab) dark")
        }
        #expect(Theme.success.light.contrast(with: Theme.card.light) >= 4.5)
        #expect(Theme.over.light.contrast(with: Theme.card.light) >= 4.5)
    }

    @Test func headerTextIsReadableOnBothGradientStops() {
        for tab in TabTheme.allCases {
            #expect(tab.onHeader.contrast(with: tab.gradient.0) >= 4.5, "\(tab) start")
            #expect(tab.onHeader.contrast(with: tab.gradient.1) >= 4.5, "\(tab) end")
        }
    }

    @Test func progressHeaderUsesTheDeeperViolet() {
        #expect(TabTheme.progress.gradient.0 == RGB(hex: 0x6D28D9))
        #expect(TabTheme.progress.gradient.1 == RGB(hex: 0x7C3AED))
    }
}
```

- [ ] **Step 2: Run tests, confirm they fail to compile** (“cannot find 'RGB' in scope”).

- [ ] **Step 3: Implement `Theme.swift`** with the interfaces above and the spec’s hex values.

- [ ] **Step 4: Run tests, confirm all pass** (existing 11 plus 5 new = 16).

---

### Task 2: Derived numbers, copy and short names

**Files:**
- Create: `FitLog/Stats.swift`
- Modify: `FitLog/Store.swift` (forwarders; `rollingAvg` delegates to `Stats`)
- Modify: `FitLog/Plan.swift` (`MealOption.short`, `enum Copy`)
- Create: `FitLogTests/StatsTests.swift`

**Interfaces:**
- Produces:
  - `enum Trend: Equatable, Sendable { case early, behind, onTrack, ahead }`
  - `struct WeightProgress: Equatable, Sendable { let total: Double; let lost: Double; let toGo: Double }`
  - `enum Stats` with:
    - `static func rollingAvg(_ days: [String: DayLog], _ key: String) -> Double?` (same rule as today’s `Store.rollingAvg`)
    - `static func firstWeighIn(_ days: [String: DayLog]) -> (date: String, weight: Double)?` (earliest date with weight > 0)
    - `static func daysLogged(_ days: [String: DayLog], through key: String) -> Int` (dates from `Plan.startKey` through `key` with `hasFood`)
    - `static func workoutsDone(_ days: [String: DayLog], through key: String) -> Int` (dates through `key`, `workout.done`, current session kind `.lift`)
    - `static func exercisesDone(_ day: DayLog) -> (done: Int, total: Int)` (current session = `day.workout.session ?? DayKit.plannedSession(day.date)`; an exercise is done when its first `DayKit.setCount(sets, index:, week: DayKit.week(day.date))` set entries all have `r != nil`; `(0, 0)` for non-lift sessions)
    - `static func trend(_ days: [String: DayLog], asOf key: String) -> Trend`
    - `static func weightProgress(_ days: [String: DayLog], asOf key: String) -> WeightProgress?` (nil without a first weigh-in on or before `key` or without `rollingAvg`; `total = first − Plan.goalWeight`, `lost = first − rollingAvg(key)`, `toGo = total − lost`)
    - `static func waterAfterTap(glass k: Int, current: Int) -> Int`
  - `Store` forwarders (no new state): `daysLogged(through:)`, `workoutsDone(through:)`, `exercisesDone(_ key: String)`, `trend(asOf:)`, `weightProgress(asOf:)`
  - `MealOption.short: String` (add as a new stored property; update all nine options with the spec’s short names)
  - `enum Copy` with `static func trainingHeadline(_ sessionKey: String) -> String`, `static func trendHeadline(_ t: Trend) -> String`, `static func phaseName(_ week: Int) -> String` (Learn for weeks 1 to 2, Build 3 to 12, Deload 13, Push 14+)

Trend algorithm (fixes the boundaries the spec pins):

```swift
guard let first = firstWeighIn(days), first.date <= key, let avg = rollingAvg(days, key) else { return .early }
let span = DayKit.diff(first.date, key)
if span < 14 { return .early }
let weeks = Double(span) / 7
let lost = first.weight - avg
let eps = 1e-9
if lost < 0.35 * weeks - eps { return .behind }
if lost > 0.5 * weeks + eps { return .ahead }
return .onTrack
```

Water rule:

```swift
if current > 10 { return k }
return current == k ? k - 1 : k
```

- [ ] **Step 1: Write the failing tests in `FitLogTests/StatsTests.swift`**

Helpers inside the test struct: `func day(_ key: String, weight: Double? = nil, meal: String? = nil, done: Bool = false, session: String? = nil) -> DayLog` building a `DayLog` with `meals["breakfast"] = MealEntry(opt: meal)` when `meal` is set; `func log(_ ds: [DayLog]) -> [String: DayLog]`.

Tests and their assertions (dates from `Plan.startKey` = `2026-12-27`, a Sunday):
- `daysLoggedCountsOnlyDaysWithAMeal`: meals A on 12-27, skip on 12-28, none on 12-29, C on 12-30 → `daysLogged(through: "2026-12-30") == 2`, `through: "2026-12-27") == 1`.
- `workoutsDoneCountsLiftSessionsOnly`: done on 12-28 (Monday, lowerA), done on 12-30 (Wednesday, walk), done on 12-31 with `session: "upperA"` → `== 2`.
- `exercisesDoneUsesPlannedSetsForTheWeek`: day 12-28 (lowerA, week 1, 2 sets each) with `gsq` sets `[r:8, r:8]`, `drdl` sets `[r:10]` → `(1, 6)`. Day 12-27 (rest) → `(0, 0)`.
- `trendIsEarlyWithoutEnoughData`: no weights → `.early`; first weigh-in 12-27 and weights to 01-09 (13 days) → `.early`.
- `trendBoundaries`: two weigh-ins only: 90.0 on 12-27 and the case’s value on `key` = 2027-01-10 (14 days later, weeks = 2), so `rollingAvg(key)` equals that value. 89.3 (lost 0.7, exactly 0.35/week) → `.onTrack`; 89.0 (lost 1.0, exactly 0.5/week) → `.onTrack`; 89.4 (lost 0.6) → `.behind`; 88.9 (lost 1.1) → `.ahead`.
- `weightProgressHandlesGainAndGoal`: first 90.0; avg 89.6 → `WeightProgress(total: 20, lost: 0.4, toGo: 19.6)` within 1e-9; avg 90.3 → `lost` ≈ −0.3; avg 69.8 → `toGo` ≤ 0; key before first weigh-in → `nil`.
- `waterTapRules`: `(6, 0)→6`, `(6, 6)→5`, `(3, 6)→3`, `(10, 10)→9`, `(10, 12)→10`, `(4, 12)→4`, `(1, 1)→0`.
- `trainingHeadlinesMatchTheSpec`: all seven keys map to the spec’s table exactly (e.g. `trainingHeadline("lowerA") == "Lower A. Squat day!"`, `"rest"` → `"Rest day. Recharge."`).
- `trendHeadlinesMatchTheSpec`: the four strings exactly.
- `phaseNames`: weeks 1, 2, 3, 12, 13, 14, 26 → Learn, Learn, Build, Build, Deload, Push, Push.
- `shortMealNames`: every option in `mealSlots` has a non-empty `short` of at most 16 characters, and breakfast A’s is `"Moong dal chilla"`.
- `storeRollingAvgMatchesStats` is not needed: `Store.rollingAvg` becomes a one-line forward.

- [ ] **Step 2: Run tests, confirm failure** (“cannot find 'Stats' in scope”).

- [ ] **Step 3: Implement `Stats.swift`, `Copy`, `MealOption.short` and the `Store` forwarders.** `Store.rollingAvg(_:)` returns `Stats.rollingAvg(days, key)`.

- [ ] **Step 4: Run tests, confirm all pass** (16 + 11 = 27).

---

### Task 3: Shared chrome: header, cards, tab bar, components

**Files:**
- Modify: `FitLog/Components.swift`
- Modify: `FitLog/TodayView.swift` (`DayScreen` only)
- Modify: `FitLog/FitLogApp.swift`
- Modify: `FitLog/ExerciseGuides.swift` (sheet colours)

**Interfaces:**
- Consumes: `Theme`, `TabTheme` (Task 1).
- Produces:
  - `extension View { func card(padding: CGFloat = 12) -> some View }`: `Theme.card` fill, 18 pt radius, light-mode shadow per spec
  - `struct Pill: View` with `init(_ text: String, tab: TabTheme)`: 10 pt bold, header text colour, 12% black fill (20% white for `.progress`)
  - `struct TabHeader<Pills: View>: View` with `init(tab: TabTheme, key: Binding<String>?, headline: String, progress: Double?, @ViewBuilder pills: () -> Pills)`: gradient block; row 1 ‹ date › only when `key` is non-nil (same enable rules and accessibility labels as today’s toolbar); headline heavy 24 pt; pills row; optional bar (0...1)
  - `DayScreen` new signature: `init(key: Binding<String>, tab: TabTheme, headline: String, progress: Double? = nil, @ViewBuilder pills: @escaping () -> Pills, @ViewBuilder content: @escaping () -> Content)`, generic over `<Pills: View, Content: View>`. Puts `TabHeader` first in the scroll content with its background extending under the status bar, hides the navigation bar, keeps notices, “Jump to today”, the keyboard Done toolbar item and the `.id` reset. Background `Theme.background`.
  - `struct CalorieRing: View` with `init(eaten: Double, target: Double)`: replaces `ThaliRing`; Food accent fill, `Theme.over` rim when over, centre “kcal left” or “kcal over”, dark-mode glow
  - `NumberField`, `TextInput`: `Theme.inset` fill, no border, 9 pt radius; behaviour unchanged
  - `OptionChip`: gains `tab: TabTheme` parameter; selected fill `tab.accent`, unselected `Theme.inset`
  - `MacroBar`: track `Theme.track`
  - `RootView`: `TabView(selection:)` over `TabTheme`, `.tint(selected.accent.color)`
- `Palette` stays until Task 7, so untouched screens keep compiling.

- [ ] **Step 1: Implement the interfaces above.** Food, Training and Body pass placeholder headlines for now (`"Day \(DayKit.dayNumber(key))"`) and no pills; Tasks 4 to 6 fill them in. Delete `ThaliRing`, `MealDot`, `MealDotInfo`; `SummaryCard` uses `CalorieRing`.

- [ ] **Step 2: Run tests and the Swift 6 MainActor build**

Run the test command, then `xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor build`.
Expected: `** TEST SUCCEEDED **` (27), `** BUILD SUCCEEDED **`, no `.swift:` warnings.

- [ ] **Step 3: Simulator check.** Launch, screenshot Food in light and dark (`xcrun simctl ui F331747A-C51F-4118-883A-C0EC19D91A37 appearance dark`). Confirm: gradient header reaches the top edge, ‹ › work, tapping a number field shows the keyboard with Done (Review Focus 2), tab bar tint follows the selected tab.

---

### Task 4: Food tab

**Files:**
- Modify: `FitLog/TodayView.swift` (`FoodTab`, `SummaryCard`, `MealRow`, `CustomMealFields`, `ExtrasSection`)

**Interfaces:**
- Consumes: `DayScreen`, `.card()`, `OptionChip(tab:)`, `CalorieRing` (Task 3); `Copy.phaseName`, `store.daysLogged(through:)`, `MealOption.short` (Task 2).

- [ ] **Step 1: Header.** Headline `"Day \(n). Fuel up!"`; pills `"🔥 \(daysLogged) days logged"` (`"1 day logged"` when 1) and `"Week \(w) · \(Copy.phaseName(w))"`.
- [ ] **Step 2: Summary card.** `CalorieRing` left; right: protein callout (`"💪 \(fmt(Plan.protein - p)) g protein to go"` or `"💪 Protein goal hit ✓"`) in a Food-tinted rounded box using `accentText`, then carbs and fat `MacroBar`s with `Theme.carbs`/`Theme.fat` (`Theme.over` above 115% fat), then the kcal-target note.
- [ ] **Step 3: Meal cards.** One `.card()` per slot: title and right-side status (`"✓ \(kcal) kcal"` in `Theme.success`, `"Skipped"`, or `"tap one to log"`); an `HStack` of three equal `OptionChip`s showing `short` and `"\(kcal) · \(p) g P"`, `.accessibilityLabel(o.name)`; a row with “Something else” and “Skipped” chips; portion picker and `CustomMealFields` as today.
- [ ] **Step 4: Quick add and extras.** “Quick add” title, all `quickExtras` as chips in a horizontal `ScrollView`; logged extras and “Add your own extra” inside a card.
- [ ] **Step 5: Run tests and the build** (same commands as Task 3 Step 2). Screenshot Food light and dark with breakfast A logged and one extra added.

---

### Task 5: Training tab

**Files:**
- Modify: `FitLog/TrainingAndBody.swift` (`TrainingTab`, `StepsField`, `TrainingSection`, `ExerciseCard`, `SetRow`, `CardioBlock`)

**Interfaces:**
- Consumes: Task 3 chrome; `Copy.trainingHeadline`, `store.exercisesDone(_:)` (Task 2).

- [ ] **Step 1: Header.** Headline `Copy.trainingHeadline(currentSessionKey)`. Lift days: pills `"\(done) of \(total) done"` and steps; `progress: Double(done) / Double(total)`. Other days: steps pill only, no bar. Steps pill: `"👟 \(fmt(steps)) steps"` or `"👟 Add steps"`.
- [ ] **Step 2: Content order.** Week and phase line, `StepsField` in a card, session picker card (“Session” + menu picker tinted Training accent; “Planned for today: …” under it when changed), then exercises.
- [ ] **Step 3: Exercise cards.** `.card()`; header row name + `GuideButton` + reps chip (`accentText` on `Theme.inset`); “last time” line in `Theme.success` when `hint.up`; `SetRow` gets a trailing `checkmark` in `Theme.success` once its set has reps; rest line. The first exercise whose `exercisesDone` rule fails gets a 4 pt Training-accent stripe on its leading edge.
- [ ] **Step 4: Other blocks.** Walk, cardio, rest and cardio finisher as cards; “Mark session done” button filled Training accent when done, `Theme.text` otherwise, with matching label colour.
- [ ] **Step 5: Run tests and the build.** Simulator: on a lift session, enter reps for every set of the first exercise and confirm the pill reads “1 of 6 done” and the bar moves; switch the session picker to Upper A and confirm headline, count and bar change at once (Review Focus 5). Screenshot light and dark.

---

### Task 6: Body tab

**Files:**
- Modify: `FitLog/TrainingAndBody.swift` (`BodyTab`, `BodySection`, `NotesField` styling)

**Interfaces:**
- Consumes: Task 3 chrome; `store.weightProgress(asOf:)`, `Stats.waterAfterTap`, `store.rollingAvg` (Task 2).

- [ ] **Step 1: Header.** Headline `"\(fmt1(w)) kg"` plus `" \(signedKg(avg(key) − avg(key−7)))"` this week when both averages exist, else `"Morning weigh-in"` when the day has no weight. Pills from `weightProgress`: `lost < 0` → `"+\(fmt1(−lost)) kg since start"`; `toGo ≤ 0` → single pill `"Goal reached 🎉"`; else `"\(fmt1(lost)) of \(fmt1(total)) kg lost"` and `"\(fmt1(toGo)) kg to go"`. Bar `max(0, min(1, lost / total))`. No pills or bar when `nil`.
- [ ] **Step 2: Weight card.** Weight and waist `NumberField`s side by side; Swift Charts `LineMark` + final `PointMark` of daily weights in the 7 days ending on `key` (Body accent), dashed goal `RuleMark` only when 75 is within the visible range; caption “Last 7 days”. Hide the chart when there are fewer than 2 weights.
- [ ] **Step 3: Water card.** Ten glass shapes (`Theme.inset` outline; filled with Body accent up to `min(water, 10)`); tap glass k → `store.update(key) { $0.water = Stats.waterAfterTap(glass: k, current: $0.water) }`; `.accessibilityLabel("Glass \(k)")` and value; `+` always, `−` when water > 10; count `"\(water) of 10"`.
- [ ] **Step 4: Sleep and notes.** Sleep `NumberField` at 26 pt heavy; `"✓ on target"` in `Theme.success` when 7 ≤ sleep ≤ 8. Notes card.
- [ ] **Step 5: Run tests and the build.** Screenshot light and dark on Day 1 with no data (Review Focus 4), then with weight 89.6 and water 12.

---

### Task 7: Progress tab, cleanup, docs and full verification

**Files:**
- Modify: `FitLog/ProgressScreen.swift`
- Modify: `FitLog/Components.swift` (delete `Palette`, `SectionTitle` if unused)
- Modify: any file still using `Palette`
- Modify: `CLAUDE.md` (files table adds `Theme.swift`, `Stats.swift`; `Palette` mentions), `docs/PROJECT.md` (section 3 screens, section 7 visual design)

**Interfaces:**
- Consumes: everything above; `store.trend(asOf:)`, `store.daysLogged`, `store.workoutsDone`, `store.weightProgress`, `Copy.trendHeadline`.

- [ ] **Step 1: Header.** `TabHeader(tab: .progress, key: nil, headline: Copy.trendHeadline(trend), progress: Double(week) / 26)` with a small “Week N of 26” line above the headline (N = `max(1, DayKit.week(DayKit.today))`), pills `"🔥 X days logged"` and `"🏋️ Y workouts"` (singular forms for 1).
- [ ] **Step 2: Stat tiles.** Start, 7-day avg, Lost, To go in `Theme.inset` tiles; `"·"` for missing values; 7-day avg in Progress `accentText`, Lost in `Theme.success`.
- [ ] **Step 3: Chart, table, backup** restyled in cards: points `Theme.secondaryText`, average line Progress accent, goal `RuleMark` `Theme.success`; table change column `Theme.success` when negative; export button Progress accent fill, restore inset.
- [ ] **Step 4: Remove `Palette`.** `grep -n "Palette" FitLog/*.swift` returns nothing.
- [ ] **Step 5: Update docs** as listed above.
- [ ] **Step 6: Full verification**

```bash
xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'id=F331747A-C51F-4118-883A-C0EC19D91A37'
xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 clean build
xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor clean build
```

Expected: `** TEST SUCCEEDED **` (27), `** BUILD SUCCEEDED **` twice, no `.swift:` warnings.

- [ ] **Step 7: Simulator walkthrough** (scratch UI test, as before). Screenshots of all four tabs in light and dark, switching appearance while the app is running (Review Focus 1); steps 12345 and water 12; Dynamic Type at the largest standard size (`xcrun simctl ui <udid> content_size extra-extra-extra-large`) on Food and Training (Review Focus 3); export, then restore, and confirm fields reload. Reset appearance and content size afterwards.
