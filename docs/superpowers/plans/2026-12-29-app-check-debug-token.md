# App Check with a debug token: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Meal writing keeps working with App Check enforced, using each device’s own App Check debug token, which the Account screen shows and checks.

**Architecture:** `FirebaseSetup.configure` installs the App Check debug provider before Firebase starts, so Firebase AI Logic attaches a token by itself. A pure `MealDeviceState` (no Firebase) holds the card’s lines; `FirebaseMealWriter.swift` (the only Firebase file) reads the device token and checks it; a `MealDeviceCard` on the Account screen shows the result.

**Tech Stack:** SwiftUI, Swift Testing, firebase-ios-sdk 13.3.0 (`FirebaseAILogic`, now also `FirebaseAppCheck`), XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-29-app-check-debug-token-design.md`

## Global Constraints

- Builds with no warnings in our files in Swift 5, `FITLOG_SWIFT_VERSION=6`, and `FITLOG_SWIFT_VERSION=6 FITLOG_ACTOR_ISOLATION=MainActor`, plus `build-for-testing FITLOG_SWIFT_VERSION=6`. Never pass `SWIFT_VERSION=6`.
- `FitLog/Meals/FirebaseMealWriter.swift` is the only file that imports `FirebaseAILogic`, `FirebaseCore` or `FirebaseAppCheck`. The test target never imports them.
- The token is never logged by our code and never appears in the repo, docs, tests, config or memory. Tests use made-up strings.
- Colours come from `Theme` and `TabTheme` only. UI text: sentence case, ’ for apostrophes, no em dashes.
- Views that take parameters and also have `@State private var` get an explicit `init`.
- The five build values stay five. No change to sign-in, sync, the day data or the meal error states.
- Simulator checks: build, install over the existing app, launch, screenshot. Never tap, uninstall or reset; the simulator is signed in to the owner’s real account. Screenshots stay in the scratchpad.

## Review Focus

1. A build without the meal-writing values: the card is hidden and nothing calls the debug provider without a Firebase app (`deviceToken()` returns nil first). Pinned by the Task 1 test `deviceTokenIsNilWithoutFirebase`.
2. Opening Account while offline: the card says "Connect to the internet to check meal writing.", not "isn’t registered". Pinned by the Task 1 test `aFailedCheckIsOfflineOnlyForALinkProblem`.
3. Tapping Check again while a check runs, or closing the screen mid-check: the newest check’s result is shown and a late result from an earlier one is dropped. Pinned by the view’s check counter (Task 2, step 3), seen in review.
4. The largest text size and dark mode: the card’s text wraps and stays readable. Simulator screenshot in Task 2 (dark mode only if the simulator is already in it; no settings changes).
5. A registered device whose token is later revoked in the console: the next check says "isn’t registered" again and the Copy button comes back. Pinned by the `MealDeviceState` rules in Task 1 (`showsCopy` is true only for `.notRegistered`).

---

### Task 1: The App Check wiring and the card’s rules

**Files:**
- Create: `FitLog/Meals/MealDeviceCard.swift` (the `MealDeviceState` enum only in this task)
- Modify: `FitLog/Meals/FirebaseMealWriter.swift` (imports, `FirebaseSetup`, a `MealDeviceState` extension)
- Modify: `project.yml` (the FitLog target’s dependencies)
- Test: `FitLogTests/MealDeviceCardTests.swift`

**Interfaces:**
- Produces, in `MealDeviceCard.swift` (no Firebase import):
  `nonisolated enum MealDeviceState: Equatable, Sendable { case checking, registered, notRegistered, offline }` with
  `var line: String`, `var showsCopy: Bool`, `var showsCheckAgain: Bool`.
- Produces, in `FirebaseMealWriter.swift`:
  `@MainActor static func FirebaseSetup.deviceToken() -> String?`,
  `nonisolated static func FirebaseSetup.checkDevice() async -> MealDeviceState`,
  `nonisolated static func MealDeviceState.after(_ error: Error) -> MealDeviceState`.

- [ ] **Step 1: Write the failing tests** in `FitLogTests/MealDeviceCardTests.swift` (`@testable import FitLog`, no Firebase import):

```swift
@Test func eachStateHasItsLine() {
    #expect(MealDeviceState.checking.line == "Checking…")
    #expect(MealDeviceState.registered.line == "This phone can write meals.")
    #expect(MealDeviceState.notRegistered.line == "This phone isn’t registered for meal writing yet. Copy its token and add it in the Firebase console: App Check, Apps, your iOS app, Manage debug tokens.")
    #expect(MealDeviceState.offline.line == "Connect to the internet to check meal writing.")
}

