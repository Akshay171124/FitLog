# README and demo screenshots: design

## Intent

The repo is public, and the owner wants people browsing their GitHub to land on a README that shows what FitLog is and how it is built, with real screenshots. The current README is a setup guide for the original fixed plan: it misses sign-in and setup, the training builder, the meals Gemini writes and the AI estimate, and it still says Firebase needs three values (it needs five).

Screenshots can’t come from the owner’s account: every screen shows their weight, targets or meals, and personal data never goes in the repo. So the app gets a demo mode that loads a made-up person, and a script that captures the screens from it.

## Goals

- A README for people browsing GitHub: what the app does first, then how it is built.
- Screenshots of the real app, from a made-up person, that one command can redo whenever a screen changes.
- The setup steps kept, whole and up to date, in their own document.

## Non-goals

- App Store marketing images, device frames, videos or GIFs.
- A demo mode in the Release build.
- A license. There is no license file, so the code is "all rights reserved" by default. Adding one is the owner’s decision and is not part of this work.
- Localisation.

## Anti-goals (a failure even if it works)

- Any personal data in the repo: the owner’s weights, targets, goal, diet, age, height, the Firebase values, the bundle ID, the team ID, an App Check token.
- The demo touching the owner’s account or files: their Keychain entry, their account folder, their pre-sign-in log, Firestore, Firebase AI Logic or App Check.
- Demo code reaching the Release build on the owner’s iPhone.
- A RepDB picture in a screenshot (RepDB’s images are never committed).
- A README that oversells: FitLog is a personal app installed with Xcode, not on the App Store.

## Approaches considered

1. **Launch options plus a script (picked).** Launch options turn demo mode on and pick the tab or sheet to open; a script builds, installs, sets a clean status bar and captures every screen. Redoable with one command. Costs a few small hooks so the app can open on a given tab or sheet.
2. **Demo data plus a UI test that taps through.** Reaches any screen without hooks, but needs a new test target, runs slower and breaks when a button moves.
3. **Demo data only, screenshots by hand.** Least code, but redone by hand after every change and harder to keep consistent.

The owner picked 1: screenshots that are easy to redo stay current, and stale screenshots look worse than none.

## Decided

### Demo mode

- **Debug builds only.** All demo code sits behind `#if DEBUG`. The Release build the owner installs on their iPhone carries none of it.
- **Turned on by a launch argument**, `-FitLogDemo YES`. Two more pick what opens: `-FitLogDemoTab food|training|body|progress` (default `food`) and `-FitLogDemoSheet plan|recipe` (default none). Read from `ProcessInfo.processInfo.arguments`, never UserDefaults, through a small pure parser that unit tests cover. Unknown values fall back to the defaults.
- **Isolation through `SessionDeps`.** The app already builds every outside service from one `SessionDeps`. Demo mode uses `SessionDeps.demo(...)` instead of `.live()`:
  - a made-up `AppConfig` (placeholder strings, never real values), so `Session.start()` passes its config check;
  - an auth client that refuses every call;
  - a remote store that never touches the network: it returns the demo profile, no days, and accepts and drops every save;
  - an in-memory vault holding the demo session (a made-up user ID such as `demo-person`, a made-up name and an `example.com` email); the Keychain is never opened;
  - its own folder under the temporary directory (for example `tmp/FitLogDemo/`), holding the accounts root, the exports folder and a legacy log path that doesn’t exist, so the owner’s pre-sign-in log is never seen;
  - a meal writer that refuses every call (the demo’s meals are complete, so nothing asks it).
- **No Firebase in demo mode.** `FitLogApp` skips `FirebaseSetup.configure` when demo mode is on.
- **Fresh every launch.** Each demo launch deletes the demo folder and writes it again from the demo data, so every screenshot run starts from the same state. Edits made in demo mode are thrown away at the next launch.
- **Opens ready.** The seeded folder has `account.json`, `profile.json` (the demo plan) and `daily-log.json`, so `Session.start()` opens straight on the tabs through its normal path.

### The made-up person

- About five weeks into a personal plan (start: the Monday five weeks before the launch day), so Progress has a real-looking downward trend and the header reads "Week 6 of N".
- Built the normal way: made-up `SetupAnswers` through `PlanRules.makePlan`, so the targets, phases and training week come from the real rules.
- Eats everything (`Diet.meat`; a nil diet reads as damaged meals elsewhere), Mediterranean and Mexican food. None of it should resemble the owner.
- Trains 3 days a week (Monday, Wednesday, Friday), full gym, 60 minutes, some experience, knees as a sore spot. (Builder’s call, from the rule above: 4 days at a basic gym with the default weekdays is the owner’s own week, `TrainingAnswers.legacy`. Three full-body days at a full gym gives a visibly different week and shows the sore-spot rules at work.)
- Meals written by hand for the demo (not by Gemini): three options for breakfast, lunch and dinner, with ingredients and steps. Each option passes `MealCheck.problems` at its slot’s target, so the numbers on screen agree with the plan. No slot wants more options, so meal writing never runs.
- A log from the start date to today: weight trending down at a believable pace with small, fixed day-to-day wobble (no randomness, so runs match), meals picked, workouts with logged sets on training days, steps, water, sleep, a note now and then.
- Today partly logged: breakfast and lunch picked, the workout half done, some water. The tabs look alive without looking finished. The script can run on any weekday, so today’s day record names its session (`workout.session`) and shows a workout even when today isn’t one of the plan’s training days.
- Every number is made up, and checked silently against the owner’s private values before it is committed.

### Hooks in the app

