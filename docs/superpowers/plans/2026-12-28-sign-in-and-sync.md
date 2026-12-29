# Sign-in and Account Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an "Add meal" button to "Something else". Then give every person a Google sign-in, a Firebase account that holds their log and plan numbers, and a local-first sync, without losing the owner's existing log.

**Architecture:**
- Task 1 is a self-contained Food tab change.
- Task 2 moves the plan numbers from compile-time constants into a lock-protected run-time value, so an account can supply them.
- Tasks 3 to 5 build the network edges against Google's and Firebase's documented web APIs. They have no SDKs and sit behind protocols, so they're unit tested with a fake transport.
- Tasks 6 to 8 add the account-aware `Store`, the sync engine (pure rules plus a main-actor coordinator) and the `Session` state machine that ties sign-in, migration, the plan and the account actions together.
- Task 9 adds the screens and wiring. Task 10 updates the docs and runs the live checks with the owner.

**Tech Stack:** SwiftUI (iOS 17), Swift Testing, `URLSession`, AuthenticationServices (`WebAuthenticationSession`), CryptoKit (SHA-256), Security (Keychain), Network (`NWPathMonitor`), `os` (`OSAllocatedUnfairLock`), Firebase Auth and Cloud Firestore REST APIs, Google OAuth 2.0 for iOS (PKCE).

**Spec:** `docs/superpowers/specs/2026-12-28-sign-in-and-sync-design.md`

## Global Constraints

- **Platform and builds.** iOS 17.0+, SwiftUI. Builds with no warnings in Swift 5, `SWIFT_VERSION=6`, and `SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`. Ignore Xcode's `appintentsmetadataprocessor` line.
- **No third-party packages.** Apple frameworks only: Foundation, SwiftUI, AuthenticationServices, CryptoKit, Security, Network, os.
- **Free only.** Firebase Spark plan, Google sign-in in Testing, free Personal Team. No paid capability or entitlement.
- **Never change the bundle ID or team.** Never commit `Config/Personal.xcconfig`.
- **Public repo.** No Firebase project ID, API key, Google client ID, bundle ID, team ID, device ID or personal plan numbers in any committed file, including tests, fixtures, docs and this plan. Tests use made-up values: `AppConfig(apiKey: "test-key", projectID: "test-project", googleClientID: "123-abc.apps.googleusercontent.com", bundleID: "com.example.fitlog")`.
- **Day JSON format and field names unchanged** (`docs/PROJECT.md` section 4). New persisted fields decode with `decodeIfPresent` and a default. Numbers go through `sane(_:_:)` or a range.
- **Day data changes** only through `store.update`, `setWeight` and `setReps`, plus the two sync entry points this plan adds to `Store` (`applyRemote`, `adopt`).
- **Colours** from `Theme` and `TabTheme` only. New text colours pass `ThemeTests`.
- **Writing style.** No em dashes; `’` for apostrophes in UI strings; sentence case; plain wording.
- **Views** that take parameters and have `@State private var` get an explicit `init`. No non-Sendable `static let` (formatters, encoders, `[String: Any]`); create them on demand.
- **Isolation rule.** New pure value types and the network layer are `nonisolated` and `Sendable`. They never touch `DayLog`, `DayKit` (except the date helpers Task 2 marks `nonisolated`), `Plan` or `Store`, which keep the default isolation.
  - Converting between `DayLog` and JSON text happens in default-isolation code: `DayCodec`, `Store`, `SyncEngine`, `Session`.
  - The network layer carries days as JSON strings (`DayRecord`).
- **Unit tests** never use the network or the user's keychain item. The one real-keychain test uses its own service name and deletes what it writes.
- **XcodeGen.** New files are picked up by `xcodegen generate` (`project.yml` includes all of `FitLog/` and `FitLogTests/`, subfolders too). Run it after adding files; never set anything by hand in Xcode.
- **Commands:**
  - Generate: `xcodegen generate`
  - One suite: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/<Suite> 2>&1 | tail -30`
  - Full suite: the same without `-only-testing`.
  - Three-mode build (zsh):
    ```zsh
    for m in "" "SWIFT_VERSION=6" "SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor"; do
      xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' ${=m} build 2>&1 \
        | grep -E "warning:|error:|BUILD (SUCCEEDED|FAILED)" | grep -v appintents
    done
    ```
    Expected: `BUILD SUCCEEDED` three times and no `warning:` or `error:` lines.
- **Commit trailer:** every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **Add meal with the keyboard up.** Tapping Add meal while a number box is focused must add the meal on the first tap, even though the keyboard toolbar's see-through band swallows taps just above the keyboard. Checked by Task 1, Step 6 (simulator, software keyboard on).
2. **A download while typing.** A download landing while the person types on the visible day must not reset the field or lose text, and a change to another day must not touch the visible day's fields. Checked by Task 6 (`applyRemoteBumpsOnlyChangedDays`) and Task 7 (`downloadKeepsNewerLocalEdit`).
3. **App killed before an upload.** A change made just before the app is killed, or while offline, must upload on the next launch. Checked by Task 7 (`pendingSurvivesRestartAndUploadsOnSync`).
4. **The owner's upgrade.** The first sign-in on the owner's phone adopts `Documents/daily-log.json` and keeps the old file. The plan screen opens prefilled with the build values and start date 2026-12-28. Checked by Task 8 (`adoptAddsDaysMarksPendingAndKeepsOldFile`, `newAccountAfterAdoptStartsOnOriginalDate`) and Task 10's live check.
5. **Session revoked mid-use.** If the account is deleted elsewhere or the refresh token is revoked, the app returns to sign-in, keeps the local copy, and never crashes or deletes data. Checked by Task 8 (`rejectedSessionKeepsLocalCopy`).

---

### Task 1: "Add meal" button for "Something else"

**Files:**
- Modify: `FitLog/TodayView.swift` (`MealRow`, `CustomMealFields`; new `CustomMealSummary`)
- Modify: `FitLog/Models.swift` (`CustomMeal.isFilled`)
- Create: `FitLogTests/AddMealTests.swift`
- Commit with this task: `docs/superpowers/specs/2026-12-28-sign-in-and-sync-design.md`, `docs/superpowers/plans/2026-12-28-sign-in-and-sync.md`

**Interfaces:**
- Produces:
  - `extension CustomMeal { var isFilled: Bool }`: true when the trimmed name isn't empty or `kcal > 0`.
  - `enum MealRowDisplay { static func showsSummary(_ entry: MealEntry, editing: Bool) -> Bool }`: true when `entry.opt == "other"`, `entry.custom?.isFilled == true` and `!editing`.

- [ ] **Step 1: Write the failing tests** in `FitLogTests/AddMealTests.swift`:

```swift
import Testing
@testable import FitLog

struct AddMealTests {
    @Test func filledNeedsANameOrCalories() {
        #expect(!CustomMeal().isFilled)
        #expect(!CustomMeal(name: "   ").isFilled)
        #expect(CustomMeal(name: "Iced caffe latte").isFilled)
        #expect(CustomMeal(name: "", kcal: 130).isFilled)
        #expect(!CustomMeal(name: "", kcal: 0).isFilled)
    }