@Test func onlyAnUnregisteredPhoneShowsItsToken() {
    #expect(MealDeviceState.notRegistered.showsCopy)
    for s in [MealDeviceState.checking, .registered, .offline] { #expect(!s.showsCopy) }
    #expect(MealDeviceState.notRegistered.showsCheckAgain && MealDeviceState.offline.showsCheckAgain)
    #expect(!MealDeviceState.checking.showsCheckAgain && !MealDeviceState.registered.showsCheckAgain)
}

@Test func aFailedCheckIsOfflineOnlyForALinkProblem() {
    #expect(MealDeviceState.after(NSError(domain: "com.firebase.appCheck", code: 1)) == .offline)   // serverUnreachable
    #expect(MealDeviceState.after(URLError(.notConnectedToInternet)) == .offline)
    #expect(MealDeviceState.after(URLError(.cannotFindHost)) == .offline)
    #expect(MealDeviceState.after(NSError(domain: "com.firebase.appCheck", code: 0)) == .notRegistered)   // unknown, e.g. a 403
    #expect(MealDeviceState.after(NSError(domain: "com.firebase.appCheck", code: 2)) == .notRegistered)
}

@MainActor @Test func deviceTokenIsNilWithoutFirebase() {
    // The test host never starts Firebase (no values in the test build’s plist), so no token is read.
    #expect(FirebaseSetup.deviceToken() == nil)
}
```

- [ ] **Step 2: Run them to see them fail**

Run: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/MealDeviceCardTests`
Expected: build failure, `MealDeviceState` and `FirebaseSetup.deviceToken` not found.

- [ ] **Step 3: Add `FirebaseAppCheck`** to the FitLog target’s dependencies in `project.yml`, as a second entry `- package: Firebase` / `product: FirebaseAppCheck` after `FirebaseAILogic`. Run `xcodegen generate`.

- [ ] **Step 4: Implement `MealDeviceState`** in `FitLog/Meals/MealDeviceCard.swift` with the lines above.

- [ ] **Step 5: Implement the Firebase side** in `FitLog/Meals/FirebaseMealWriter.swift`:
  - `import FirebaseAppCheck`.
  - In `FirebaseSetup.configure`, after the guard and before `FirebaseApp.configure(options:)`: `AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())`.
  - `deviceToken()`: nil when `FirebaseApp.app()` is nil; otherwise `AppCheckDebugProvider(app:)?.localDebugToken()`.
  - `checkDevice()`: returns `.notRegistered` when `FirebaseApp.app()` is nil (unreachable in practice: the card is hidden then). Otherwise a successful `try await AppCheck.appCheck().token(forcingRefresh: false)` gives `.registered`, and a thrown error gives `MealDeviceState.after(error)`.
  - `MealDeviceState.after(_:)`: `.offline` when the error is in `AppCheckErrorDomain` with `AppCheckErrorCode.serverUnreachable.rawValue`, or when `MealWriteError.from(error) == .offline`; otherwise `.notRegistered`.

- [ ] **Step 6: Run the tests**

Run: the Step 2 command. Expected: `MealDeviceCardTests` pass.

- [ ] **Step 7: Run the four builds** (Global Constraints). Expected: all succeed, no warnings in our files.

- [ ] **Step 8: Commit**

```bash
git add project.yml FitLog/Meals/MealDeviceCard.swift FitLog/Meals/FirebaseMealWriter.swift FitLogTests/MealDeviceCardTests.swift
git commit -m "feat: meal writing sends an App Check debug token, and the app can read and check it"
```

### Task 2: The Meal writing card on the Account screen

**Files:**
- Modify: `FitLog/Meals/MealDeviceCard.swift` (add the view)
- Modify: `FitLog/Account/AccountView.swift` (show it)

**Interfaces:**
- Consumes: `MealDeviceState`, `FirebaseSetup.deviceToken()`, `FirebaseSetup.checkDevice()` from Task 1.
- Produces: `struct MealDeviceCard: View` with `init(token: String, check: @escaping @Sendable () async -> MealDeviceState)`.

- [ ] **Step 1: Write `MealDeviceCard`**: a `.card()` with the title "Meal writing" (`.subheadline.weight(.semibold)`, `Theme.text`), the state’s `line` (`.subheadline`, `Theme.secondaryText`; `Theme.success` for `.registered`), then a row with "Copy this phone’s token" when `showsCopy` (puts `token` on `UIPasteboard.general`, then reads "Copied") and "Check again" when `showsCheckAgain`. Buttons use `.subheadline.weight(.semibold)` and `TabTheme.progress.accentText`, like the sync line’s Try again. Never show the token text itself.

- [ ] **Step 2: Run a check when the card appears and on Check again**: set `.checking`, await `check()`, then apply the result.

- [ ] **Step 3: Drop late results** with a `@State private var checkID = 0`: each check takes `checkID += 1` and applies its result only if `checkID` still matches. Run the first check from `.task`, so closing the screen cancels it.

- [ ] **Step 4: Show it on the Account screen**: in `AccountView`’s `VStack`, between the actions card and the progress view, `if let deviceToken { MealDeviceCard(token: deviceToken, check: { await FirebaseSetup.checkDevice() }) }`, where `@State private var deviceToken: String?` is set once in `.onAppear { deviceToken = FirebaseSetup.deviceToken() }`. Reading it in `body` would make a debug provider, and the SDK’s log line, on every redraw.

- [ ] **Step 5: Run the four builds and the full suite**

Run: the four builds, then `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: all succeed; the suite passes.

- [ ] **Step 6: Simulator check** (Global Constraints: launch and screenshot only). Build and install over the existing app, launch, and screenshot the Food tab to confirm the app still opens. The Account sheet can’t be opened without a tap, so the card itself is checked by the owner on the device.

- [ ] **Step 7: Commit**

```bash
git add FitLog/Meals/MealDeviceCard.swift FitLog/Account/AccountView.swift
git commit -m "feat: the Account screen shows whether this phone can write meals, with its App Check token"
```

### Task 3: Docs

**Files:**
- Modify: `docs/FIREBASE-SETUP.md` (section 8), `CLAUDE.md`, `docs/PROJECT.md` (line 125, "App Check is off.")

- [ ] **Step 1: `docs/FIREBASE-SETUP.md` section 8**: replace the "App Check stays off" note with the design’s six owner steps (add Firebase App Check API to the iOS key, install, copy the token from Account, add it under App Check, Apps, Manage debug tokens, Check again, leave App Check enforced), the January 21, 2027 re-enforcement, and that deleting the app makes a new token. Step 2 of section 8 lists five APIs on the key; update section 6’s list to match.

- [ ] **Step 2: `CLAUDE.md`**: the Constraints line names `FirebaseAppCheck` beside `FirebaseAILogic` (same package, App Check debug provider only); the files table’s `Meals/` row adds `MealDeviceCard` and says `FirebaseMealWriter` also imports `FirebaseAppCheck`, and the `Account/` row’s `AccountView` mentions the Meal writing card; the import rule names all three modules; a Current status line for December 29 (App Check with a per-device debug token, why, the Personal Team finding); "Next" swaps the App Check worry for the owner’s steps; the manual checklist gains the card ("Account shows Meal writing: isn’t registered, Copy, then after adding the token in the console, Check again says This phone can write meals; offline says Connect to the internet…").

- [ ] **Step 3: `docs/PROJECT.md`**: "App Check is off." becomes one sentence on the debug provider and the per-device token.

- [ ] **Step 4: Check the docs**: `grep -n "App Check stays off\|App Check is off" docs/*.md CLAUDE.md` prints nothing; the usual secret scan of added lines (its patterns are kept outside the repo) prints 0.

- [ ] **Step 5: Commit**

```bash
git add docs/FIREBASE-SETUP.md CLAUDE.md docs/PROJECT.md
git commit -m "docs: App Check with a per-device debug token for meal writing"
```
