# README and demo screenshots Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A README for people browsing GitHub, with screenshots of the real app taken from a made-up person in a Debug-only demo mode, redone by one script.

**Architecture:** Demo mode swaps every outside service through the existing `SessionDeps` seam (`SessionDeps.demo`), seeds a fresh account folder under the temporary directory at each launch, and opens through `Session.start()`’s normal path. Launch arguments pick the tab and an optional sheet. `scripts/demo-screenshots.sh` drives a dedicated `FitLog Demo` simulator with `simctl` and saves light and dark screenshots to `docs/screenshots/`.

**Tech Stack:** SwiftUI, Swift Testing, XcodeGen, `xcrun simctl`, `sips`, bash.

**Spec:** `docs/superpowers/specs/2026-12-30-readme-and-demo-screenshots-design.md`

## Global Constraints

- All demo code is inside `#if DEBUG` (Debug has `SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG`; Release has none). Nothing demo reaches the Release build.
- Demo mode never configures Firebase, never opens the Keychain, never reaches the network, never reads or writes the live accounts root (`Application Support/Accounts`) or `Store.legacyFileURL`.
- Demo folder: `FileManager.default.temporaryDirectory/FitLogDemo/`, deleted and rewritten at every demo launch. Demo user ID: `demo-person`.
- Launch arguments: `-FitLogDemo YES`, `-FitLogDemoTab food|training|body|progress` (default `food`), `-FitLogDemoSheet plan|recipe` (default none). Read from `ProcessInfo.processInfo.arguments`, never UserDefaults.
- Demo code never imports `FirebaseAILogic`, `FirebaseAppCheck` or `FirebaseCore`; demo fakes are `nonisolated` and `Sendable` like the test fakes.
- No real values anywhere: no bundle ID, team ID, Firebase value or App Check token in code, script, docs or output; the made-up `AppConfig` uses the string `demo` for every field. Don’t write the secret-scan patterns into committed files.
- Tests never call `ActivePlan.shared.set`: demo session tests pass their own `PlanBox`.
- No non-Sendable `static let`; views that take parameters and have `@State` get an explicit `init`.
- Writing style for docs and UI text: plain, sentence case, no em dashes, ’ in UI strings.
- The script acts only on the simulator named `FitLog Demo`, by its UDID. It never uses `booted`, never erases, and never installs on any other simulator.
- Checks after code changes:
  - TEST: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
  - BUILDS: the four commands in `CLAUDE.md` (plain; `FITLOG_SWIFT_VERSION=6`; `FITLOG_SWIFT_VERSION=6 FITLOG_ACTOR_ISOLATION=MainActor`; `FITLOG_SWIFT_VERSION=6 build-for-testing`), each with `-destination 'generic/platform=iOS Simulator'`. Never pass `SWIFT_VERSION=6`.

## Review Focus

1. **The owner’s simulator is booted while the script runs.** Expected: the script touches only `FitLog Demo`. Test: Task 3 Step 2’s grep for `booted` returns 0, and every `simctl` call takes `"$UDID"`.
2. **A demo code path reaching the owner’s data** (the live accounts root, `Store.legacyFileURL`, the Keychain, `ActivePlan` in tests). Expected: none. Test: Task 2’s `demoDepsNeverPointAtTheLiveAccount`.
3. **Demo code in the Release build.** Expected: absent. Test: Task 2 Step 7’s symbol count for `DemoData` in a Release build is 0 (and above 0 in Debug).
4. **A screenshot taken before its sheet is up or before dark mode applies.** Expected: each file shows its screen in its appearance. Test: Task 3 Step 5 opens every image and checks it.
5. **The bundle ID or team ID in the script’s console output.** Expected: neither. Test: Task 3 Step 4 counts both in the captured output (0).

---

### Task 1: Demo launch options and the made-up person

**Files:**
- Create: `FitLog/Demo/DemoLaunch.swift`
- Create: `FitLog/Demo/DemoData.swift`
- Test: `FitLogTests/DemoDataTests.swift`