    @Test func summaryShowsOnlyForAFilledSomethingElseNotBeingEdited() {
        let latte = CustomMeal(name: "Iced caffe latte", kcal: 130, p: 8, c: 15, f: 4)
        #expect(MealRowDisplay.showsSummary(MealEntry(opt: "other", custom: latte), editing: false))
        #expect(!MealRowDisplay.showsSummary(MealEntry(opt: "other", custom: latte), editing: true))
        #expect(!MealRowDisplay.showsSummary(MealEntry(opt: "other", custom: CustomMeal()), editing: false))
        #expect(!MealRowDisplay.showsSummary(MealEntry(opt: "A", custom: latte), editing: false))
    }
}
```

- [ ] **Step 2: Run them.** `xcodegen generate`, then the one-suite command with `AddMealTests`.
  Expected: FAIL to compile, with "value of type 'CustomMeal' has no member 'isFilled'" and "cannot find 'MealRowDisplay'".

- [ ] **Step 3: Implement.**
  - **`Models.swift`:** add `isFilled` to `CustomMeal`.
  - **`TodayView.swift`:** add `MealRowDisplay`.
  - **`MealRow`:**
    - Gains `@State private var editingOther = false` and an explicit `init(key: String, slot: MealSlot)`.
    - `choose("other")` sets `editingOther = true` when it turns "Something else" on; turning it off keeps today's toggle.
    - When `MealRowDisplay.showsSummary(entry, editing: editingOther)` is true, it shows `CustomMealSummary`. Otherwise, with `opt == "other"`, it shows `CustomMealFields`.
  - **`CustomMealFields`:**
    - Gains `let onAdd: () -> Void`; update its explicit `init`.
    - Under the four boxes, it shows an "Add meal" button styled like "Add extra" (`TabTheme.food.accent` capsule, `TabTheme.food.onHeader` text).
    - The button is disabled unless the live saved value (`store.day(key).meal(slotID).custom`) `isFilled`.
    - The action calls `hideKeyboard()`, then `onAdd()`. `MealRow` passes `{ editingOther = false }`.
  - **`CustomMealSummary(custom: CustomMeal, onEdit: () -> Void)`:**
    - One row: a check in `Theme.success`, the name (or "Something else" when the name is empty), `"\(fmt(kcal)) kcal · \(fmt(p)) g P"` in `Theme.secondaryText`, and an "Edit" button in `TabTheme.food.accentText`.
    - Accessibility label: "\(name), \(kcal) calories, \(p) grams protein". Edit has its own label.
  - **Kept as is:** values still save as typed. Presets, portions and Skipped are unchanged.

- [ ] **Step 4: Run the tests.** The one-suite command with `AddMealTests`, then the full suite.
  Expected: PASS, and the full suite passes (92 existing tests + 2).

- [ ] **Step 5: Build in three modes.** Run the three-mode command.
  Expected: three `BUILD SUCCEEDED`, no warnings.

- [ ] **Step 6: Check by hand in the simulator** (Review Focus 1). Run on iPhone 18 Pro with the software keyboard on (I/O, Keyboard, Toggle Software Keyboard).
  1. On Breakfast, tap "Something else", type a name, focus the Calories box, type 130, then tap Add meal once.
     Expected: the boxes close into the summary on the first tap, and the card header shows "✓ 130 kcal".
     If the band swallows the tap, move the button out of its reach (for example onto the description field's row, beside Estimate). Ledger the ruling and re-check.
  2. Edit reopens the boxes with the same values.
  3. Switch day and back: the summary shows.
  4. Tap "Something else" on a fresh meal: the boxes show, and Add meal is disabled until a name or calories exist.

- [ ] **Step 7: Commit.**

```bash
git add FitLog/Models.swift FitLog/TodayView.swift FitLogTests/AddMealTests.swift \
  docs/superpowers/specs/2026-12-28-sign-in-and-sync-design.md docs/superpowers/plans/2026-12-28-sign-in-and-sync.md
git commit -m "Add an Add meal button to Something else

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2: Plan numbers held at run time

**Files:**
- Create: `FitLog/PlanNumbers.swift`
- Modify: `FitLog/Plan.swift` (`Plan` statics become computed; `DayKit` date helpers `nonisolated`; `isValidKey` fixed window)
- Create: `FitLogTests/PlanNumbersTests.swift`

**Interfaces:**
- Produces (all `nonisolated`, `Sendable`):
  - **`PlanNumbers`:**
    - `struct PlanNumbers: Codable, Equatable { var startKey: String; var kcal, protein, carbs, fat, goalWeight, dietBreakKcal, reducedKcal, reducedKcalWeight: Double }`
    - `static let originalStartKey = "2026-12-28"`
    - `static let placeholders`: `originalStartKey`, then 2000, 120, 250, 65, 70, 2500, 1900, 73.
    - `static func fromBuild(startKey: String) -> PlanNumbers`: each number through `PlanSetting.number` with today's keys and ranges.
    - `func sanitized() -> PlanNumbers`: each number not finite or outside its `PlanField.range` becomes its placeholder. A `startKey` that isn't a valid key or isn't a Monday becomes `originalStartKey`.
    - A tolerant `init(from:)`: a missing or non-number field takes its placeholder, then the result is `sanitized()`.
    - `subscript(field: PlanField) -> Double { get set }`
    - `static func startChoices(today: String, adoptedLog: Bool) -> [String]`: Mondays `m` with `today − 28 days ≤ m ≤ today + 28 days`, ascending. When `adoptedLog`, `originalStartKey` is first if it's not already in the list.
    - `static func defaultStart(today: String, adoptedLog: Bool) -> String`: `originalStartKey` when adopted, otherwise the most recent Monday on or before `today`.
  - **`PlanField`:** `enum PlanField: String, CaseIterable { case kcal, protein, carbs, fat, goalWeight, dietBreakKcal, reducedKcal, reducedKcalWeight }` with:
    - `var range: ClosedRange<Double>`: today's ranges from `Plan.swift`.
    - `var label: String`: "Daily calories", "Protein", "Carbs", "Fat", "Goal weight", "Diet-break calories (week 13)", "Reduced calories", "Switch to reduced calories at".
    - `var unit: String`: kcal, g, g, g, kg, kcal, kcal, "kg, 7-day average".
  - **`PlanBox`:** `final class PlanBox: Sendable { init(_ initial: PlanNumbers); var current: PlanNumbers { get }; func set(_ numbers: PlanNumbers) }`, backed by `OSAllocatedUnfairLock<PlanNumbers>`. `set` stores `numbers.sanitized()`.
  - **`ActivePlan`:** `enum ActivePlan { static let shared = PlanBox(.fromBuild(startKey: PlanNumbers.originalStartKey)) }`
  - **`Plan`:** `Plan.startKey`, `kcal`, `protein`, `carbs`, `fat`, `goalWeight`, `dietBreakKcal`, `reducedKcal` and `reducedKcalWeight` become `nonisolated static var … { ActivePlan.shared.current.… }`. Every call site keeps compiling unchanged.
  - **`DayKit`:**
    - `calendar`, `keyFor`, `dateFor`, `add`, `diff` and `isValidKey` become `nonisolated`.
    - `isValidKey` accepts real `yyyy-MM-dd` keys from `DayKit.earliestKey = "2025-12-28"` to `DayKit.latestKey = "2036-12-31"` inclusive. It no longer reads `Plan.startKey`.
    - `maxWeek` is unchanged (the weekly table already caps with it).

- [ ] **Step 1: Write the failing tests** in `FitLogTests/PlanNumbersTests.swift`:

```swift
@Test func decodingFillsMissingAndOutOfRangeWithPlaceholders() throws {
    let json = #"{"startKey":"2027-01-04","kcal":99999,"protein":"x","fat":50}"#
    let p = try JSONDecoder().decode(PlanNumbers.self, from: Data(json.utf8))
    #expect(p.startKey == "2027-01-04")
    #expect(p.kcal == 2000)
    #expect(p.protein == 120)
    #expect(p.fat == 50)
    #expect(p.goalWeight == 70)
}
@Test func badStartKeyFallsBackToTheOriginalStart() {
    var p = PlanNumbers.placeholders
    p.startKey = "2027-01-05"   // a Tuesday
    #expect(p.sanitized().startKey == "2026-12-28")
    p.startKey = "garbage"
    #expect(p.sanitized().startKey == "2026-12-28")
}
@Test func roundTripsThroughJSON() throws {
    var p = PlanNumbers.placeholders
    p.kcal = 2100
    let back = try JSONDecoder().decode(PlanNumbers.self, from: JSONEncoder().encode(p))
    #expect(back == p)
}
@Test func boxReturnsWhatWasSetAndSanitizes() {
    let box = PlanBox(.placeholders)
    var p = PlanNumbers.placeholders
    p.kcal = 1800
    p.fat = -5
    box.set(p)
    #expect(box.current.kcal == 1800)
    #expect(box.current.fat == 65)
}
@Test func startChoicesAreMondaysWithinFourWeeks() {
    #expect(PlanNumbers.startChoices(today: "2027-03-10", adoptedLog: false) ==
        ["2027-02-15", "2027-02-22", "2027-03-01", "2027-03-08", "2027-03-15", "2027-03-22", "2027-03-29", "2027-04-05"])
    #expect(PlanNumbers.startChoices(today: "2027-03-10", adoptedLog: true).first == "2026-12-28")
}
@Test func defaultStartIsTheMostRecentMondayOrTheOriginal() {
    #expect(PlanNumbers.defaultStart(today: "2027-03-10", adoptedLog: false) == "2027-03-08")
    #expect(PlanNumbers.defaultStart(today: "2027-03-08", adoptedLog: false) == "2027-03-08")
    #expect(PlanNumbers.defaultStart(today: "2027-03-10", adoptedLog: true) == "2026-12-28")
}
@Test func validDatesNoLongerDependOnThePlanStart() {
    #expect(DayKit.isValidKey("2025-12-28"))
    #expect(!DayKit.isValidKey("2025-12-27"))
    #expect(DayKit.isValidKey("2036-12-31"))
    #expect(!DayKit.isValidKey("2037-01-01"))
}
@Test func buildValuesAreTheActivePlanAtLaunch() {
    #expect(ActivePlan.shared.current == PlanNumbers.fromBuild(startKey: "2026-12-28"))
    #expect(Plan.kcal == ActivePlan.shared.current.kcal)
}
```

  No test calls `ActivePlan.shared.set`: Swift Testing runs suites in parallel, and `StatsTests` reads `Plan.startKey`.

- [ ] **Step 2: Run them.** `xcodegen generate`, then the one-suite command with `PlanNumbersTests`.
  Expected: FAIL to compile, with "cannot find 'PlanNumbers' in scope".

- [ ] **Step 3: Implement** per the Interfaces block.

