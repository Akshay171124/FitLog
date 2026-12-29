# FitLog

Native SwiftUI iPhone app: a personal daily food and training log on a 6-month fat-loss plan, for the owner plus a few testers, each with their own account. Local first: the phone keeps a full copy of the log and works offline. Each person signs in with Google and has a Firebase account that holds a copy of their log and plan numbers (Firestore over REST, Spark plan).

Full product, plan and data documentation: `docs/PROJECT.md`. Read it before changing plan logic or the data format.

## Current status

- Written in a claude.ai chat on December 26, 2026. Builds with no errors or warnings in Swift 5, Swift 6, and Swift 6 with default MainActor isolation (Xcode 27.3), and runs in the iOS 27.3 simulator.
- December 27, 2026: Today tab split into Food, Training and Body tabs sharing one day; how-to guides added for every exercise and stretch. Then an energetic redesign: a coloured gradient header per tab (amber Food, cyan Training, lime Body, violet Progress), cards, and light and dark mode following the iPhone setting. Designs and plans in `docs/superpowers/`.
- December 27, 2026: AI food estimate. An "Estimate" button beside the custom meal and custom extra text fields uses Apple’s on-device model (iOS 26+, Apple Intelligence), grounded by a built-in food table, to fill calories and macros. Hidden on phones without it.
- December 28, 2026: installed on the user's iPhone (signing values in the git-ignored `Config/Personal.xcconfig`). Plan Day 1 moved to Monday, December 28, so plan weeks run Monday to Sunday.
- December 28, 2026: app icon, the day ring (four arcs, one per tab, around a tick) in default, dark and tinted looks, drawn in `Design/`.
- December 28, 2026: Google sign-in, Firebase accounts and sync; Add meal button for "Something else". Built on branch `sign-in`, merged to main. Design in `docs/superpowers/specs/2026-12-28-sign-in-and-sync-design.md`.
- December 28, 2026: Firebase project set up from `docs/FIREBASE-SETUP.md` (values in `Config/Personal.xcconfig`), installed on the user's iPhone, and signed in on the iPhone and the simulator with the same account. Passed: the pre-sign-in log added, sync both ways, an offline edit surviving a force-quit, the unsent-changes warning on sign out, sign out and back in, the plan screen's Done and Cancel, the Rules Playground check.
- Next: the remaining manual checks, which need a throwaway Google account (a non-test account is blocked, a revoked session, Delete account), and Add meal’s first tap on the iPhone. Then part 2: the setup questions and the plan builder.
- A web version of the same tracker exists as a claude.ai artifact with the same JSON field names. The user logs in one of the two, not both.

## Build and run

```bash
brew install xcodegen                 # once
xcodegen generate                     # creates FitLog.xcodeproj from project.yml
xcodebuild -project FitLog.xcodeproj -scheme FitLog \
  -destination 'generic/platform=iOS Simulator' build     # compile check
xcodebuild test -project FitLog.xcodeproj -scheme FitLog \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'   # unit tests
xcodebuild build-for-testing -project FitLog.xcodeproj -scheme FitLog \
  -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6   # the tests compile under Swift 6
xcrun simctl list devices available   # pick a simulator name for running
open FitLog.xcodeproj
```

`project.yml` is untested. If XcodeGen fails or the scheme is missing, fix the spec or fall back to the manual Xcode steps in `README.md` (new SwiftUI App project, delete the template files, add the files in `FitLog/`).

Device install uses a free Apple ID (Personal Team). The repo is public, so the team ID, the real bundle ID and the personal plan numbers live in `Config/Personal.xcconfig`, which git ignores (copy `Config/Personal.example.xcconfig`). `Config/FitLog.xcconfig` holds the placeholders and includes it when present; `project.yml` must not set either value, or it would override the file. Don't set them in Xcode either: `xcodegen generate` throws that away. Free provisioning expires after 7 days; rebuilding with the same bundle ID and team keeps the user's data. Never change the bundle ID casually: a new ID means a new app container and an empty log.

## Constraints

- Local first, with an account: the app opens and logs offline from the local copy. Sign-in is Google through `ASWebAuthenticationSession` (code flow with PKCE), then Firebase Auth over REST. Sync is Cloud Firestore over REST. Firebase Spark plan only, Google sign-in project in Testing.
- Firebase and Google SDKs are allowed, added through Swift Package Manager in `project.yml`. Sign-in, auth and sync keep their working REST code unless a design moves them. Other third-party packages need a stated reason.
- iOS 17.0+, SwiftUI, Swift Charts. The AI estimate uses Foundation Models (iOS 26+ with Apple Intelligence) and is hidden elsewhere. Keep it compiling in both Swift 5 mode and Swift 6 / default MainActor isolation (Xcode 26 templates).
- Free Personal Team only: no iCloud/CloudKit, push or other paid-only capabilities.
- Units: lifts in lb, body weight in kg, waist in cm, water in 250 ml glasses.
- The plan’s start date (Day 1, always a Monday) comes from the account’s plan: picked once on the Your plan screen, then locked. It is 2026-12-28 for the log adopted from before sign-in. Weeks count in 7-day blocks from the start date, so they still run Monday to Sunday.