**Interfaces:**
- Produces:
  - `nonisolated struct DemoLaunch: Equatable, Sendable { enum Sheet: String, Identifiable, Sendable { case plan, recipe; var id: String }; var tab: TabTheme; var sheet: Sheet?; static func parse(_ arguments: [String]) -> DemoLaunch?; static var current: DemoLaunch? }`
  - `nonisolated enum DemoData` with `static var user: FirebaseUser` (uid `demo-person`, a made-up name, an `example.com` email), `static var answers: SetupAnswers`, `static func startKey(today: String) -> String`, `static func plan(today: String) -> PersonalPlan` (with meals), `static func days(today: String, plan: PersonalPlan) -> [DayLog]`, `static func recipe(plan: PersonalPlan) -> (slotId: String, meal: PlannedMeal)?` (today’s picked lunch).
  - Both files are wrapped in `#if DEBUG` … `#endif`; so is the test file.

- [ ] **Step 1: Write the failing tests** in `FitLogTests/DemoDataTests.swift` (`struct DemoDataTests`, Swift Testing):

```swift
@Test func demoModeNeedsTheSwitch() {
    #expect(DemoLaunch.parse(["FitLog"]) == nil)
    #expect(DemoLaunch.parse(["FitLog", "-FitLogDemo", "NO"]) == nil)
    #expect(DemoLaunch.parse(["FitLog", "-FitLogDemoTab", "body"]) == nil)
    #expect(DemoLaunch.parse(["FitLog", "-FitLogDemo", "YES"]) == DemoLaunch(tab: .food, sheet: nil))
}
@Test func theTabAndSheetComeFromTheirArguments() {
    let args = ["FitLog", "-FitLogDemo", "YES", "-FitLogDemoTab", "progress", "-FitLogDemoSheet", "recipe"]
    #expect(DemoLaunch.parse(args) == DemoLaunch(tab: .progress, sheet: .recipe))
}
@Test func unknownValuesFallBackToTheDefaults() {
    let args = ["FitLog", "-FitLogDemo", "YES", "-FitLogDemoTab", "nope", "-FitLogDemoSheet", "nope"]
    #expect(DemoLaunch.parse(args) == DemoLaunch(tab: .food, sheet: nil))
    #expect(DemoLaunch.parse(["FitLog", "-FitLogDemo", "YES", "-FitLogDemoTab"]) == DemoLaunch(tab: .food, sheet: nil))
}
@Test func thePersonIsNotTheOwner() {
    let a = DemoData.answers
    #expect(a.training != TrainingAnswers.legacy)
    #expect(a.training.days == 3 && a.training.weekdays == [1, 3, 5])
    #expect(a.training.equipment == .fullGym && a.training.minutes == 60)
    #expect(a.training.experience == .experienced && a.training.soreSpots == [.knees])
    #expect(a.food.diet == .meat && !a.food.snack)
    #expect(PlanRules.problem(a.about, pregnant: false) == nil)
}
@Test(arguments: ["2026-12-30", "2027-01-03", "2027-01-04", "2027-02-27"])
func everyLaunchDayIsWeekSixWithAWorkoutToday(today: String) {
    let plan = DemoData.plan(today: today)
    let start = DemoData.startKey(today: today)
    #expect(DayKit.mondayIndex(start) == 0)
    #expect(plan.numbers.startKey == start && plan.week(today) == 6 && plan.setup != nil)
    let days = DemoData.days(today: today, plan: plan)
    #expect(days.first?.date == start && days.last?.date == today)
    #expect(days.count == DayKit.diff(start, today) + 1)
    let now = days.last!
    #expect(now.meals["breakfast"]?.meal != nil && now.meals["lunch"]?.meal != nil && now.meals["dinner"] == nil)
    #expect(now.workout.session != nil && now.workout.session != "rest" && !now.workout.done)
    #expect(!now.workout.sets.isEmpty)
}
@Test func theMealsAreCompleteAndPassTheChecks() throws {
    let plan = DemoData.plan(today: "2026-12-30")
    let meals = try #require(plan.meals)
    #expect(meals.slots.map(\.id) == ["breakfast", "lunch", "dinner"])
    for slot in meals.slots {
        #expect(slot.options.count == 3 && slot.wanted == 0 && !slot.failed && !slot.replacing)
        for meal in slot.options {
            let taken = slot.options.filter { $0.id != meal.id }.map(\.name)
            let context = MealCheckContext(food: meals.food, kcal: slot.kcal, protein: slot.protein, takenNames: taken)
            #expect(MealCheck.problems(written(meal), context).isEmpty, "\(meal.name)")
            #expect(meal.ingredients.allSatisfy { (5...600).contains($0.grams) })
        }
    }
}
@Test func theLogTrendsDownAndIsTheSameEveryTime() {
    let plan = DemoData.plan(today: "2026-12-30")
    let a = DemoData.days(today: "2026-12-30", plan: plan)
    #expect(a == DemoData.days(today: "2026-12-30", plan: plan))
    let weights = a.compactMap(\.weight)
    #expect(weights.count >= a.count - 6)
    let first = weights.prefix(7).reduce(0, +) / 7, last = weights.suffix(7).reduce(0, +) / 7
    #expect(first - last >= 1.5)
    let names = Set(plan.meals!.slots.flatMap(\.options).map(\.name))
    #expect(a.allSatisfy { $0.meals.values.allSatisfy { $0.meal.map { names.contains($0.name) } ?? true } })
}
@Test func theRecipeIsTodaysLunch() throws {
    let plan = DemoData.plan(today: "2026-12-30")
    let today = DemoData.days(today: "2026-12-30", plan: plan).last!
    let recipe = try #require(DemoData.recipe(plan: plan))
    #expect(recipe.slotId == "lunch" && recipe.meal.id == today.meals["lunch"]?.meal?.id)
}
```