- [ ] **Step 4: Run the tests.** `PlanNumbersTests`, then the full suite.
  Expected: PASS. `ImportSafetyTests.validKeys` and `StatsTests` pass unchanged.

- [ ] **Step 5: Build in three modes.**
  Expected: three `BUILD SUCCEEDED`, no warnings. If default-MainActor mode reports an isolation error at a `Plan` or `DayKit` member, mark that member `nonisolated` only if it touches nothing main-actor. Otherwise keep its caller in default isolation, and ledger it.

- [ ] **Step 6: Commit** `FitLog/PlanNumbers.swift FitLog/Plan.swift FitLogTests/PlanNumbersTests.swift` with the message "Hold the plan numbers at run time".

---

### Task 3: App config, HTTP layer and Google sign-in pieces

**Files:**
- Create: `FitLog/Account/AppConfig.swift`, `FitLog/Net/HTTP.swift`, `FitLog/Account/GoogleSignIn.swift`
- Create: `FitLogTests/Fakes.swift`, `FitLogTests/GoogleSignInTests.swift`

**Interfaces:**
- Produces (all `nonisolated`, `Sendable`):
  - **`AppConfig`:**
    - `struct AppConfig: Equatable { let apiKey, projectID, googleClientID, bundleID: String }`
    - `static func parse(_ info: [String: Any], bundleID: String?) -> AppConfig?` reads keys `FitLogFirebaseAPIKey`, `FitLogFirebaseProjectID` and `FitLogGoogleClientID`. It returns nil when:
      - any value is missing, empty or contains `$(`;
      - `bundleID` is nil;
      - the client ID doesn't end with `.apps.googleusercontent.com`.
    - `static func current() -> AppConfig?` reads `Bundle.main`.
    - `var googleRedirectScheme: String`: `"com.googleusercontent.apps." + <client ID prefix>`.
    - `var googleRedirectURI: String`: `googleRedirectScheme + ":/oauth2redirect"`.
  - **HTTP:**
    - `struct HTTPReply { let status: Int; let data: Data }`
    - `protocol HTTPTransport: Sendable { func send(_ request: URLRequest) async throws -> HTTPReply }`
    - `struct URLSessionTransport: HTTPTransport`: 20 s timeout. It maps the `URLError` codes `notConnectedToInternet`, `networkConnectionLost`, `timedOut`, `cannotFindHost`, `cannotConnectToHost` and `dataNotAllowed` to `NetError.offline`.
    - `enum NetError: Error, Equatable { case offline }`
    - `extension URLRequest { static func form(_ url: URL, _ fields: [String: String], headers: [String: String] = [:]) -> URLRequest; static func json(_ url: URL, _ body: Data, headers: [String: String] = [:]) -> URLRequest }`. Both are POST, and form values are percent-encoded.
  - **Google sign-in:**
    - `struct PKCE { let verifier: String; let challenge: String; static func make() -> PKCE; static func challenge(for verifier: String) -> String }`. The verifier is 64 random unreserved characters; the challenge is base64url (no padding) SHA-256.
    - `struct GoogleSignInRequest { let url: URL; let state: String; let pkce: PKCE; init(config: AppConfig, pkce: PKCE = .make(), state: String = <random 32 chars>) }`
      - The URL is `https://accounts.google.com/o/oauth2/v2/auth` with `client_id`, `redirect_uri`, `response_type=code`, `scope=openid email profile`, `code_challenge`, `code_challenge_method=S256` and `state`.
    - `static func code(from callback: URL, expectedState: String) throws -> String`
    - `enum GoogleSignInError: Error, Equatable { case stateMismatch, denied(String), missingCode, exchangeFailed(Int), cancelled }`
    - `protocol GoogleTokenExchanging: Sendable { func idToken(code: String, request: GoogleSignInRequest, config: AppConfig) async throws -> String }`
    - `struct GoogleTokenExchange: GoogleTokenExchanging { let transport: HTTPTransport }` posts a form to `https://oauth2.googleapis.com/token` with `code`, `client_id`, `redirect_uri`, `code_verifier` and `grant_type=authorization_code`. It returns `id_token`; a non-200 reply throws `exchangeFailed(status)`.
- Test helpers in `FitLogTests/Fakes.swift`, used by Tasks 4 to 8:
  - `final class FakeTransport: HTTPTransport, @unchecked Sendable`: `queue(_ status: Int, _ body: String)`, `queue(error: Error)`, `var requests: [URLRequest]`, NSLock-guarded.
  - `func formFields(_ r: URLRequest) -> [String: String]`
  - `func jsonBody(_ r: URLRequest) -> [String: Any]`
  - `let testConfig = AppConfig(apiKey: "test-key", projectID: "test-project", googleClientID: "123-abc.apps.googleusercontent.com", bundleID: "com.example.fitlog")`

- [ ] **Step 1: Write the failing tests** in `GoogleSignInTests.swift`:
  - `pkceMatchesTheRFC7636Example`: `PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"`.
  - `madePKCEIsWellFormed`: verifier count is 64 and only `[A-Za-z0-9-._~]`; `challenge == PKCE.challenge(for: verifier)`.
  - `configParsesAndRejectsBadValues`:
    - `AppConfig.parse(["FitLogFirebaseAPIKey": "k", "FitLogFirebaseProjectID": "p", "FitLogGoogleClientID": "123-abc.apps.googleusercontent.com"], bundleID: "b")?.googleRedirectURI == "com.googleusercontent.apps.123-abc:/oauth2redirect"`.
    - Each of these gives nil: an empty key, `"$(FITLOG_FIREBASE_API_KEY)"`, client ID `"abc"`, and `bundleID: nil`.
  - `signInURLCarriesEveryParameter`: with `PKCE(verifier: "v", challenge: "c")` and `state: "s"`, the query items equal `client_id=123-abc.apps.googleusercontent.com`, `redirect_uri=com.googleusercontent.apps.123-abc:/oauth2redirect`, `response_type=code`, `scope=openid email profile`, `code_challenge=c`, `code_challenge_method=S256`, `state=s`. Host `accounts.google.com`, path `/o/oauth2/v2/auth`.
  - `callbackGivesTheCode`: `code(from: URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=s&code=abc")!, expectedState: "s") == "abc"`.
  - `callbackRejectsAWrongState`: throws `.stateMismatch`.
  - `callbackReportsDenial`: `?error=access_denied&state=s` throws `.denied("access_denied")`.
  - `exchangeSendsTheVerifierAndReadsTheIDToken`:
    - Queue `200` with `{"id_token":"gid","access_token":"a","expires_in":3599,"token_type":"Bearer"}`.
    - The result is `"gid"`.
    - The request URL is `https://oauth2.googleapis.com/token`, and its form fields are `code`, `client_id`, `redirect_uri`, `code_verifier=v` and `grant_type=authorization_code`.
  - `exchangeFailureThrows`: queue `400` with `{"error":"invalid_grant"}` throws `.exchangeFailed(400)`.

- [ ] **Step 2: Run them.** `xcodegen generate`, then `GoogleSignInTests`.
  Expected: FAIL to compile, with "cannot find 'PKCE'".

- [ ] **Step 3: Implement** per Interfaces.

- [ ] **Step 4: Run the tests.** `GoogleSignInTests`, then the full suite. Expected: PASS.

- [ ] **Step 5: Build in three modes.** Expected: clean.

- [ ] **Step 6: Commit** the five files: "Add app config, HTTP layer and Google sign-in pieces".

---

### Task 4: Firebase auth client, ID tokens and the Keychain vault

**Files:**
- Create: `FitLog/Account/FirebaseAuth.swift`, `FitLog/Account/AuthTokens.swift`, `FitLog/Account/Keychain.swift`
- Create: `FitLogTests/FirebaseAuthTests.swift`
- Modify: `FitLogTests/Fakes.swift` (`FakeVault`, `FakeAuth`)