## Files (all in `FitLog/`)

| File | What it holds |
|---|---|
| `FitLogApp.swift` | `@main`: creates the `Session`, starts it and the connectivity monitor. `ScreenForPhase` (the screen for the session’s phase: sign-in, Your plan or the tabs; a different account rebuilds the tree), `BackgroundWork` (keeps the app alive briefly after it leaves the screen so a pending upload can finish), `RootView` with the Food, Training, Body and Progress tabs and the shared selected day; saves when the app leaves the foreground |
| `Plan.swift` | Every plan constant (the training session type is `TrainingSession`, so it doesn’t clash with the account `Session`): personal targets and goal weight (read from the build by `PlanSetting`, neutral placeholders otherwise), meal presets and macros, quick extras, portions, sessions and exercises, weekday schedule, `DayKit` date and phase helpers, number formatting |
| `PlanNumbers.swift` | `PlanNumbers` (start date and the eight plan numbers, clamped to their ranges, with neutral placeholders) and `PlanBox`, the lock-protected current plan that `Plan` reads from any thread |
| `Account/` | `AppConfig` (the three Firebase values from Info.plist), `GoogleSignIn` (PKCE request, redirect parsing), `FirebaseAuth` (sign in with the Google token, refresh, delete), `AuthTokens`, `Keychain` (refresh token vault), `AccountFiles` (the per-account folder), `Session` (the app-level phase: signed out, signing in, adopt, needs plan, ready; sign out, delete account), and the screens `SignInView`, `PlanNumbersView` (Your plan) and `AccountView` |
| `Net/` | `HTTP.swift`: the one small `URLSession` layer and its error mapping |
| `Sync/` | `Firestore` (REST client), `RFC3339`, `DayCodec` (a day to and from its Firestore document), `SyncRules` (pure: what to upload, the conflict rule, the download cutoff), `SyncEngine` (pending days, debounced upload, download, plan upload), `Connectivity` |
| `firebase/firestore.rules` | The Firestore security rules to paste into the console: a person reads and writes only `users/<their uid>` and below |
| `docs/FIREBASE-SETUP.md` | The owner’s console steps and the three values for `Config/Personal.xcconfig` |
| `Models.swift` | `DayLog` and nested Codable types with tolerant decoders, plus meal macros and day totals |
| `Store.swift` | `@MainActor` `ObservableObject`: in-memory days, `update(_:_:)`, debounced save, load, derived numbers, backup export and import. Sync entry points: `onEdit` (the hook that tells the sync engine a day changed), `applyRemote` (days from the server, not reported as edits) and `adopt` (the pre-sign-in log’s days, reported as edits); `revision(for:)`, the per-day revision that resets a day’s fields |
| `Theme.swift` | Adaptive colours (`Theme`, light and dark per trait), per-tab colours and header gradients (`TabTheme`), `RGB` contrast helpers |
| `Stats.swift` | Pure derived numbers, unit tested: 7-day average, first weigh-in, days logged, workouts done, exercises done, on-track trend, weight progress, water taps |
| `Components.swift` | `TabHeader`, `Pill`, `BarTitle`, `DayNavButton`, `card()`, `softShadow()`, `tabChrome(_:)`, `insetField()`, `NoticeView`, `Labeled`, `NumberField`, `TextInput`, `OptionChip`, `RoundIconButton`, `MacroBar`, `CalorieRing`, `ShareSheet`, `hideKeyboard()` |
| `TodayView.swift` | `DayScreen` (shared header, pinned day bar with previous and next buttons, notices, field reset), `FoodTab`, `SummaryCard`, `MealRow`, `CustomMealFields` ("Something else": name, number boxes, Add meal at the end of the boxes’ row), `CustomMealSummary` (an added meal as one line with Edit), `ExtrasSection` |
| `TrainingAndBody.swift` | `TrainingTab`, `BodyTab`, `StepsField`, `TrainingSection`, `ExerciseCard`, `SetRow`, `CardioBlock`, `BodySection`, `NotesField` |
| `ExerciseGuides.swift` | How-to text for every exercise and mobility stretch, keyed by exercise id; `demoSearchURL`, `ExerciseGuideSheet`, `GuideButton` |
| `ExerciseVisuals.swift` | RepDB illustration ids per exercise and stretch, image URL building, `FrameLoader` (frames load together under one 10 s deadline), `ExerciseIllustration` view |
| `FoodReference.swift` | About 60 common foods with per-serving macros (`foodReference`) and `renderFoodReference()`, the model’s grounding text |
| `FoodEstimate.swift` | AI estimate: pure rules (`FoodEstimateRules`), `EstimateRunner` (one retry after a safety block, 20 s deadline), the model instructions, `OnDeviceFoodEstimator`, `availableFoodEstimator()` |
| `FoodEstimateView.swift` | `EstimateControl`: a text field with the Estimate button on its row, the item list, note and failure line; `EstimateRun`, its state (one estimate at a time, stopped when the text is cleared or the control leaves the screen); `EstimateFlow`, which drops late results and checks the totals before handing them over |
| `ProgressScreen.swift` | Trend header, stat tiles, weight chart, week-by-week table, backup export and restore; the Account button (top right) opens `AccountView` |
| `Assets.xcassets` | The app icon in default, dark and tinted looks, rendered from `Design/AppIcon*.svg` |