- `RootView` takes the tab to open with (default `.food`), so demo mode can open on any tab.
- In demo mode, `RootView` presents the requested sheet on top: Your plan (`PlanSheet`) or the recipe sheet (`RecipeSheet`) for one of today’s picked meals.
- Outside demo mode nothing changes: the app opens on Food, as now.

### The script: `scripts/demo-screenshots.sh`

- Uses a simulator named `FitLog Demo` (iPhone 18 Pro, the newest installed iOS runtime). Creates it if it is missing. Finds it by name and acts only on its ID: it never touches, erases or installs on any other simulator.
- Boots it, builds the Debug app for it into a git-ignored `build/` folder, and installs it.
- Sets the status bar to 9:41 with full battery and signal.
- For each screen in light and then dark appearance: launches with the demo arguments, waits for the screen to settle, takes a screenshot, ends the app.
- Screens: Food, Training, Body, Progress, Your plan and a recipe, each in light and dark (12 images). Saved as `docs/screenshots/<screen>-light.png` and `<screen>-dark.png`, downscaled to about 600 pixels wide so the repo stays small.
- Reads the bundle ID from the built app at run time and never prints it. The script contains no bundle ID, team ID or Firebase value.
- Keeps command output that can carry private values off the screen: `xcodebuild` runs quietly with its full log in the git-ignored `build/` folder (its signing step prints the team and bundle ID), and `simctl launch` output (which prints the bundle ID) is discarded. The script prints only its own progress lines and the saved file names.

### README

Front to back:

1. The app icon (light icon on GitHub’s light theme, dark icon on its dark theme, using `<picture>`), the name, one line on what it is, and badges for facts that don’t go stale: iOS 17+, Swift 6, SwiftUI.
2. The four tabs in one row. They follow the viewer’s GitHub theme: light screenshots on the light theme, dark on the dark theme (`<picture>` with `prefers-color-scheme`).
3. **What it does:** setup questions to a fat-loss plan (calories, macros, pace, phases, 8 to 52 weeks); a training week picked for equipment, days, time and sore spots, with Swap; meals written by Gemini and checked by the app for calories, protein, diet and allergies; logging meals, extras, sets, cardio, steps, water, sleep and weight; Progress with the trend against the plan, a weekly table and the next milestone; Estimate with Apple’s on-device model.
4. Your plan and a recipe, side by side, also following the viewer’s theme.
5. **How it’s built:** local first, with sync to Firestore over REST; the plan, training and meal checks as pure rules covered by unit tests (no test count, which would go stale); Swift 6 strict concurrency; Google sign-in without an SDK (PKCE); Firebase AI Logic with App Check for meal writing; free tiers only.
6. **Privacy:** each person’s log lives on their phone and in their own account; no personal data in the repo.
7. **Run it yourself:** two lines and a link to `docs/SETUP.md`.
8. **Built with Claude Code:** one line, pointing at `CLAUDE.md` and `docs/superpowers/` for the instructions, designs and plans it worked from.
9. **Credits:** RepDB.

Writing style as everywhere in the project: plain, direct, sentence case, no em dashes.

### `docs/SETUP.md`

The current README’s setup content, kept whole and brought up to date: the XcodeGen route first, then the manual Xcode steps; Firebase setup through `docs/FIREBASE-SETUP.md` with all five values; rebuilding every 7 days; backups; what to do with Xcode errors; how to redo the screenshots (`scripts/demo-screenshots.sh`).

### Project docs

- `CLAUDE.md`: point its fallback at `docs/SETUP.md` (it names the README’s manual steps now); add the new files to the Files table; add rules: demo mode is Debug-only and never configures Firebase; screenshots come only from demo mode on the `FitLog Demo` simulator; the script never touches another simulator; redo the screenshots after a visible change to a tab, the plan sheet or the recipe sheet.
- `docs/PROJECT.md`: a short note on demo mode.

## Constraints

- Builds stay clean in Swift 5, Swift 6 and Swift 6 with default MainActor isolation; the tests compile under Swift 6; the whole suite passes.
- Colours from `Theme` and `TabTheme` only; no new UI beyond the hooks.
- Demo code never imports Firebase. `FirebaseMealWriter.swift` stays the only file that does.
- The network layer stays `nonisolated` and `Sendable`; demo fakes follow the same rules as the test fakes.
- Before commit: every committed screenshot is looked at, and the made-up numbers are checked against the owner’s private values (counts only, never printed).
- **The privacy check (the owner picked this).** The owner’s body and plan numbers are no longer in `Config/Personal.xcconfig`. Their only local copy is the owner’s account folder on their main simulator (`profile.json` for the plan numbers, `daily-log.json` for weights and waist). Before each commit of demo data or screenshots, a check script kept in the session scratchpad, never in the repo:
  - reads those two files read-only, finding the container by the bundle ID held in a shell variable (never printed);
  - reads the numbers the demo actually shows from the seeded demo files on the `FitLog Demo` simulator;
  - compares the categories that matter (body weights to 0.1 kg, waist, the calorie and macro targets, the goal weight), printing only a match count per category;
  - writes nothing, copies nothing and prints no value.

  A match means changing the made-up answers or numbers and running the screenshots again. The check can’t cover age or height, which a legacy account doesn’t store; the demo’s are made up without reference to the owner’s. On the owner’s simulator it only reads files: it never installs, launches, taps or changes anything there.

## Left to the builder

- The made-up answers, numbers, names and meal texts, within the rules above.
- Where the demo files live in `FitLog/` (for example a `Demo/` folder), and how the hooks are plumbed.
- How long the script waits for a screen to settle, and how it downscales (`sips` is on every Mac).
- The exact README wording and badge style, and the one-line description.
- How to show that no demo code reaches the Release build (for example, a Release build checked for the demo type names).