**Interfaces:**
- Consumes: `AppConfig`, `HTTPTransport`, `HTTPReply`, `NetError`, `URLRequest.form/json` (Task 3).
- Produces (all `nonisolated`, `Sendable`):
  - **Account types:**
    - `struct FirebaseUser: Codable, Equatable { let uid: String; let email: String; let displayName: String }`
    - `struct StoredSession: Codable, Equatable { let user: FirebaseUser; var refreshToken: String }`
    - `struct IDToken: Equatable { let value: String; let expiresAt: Date; func isFresh(now: Date) -> Bool }`: more than 5 minutes left.
    - `struct SignInResult: Equatable { let session: StoredSession; let idToken: IDToken }`
    - `struct Refreshed: Equatable { let refreshToken: String; let idToken: IDToken }`
  - **Errors:**
    - `enum AuthError: Error, Equatable { case offline, sessionRejected, credentialTooOld, server(String) }`
    - `static func AuthError.from(status: Int, data: Data) -> AuthError` takes `error.message` up to `" : "`. It maps:
      - `INVALID_REFRESH_TOKEN`, `USER_NOT_FOUND`, `USER_DISABLED`, `TOKEN_EXPIRED` and `INVALID_ID_TOKEN` to `.sessionRejected`;
      - `CREDENTIAL_TOO_OLD_LOGIN_AGAIN` to `.credentialTooOld`;
      - anything else to `.server(code)`, or `.server("HTTP \(status)")` when unreadable.
  - **Auth API:**
    - `protocol FirebaseAuthAPI: Sendable { func signIn(googleIDToken: String) async throws -> SignInResult; func refresh(_ refreshToken: String) async throws -> Refreshed; func deleteAccount(idToken: String) async throws }`
    - `struct FirebaseAuthClient: FirebaseAuthAPI { let config: AppConfig; let transport: HTTPTransport; var now: @Sendable () -> Date = { Date() } }`. Every request sends `X-Ios-Bundle-Identifier: config.bundleID`, and `NetError.offline` becomes `AuthError.offline`.
      - Sign-in: POST `https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=<apiKey>` with JSON `{"postBody":"id_token=<t>&providerId=google.com","requestUri":"http://localhost","returnSecureToken":true,"returnIdpCredential":true}`. It reads `localId`, `email`, `displayName` (default `""`), `idToken`, `refreshToken` and `expiresIn` (a string of seconds).
      - Refresh: POST a form to `https://securetoken.googleapis.com/v1/token?key=<apiKey>` with `grant_type=refresh_token&refresh_token=<t>`. It reads `id_token`, `refresh_token` and `expires_in` (a string).
      - Delete: POST `https://identitytoolkit.googleapis.com/v1/accounts:delete?key=<apiKey>` with JSON `{"idToken":"<t>"}`.
  - **Tokens:**
    - `protocol IDTokenSource: Sendable { func idToken() async throws -> String; func invalidate() async }`
    - `actor AuthTokens: IDTokenSource { init(refreshToken: String, idToken: IDToken?, api: FirebaseAuthAPI, now: @escaping @Sendable () -> Date, onRotate: @escaping @Sendable (String) -> Void) }`. It returns the cached token while fresh. Otherwise it refreshes once, sharing a single in-flight refresh between concurrent callers. When the refresh token changes it calls `onRotate`, and it rethrows `AuthError`.
  - **Vault:**
    - `protocol SessionVault: Sendable { func load() -> StoredSession?; func save(_ s: StoredSession) throws; func delete() throws }`
    - `struct KeychainVault: SessionVault { let service: String }`: generic password, account `"session"`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, JSON data. `delete()` treats `errSecItemNotFound` as success and throws on any other failure. `load()` returns nil when absent and logs any other failure status or a decode failure with `os.Logger` (status code only, never the data).
- Test helpers:
  - `final class FakeVault: SessionVault, @unchecked Sendable`, in memory.
  - `final class FakeAuth: FirebaseAuthAPI, @unchecked Sendable`, with queued results and recorded calls, used by Task 8.

- [ ] **Step 1: Write the failing tests** in `FirebaseAuthTests.swift`:
  - `signInPostsTheGoogleTokenAndReadsTheSession`:
    - Queue `200` with `{"localId":"u1","email":"a@b.c","displayName":"A","idToken":"fid","refreshToken":"r1","expiresIn":"3600"}`.
    - `now` is fixed at `Date(timeIntervalSince1970: 1000)`.
    - The result has `.session == StoredSession(user: FirebaseUser(uid: "u1", email: "a@b.c", displayName: "A"), refreshToken: "r1")` and `.idToken == IDToken(value: "fid", expiresAt: Date(timeIntervalSince1970: 4600))`.
    - The request URL ends with `accounts:signInWithIdp?key=test-key`.
    - `jsonBody["postBody"] == "id_token=gid&providerId=google.com"`, `["requestUri"] == "http://localhost"` and `["returnSecureToken"] == true`.
    - The header is `X-Ios-Bundle-Identifier: com.example.fitlog`.
  - `missingDisplayNameIsEmpty`.
  - `refreshSendsAFormAndReadsSnakeCase`: queue `{"id_token":"f2","refresh_token":"r2","expires_in":"3600","token_type":"Bearer","user_id":"u1","project_id":"x"}`; the form has `grant_type=refresh_token`, `refresh_token=r1`; the result is `Refreshed(refreshToken: "r2", …)`.
  - `errorsMapToAuthError`, table-driven over status `400` and the bodies `{"error":{"code":400,"message":"<CODE>"}}`:
    - `INVALID_REFRESH_TOKEN` → `.sessionRejected`
    - `USER_DISABLED` → `.sessionRejected`
    - `USER_NOT_FOUND` → `.sessionRejected`
    - `TOKEN_EXPIRED` → `.sessionRejected`
    - `CREDENTIAL_TOO_OLD_LOGIN_AGAIN` → `.credentialTooOld`
    - `TOO_MANY_ATTEMPTS_TRY_LATER : Too many attempts` → `.server("TOO_MANY_ATTEMPTS_TRY_LATER")`
    - `<html>` → `.server("HTTP 400")`
  - `offlineBecomesAuthOffline`: `queue(error: NetError.offline)` throws `.offline`.
  - `freshTokenIsNotRefreshed`: `AuthTokens` with a token that expires in an hour; `idToken()` makes 0 refresh calls.
  - `staleTokenRefreshesOnceForConcurrentCallers`: an expired token; two concurrent `idToken()` calls give both `"f2"` and `FakeAuth.refreshCalls == 1`.
  - `rotatedRefreshTokenIsReported`: `onRotate` receives `"r2"`.
  - `rejectedRefreshPropagates`: refresh throws `.sessionRejected`, and `idToken()` throws `.sessionRejected`.
  - `keychainVaultRoundTrips`:
    - `KeychainVault(service: "fitlog.tests.\(UUID())")`: save, load equals, delete, load is nil.
    - If the simulator refuses keychain access in hosted tests (`errSecMissingEntitlement`), mark the test `.disabled` with that reason and ledger the ruling.

- [ ] **Step 2: Run them.** `xcodegen generate`, then `FirebaseAuthTests`. Expected: FAIL to compile.

- [ ] **Step 3: Implement** per Interfaces.

- [ ] **Step 4: Run the tests.** `FirebaseAuthTests`, then the full suite. Expected: PASS.

- [ ] **Step 5: Build in three modes.** Expected: clean.

- [ ] **Step 6: Commit:** "Add the Firebase auth client, ID tokens and Keychain vault".

---

### Task 5: Firestore client and codecs

**Files:**
- Create: `FitLog/Sync/Firestore.swift`, `FitLog/Sync/RFC3339.swift`, `FitLog/Sync/DayCodec.swift`
- Create: `FitLogTests/FirestoreTests.swift`
- Modify: `FitLogTests/Fakes.swift` (`FakeTokens: IDTokenSource`)

**Interfaces:**
- Consumes: `AppConfig`, `HTTPTransport`, `NetError` (Task 3); `IDTokenSource` (Task 4); `PlanNumbers` (Task 2).
- Produces:
  - **Timestamps:** `nonisolated enum RFC3339 { static func string(_ d: Date) -> String; static func date(_ s: String) -> Date? }`. Strings are UTC `Z` with milliseconds; parsing accepts 0 to 9 fractional digits.
  - **Records (`nonisolated`, `Sendable`):**
    - `struct DayRecord: Equatable { let key: String; let json: String; let editedAt: Date; let savedAt: Date? }`
    - `struct DayBatch: Equatable { let records: [DayRecord]; let readTime: Date? }`
    - `struct DayUpload: Equatable { let key: String; let json: String; let editedAt: Date }`
    - `struct RemoteProfile: Codable, Equatable { var plan: PlanNumbers; var updatedAt: Date }`
  - **Errors:** `nonisolated enum RemoteError: Error, Equatable { case offline, denied, sessionRejected, server(Int) }`. An `AuthError.sessionRejected` from the token source surfaces as `.sessionRejected`.
  - **Remote store:**
    - `nonisolated protocol RemoteStore: Sendable { func fetchProfile() async throws -> RemoteProfile?; func saveProfile(_ p: RemoteProfile) async throws; func fetchDays(since: Date?) async throws -> DayBatch; func saveDays(_ days: [DayUpload]) async throws; func deleteEverything() async throws }`
    - `nonisolated struct FirestoreClient: RemoteStore { let config: AppConfig; let uid: String; let transport: HTTPTransport; let tokens: IDTokenSource }`
      - **Requests:**
        - Base: `https://firestore.googleapis.com/v1/projects/<projectID>/databases/(default)/documents`.
        - Every request sends `Authorization: Bearer <idToken>` and `X-Ios-Bundle-Identifier`.
        - A 401 calls `tokens.invalidate()` and retries once.
        - 403 → `.denied`; `NetError.offline` → `.offline`; other non-2xx → `.server(status)`.
      - **Profile:**
        - `fetchProfile`: GET `<base>/users/<uid>`. 404 → nil.
        - The profile has fields `plan` (`mapValue` of `startKey` `stringValue` and eight `doubleValue`s; decoding accepts `integerValue` strings too), `updatedAt` (`timestampValue`) and `schema` (`integerValue` `"1"`). The decoded plan goes through `PlanNumbers` sanitizing.
        - `saveProfile`: POST `<base>:commit` with one `update` write of the profile document.
      - **Days:**
        - `fetchDays(since:)`: POST `<base>/users/<uid>:runQuery` with `{"structuredQuery":{"from":[{"collectionId":"days"}]}}`. When `since` isn't nil, it adds `"where":{"fieldFilter":{"field":{"fieldPath":"savedAt"},"op":"GREATER_THAN_OR_EQUAL","value":{"timestampValue":<since>}}}`.
        - The reply is an array of `{document?, readTime}`. Records come from the documents whose ID is the last path component and that have a `log` `stringValue`; others are skipped. `readTime` is the latest seen.
        - `saveDays`: POST `<base>:commit` in batches of at most 500 writes. Each write is `{"update":{"name":"projects/<p>/databases/(default)/documents/users/<uid>/days/<key>","fields":{"log":{"stringValue":…},"editedAt":{"timestampValue":…},"schema":{"integerValue":"1"}}},"updateTransforms":[{"fieldPath":"savedAt","setToServerValue":"REQUEST_TIME"}]}`.
      - **Delete:** `deleteEverything` runs `runQuery` with `"select":{"fields":[{"fieldPath":"__name__"}]}`, then commits `{"delete": name}` for every day (batches of 500), then the profile.
  - **Day codec (default isolation):** `enum DayCodec { static func json(_ day: DayLog) throws -> String; static func day(_ record: DayRecord) -> DayLog? }`
    - Encoding uses sorted keys, compact.
    - Decoding uses `Backup.decoder()`. It returns nil when the JSON doesn't decode, when `day.date != record.key`, or when `!DayKit.isValidKey(record.key)`.