Add a private helper `written(_ meal: PlannedMeal) -> WrittenMeal` in the test file that copies the name, `prepMinutes`, `planAhead`, steps and each ingredient into `WrittenIngredient`.

- [ ] **Step 2: Run the tests to see them fail**

Run: TEST with `-only-testing:FitLogTests/DemoDataTests`
Expected: build failure, `DemoLaunch` and `DemoData` not found.

- [ ] **Step 3: Implement `DemoLaunch` in `FitLog/Demo/DemoLaunch.swift`**

`parse` returns nil unless `-FitLogDemo` is followed by `YES`; reads the value after each other flag; matches `TabTheme(rawValue:)` and `Sheet(rawValue:)`, defaulting to `.food` and nil. `current` is a computed property over `ProcessInfo.processInfo.arguments`.

- [ ] **Step 4: Implement `DemoData` in `FitLog/Demo/DemoData.swift`**

- `answers`: made-up `AboutYou` (an eligible adult; goal weight that `PlanRules` accepts, giving a plan of roughly 12 to 20 weeks); training as the test pins; food: `.meat`, no rules, no allergies, cuisines `["Mediterranean", "Mexican"]`, a made-up city, oven and blender, comfortable skill, 30 cooking minutes, moderate budget, no snack.
- `startKey(today:)`: the Monday of today’s week (`DayKit.add(today, days: -DayKit.mondayIndex(today))`) minus 35 days.
- `plan(today:)`: `PlanRules.makePlan(answers, startKey:)`, then `.withMeals(...)` with a `MealPlan` whose slots come from `MealSlots.targets(kcal:protein:snack:)` for the plan’s kcal and protein, generation `demo`, version 1, no reasons, three options a slot, `wanted: 0`.
- The nine meals are hand-written base recipes (Mediterranean or Mexican, 3 to 7 ingredients, 2 to 5 steps, a prep time within 30 minutes), protein-rich enough to pass the protein check. Each is scaled to its slot’s kcal at build time (grams and macros multiplied by target ÷ base kcal, grams rounded to 5 g, macros to 0.1), so a change to the answers keeps the meals fitting. Meal IDs: `demo-<slot>-<n>`.
- `days(today:plan:)`: one `DayLog` per day from the start to today, all from fixed tables indexed by day number (no randomness, no `UUID()`, no extras):
  - weight from the start weight down at about 0.6 kg a week plus a fixed wobble table, rounded to 0.1; a few days skipped; waist each Monday, slowly down;
  - breakfast, lunch and dinner picked, cycling A, B, C, with `meal` set to the option’s `snapshot` and portion 1;
  - on `plan.plannedSession(day)` training days: `workout.session` set, every exercise of `TrainingBuilder.session(key, in: plan.trainingPlan)` logged with `DayKit.setCount(exercise.sets, index:, phase: plan.phases.phase(plan.week(day)))` sets, weights rising a little each week (`w` nil for exercises with `load == false` or `timed`), `done: true`, some days with cardio minutes;
  - steps, water (6 to 10) and sleep from tables, a short note on a few days;
  - today: breakfast and lunch only, the session for today (the first training session of the week when `plannedSession(today)` is `rest`), the first half of its exercises logged, `done: false`, 4 glasses, steps about 4,000.
