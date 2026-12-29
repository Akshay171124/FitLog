# App Check for meal writing, with a debug token

December 29, 2026. A small change to plan 3 (the meals).

## Why

Firebase has enforced App Check for Firebase AI Logic in every project since November 2, 2026. A project can set it to "Unenforced" only until January 21, 2027; after that it is enforced for good. FitLog sends no App Check token, so from then on every meal request is refused and meal writing stops. Plan 3 assumed App Check could stay off; that is no longer true.

App Check’s proper Apple providers are out of reach on the free plan. A signing test showed that a free Personal Team can’t use the App Attest capability ("Personal development teams ... do not support the App Attest capability"). DeviceCheck needs a private key from Apple’s developer portal, which free accounts can’t create. A custom provider needs a server, and Cloud Functions needs the paid Blaze plan. What’s left is App Check’s debug provider.

For now the owner is the only tester, with several throwaway accounts as personas, on their own iPhone and the simulator.

## Goals

- Meal writing keeps working after January 21, 2027, with App Check enforced, at no cost.
- Setting it up takes a few console steps and nothing in the repo.
- The owner can see on the phone whether meal writing will be accepted, without writing a meal.

Non-goals: App Attest or DeviceCheck (paid), replay protection (limited-use tokens stay off), a custom provider, handing tokens to other testers.

Anti-goals: no secret in the repo, docs, tests or memory; no change to sign-in, sync or the day data; no paid plan.

## Approaches

**A. Each device’s own token, shown on the Account screen (picked).** The debug provider makes a random token on each device and keeps it there. The app reads it with the SDK’s public `localDebugToken()` and shows it on the Account screen with a Copy button. The owner adds it in the Firebase console once per device (iPhone and simulator). No token is in the build, the config or the repo, and each device’s token can be revoked on its own. Cost: one console step per device, and deleting the app makes a new token to add.

**B. One token from the console, in `Config/Personal.xcconfig`.** One console step in all, but the SDK has no public way to take a token from the app. It would mean writing the token into the SDK’s internal storage key (`GACAppCheckDebugToken`) before Firebase starts, which a Firebase update could rename without notice, silently stopping meal writing. The token would also ride in every build.

**C. The token as an Xcode scheme environment variable.** Supported by the SDK, but it only applies when Xcode launches the app, not when the owner opens it from the home screen.

A uses only public API, keeps the token off the build entirely, and the extra step is small with one tester and two devices.

## Design

**Starting Firebase.** `FirebaseSetup.configure` (in `FitLog/Meals/FirebaseMealWriter.swift`) sets `AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())` before `FirebaseApp.configure`. Firebase AI Logic then attaches an App Check token to each request by itself. The `FirebaseAppCheck` product comes from the same firebase-ios-sdk package as `FirebaseAILogic`, added in `project.yml`. `FirebaseMealWriter.swift` stays the only file that imports Firebase. The five build values stay five.

**Reading the token and checking the device.** `FirebaseMealWriter.swift` gains two small entry points the Account screen calls:
- the device’s token (`localDebugToken()`), or nil when meal writing isn’t set up in this build;
- a check that asks App Check for a token: a token means the device is registered, an unreachable server means offline, any other failure means not registered yet.

**The Account screen** gets a "Meal writing" card, shown only when the build has the meal-writing values:

```
Meal writing
This phone isn’t registered for meal writing yet. Copy its
token and add it in the Firebase console: App Check, Apps,
your iOS app, Manage debug tokens.
[ Copy this phone’s token ]              Check again
```

Registered: "This phone can write meals." with no token shown. Offline: "Connect to the internet to check meal writing." While checking: "Checking…". The check runs when the screen opens and on Check again. The lines come from a small pure helper with a unit test. Colours come from `Theme`.

**Errors.** A meal request refused by App Check stays a failed write, as today: the slot shows "Couldn’t write your meals right now." with Try again. The Account card explains why.

**The token stays private.** Our code never logs it. It is stored only by the SDK, in the app’s own storage on the device, and appears only on that device’s Account screen until it is registered. The app never touches that storage, so the token survives sign-out, switching accounts and Delete account. The SDK prints the token in a warning each time it makes a debug provider, so `configure` sets Firebase’s log level to errors only before any provider exists, which keeps the token out of the device log.

## Owner steps (they go into `docs/FIREBASE-SETUP.md`, section 8)

1. Google Cloud, Credentials, the iOS key: add **Firebase App Check API** to its API restrictions, making five. The token exchange calls `firebaseappcheck.googleapis.com` with this key.
2. Install the new build on the iPhone and the simulator.
3. On each, open Account, Meal writing, and tap Copy this phone’s token.
4. Firebase console, App Check, Apps tab: on the iOS app’s menu, choose Manage debug tokens, add the token, and name it after the device. If the console wants the app registered first, register it with App Attest; that needs only the team ID on Firebase’s side, and the app never uses it.
5. Back in the app, tap Check again: "This phone can write meals."
6. Leave App Check enforced for Firebase AI Logic.

Deleting the app from a device makes a new token: add it, and remove the old one. Rebuilding over the app keeps the token.

## Docs and checks

- `docs/FIREBASE-SETUP.md` section 8: the steps above, in place of "App Check stays off".
- `CLAUDE.md`: the `FirebaseAppCheck` product in the constraints, the files table and the import rule; the Account card in the manual checklist; the January 21 deadline gone from "Next" once this ships.
- Unit test for the card’s lines; the full suite and the four builds. The rest needs a live check on the owner’s devices: the card goes from "isn’t registered" to "can write meals" after step 4, and a meal writes on a throwaway account with App Check enforced.

## Left to the builder

- The exact App Check error codes that mean offline.
- Where the card sits on the Account screen.

## Calls made in this design

- Approach A over B, so nothing depends on an SDK internal and no token is in the build.
- A refused request stays a plain failed write, with no new error state, because the Account card covers the one tester.
- The token is hidden once the device is registered.
- The Copy button puts the token on the clipboard; with Universal Clipboard it can also reach the owner’s Mac, which is fine for pasting into the console.