- [ ] **Step 1: Write the failing tests** in `FirestoreTests.swift`. Use `FakeTransport`, `FakeTokens(token: "fid")` and `uid "u1"`.
  - **Timestamps:**
    - `rfc3339ParsesAnyFraction`: `"2026-12-28T10:00:00Z"`, `".123Z"` and `".123456Z"` parse; the last two are 0.123 s after the first (±0.001).
    - `rfc3339RoundTripsToTheMillisecond`.
  - **Fetching days:**
    - `fetchAllDaysQueriesTheDaysCollection`:
      - URL `…/projects/test-project/databases/(default)/documents/users/u1:runQuery`; header `Authorization: Bearer fid`; the body has `from[0].collectionId == "days"` and no `where`.
      - The reply holds two documents and a bare `{"readTime":…}` element. The result has 2 records with keys from the document names, `json` from `log`, and `editedAt`/`savedAt` parsed. `readTime` equals the latest.
    - `fetchSinceFiltersOnSavedAt`: the `where.fieldFilter` has `fieldPath "savedAt"`, `op "GREATER_THAN_OR_EQUAL"` and the RFC 3339 of `since`.
    - `documentsWithoutALogAreSkipped`.
  - **Saving days:**
    - `saveDaysWritesTheDayDocumentAndServerTime`:
      - URL `…/documents:commit`.
      - `writes[0].update.name == "projects/test-project/databases/(default)/documents/users/u1/days/2026-12-28"`.
      - Fields: `log.stringValue`, `editedAt.timestampValue` and `schema.integerValue == "1"`.
      - `updateTransforms[0] == {"fieldPath":"savedAt","setToServerValue":"REQUEST_TIME"}`.
    - `manyDaysGoInBatchesOf500`: 600 uploads give 2 commit requests with 500 and 100 writes.
  - **Profile:**
    - `missingProfileIsNil`: 404 gives nil.
    - `profileDecodesIntegerOrDoubleNumbers`.
    - `saveProfileWritesThePlanMap`.
  - **Errors and delete:**
    - `unauthorizedRetriesOnceWithAFreshToken`: replies 401 then 200; 2 requests; `FakeTokens.invalidations == 1`.
    - `forbiddenIsDenied`, `offlineIsOffline`.
    - `deleteEverythingDeletesEachDayThenTheProfile`: the commit deletes every day name and then `users/u1`.
  - **Day codec:**
    - `dayCodecRoundTripsEveryField`: a `DayLog` with weight, waist, steps, water, sleep, three meals (one `other` with custom macros), an extra, workout sets, cardio, mobility, done and notes; `DayCodec.day(DayRecord(key:json:…))` equals it.
    - `dayCodecRejectsAMismatchedKey`.

- [ ] **Step 2: Run them.** `xcodegen generate`, then `FirestoreTests`. Expected: FAIL to compile.

- [ ] **Step 3: Implement** per Interfaces. Build request and reply bodies with small private `Codable` structs or `JSONSerialization` built locally, never in a `static let`.

- [ ] **Step 4: Run the tests.** `FirestoreTests`, then the full suite. Expected: PASS.

- [ ] **Step 5: Build in three modes.** Expected: clean.

- [ ] **Step 6: Commit:** "Add the Firestore client and day codec".

---

### Task 6: An account-aware Store

**Files:**
- Modify: `FitLog/Store.swift`, `FitLog/TodayView.swift` (`DayScreen` id), `FitLog/FitLogApp.swift` (temporary `Store(fileURL: Store.legacyFileURL)`)
- Create: `FitLogTests/StoreTests.swift`

**Interfaces:**
- Produces (default isolation, `Store` stays `@MainActor`):
  - **Files:** `init(fileURL: URL)` replaces `init()`. `static var legacyFileURL: URL` is `Documents/daily-log.json`.
  - **Edit hook:** `var onEdit: ((String) -> Void)?` is called with the day key from `update` (so `setWeight` and `setReps` too) and for every day `importBackup` brings in.
  - **Per-day revisions:**
    - `@Published private(set) var dayRevisions: [String: Int]`
    - `func revision(for key: String) -> Int`: `revision + (dayRevisions[key] ?? 0)`.
  - **Remote and migration entry points:**
    - `func applyRemote(_ incoming: [DayLog]) -> Set<String>`
      - Takes only valid keys whose content differs from the local day.
      - Bumps `dayRevisions` for exactly those keys and saves.
      - Doesn't bump `revision` and doesn't call `onEdit`.
      - Returns the changed keys.
    - `func adopt(_ incoming: [DayLog])`: sets the valid days, calls `onEdit` for each, bumps `revision`, saves.
  - **Other:**
    - `func refreshAll()`: bumps `revision`, used after a plan change.
    - `static func readDays(at url: URL) throws -> [DayLog]`: valid days of a log file, without creating a `Store`.
  - **`DayScreen`:** `.id("\(key)-\(store.revision(for: key))")`.

- [ ] **Step 1: Write the failing tests** in `StoreTests.swift`. Each test gets a fresh temp folder.
  - `updateReportsTheEditedDay`: `onEdit` gets `["2026-12-28"]` after `update("2026-12-28") { $0.water = 3 }`.
  - `setWeightReportsTheEditedDay`.
  - `importReportsEveryDayAndBumpsRevision`.
  - `applyRemoteBumpsOnlyChangedDays` (Review Focus 2):
    - Local has `2026-12-28` (water 3) and `2026-12-29` (water 1).
    - `applyRemote` with `2026-12-28` water 3 (same) and `2026-12-29` water 5 returns `["2026-12-29"]`.
    - `revision(for: "2026-12-28")` is unchanged, `revision(for: "2026-12-29")` went up, global `revision` is unchanged, and `onEdit` was never called.
  - `applyRemoteSkipsInvalidKeys`.
  - `adoptReportsEachDay`.
  - `savedFileLoadsInANewStore`: `update`, `saveNow()`, then `Store(fileURL:)` on the same URL has the day.
  - `readDaysReadsALogFileWithoutAStore`.

- [ ] **Step 2: Run them.** `xcodegen generate`, then `StoreTests`. Expected: FAIL to compile.

- [ ] **Step 3: Implement** per Interfaces. `FitLogApp` uses `Store(fileURL: Store.legacyFileURL)` until Task 9, so the app behaves exactly as today.

- [ ] **Step 4: Run the tests.** `StoreTests`, then the full suite. Expected: PASS.

- [ ] **Step 5: Build in three modes.** Expected: clean.

- [ ] **Step 6: Commit:** "Let the store report edits and take remote days".

---

### Task 7: Sync rules and the sync engine

**Files:**
- Create: `FitLog/Sync/SyncRules.swift`, `FitLog/Sync/SyncEngine.swift`
- Create: `FitLogTests/SyncTests.swift`
- Modify: `FitLogTests/Fakes.swift` (`FakeRemote: RemoteStore`, in memory, with `offline` flag, recorded calls, settable `readTime`, and an optional hook run inside `saveDays`)

