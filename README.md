<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="FitLog/Assets.xcassets/AppIcon.appiconset/AppIcon-dark.png">
  <img src="FitLog/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="120" alt="FitLog app icon">
</picture>

# FitLog

A food and training log for iPhone that builds your fat-loss plan for you.

![iOS 17+](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-0A84FF?logo=swift&logoColor=white)

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/food-dark.png">
    <img src="docs/screenshots/food-light.png" width="200" alt="Food tab: calories left, macros and today’s meal options">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/training-dark.png">
    <img src="docs/screenshots/training-light.png" width="200" alt="Training tab: today’s session with logged sets">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/body-dark.png">
    <img src="docs/screenshots/body-light.png" width="200" alt="Body tab: weight, water and sleep">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/progress-dark.png">
    <img src="docs/screenshots/progress-light.png" width="200" alt="Progress tab: weight trend against the plan">
  </picture>
</p>

## What it does

- **A plan from a few questions.** Your age, height, weight, goal, training and food answers become daily calories, macros, a weekly pace and training phases, over a plan of 8 to 52 weeks.
- **A training week that fits you.** Rules pick each session from your equipment, days, minutes, experience and sore spots. Swap any exercise for another that fits the same slot; sets change with the phase.
- **Meals written for you.** Gemini writes three options for each meal. The app checks every one for calories, protein, macros, diet and allergies, and asks again when a check fails. Each meal opens to a recipe scaled to your portion.
- **One log for the day.** Meals, extras, sets and reps, cardio, steps, water, sleep, weight and notes.
- **Progress against the plan.** Your weight trend with a 7-day average, a week-by-week table, the next milestone, and a nudge to eat more or less when the trend drifts from the plan.
- **Estimate.** On an iPhone with Apple Intelligence (iOS 26 or later), type “two eggs and toast” and Apple’s on-device model fills in the calories and macros, grounded by a built-in food table. You check the numbers before adding them.

It follows the iPhone’s light or dark mode, and each tab has its own colour.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/plan-dark.png">
    <img src="docs/screenshots/plan-light.png" width="200" alt="Your plan: goal, daily targets, training week and meals">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/recipe-dark.png">
    <img src="docs/screenshots/recipe-light.png" width="200" alt="A recipe with ingredients, steps and its numbers">
  </picture>
</p>

## How it’s built

- **Local first.** The phone keeps the whole log and works offline. Changes sync to the person’s account in Cloud Firestore over REST when there’s a connection.
- **Rules you can test.** The plan formulas, the training builder and the meal checks are pure Swift, covered by unit tests that use made-up people.
- **Swift 6 strict concurrency.** Its own code builds with no warnings in Swift 5, Swift 6, and Swift 6 with default MainActor isolation.
- **Google sign-in without an SDK.** `ASWebAuthenticationSession` with PKCE, then Firebase Auth over REST.
- **AI where it helps.** Gemini writes the meals through Firebase AI Logic, behind App Check. Apple’s Foundation Models estimates food on the device, and only fills in fields you can edit.
- **Free to run.** Firebase’s Spark plan, Gemini’s free tier and a free Apple ID. No paid services.

SwiftUI, Swift Charts, Swift Testing and XcodeGen. The full product, plan and data documentation is in [docs/PROJECT.md](docs/PROJECT.md).

## Privacy

Your log lives on your phone and in your account in the app’s Firebase project, where the security rules let each signed-in person read and write only their own data ([firebase/firestore.rules](firebase/firestore.rules)). The repo holds no personal data: the screenshots come from a made-up person in a demo mode that exists only in development builds.

## Run it yourself

FitLog is a personal app, not on the App Store. You can build it with Xcode and install it on your own iPhone with a free Apple ID: see [docs/SETUP.md](docs/SETUP.md). It needs your own free Firebase project ([docs/FIREBASE-SETUP.md](docs/FIREBASE-SETUP.md)): without one, the app stops at the sign-in screen.

To look around without Firebase, run it in the simulator from Xcode with the launch argument `-FitLogDemo YES` (Product › Scheme › Edit Scheme › Run › Arguments). It opens the made-up person from the screenshots and starts afresh at every launch.

## Built with Claude Code

FitLog was built with [Claude Code](https://claude.com/claude-code). [CLAUDE.md](CLAUDE.md) holds the project’s instructions and rules, and [docs/superpowers/](docs/superpowers/) the designs and plans each feature was built from.

## Credits

Exercise data by [RepDB (repdb.co)](https://repdb.co). The pictures in the how-to guides load from RepDB’s site, so they need a connection; everything else works offline.