- `recipe(plan:)`: the lunch option today’s log picked.

- [ ] **Step 5: Run the tests to see them pass**

Run: TEST with `-only-testing:FitLogTests/DemoDataTests`
Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add FitLog/Demo FitLogTests/DemoDataTests.swift
git commit -m "feat: demo launch options and a made-up person for screenshots"
```

---

### Task 2: Demo services and the app hooks

**Files:**
- Create: `FitLog/Demo/DemoServices.swift`
- Create: `FitLog/Demo/DemoSheet.swift`
- Create: `FitLog/AppLaunch.swift`
- Modify: `FitLog/FitLogApp.swift` (the `Session` deps, Firebase configure, `RootView` opening tab, the demo sheet)
- Test: `FitLogTests/DemoServicesTests.swift`

**Interfaces:**
- Consumes: `DemoLaunch`, `DemoData` (Task 1).
- Produces:
  - `#if DEBUG` `enum DemoServices { static var root: URL; static func prepare(root: URL, today: String) throws; static func deps(root: URL, planBox: PlanBox) -> SessionDeps }` plus private fakes `DemoRemote: RemoteStore` (holds a `RemoteProfile`), `DemoVault: SessionVault`, `DemoAuth: FirebaseAuthAPI`, `DemoGoogle: GoogleTokenExchanging`, `DemoMealWriter: MealWriter` (`isConfigured` false, `write` throws).
  - `@MainActor enum AppLaunch { static func sessionDeps() -> SessionDeps; static var configuresFirebase: Bool; static var openingTab: TabTheme }` (not inside `#if DEBUG`; its demo branches are).
  - `RootView.init(openingDay: String, tab: TabTheme = .food)`.
  - `#if DEBUG` `struct DemoSheet: ViewModifier` (presents `PlanSheet()` or `RecipeSheet(meal:slotId:portion: 1, canReplace: true)`).

- [ ] **Step 1: Write the failing tests** in `FitLogTests/DemoServicesTests.swift` (`@MainActor struct DemoServicesTests`, inside `#if DEBUG`), using `StoreTests.Folder()` for the root:

```swift
@Test func aDemoLaunchOpensReadyOnTheMadeUpPerson() async throws {
    let folder = StoreTests.Folder()
    try DemoServices.prepare(root: folder.url, today: DayKit.today)
    let box = PlanBox(.signedOut)
    let session = Session(deps: DemoServices.deps(root: folder.url, planBox: box))
    session.start()
    #expect(session.phase == .ready)
    #expect(session.user?.uid == "demo-person")
    #expect(box.current == DemoData.plan(today: DayKit.today))
    #expect(session.store?.days[DayKit.today] != nil)
}
@Test func prepareStartsFromScratch() throws {
    let folder = StoreTests.Folder()
    let stray = folder.url.appendingPathComponent("stray.txt")
    try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
    try Data("x".utf8).write(to: stray)
    try DemoServices.prepare(root: folder.url, today: DayKit.today)
    #expect(!FileManager.default.fileExists(atPath: stray.path(percentEncoded: false)))
}
@Test func demoDepsNeverPointAtTheLiveAccount() {
    let folder = StoreTests.Folder()
    let deps = DemoServices.deps(root: folder.url, planBox: PlanBox(.signedOut))
    let live = SessionDeps.live()
    #expect(deps.accountsRoot != live.accountsRoot && deps.legacyFileURL != Store.legacyFileURL)
    #expect(deps.accountsRoot.path.hasPrefix(folder.url.path) && deps.legacyFileURL.path.hasPrefix(folder.url.path))
    #expect(!(deps.vault is KeychainVault) && !deps.isTestHost && !deps.mealWriter.isConfigured)
    #expect(deps.config == AppConfig(apiKey: "demo", projectID: "demo", googleClientID: "demo", bundleID: "demo"))
    #expect(DemoServices.root.path.hasPrefix(FileManager.default.temporaryDirectory.path))
}
@Test func theDemoServerAcceptsEverythingAndKeepsNothing() async throws {
    let folder = StoreTests.Folder()
    try DemoServices.prepare(root: folder.url, today: DayKit.today)
    let remote = DemoServices.deps(root: folder.url, planBox: PlanBox(.signedOut)).makeRemote("demo-person", NoTokens())
    #expect(try await remote.fetchProfile()?.personalPlan.numbers.startKey == DemoData.startKey(today: DayKit.today))
    try await remote.saveDays([])
    #expect(try await remote.fetchDays(since: nil).records.isEmpty)
}
```