**Interfaces:**
- Consumes: `Store` (Task 6); `RemoteStore`, `DayRecord`, `DayUpload`, `DayBatch`, `RemoteProfile`, `RemoteError`, `DayCodec` (Task 5); `PlanNumbers` (Task 2).
- Produces:
  - **`SyncRules`** (`nonisolated enum`, pure):
    - `static func shouldApply(remoteEditedAt: Date, pendingEditedAt: Date?) -> Bool`: true when there's no pending edit, or the remote edit is strictly later.
    - `static func pullSince(_ lastPull: Date?) -> Date?`: `lastPull − 300 s`.
    - `static func remainingAfterUpload(pending: [String: Date], sent: [String: Date]) -> [String: Date]`: drops keys whose pending date equals the sent date.
    - `static func batches<T>(_ items: [T], size: Int = 500) -> [[T]]`
    - `static func longFailure(oldestPending: Date?, now: Date) -> Bool`: more than 24 hours.
  - **`SyncState`** (`nonisolated struct`, `Codable`, `Equatable`, `Sendable`): `pending: [String: Date]`, `lastPull: Date?`, `profilePending: Bool`, `oldestFailureSince: Date?`. Each field decodes with `decodeIfPresent` and a default.
  - **`Migration`** (default isolation, pure):
    - `static func differingDays(phone: [String: DayLog], account: [String: DayLog]) -> [String]`: keys in both whose content differs, sorted.
    - `static func daysToAdopt(phone: [String: DayLog], account: [String: DayLog], keepPhone: Bool) -> [DayLog]`: every phone day not in the account, plus the differing days when `keepPhone`.
  - **`SyncStatus`:** `enum SyncStatus: Equatable { case saved, saving, waiting, failed(String) }`
  - **`SyncEngine`:**
    - `@MainActor final class SyncEngine: ObservableObject { @Published private(set) var status: SyncStatus; @Published private(set) var longFailure: Bool }`
    - `init(store: Store, remote: RemoteStore, stateURL: URL, now: @escaping () -> Date = Date.init, uploadDelay: Duration = .seconds(3))`. It sets `store.onEdit`.
    - `func noteEdit(_ key: String)`: pending gets `now()`, the state is persisted at once, and an upload is scheduled after `uploadDelay`.
    - `func uploadPending() async -> Bool`
      - Encodes the pending days with `DayCodec`, saves them in batches, and keeps only what `remainingAfterUpload` returns.
      - Also uploads the profile when `profilePending`.
      - Returns true when nothing is left. On `.offline` the status is `.waiting`; on other errors it's `.failed`. It records `oldestFailureSince`.
    - `func download() async throws`
      - `fetchDays(since: SyncRules.pullSince(lastPull))` (nil on the first run), decoding each record with `DayCodec`.
      - Applies the ones where `shouldApply` holds through `store.applyRemote`, and clears pending for keys the remote won.
      - Sets `lastPull` from `readTime` (server time), never from `now()`, and persists.
    - `func syncNow() async`: upload pending, then download.
    - `func savePlan(_ plan: PlanNumbers, cacheURL: URL) async`: writes the cache file, sets `profilePending`, uploads.
    - `var hasPendingChanges: Bool`
    - `var onSessionRejected: (() -> Void)?`: called when any remote call throws `.sessionRejected`.

- [ ] **Step 1: Write the failing tests** in `SyncTests.swift`:
  - **Pure rules:**
    - `shouldApplyTable`: no pending → true; remote later → true; remote equal → false; remote earlier → false.
    - `remainingAfterUploadKeepsEditsMadeDuringUpload`: pending `{a: t2, b: t1}`, sent `{a: t1, b: t1}` → `{a: t2}`.
    - `batchesSplitAt500`.
    - `differingAndAdoptedDays`: phone `{1, 2(x)}`, account `{2(y), 3}` → differing `[2]`. Keep phone → days `1, 2(x)`; keep account → `1`.
  - **Engine:**
    - `editMarksPendingAndPersists`: `noteEdit` → a new `SyncEngine` on the same `stateURL` has `hasPendingChanges`.
    - `pendingSurvivesRestartAndUploadsOnSync` (Review Focus 3): edit, then a new engine instance's `syncNow()` → `FakeRemote.saved` has the day and pending is empty.
    - `uploadFailureKeepsPendingAndWaits`: offline → `hasPendingChanges`, `status == .waiting`.
    - `editDuringUploadStaysPending`: the `FakeRemote` `saveDays` hook calls `noteEdit` for the same key with a later clock → still pending after the upload.
    - `downloadAppliesRemoteWhenNoLocalEdit`.
    - `downloadKeepsNewerLocalEdit` (Review Focus 2): pending edit at t2, remote `editedAt` t1 → the local day is unchanged and still pending.
    - `downloadAppliesNewerRemoteAndClearsPending`.
    - `firstDownloadFetchesEverythingThenUsesServerTime`: the first `fetchDays` has `since == nil`. `readTime` R comes back, the engine's `now()` is set 3 hours ahead of R, and the next `since == R − 300 s`.
    - `unchangedRemoteDayDoesNotBumpRevision`.
    - `planSavedOfflineUploadsLater`.
    - `rejectedSessionIsReported`: `FakeRemote` throws `.sessionRejected` → `onSessionRejected` is called once.
    - `longFailureAfterADay`.

- [ ] **Step 2: Run them.** `xcodegen generate`, then `SyncTests`. Expected: FAIL to compile.

- [ ] **Step 3: Implement** per Interfaces. The upload debounce is a cancellable `Task` like `Store.scheduleSave`; tests call `uploadPending()` directly.

- [ ] **Step 4: Run the tests.** `SyncTests`, then the full suite. Expected: PASS.

- [ ] **Step 5: Build in three modes.** Expected: clean.

- [ ] **Step 6: Commit:** "Add the sync rules and sync engine".

---

### Task 8: The session

**Files:**
- Create: `FitLog/Account/Session.swift`, `FitLog/Account/AccountFiles.swift`
- Create: `FitLogTests/SessionTests.swift`

**Interfaces:**
- Consumes: Tasks 2 to 7. `PlanBox`, `PlanNumbers`, `AppConfig`, `GoogleSignInRequest`, `GoogleTokenExchanging`, `FirebaseAuthAPI`, `AuthTokens`, `SessionVault`, `RemoteStore`, `FirestoreClient`, `Store`, `SyncEngine`, `Migration`.
- Produces:
  - **`AccountFiles`** (`nonisolated struct`, `Sendable`): `init(root: URL, uid: String)`.
    - URLs: `folder`, `log` (`daily-log.json`), `syncState`, `profile` (`profile.json`, a `RemoteProfile`) and `account` (`account.json`, a `FirebaseUser`).
    - `static func otherAccounts(root: URL, except uid: String) -> [String]`
    - `func remove() throws`
  - **`SessionDeps`:**
    - `struct SessionDeps { var config: AppConfig?; var auth: FirebaseAuthAPI; var google: GoogleTokenExchanging; var makeRemote: (String, IDTokenSource) -> RemoteStore; var vault: SessionVault; var accountsRoot: URL; var legacyFileURL: URL; var planBox: PlanBox; var today: () -> String; var now: () -> Date; var isTestHost: Bool }`
    - `static func live() -> SessionDeps` uses:
      - `AppConfig.current()`;
      - `URLSessionTransport`;
      - `KeychainVault(service: "<bundle id>.session")`;
      - `Application Support/Accounts`;
      - `Store.legacyFileURL`;
      - `ActivePlan.shared`;
      - `DayKit.today`;
      - `AppEnvironment.isTestHost`.
  - **`AppEnvironment`:** `nonisolated enum AppEnvironment { static var isTestHost: Bool }`: `XCTestConfigurationFilePath` is in the environment, or `NSClassFromString("XCTestCase") != nil`.
  - **Phases and answers:**
    - `enum SessionPhase: Equatable { case starting, signedOut(SignInMessage?), signingIn, confirmDiscard(email: String), adopt(AdoptQuestion), needsPlan(PlanDraft), ready }`
    - `enum SignInMessage: Equatable { case notConfigured, offline, sessionEnded, failed }`
    - `struct AdoptQuestion: Equatable { let dayCount: Int; let email: String; let differing: Int }`
    - `enum AdoptChoice: Equatable { case skip, add(keepPhone: Bool) }`
    - `struct PlanDraft: Equatable { var numbers: PlanNumbers; let startChoices: [String]; let isNew: Bool }`
    - `enum SignOutResult: Equatable { case done, unsentChanges, failed }`
    - `enum DeleteResult: Equatable { case done, failed }`
  - **`Session`:** `@MainActor final class Session: ObservableObject`
    - State: `@Published private(set) var phase: SessionPhase`, `@Published private(set) var user: FirebaseUser?`, `private(set) var store: Store?`, `private(set) var sync: SyncEngine?`
    - `init(deps: SessionDeps)`
    - `func start()`: a test host stays `.signedOut(nil)` and touches nothing. With no config → `.signedOut(.notConfigured)`. With a stored session:
      - opens the account's `Store` and `SyncEngine`;
      - loads the cached profile into `planBox` and goes to `.ready`, or to `.needsPlan` with no cached profile;
      - then runs `syncNow()` in the background, with no network wait before `.ready`.
    - `func signIn(authenticate: (URL, String) async throws -> URL) async`. The flow, in order:
      1. Google request, then `authenticate(url, googleRedirectScheme)`, then code exchange, then Firebase sign-in.
      2. If other account folders exist → `.confirmDiscard`, and wait for `answerDiscard`.
      3. Save the vault, write `account.json`, and open `Store` and `SyncEngine`.
      4. Fetch the profile, then a full download.
      5. If the legacy file exists → `.adopt`, and wait for `answerAdopt`.
      6. Profile present → cache it, set `planBox`, `.ready`. Absent → `.needsPlan` with `numbers = .fromBuild(startKey: defaultStart(today:adoptedLog:))` and `startChoices(today:adoptedLog:)`.
      7. Errors: `GoogleSignInError.cancelled` (or a cancelled authentication) → `.signedOut(nil)`. Offline → `.signedOut(.offline)`. Others → `.signedOut(.failed)`. The vault is only written after Firebase sign-in succeeds.
    - `func answerDiscard(_ remove: Bool) async`: remove → delete the other folders and continue; false → `.signedOut(nil)`, with nothing saved.
    - `func answerAdopt(_ choice: AdoptChoice) async`
      - `.add(keepPhone:)` calls `store.adopt(Migration.daysToAdopt(...))`. These days are marked pending by the edit hook.
      - Either way, the legacy file is renamed to `daily-log-before-sign-in.json` in the same folder, never deleted, and the flow continues.
    - `func savePlan(_ numbers: PlanNumbers) async`: `planBox.set`, then `sync.savePlan`, then `store.refreshAll()`; `.needsPlan` → `.ready`.
    - `func signOut(force: Bool) async -> SignOutResult`
      - Tries `uploadPending()`. With pending left and `!force` → `.unsentChanges`.
      - Otherwise: `try vault.delete()` first. If it throws → `.failed`, and nothing else changes (still signed in). Then remove the account folder, `planBox.set(.fromBuild(startKey: originalStartKey))`, clear `store`/`sync`/`user`, `.signedOut(nil)`.
    - Session code maps any error that isn't an `AuthError`, `RemoteError` or `GoogleSignInError` (for example a raw `URLError` or `CancellationError` from the transport) to its generic failure path, never to a crash or a hang.
    - `func deleteAccount(authenticate: (URL, String) async throws -> URL) async -> DeleteResult`
      - Order: `remote.deleteEverything()`, then `auth.deleteAccount`, then local cleanup as in sign-out, except that a failing `vault.delete()` is ignored here (the account is gone, so its refresh token is dead).
      - On `.credentialTooOld`, run Google and Firebase sign-in again through `authenticate` and retry the delete once.
      - Any failure → `.failed`, still signed in.
    - `func handleSessionRejected()`: wired to `sync.onSessionRejected`. It runs `try? vault.delete()` (the token is already dead), keeps the account folder, clears `store`/`sync`, resets `planBox`, and goes to `.signedOut(.sessionEnded)`. Signing in again as the same uid reuses the folder.
    - `func appBecameActive() async` and `func appWentToBackground()`: sync triggers, used by Task 9.