## Rules for changes

- The three Firebase values (`FITLOG_FIREBASE_API_KEY`, `FITLOG_FIREBASE_PROJECT_ID`, `FITLOG_GOOGLE_CLIENT_ID`) live only in `Config/Personal.xcconfig`. The project ID, API key, client ID, bundle ID and team ID never go in the repo, docs or tests. Tests use `testConfig` and made-up values, never real ones.
- Keep the network layer (`Net/`, `Account/` clients, `Sync/`) `nonisolated` and `Sendable`; it never touches `DayLog`, `Plan` or `Store`.
- Day changes reach the account only through `Store` and its edit hook (`store.update`, `setWeight`, `setReps`, plus the sync entry points `applyRemote` and `adopt`). The hook marks the day pending.
- Keep the day JSON as the stored `log` string in Firestore, in the same format as the file and backups.
- Never delete `daily-log-before-sign-in.json`, the renamed pre-sign-in log (a timestamped name if one already exists). Not even Delete account removes it.
- Tests never call `ActivePlan.shared.set`; they use `testConfig` and compare against `Plan` values, so they pass with any plan.
- A build for a tester leaves all eight plan keys (`FITLOG_KCAL` to `FITLOG_REDUCED_KCAL_WEIGHT`, not the three Firebase values) empty in that build’s `Personal.xcconfig`, so the Your plan prefill falls back to neutral placeholders and the owner’s numbers never reach a tester’s phone. Better still, testers wait for part 2 (the setup questions). See `docs/FIREBASE-SETUP.md`, "Adding a tester".
- Mutate data only through `store.update(key) { ... }`, `setWeight` or `setReps`. They schedule the save.
- Personal numbers never go in the repo: no real weights, targets or body data in code, tests, docs or examples. Plan numbers come from `Config/Personal.xcconfig` through `Config/Info.plist` and `PlanSetting`. A new one needs a build setting, an Info.plist key, a `Plan` value with a neutral placeholder and range, and a line in `Personal.example.xcconfig`. Tests use made-up weights and compare goal-based results against `Plan.goalWeight`, so they pass with any plan.
- Days are keyed by local `yyyy-MM-dd` strings. Use `DayKit` (Gregorian calendar, noon dates to avoid DST bugs).
- Text inputs: `NumberField` and `TextInput` keep their own `@State` text and commit the parsed value on every change. Do not bind a `TextField` straight to a store value formatted back to text; typing "90." breaks. `DayScreen` puts `.id("\(key)-\(store.revision(for: key))")` on each tab’s content. `revision(for:)` is the store-wide `revision` (bumped by a restore, an adopt or a plan change) plus that day’s own count (bumped by `applyRemote` when a download changes the day). So fields reset on day change, restore, plan change or a remote change to the day shown, and a download that changes another day leaves the fields being typed in alone.
- Every exercise needs an entry in `exerciseGuides`; the unit tests fail otherwise.
- Every exercise needs an entry in `exerciseVisuals` (a RepDB id); the unit tests fail otherwise. Never commit RepDB images or its catalogue.
- Every food in `foodReference` needs kcal within 15% or 15 kcal of 4 × protein + 4 × carbs + 9 × fat; the tests fail otherwise. Keep the accuracy check’s unseen foods (listed in `FoodReference.swift`) out of the table.
- The AI estimate only fills fields the user can see and edit; it never saves on its own. Foundation Models code stays behind `#if canImport(FoundationModels)` and iOS 26 availability checks. Keep buttons that must work while a field is focused on the field’s row: the keyboard toolbar is a full-width see-through band just above the keyboard that swallows taps.
- After changing the instructions or the table, run the accuracy report: `TEST_RUNNER_FITLOG_ACCURACY=1 xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/FoodAccuracyCheck` (needs a Mac with Apple Intelligence).
- The app icon is drawn in `Design/AppIcon.svg`, `AppIcon-dark.svg` and `AppIcon-tinted.svg`. After changing one, run `scripts/render-app-icon.sh` (needs `brew install librsvg`) and commit the PNGs. The icon set must stay named `AppIcon`, the name XcodeGen’s preset uses; `AppIconTests` fails otherwise.
- Guide pictures load from RepDB’s site and need a connection; the rest of the app works offline. A failed load hides the picture and leaves the text.
- Colours come from `Theme` and `TabTheme` only. The one exception is translucent white or black washes on the gradient headers (and `Color.clear`). New text colours must pass the contrast tests in `ThemeTests` (4.5:1 for small text) in both light and dark.
- Put new derived numbers in `Stats` (pure, unit tested) and forward them from `Store`.
- Persisted identifiers are a public contract: meal options `A`, `B`, `C`, `other`, `skip`; meal slots `breakfast`, `lunch`, `dinner`; exercise ids such as `gsq`, `drdl`; session keys such as `lowerA`. Never rename them. Add new ones instead.
- Keep JSON field names compatible with the web tracker (see `docs/PROJECT.md`). New fields must decode with `decodeIfPresent` and a default. New number fields also go through `sane(_:_:)` with a range, so a damaged backup can’t crash the app; never convert a decoded `Double` to `Int` without bounding it first.
- Views that take parameters and also have `@State private var` properties get an explicit `init`, so the memberwise init doesn't become private.
- No non-Sendable `static let` (formatters, encoders). Create them on demand.
- Writing style for all user-facing text and docs: no em dashes; use ’ for apostrophes in UI strings; sentence case; plain, direct wording.