`NoTokens` is a test-local `IDTokenSource` that throws. If `SessionDeps.live()` can’t be called in the test host, compare against `FileManager`’s Application Support `Accounts` path instead.

- [ ] **Step 2: Run the tests to see them fail**

Run: TEST with `-only-testing:FitLogTests/DemoServicesTests`
Expected: build failure, `DemoServices` not found.

- [ ] **Step 3: Implement `DemoServices` in `FitLog/Demo/DemoServices.swift`**

- `root`: `temporaryDirectory/FitLogDemo`.
- `prepare(root:today:)`: removes `root`, creates `root/Accounts/demo-person/`, writes `account.json` (`DemoData.user`), `profile.json` (`RemoteProfile` from `DemoData.plan(today:)`, `updatedAt` now) with `AccountFiles`’ own writers, and `daily-log.json` as a `Backup(version: 1, exportedAt:, days:)` encoded with `Backup.encoder()`.
- `deps(root:planBox:)`: the made-up config; the fakes; `vault` holds `StoredSession(user: DemoData.user, refreshToken: "demo")` (save and delete do nothing); `accountsRoot: root/Accounts`; `legacyFileURL: root/daily-log.json` (never written); `exportsFolder: root/Exports`; `today: { DayKit.today }`; `now: { Date() }`; `isOnline: { true }`; `isTestHost: false`; `mealModels: MealModels.chain`; `mealSleep` as live. `DemoRemote` reads `profile.json` once from `root` at creation, returns it from `fetchProfile`, returns an empty `DayBatch(records: [], readTime: nil)`, and does nothing on save or delete.

- [ ] **Step 4: Implement `AppLaunch` and the hooks**

- `AppLaunch.sessionDeps()`: in Debug, when `DemoLaunch.current` is set and it isn’t the test host, `try? DemoServices.prepare(root: DemoServices.root, today: DayKit.today)` and return `DemoServices.deps(root: DemoServices.root, planBox: ActivePlan.shared)`; otherwise `.live()`. A failed prepare leaves no `account.json`, so the app opens signed out on the demo services: still nothing real.
- `configuresFirebase`: false in demo mode or the test host. `openingTab`: the demo tab in demo mode, else `.food`.
- `FitLogApp`: `Session(deps: AppLaunch.sessionDeps())`; `init` configures Firebase only when `AppLaunch.configuresFirebase`.
- `RootView.init(openingDay:tab:)` sets `_tab`. `ScreenForPhase` passes `AppLaunch.openingTab`, and in Debug applies `.modifier(DemoSheet(launch:))` on `RootView` before its `.environmentObject` calls, so the sheet has the store, sync and meals.
- `DemoSheet`: holds `@State private var shown: DemoLaunch.Sheet?`; in `.task`, waits 300 ms, then sets it from the launch; `.sheet(item: $shown)` shows `PlanSheet()` or the recipe from `DemoData.recipe(plan: ActivePlan.shared.current)`.

- [ ] **Step 5: Run the tests to see them pass**

Run: TEST with `-only-testing:FitLogTests/DemoServicesTests`
Expected: all pass.

- [ ] **Step 6: Run the whole suite and the four builds**

Run: TEST, then BUILDS.
Expected: every test passes; four builds with no errors and no new warnings.

- [ ] **Step 7: Show that Release carries no demo code**

Run: build Release for the simulator (`xcodebuild -project FitLog.xcodeproj -scheme FitLog -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath build/release-check build -quiet`), then `nm build/release-check/Build/Products/Release-iphonesimulator/FitLog.app/FitLog | grep -c DemoData`, and the same `nm | grep -c DemoData` on a Debug build’s binary.
Expected: 0 for Release, above 0 for Debug.

- [ ] **Step 8: Commit**

```bash
git add FitLog/Demo FitLog/AppLaunch.swift FitLog/FitLogApp.swift FitLogTests/DemoServicesTests.swift
git commit -m "feat: Debug-only demo mode on made-up services, opening on a chosen tab or sheet"
```

---

### Task 3: The screenshot script and the screenshots