- [ ] **Step 1: Write the failing tests** in `SessionTests.swift`.
  - **Setup:**
    - Fakes: `FakeAuth`, a `FakeGoogle` that returns `"gid"`, `FakeVault`, and a `FakeRemote` per uid through `makeRemote`.
    - A temp `accountsRoot` and temp `legacyFileURL`.
    - A test-local `PlanBox(.placeholders)`, never `ActivePlan.shared`.
    - `today: { "2027-03-10" }`.
    - `authenticate` returns `"<redirectURI>?state=<state>&code=abc"`. It reads `state` from the URL it's given.
  - **Launch:**
    - `testHostTouchesNothing`: `isTestHost: true` → after `start()`, phase `.signedOut(nil)`, 0 vault reads, 0 auth calls.
    - `noConfigShowsNotSetUp`.
    - `storedSessionOpensReadyWithoutNetwork`: vault has a session and the account folder has `profile.json` with `kcal 1800`. The remote is offline → phase `.ready` right after `start()`, `planBox.current.kcal == 1800`.
    - `storedSessionWithoutProfileNeedsPlan`.
  - **Sign-in:**
    - `newAccountGoesToPlanWithBuildPrefill`: no profile, no days, no legacy file → `.needsPlan(PlanDraft(numbers: .fromBuild(startKey: "2027-03-08"), startChoices: PlanNumbers.startChoices(today: "2027-03-10", adoptedLog: false), isNew: true))`. The vault holds the session.
    - `existingAccountDownloadsAndIsReady`: profile plus 3 remote days → `.ready`; `store.days.count == 3`.
    - `cancelledSignInIsQuiet`: `authenticate` throws `GoogleSignInError.cancelled` → `.signedOut(nil)`; the vault is empty.
    - `offlineSignInSaysSo`.
  - **Adopting the legacy log:**
    - `legacyLogAsksToAdopt`: the legacy file has 2 days and the account is empty → `.adopt(AdoptQuestion(dayCount: 2, email: "a@b.c", differing: 0))`.
    - `adoptAddsDaysMarksPendingAndKeepsOldFile` (Review Focus 4): `.add(keepPhone: true)` → the store has the 2 days, `sync.hasPendingChanges`, the legacy file is gone, and `daily-log-before-sign-in.json` exists with the same bytes.
    - `newAccountAfterAdoptStartsOnOriginalDate`: then `.needsPlan` with `numbers.startKey == "2026-12-28"`, and `startChoices.first == "2026-12-28"`.
    - `adoptKeepingTheAccountVersionSkipsDifferingDays`.
    - `declineAdoptKeepsTheOldFileAndAddsNothing`.
  - **Plan and sign-out:**
    - `savePlanSetsTheBoxCachesAndUploads`.
    - `signOutWithUnsentChangesAsksFirst`: offline plus a pending edit → `.unsentChanges`; nothing is removed.
    - `signOutWhenTheKeychainWontDeleteReportsFailure`: `FakeVault` set to fail `delete` → `.failed`; the folder, `store` and phase are unchanged.
    - `forcedSignOutClearsEverything`: the folder is gone, the vault is empty, `planBox.current == .fromBuild(startKey: "2026-12-28")`, `.signedOut(nil)`.
  - **Rejected sessions:**
    - `rejectedSessionKeepsLocalCopy` (Review Focus 5): `handleSessionRejected()` → `.signedOut(.sessionEnded)`, the folder still exists, and the vault is empty. Signing in again as the same uid → `store.days` still holds the local day.
    - `differentAccountAsksBeforeRemovingKeptCopy`: a kept folder for `u0`, then sign in as `u1` → `.confirmDiscard(email: <u0's email>)`. `answerDiscard(false)` → `.signedOut(nil)` and the `u0` folder still exists.
  - **Delete account:**
    - `deleteRemovesRemoteThenAccountThenLocal`: the recorded order is `deleteEverything`, `deleteAccount`, then the folder removed.
    - `deleteWithAnOldSignInReauthenticatesOnce`: the first `deleteAccount` throws `.credentialTooOld` → `authenticate` is called once and the second delete succeeds → `.done`.

- [ ] **Step 2: Run them.** `xcodegen generate`, then `SessionTests`. Expected: FAIL to compile.

- [ ] **Step 3: Implement** per Interfaces.

- [ ] **Step 4: Run the tests.** `SessionTests`, then the full suite. Expected: PASS. Also confirm the test-host guard works: add `#expect(AppEnvironment.isTestHost)` in `testHostTouchesNothing`.

- [ ] **Step 5: Build in three modes.** Expected: clean.

- [ ] **Step 6: Commit:** "Add the session: sign-in, migration, plan and account actions".

---

### Task 9: Screens, wiring, config and rules

**Files:**
- Create: `FitLog/Account/SignInView.swift`, `FitLog/Account/PlanNumbersView.swift`, `FitLog/Account/AccountView.swift`
- Create: `FitLog/Sync/Connectivity.swift` (`NWPathMonitor` → `session.appBecameActive()` when the path becomes satisfied)
- Modify:
  - `FitLog/FitLogApp.swift`: `@StateObject` `Session(deps: .live())`; switches on `phase`; `.ready` shows `RootView` with `store`, `sync` and `session` environment objects; scene phase calls `appBecameActive`/`appWentToBackground`, the latter inside `UIApplication.beginBackgroundTask`.
  - `FitLog/ProgressScreen.swift`: a person button in `.topBarTrailing` opens `AccountView` as a sheet. The backup card text becomes "Your log is saved on this iPhone and in your account. A backup is still handy before big changes, and you can share one with Claude for a progress review."
  - `FitLog/TodayView.swift`: `DayScreen` shows a `NoticeView` when `sync.longFailure`: "Your recent changes haven’t reached your account for over a day. They’re safe on this iPhone."
  - `Config/Info.plist`: add `FitLogFirebaseAPIKey` = `$(FITLOG_FIREBASE_API_KEY)`, `FitLogFirebaseProjectID` = `$(FITLOG_FIREBASE_PROJECT_ID)` and `FitLogGoogleClientID` = `$(FITLOG_GOOGLE_CLIENT_ID)`.
  - `Config/Personal.example.xcconfig`: the three keys, empty, with a comment pointing to `docs/FIREBASE-SETUP.md`.
