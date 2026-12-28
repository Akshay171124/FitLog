# Sign-in and account sync: design

Date: December 28, 2026. Part 1 of 2 of "accounts and a personal plan". Part 2, the setup questions and the plan builder, gets its own design after this one.

## Why

FitLog is one person's app today. The plan numbers are baked into the build from `Config/Personal.xcconfig`, and the log is one JSON file on one phone.

The owner wants it to work like a real production app: each person signs in with Google, has their own account, and, in part 2, gets a plan built from their own answers. It stays private, with the owner plus 2 or 3 testers whose phones the owner installs it on. Everything must be free: no paid Apple program, no card on any service.

This part gives each person an account, keeps their log in it, and moves the plan numbers out of the build into the account. The app keeps working offline, as it does today.

## What the person sees

1. **Sign-in screen** on first launch: the app name and icon, a "Continue with Google" button, and one line saying the log is stored in FitLog's private database, which the app's owner can see. Nothing else is reachable until sign-in.
2. **Google's sign-in sheet**, shown by iOS. Cancelling returns to the sign-in screen with no message.
3. After sign-in:
   - **A new account** goes to the **Your plan** screen: the start date and the eight plan numbers, filled in already, with Save. Part 2 puts the setup questions before this screen and renames it "Adjust your plan".
   - **An existing account** (a new phone, or after signing out) downloads its log and opens the tabs.
4. **The four tabs**, unchanged.
5. **Account screen**, opened from a person button on the Progress tab: the Google name and email, a sync status line, Your plan, Sign out and Delete account. Backup export and restore stay on the Progress tab.

```
Sign-in                        Account
┌──────────────────────┐       ┌──────────────────────────┐
│      (app icon)      │       │ Your name                │
│        FitLog        │       │ you@gmail.com            │
│                      │       │ All changes saved        │
│ [ Continue with      │       │                          │
│   Google           ] │       │ Your plan              › │
│                      │       │                          │
│ Your log is stored in│       │ Sign out                 │
│ FitLog’s private     │       │ Delete account           │
│ database. The app’s  │       └──────────────────────────┘
│ owner can see it.    │
└──────────────────────┘
```

## Goals

- Sign in with Google. One account per person, identified by Firebase.
- Each person's log and plan numbers are stored in their account and can be read and written only by them.
- Local first: the phone keeps a full copy, every edit saves locally right away, and changes go to the account when there's a connection.
- A second phone signed in to the same account gets the same log.
- The owner's existing log carries over into their account on first sign-in, with nothing lost.
- The plan numbers and start date come from the account, not the build.
- Sign out and Delete account work the way they do in real apps.
- Code is structured like a production app: clear layers, network edges behind protocols, pure rules unit tested, no secrets or personal values in the repo.

## Non-goals

- The setup questions and the plan builder (part 2).
- Apple, email or phone sign-in.
- Public release, TestFlight or the App Store.
- Sharing data between people, coaches, or an admin view inside the app.
- Live updates while two phones are both open. Changes arrive on the next launch, return to the app, or pull.
- Syncing with the web tracker. Its JSON format stays compatible; nothing more.
- HealthKit, push notifications.

## Anti-goals (failure even if it works)

- Losing any of the owner's existing log, in the migration or ever after.
- One person able to read or change another person's data.
- The app needing a connection to open or to log.
- A tester's build carrying the owner's plan numbers. This part keeps the build values only as a prefill for the owner; part 2 removes them before any tester gets the app.
- The Firebase project ID, API key, Google client ID, bundle ID or team ID in the repo.
- Any cost, card or paid capability.
- Third-party packages, including Google's and Firebase's SDKs.

## Constraints