**Files:**
- Create: `scripts/demo-screenshots.sh` (executable)
- Create: `docs/screenshots/{food,training,body,progress,plan,recipe}-{light,dark}.png` (12 files, written by the script)
- Scratch only (never committed): the privacy check script in the session scratchpad

**Interfaces:**
- Consumes: the launch arguments from Task 1 and demo mode from Task 2.

- [ ] **Step 1: Write `scripts/demo-screenshots.sh`**

`set -euo pipefail`; runs from the repo root; `xcodegen generate --quiet` when `FitLog.xcodeproj` is missing. Then:
1. Finds the UDID of the simulator named `FitLog Demo` from `xcrun simctl list devices --json` (parsed with `python3 -I`); creates it with `xcrun simctl create "FitLog Demo" com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro <newest iOS runtime id>` when missing.
2. `xcrun simctl boot "$UDID"` if it’s shut down, then `xcrun simctl bootstatus "$UDID" -b`.
3. Builds Debug for `-destination "id=$UDID"` with `-derivedDataPath build/demo -quiet`, all output to `build/demo-build.log`; on failure prints "Build failed, see build/demo-build.log" and exits.
4. Reads the bundle ID with `/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier'` into a variable, never echoed. Installs with `xcrun simctl install "$UDID" <app>`.
5. `xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 --dataNetwork wifi`.
6. For appearance in `light dark` (`xcrun simctl ui "$UDID" appearance <mode>`), for each screen (`food`, `training`, `body`, `progress` as `-FitLogDemoTab`; `plan`, `recipe` as `-FitLogDemoSheet`): `xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -FitLogDemo YES …` with output to `/dev/null`, sleeps 4 s (6 s for a sheet), `xcrun simctl io "$UDID" screenshot` to a temp file, `sips --resampleWidth 600` into `docs/screenshots/<screen>-<mode>.png`, `xcrun simctl terminate "$UDID" "$BUNDLE"`. Prints one line per saved file.
7. Ends with the appearance back to light and `xcrun simctl status_bar "$UDID" clear`.

- [ ] **Step 2: Check the script’s safety rules**

Run: `grep -c booted scripts/demo-screenshots.sh; grep -nE 'simctl (launch|install|io|ui|terminate|status_bar|boot)' scripts/demo-screenshots.sh | grep -vc '"\$UDID"'`
Expected: `0` and `0` (every acting `simctl` call names `"$UDID"`). Then `bash -n scripts/demo-screenshots.sh` exits 0.

- [ ] **Step 3: Run the script**

Run: `scripts/demo-screenshots.sh 2>&1 | tee build/demo-run.out`
Expected: 12 "saved" lines; `ls docs/screenshots | wc -l` is 12; `sips -g pixelWidth docs/screenshots/*.png` shows 600 for each.

- [ ] **Step 4: Check the output for private values (counts only)**

Run a `python3 -I` check that reads the bundle ID and `DEVELOPMENT_TEAM` from `Config/Personal.xcconfig` and counts them in `build/demo-run.out` and in `scripts/demo-screenshots.sh`, printing only the counts.
Expected: all 0.

- [ ] **Step 5: Look at every screenshot**

Open each of the 12 images. Each must show its screen in its appearance: the tab named, the plan sheet or the recipe sheet up (not still sliding in), a 9:41 status bar, the made-up person’s data, no sign-in screen, no error notice, no RepDB picture. Rerun with longer waits if any is caught mid-animation.

- [ ] **Step 6: The privacy check against the owner’s numbers (counts only)**

Write a scratchpad `python3 -I` script (never in the repo) that:
- takes the bundle ID from `Config/Personal.xcconfig` in a variable, never printed;
- finds the owner’s simulator(s): every available simulator other than `FitLog Demo` where `xcrun simctl get_app_container <udid> "$BUNDLE" data` succeeds and holds `Library/Application Support/Accounts/*/profile.json`; reads every account’s `profile.json` (`plan` numbers) and `daily-log.json` (weights, waist), read-only;
- reads the demo’s `profile.json` and `daily-log.json` from the `FitLog Demo` container’s `tmp/FitLogDemo/Accounts/demo-person/`;
- prints only a match count for each category: weights (rounded to 0.1 kg), waist (0.1), each plan number (kcal, protein, carbs, fat, goal weight, diet-break kcal and the rest of `PlanNumbers`’ numbers).