- Create: `firebase/firestore.rules`, `docs/FIREBASE-SETUP.md`
- Modify: `FitLogTests/AppIconTests.swift`, or create `FitLogTests/ConfigKeysTests.swift`

**Interfaces:**
- Consumes: `Session`, `SessionPhase`, `SyncEngine`, `SyncStatus`, `PlanField`, `PlanDraft`, `AdoptQuestion` (Tasks 2, 7, 8).

**Screen copy (exact):**
- **Sign-in:**
  - Button: "Continue with Google".
  - Footnote: "Your log is stored in FitLog’s private database. The app’s owner can see it."
  - Messages: `.notConfigured` "Sign-in isn’t set up in this build."; `.offline` "Connect to the internet to sign in."; `.sessionEnded` "You were signed out. Sign in again to keep going."; `.failed` "Sign-in didn’t work. Try again."
  - The button runs `session.signIn { url, scheme in try await webAuthenticationSession.authenticate(using: url, callbackURLScheme: scheme, preferredBrowserSession: .shared) }`, using the SwiftUI `@Environment(\.webAuthenticationSession)`. `ASWebAuthenticationSessionError.canceledLogin` maps to `GoogleSignInError.cancelled`.
- **Adopt:**
  - "Add the \(n) days on this phone to \(email)?" with "Add" and "Don’t add".
  - Then, if `differing > 0`: "\(n) days differ between this phone and your account. Which version should FitLog keep?" with "This phone’s" and "Your account’s".
- **Discard:** "This phone still has a log for \(email) with changes that never reached that account. Remove it and continue?" with "Remove and continue" and "Cancel".
- **Your plan:**
  - Title "Your plan". Start date picker over `startChoices`, showing `DayKit.longDate`, only when `isNew`; otherwise the text "Started \(DayKit.longDate(startKey))".
  - One `NumberField` per `PlanField` with label and unit, clamped to `range` on save. Button "Save".
  - Opened from Account as edit mode with the current `planBox` numbers.
- **Account:**
  - Name, email, then the status line:
    - `.saved` → "All changes saved to your account"
    - `.saving` → "Saving…"
    - `.waiting` → "Waiting for a connection. Your changes are safe on this phone."
    - `.failed` → "Couldn’t reach your account" with "Try again"
  - Rows: "Your plan", "Sign out", "Delete account".
  - **Sign out:** on `.failed`, "Couldn’t sign out. Try again." On `.unsentChanges`, the confirmation "Some changes haven’t reached your account yet. Sign out anyway and lose them on this phone?" with "Sign out" (destructive) and "Cancel".
  - **Delete account:** confirmation "Delete your account? This removes your log and plan from your account and this iPhone. Export a backup first if you might want it." with "Delete account" (destructive) and "Cancel". `.failed` shows "Couldn’t delete your account. Try again."

`firebase/firestore.rules` (exact):

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid} {
      allow read, delete: if request.auth != null && request.auth.uid == uid;
      allow create, update: if request.auth != null && request.auth.uid == uid
        && request.resource.data.plan is map;
      match /days/{day} {
        allow read, delete: if request.auth != null && request.auth.uid == uid;
        allow create, update: if request.auth != null && request.auth.uid == uid
          && day.matches('^[0-9]{4}-[0-9]{2}-[0-9]{2}$')
          && request.resource.data.log is string
          && request.resource.data.log.size() < 100000;
      }
    }
  }
}
```

`docs/FIREBASE-SETUP.md` holds the spec's seven setup steps in order, for a reader who has never used Firebase. It includes where each of the three values is found and that they go only in `Config/Personal.xcconfig`. It also covers how to add a tester (Google sign-in audience, test users) and how to check the rules in the console's Rules Playground (a read of `users/<other uid>` must be denied).

- [ ] **Step 1: Write the failing test** `builtAppHasTheSignInKeys` in `ConfigKeysTests.swift`: for each of the three keys, `Bundle.main.object(forInfoDictionaryKey: key) != nil`. An empty expansion is still present.
- [ ] **Step 2: Run it.** `xcodegen generate`, then `ConfigKeysTests`. Expected: FAIL, the expectation failed for `FitLogFirebaseAPIKey`.
- [ ] **Step 3: Implement** the Info.plist keys, the example config, the screens, the wiring, the rules file and the setup guide, as listed above.
- [ ] **Step 4: Run the tests.** `ConfigKeysTests`, then the full suite. Expected: PASS.
- [ ] **Step 5: Build in three modes.** Expected: clean.
- [ ] **Step 6: Check by hand in the simulator.**
  - With `Personal.xcconfig` lacking the Firebase keys: the app opens on the sign-in screen, which shows "Sign-in isn’t set up in this build."
  - Light and dark both read well.
  - Status bar text is visible.
- [ ] **Step 7: Commit:** "Add the sign-in, plan and account screens, config keys and rules".

---

### Task 10: Docs, final checks and the live run with the owner

**Files:**
- Modify: `CLAUDE.md`, `docs/PROJECT.md`, `README.md`

- [ ] **Step 1: Update the docs.**
  - **`CLAUDE.md`:**
    - Header and status: "December 28, 2026: Google sign-in, Firebase accounts and sync; Add meal button." The "Next" line is the live checklist.
    - Constraints: replace "offline, no accounts, no backend" with the new truth: local first, a Firebase account, REST only, Spark plan.
    - Files table: rows for `PlanNumbers.swift`, `Account/`, `Net/`, `Sync/`, `firebase/firestore.rules`, `docs/FIREBASE-SETUP.md`.
    - Rules:
      - the three Firebase values live only in `Personal.xcconfig`;
      - no Firebase or Google SDKs;
      - day changes reach the account only through `Store` and its edit hook;
      - keep the day JSON as the stored `log` string;
      - never delete `daily-log-before-sign-in.json`;
      - tests use `testConfig` and never `ActivePlan.shared.set`.
    - Manual checklist: add sign-in, adopt, two devices, offline, sign out, delete account, a non-test account blocked, Add meal.
  - **`docs/PROJECT.md`:**
    - Purpose goal 3: works offline, saved to your account.
    - Section 5 becomes storage and sync: account folders, the Firestore layout, sync rules, migration.
    - Section 7 architecture: the session, sync engine and network layer.
    - Section 8: replace "Data is on one device only" and "Plan values are hard-coded".
    - Section 9: mark idea 6 partly done (the Your plan screen).
  - **`README.md`:** a "Sign-in setup" pointer to `docs/FIREBASE-SETUP.md`.
- [ ] **Step 2: Run the full suite and the three-mode build.**
  Expected: all tests pass (92 existing plus the new ones), three clean builds.
- [ ] **Step 3: Scan for personal data.**
  - Read the values of `DEVELOPMENT_TEAM`, `PRODUCT_BUNDLE_IDENTIFIER` and any `FITLOG_FIREBASE_*`/`FITLOG_GOOGLE_*` from `Config/Personal.xcconfig`.
  - Search the tracked files for each with `git grep -lF`, printing only file names, never the values.
  - Expected: no files.
- [ ] **Step 4: Commit:** "Document sign-in, accounts and sync".
- [ ] **Step 5: STOP, the owner's part.** Ask the owner to follow `docs/FIREBASE-SETUP.md` (console steps on their own Google account) and put the three values in `Config/Personal.xcconfig`. Then ask before installing on the iPhone; it's a device action outside the repo.
- [ ] **Step 6: Live checks** with the owner's iPhone and the iPhone 18 Pro simulator signed in to the same account:
  1. **First sign-in on the phone.**
     - The adopt prompt shows the phone's day count. Add.
     - The plan screen shows the build numbers and start 2026-12-28. Save.
     - The tabs show the same log as before.
     - The Firebase console shows `users/<uid>` and the days.
  2. **Simulator.**
     - Sign in with the same account; for the simulator's own test log, choose "Don’t add".
     - The phone's log appears.
     - An edit on one shows up on the other after returning to the app.
  3. **Offline.** Airplane mode on the phone, edit, kill the app, relaunch online: the edit reaches the simulator.
  4. **Blocked account.** A Google account that isn't a test user is blocked by Google's sheet.
  5. **Rules.** The Rules Playground read of another uid is denied.
  6. **Sign out and back in.** Sign out on the simulator, then sign in again: the log comes back.
  7. **Delete account.** On a throwaway test user account: the data disappears from the console and the account from Authentication.
  8. **The manual checklist** in `CLAUDE.md`, including Add meal.
- [ ] **Step 7: Install on the owner's iPhone,** after the owner says yes, with the device commands from memory. Confirm the bundle ID matches `Personal.xcconfig` before installing.