- iOS 17.0+, SwiftUI. Builds with no warnings in Swift 5, Swift 6, and Swift 6 with default MainActor isolation.
- Free Personal Team: no Sign in with Apple, no iCloud, no push, no keychain sharing groups.
- Bundle ID and team never change; a new ID means an empty app.
- No third-party packages. Network calls use `URLSession` against Google's and Firebase's documented web APIs.
- Firebase Spark plan only (free, no payment method). Its daily free database allowance is about 50,000 reads and 20,000 writes with 1 GB stored; usage must stay far below it.
- Google sign-in project stays in Testing: at most 100 listed test users, and only they can sign in.
- Day JSON keeps the current format and field names (`docs/PROJECT.md` section 4). Days are keyed by local `yyyy-MM-dd` from `DayKit`.
- All existing rules in `CLAUDE.md` still hold: data changes only through `store.update`, `setWeight` or `setReps`; colours from `Theme` and `TabTheme`; the writing style; no non-Sendable `static let`.

## Approaches considered

| | Approach | Trade-offs |
|---|---|---|
| A | Google sign-in, data only on the phone | Simplest, nothing leaves the phone. The login does nothing real: a new phone still needs a backup file. |
| B | Google sign-in, log saved to the person's own Google Drive (hidden app folder) | Free, no server, data in their own Drive. Google access in testing mode expires every 7 days, so everyone signs in weekly; no server-side rules or accounts. |
| C | Supabase (free database server) | Real accounts and a Postgres database. Free projects pause after about a week of low activity; two free projects at most. |
| D | **Firebase Auth and Cloud Firestore (picked)** | Real accounts that stay signed in, server-side rules per person, free Spark plan with no card that never pauses, more sign-in methods later as settings. The owner can read testers' data in the console. |

D was picked because the owner wants a production-like app that's free. B was the first pick until "production-like" ruled out a weekly re-sign-in and a login that only unlocks a file.

Two smaller calls, made by the designer:

- **Google sign-in through iOS's own web sign-in sheet, not Google's sign-in library.** The library is a third-party package. The sheet runs Google's documented sign-in for phone apps and shares Safari's Google login, so it's often one tap.
- **Firebase through its documented web APIs, not the Firebase SDK.** Same reason. The SDK would add an offline cache and token handling, but the app already keeps its own local copy, and the token handling is small.

## Design

### One-time setup by the owner (documented in the repo, values kept out of it)