## Things that can break the Swift 6 builds

- Swift 6 isolation warnings or errors around `Binding(get:set:)`, Codable conformances under default MainActor isolation, or global `let` constants.
- `.accessibilityLabel` applied to the custom `NumberField` view.
- Swift Charts mixing `PointMark` and `LineMark` with constant `foregroundStyle`.
- Toolbar placements (`.topBarLeading`, `.topBarTrailing`) and `onChange(of:)` two-parameter form, which need iOS 17.

## Manual test checklist

Sign-in and Add meal: first launch shows the sign-in screen, and cancelling Google’s sheet returns to it with no message; in airplane mode, Sign in says "Connect to the internet to sign in." without opening Google’s sheet; a build without the Firebase values says "Sign-in isn’t set up in this build."; first sign-in on a phone with the old log asks "Add the N days…" (Add or Don’t add), the old file is kept as `daily-log-before-sign-in.json`; adopt into an account with differing days asks which version to keep (both questions appear in turn); a new account goes to Your plan with prefilled numbers, the keyboard Done button works on the plan screen, Save shows "Saving…"; the tabs show the same log; two devices (iPhone and simulator, same account): an edit on one appears on the other after returning to the app; offline: edit in airplane mode, kill the app, relaunch online, the edit reaches the other device; Account screen shows name, email and the sync status line; sign out (with unsent changes it asks first) and sign in again, the log comes back; a Google account that isn’t a test user is blocked by Google’s sheet; Rules Playground read of another uid is denied; a revoked session: disable the user in the Firebase console (Authentication, Users), relaunch, and the app returns to sign-in with "You were signed out. Sign in again to keep going." and the log kept; re-enable the user and sign in again, and it continues with the same log (deleting the user instead also returns to sign-in, but signing in again makes a new account); Delete account on a throwaway user removes the console data and the Authentication user, and the alert has the extra sentence about the copy staying on this iPhone when `daily-log-before-sign-in.json` exists; Add meal under "Something else" (disabled until a name or calories, closes to a summary with Edit, works while a box is focused, a saved day opens on the summary). Also: the icon on the home screen and in Settings, in light, dark and tinted (long-press the home screen, Edit, Customize); four tabs share one day (change the day on one tab, check the others); day navigation and the start-date notice; each tab’s header headline, pills and bar (Food days logged, Training X of Y done and steps, Body weight and kg lost, Progress week, trend and workouts); switch the iPhone between light and dark with the app open and check every tab, including the status bar text; each meal option, portions, "Something else" fields and skip; quick and custom extras; ring and bars update; session picker and set counts by week (weeks 1 to 2 show 2 sets, week 13 halves, week 14+ adds a set to the first exercise); "last time" text and the weight-up hint; every ⓘ guide opens and swipes away, “Watch a demo” opens a search; Estimate in "Something else" and "Add your own extra" (fills the boxes and shows the item list; editing the text clears the list; an extra still needs "Add extra"; with Apple Intelligence off the button is gone); steps on Training; cardio, mobility and done toggle; body fields and water (tap a glass, tap the last full glass to empty it, go above 10 with + and check − appears, tap glass 10 above 10); notes; Progress stats, chart and weekly table; export a backup, delete a day's data, restore; kill and relaunch to confirm the save.