Expected: every count 0. On a match: change the made-up answers or the weight table in `DemoData`, rerun Task 1’s tests, rerun Steps 3 to 6.

- [ ] **Step 7: Commit**

```bash
git add scripts/demo-screenshots.sh docs/screenshots
git commit -m "feat: screenshot script and demo screenshots in light and dark"
```

---

### Task 4: README, setup guide and project docs

**Files:**
- Modify: `README.md` (rewritten)
- Create: `docs/SETUP.md`
- Modify: `CLAUDE.md`, `docs/PROJECT.md`

**Interfaces:**
- Consumes: the 12 files in `docs/screenshots/` (Task 3), `FitLog/Assets.xcassets/AppIcon.appiconset/AppIcon.png` and `AppIcon-dark.png`.

- [ ] **Step 1: Write `docs/SETUP.md`**

The current README’s setup content, kept whole and updated: the XcodeGen route first (`brew install xcodegen`, `xcodegen generate`, signing in `Config/Personal.xcconfig`), then the manual Xcode steps; device install and Developer Mode; Firebase through `docs/FIREBASE-SETUP.md` with all five values (by name only: `FITLOG_FIREBASE_API_KEY`, `FITLOG_FIREBASE_PROJECT_ID`, `FITLOG_GOOGLE_CLIENT_ID`, `FITLOG_FIREBASE_APP_ID`, `FITLOG_FIREBASE_SENDER_ID`) and what a build without them shows; every 7 days; backups; Xcode errors; redoing the screenshots with `scripts/demo-screenshots.sh` (Xcode and XcodeGen needed; it makes its own `FitLog Demo` simulator).

- [ ] **Step 2: Rewrite `README.md`** in the spec’s order:

1. Centred header: the icon as `<picture>` (`AppIcon-dark.png` for `prefers-color-scheme: dark`, `AppIcon.png` otherwise, width 120), `FitLog`, a one-line description, static shields.io badges for iOS 17+, Swift 6 and SwiftUI.
2. The four tabs in one centred row, each a `<picture>` (dark source for `prefers-color-scheme: dark`, light `img`, width 200, alt text naming the tab).
3. **What it does**: the six points from the spec.
4. Your plan and the recipe side by side, the same `<picture>` pattern.
5. **How it’s built**: local first with REST sync to Firestore; plan, training and meal checks as pure rules covered by unit tests (no count); Swift 6 strict concurrency; Google sign-in with PKCE and no SDK; Firebase AI Logic with App Check for meals; free tiers only.
6. **Privacy**: logs live on the phone and in each person’s own account; no personal data in the repo.
7. **Run it yourself**: it’s a personal app installed with Xcode and a free Apple ID, not on the App Store; link to `docs/SETUP.md`.
8. **Built with Claude Code**: one line linking [Claude Code](https://claude.com/claude-code), naming `CLAUDE.md` and `docs/superpowers/`.
9. **Credits**: RepDB, as now.

- [ ] **Step 3: Update `CLAUDE.md` and `docs/PROJECT.md`**

- `CLAUDE.md`: the XcodeGen fallback points to `docs/SETUP.md`; a status line for December 30, 2026 (demo mode, screenshots, README); a Files table row for `Demo/` (`DemoLaunch`, `DemoData`, `DemoServices`, `DemoSheet`) and one for `AppLaunch.swift`; Rules: demo mode is Debug-only, never configures Firebase and never touches the live account; screenshots come only from demo mode via `scripts/demo-screenshots.sh` on the `FitLog Demo` simulator, which never uses `booted`; redo them after a visible change to a tab, the plan sheet or the recipe sheet, and run the privacy check before committing them.
- `docs/PROJECT.md`: a short "Demo mode" section (what it is, the launch arguments, where the data comes from).

- [ ] **Step 4: Check the docs**

Run: `grep -c '—' README.md docs/SETUP.md` (expected 0 each); a link check that every relative path in `README.md` and `docs/SETUP.md` exists (`python3 -I` over the markdown links and `src`/`srcset` values); the Task 3 Step 4 counts over `README.md` and `docs/SETUP.md` (expected 0).
Then open the README in the markdown preview to check the layout.

- [ ] **Step 5: Commit**

```bash
git add README.md docs/SETUP.md CLAUDE.md docs/PROJECT.md
git commit -m "docs: README for people browsing GitHub, setup guide moved to docs/SETUP.md"
```