1. Create a Firebase project on the Spark plan.
2. Register an iOS app with the real bundle ID and turn on the Google sign-in provider. This gives an iOS OAuth client ID. If Firebase doesn't create one, create an iOS OAuth client in Google Cloud for the same bundle ID in the same project.
3. Google sign-in audience: External, publishing status Testing, test users the owner and each tester. Scopes: `openid`, `email`, `profile` only.
4. Create the Cloud Firestore `(default)` database in production mode, in a location near the owner (it can't be changed later).
5. Paste the security rules from `firebase/firestore.rules` (in the repo) into the console.
6. Restrict the API key to iOS apps with this bundle ID and to the Identity Toolkit, Token Service and Cloud Firestore APIs.
7. Put three values in `Config/Personal.xcconfig`: `FITLOG_FIREBASE_API_KEY`, `FITLOG_FIREBASE_PROJECT_ID`, `FITLOG_GOOGLE_CLIENT_ID`. `Config/Info.plist` passes them to the app; `Personal.example.xcconfig` gets placeholders and comments.

A setup guide with these steps goes in `docs/FIREBASE-SETUP.md`.

### Sign-in

1. Open Google's sign-in page in `ASWebAuthenticationSession`. Use the authorization code flow with PKCE (S256) and a random `state`. Scopes: `openid email profile`. The redirect URI uses the reversed client ID as its scheme (`com.googleusercontent.apps.<id>:/oauth2redirect`). Don't use an ephemeral session, so Safari's Google login is reused.
2. Check `state`, then exchange the code at Google's token endpoint for a Google ID token. iOS clients have no client secret.
3. Exchange the Google ID token at Firebase's `accounts:signInWithIdp`. The response gives the Firebase user ID, a Firebase ID token (valid one hour), a refresh token, the display name, the email, and whether the account is new.
4. Drop the Google tokens. Store the Firebase refresh token, user ID, name and email in the Keychain (this device only, available after first unlock). Keep the Firebase ID token in memory. Refresh it at Firebase's token endpoint when it's near expiry or a request is refused as unauthorised.
5. Every request to Google's APIs sends `X-Ios-Bundle-Identifier` with the app's bundle ID, so the restricted key works.

At launch, a stored session opens the tabs straight away from the local copy, with no network wait. If Firebase later rejects the session (account deleted elsewhere, user disabled, refresh token revoked), the app shows the sign-in screen and keeps this phone's copy of that account's data. Signing in again as the same account carries on with it. Signing in as a different account asks first, then removes the other account's copy.

### Local storage

- Each account gets a folder: `Application Support/Accounts/<user id>/`. It holds:
  - `daily-log.json`, in exactly today's format;
  - the sync state (which days have unsent changes and when each was edited, and when the last download ran);
  - the cached profile (plan numbers and start date).
- The unreadable-file handling in `Store.load()` stays, per account file.
- **Migration (designer's call: confirmed, never silent).** On the first sign-in on a phone with the pre-sign-in file `Documents/daily-log.json`:
  1. The app asks: "Add the N days on this phone to <email>?" with Add and Don’t add. This keeps a simulator's test entries out of a real account.
  2. If the account already holds some of the same days with different content, the app asks once which version to keep for those N days: "This phone’s" (the default) or "Your account’s". Edit times don't decide this, because they can't tell real entries from test ones.
  3. The added days are marked as edited now, so they upload and win on other phones.
  4. Whichever is chosen, the old file is renamed to `daily-log-before-sign-in.json` and kept. The app never deletes it.

  This happens once per phone.

### Data in Firestore

- `users/{uid}`: the profile.
  - `plan`: a map with `startKey` (string) and `kcal`, `protein`, `carbs`, `fat`, `goalWeight`, `dietBreakKcal`, `reducedKcal` and `reducedKcalWeight` (numbers).
  - Also `schema` (1) and `updatedAt`.
  - Name and email aren't copied here; Firebase Auth already holds them.
- `users/{uid}/days/{yyyy-MM-dd}`: one document per day.
  - `log` (string): that day's JSON, exactly as the file and backups store it.
  - `editedAt` (timestamp): when the day last changed on a phone.
  - `savedAt` (timestamp set by the server at write time).
  - `schema` (1).

  Storing the day as one JSON string keeps a single format everywhere and reuses the tolerant decoders and their range checks. It also avoids mapping every number to Firestore's typed values. The console still shows it readably.
- **Rules:** a signed-in user can read and write `users/{uid}` and everything under it only when `uid` is their own. A day's ID must look like `yyyy-MM-dd`, and `log` must be a string under 100 KB. Everything else is denied.

### Sync

- Every edit saves locally exactly as today (600 ms debounce). The day is also marked as changed, with the edit time.
- **Upload:**
  - When: a few seconds after the last edit, when the app goes to the background (inside the background time iOS allows), at launch, and when the connection comes back.
  - How: changed days go in one batched Firestore write (up to 500 per batch; the server stamps `savedAt`).
  - A day stays marked until the server confirms it.
- **Download:**
  - When: at launch, on return to the app, and right after sign-in.
  - What: days whose `savedAt` is later than the last download minus a safety margin. A new phone downloads everything.
  - Server time is used for this so phones with wrong clocks don't miss changes.
- **Conflict rule:** when the same day differs between phone and account, the version with the later `editedAt` wins. A day with unsent local edits newer than the downloaded one keeps the local version and is uploaded.
- Downloaded changes reach the screen through `Store`. A download must never throw away what the person is typing on the visible day, and must not reset fields when nothing visible changed.
- Restoring a backup counts as editing those days now, so they upload.
- Days are never deleted one at a time (the app has no "delete a day"), so sync only adds and replaces. Deletion happens only with Delete account.
- **Sync status line** on the Account screen:
  - "All changes saved to your account"
  - "Saving…"
  - "Waiting for a connection. Your changes are safe on this phone."
  - an error with a retry.

  A notice appears on the tabs only if uploads have failed for a long time, for example more than a day.

### Plan numbers move into the account

- `Plan.startKey` and the eight numbers come from the signed-in account's cached profile instead of Info.plist. The many existing call sites (`Plan.kcal`, `Plan.goalWeight`, `Plan.startKey`, ...) keep working unchanged in this part. The values must be readable from non-main code (`Stats`, `DayKit`) and compile in Swift 6 strict mode. Turning `Plan` into a per-person value is part 2's job.
- **Your plan screen:** start date (a Monday), daily calories, protein, carbs, fat, goal weight, diet-break calories (week 13), reduced calories, and the 7-day average weight that switches to them. Each number uses the range `Plan.swift` already uses.
- **Start date (designer's call):** it's picked once, when the profile is created: a Monday from 4 weeks before today to 4 weeks after, or 2026-12-28 when a pre-sign-in log was adopted. After that it's shown but can't be edited in this part. Moving it would change the week and phase of every past day. Whether a plan can be restarted is a part 2 question.
- **Which dates count as valid** (`DayKit.isValidKey`) must no longer depend on the profile's start date. No stored or downloaded day is ever dropped because of a profile value. Days before the start stay in the file and the account; they just aren't reachable by day navigation, as today.
- **Prefill for a new account:**
  - The numbers come from `PlanSetting`: the build values if present (only the owner's builds have them), otherwise the neutral placeholders.
  - The start date is 2026-12-28 when a pre-sign-in log was adopted, otherwise the most recent Monday (today if it's Monday).
- Saving updates the cached profile, uploads it, and refreshes the screens (`store.revision`).
- An account whose stored profile has a missing or out-of-range value uses the placeholder for that value. It never crashes.
- `PlanSetting` and the `FITLOG_*` plan keys stay in this part only as the prefill. Part 2 removes them from the build.

### Account actions

- **Sign out:**
  - First tries to send unsent changes. If it can't, it asks: "Some changes haven’t reached your account yet. Sign out anyway and lose them on this phone?"
  - Then removes this account's folder and Keychain entry and shows the sign-in screen.
- **Delete account:**
  - Asks first. The prompt says everything is removed from the account and this phone, and suggests exporting a backup.
  - Then deletes all day documents and the profile, deletes the Firebase account (`accounts:delete`), and removes local data.
  - If Firebase says the sign-in is too old, it runs Google sign-in again and retries.
  - If any step fails, it reports it and stays signed in so it can be retried.

### Offline and errors

- With a stored session, the app works fully offline.
- First launch offline: the sign-in screen says "Connect to the internet to sign in."
- A Google account that isn't a test user is stopped by Google's own sheet; the app just returns to the sign-in screen.
- A build without the Firebase settings shows the sign-in screen with "Sign-in isn’t set up in this build." The unit tests need neither sign-in nor network.

### Code structure

- New code lives in subfolders of `FitLog/`, for example `Account/` (Google sign-in, Firebase auth client, Keychain, session), `Sync/` (Firestore client, sync engine, sync rules) and the new screens. Existing files stay where they are.
- An app-level session object decides what shows: signed out, signing in, needs plan, or ready. `FitLogApp` creates the `Store` for the signed-in account.
- Network edges sit behind protocols (sign-in provider, auth client, remote days and profile) with one small HTTP layer on `URLSession`. The session and sync logic are unit tested against fakes.
- Pure rules, like `Stats`, are unit tested. They cover:
  - the PKCE values and sign-in URL;
  - request and response encoding;
  - the conflict rule and which days to upload;
  - token expiry;
  - error mapping;
  - migration merging;
  - profile decoding with bad values.
- `Store` still owns the days in memory and the local file, and views still write through `store.update`. `Store` gains an account folder and tells the sync engine which day changed.

### Verification

- Unit tests:
  - the pure rules above;
  - a day document round trip carrying every `DayLog` field;
  - migration into an empty account and into an account with overlapping days;
  - the sign-out guard with unsent changes;
  - profile fallback for bad values.
- Builds in the three Swift modes, no warnings.
- Manual, on the owner's iPhone and a simulator signed in to the same account:
  - sign in, and the pre-sign-in log appears in the account;
  - an edit on one shows up on the other after returning to the app;
  - offline edits upload later;
  - sign out and back in;
  - a non-test Google account is blocked;
  - another user's documents can't be read (the console's rules playground);
  - delete a throwaway account.

## Left to the builder

- File and type names, folder layout inside `FitLog/`.
- Exact sync timing, retry backoff and the download safety margin.
- Screen layout and wording, within `Theme`/`TabTheme` and the writing style rules. The sign-in screen may reuse the icon artwork.
- How the current plan values are held so they're isolation-safe.
- Firestore query and batch details.
- Where exactly the person button sits on the Progress tab.

## Risks

- Google or Firebase could change their free terms.
- Hand-written sign-in and token code is more to get right than the SDKs. Tests and the final review focus there.
- The owner can read testers' data in the console; the sign-in screen says so.
- "Later edit wins" depends on phone clocks for edit times. Downloads use server time, so nothing is missed, but a wrong clock can pick the wrong winner for the same day edited on two phones.
- Adding a tester means adding their Google account as a test user in the console.
- Testers' installs still expire every 7 days under free provisioning, as today.

## Docs to update with the build

- `CLAUDE.md`: status, constraints (no longer "offline, no accounts, no backend"), the files table, new rules (Firebase settings in `Personal.xcconfig`, no SDKs, sync through `Store`), and the manual checklist.
- `docs/PROJECT.md`: purpose, storage and sync, the setup.
- `README.md`: point to `docs/FIREBASE-SETUP.md`.
- `Config/Personal.example.xcconfig`: the three new values.

## Also in this plan: an "Add meal" button for "Something else"

Requested by the owner on December 28, 2026, from the phone. It has nothing to do with sign-in. It touches only the Food tab and goes first in the plan.

**Today:** tapping "Something else" logs the meal at once, and every box saves as you type. There's no moment that feels like adding it.

**Change:**

- **The button.** An "Add meal" button sits under the four number boxes. It's disabled until there's a name or calories.
- **The summary.** Pressing it closes the boxes into one summary line in the meal card: a check, the name, "130 kcal · 8 g P", and an Edit button. Edit opens the boxes again with the same values.
- **Saving (designer's call).** Values keep saving as you type, so nothing is lost if you switch tabs or days before pressing.
- **Which view shows.** A day whose "Something else" meal has a name or calories opens on the summary. With nothing filled in, it opens on the boxes.
- **Kept as is.** Presets, portions and Skipped. No change to the saved data or the JSON format.
- **Keyboard.** The button must work while a box is focused. The keyboard toolbar is a full-width see-through band just above the keyboard that swallows taps (see `CLAUDE.md`). Check this on the phone. If the band covers the button, the builder moves it out of the band's reach.

```
Breakfast                          ✓ 130 kcal
[Moong dal] [Sprout chaat] [Masala oats]
[Something else]  [Skipped]
✓ Iced caffe latte
  130 kcal · 8 g P                   [Edit]
```

**Rejected alternative:** nothing counts until Add meal is pressed, like "Add extra". The ring would move only at the press. But anything typed and not added would be lost on leaving the day, and it needs a draft path around the save-as-you-type rule.
