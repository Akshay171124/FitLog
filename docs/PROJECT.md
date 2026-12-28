# FitLog: project documentation

This is the complete reference for FitLog: who it's for, the fitness and nutrition plan it encodes, every feature, the data format, how the code is organized, and what's left to do. Short working rules for Claude Code are in `CLAUDE.md` at the repo root.

All plan numbers below came from a planning conversation with Claude in December 2026. They're estimates for one person, not medical advice.

## 1. Purpose

FitLog is a private, single-user iPhone app for logging food and training every day against a fixed 6-month plan. Each person who signs in gets their own log and plan numbers (the owner plus a few testers). It replaces a web tracker built earlier (a claude.ai artifact) and keeps the same data format so logs can move between them.

Design goals, in order:

1. Fast daily logging with the plan built in: meals are picked from presets, workouts load by weekday, set counts follow the training phase.
2. Coaching nudges, not just storage: calories left, protein progress, what you lifted last time, and when to add weight.
3. Works offline, saved to your account. The phone keeps a full copy and every edit saves locally first; a Google sign-in and a Firebase account hold a copy that other phones can download. Manual JSON backups still work.

## 2. The user and the plan

### Who it’s for

- One adult beginner with low activity before starting, aiming to lose fat over about 6 months. No injuries or limitations.
- Trains 4 days a week, about 60 minutes, in a basic gym (dumbbells, cables, machines).

### Goal and timeline

- About 6 months, losing roughly 0.35 to 0.5 kg a week toward the goal weight in `Plan.goalWeight`, with a smaller waist.
- The calorie target sits about 500 kcal below maintenance with the training plan.

Monthly focus (not yet shown in the app):

| Month | Focus | Milestones |
|---|---|---|
| 1 | Foundation | 12 workouts done, food logged 5+ days a week, 7,000 average steps |
| 2 | Consistency | Every lift heavier than week 1, protein target hit 5 of 7 days |
| 3 | Build | 10,000 average steps; diet break at maintenance in the last week |
| 4 | Push | One interval session a week |
| 5 | Refine | Walk/jog 5 km without stopping |
| 6 | Arrive | Waist down 8-10 cm, then reassess |

### Daily nutrition targets

The personal numbers are build settings in `Config/Personal.xcconfig`, which git ignores because the repo is public (copy `Config/Personal.example.xcconfig`). `Config/Info.plist` passes them into the app, and `Plan` reads them through `PlanSetting`. Without that file, or with a missing or out-of-range value, the app uses the placeholder shown.

| Nutrient | Setting (placeholder) | Notes |
|---|---|---|
| Calories | `FITLOG_KCAL` (2,000 kcal) | About a 500 kcal deficit |
| Protein | `FITLOG_PROTEIN` (120 g) | |
| Carbs | `FITLOG_CARBS` (250 g) | |
| Fat | `FITLOG_FAT` (65 g) | The bar turns red above 115% |
| Water | 10 glasses of 250 ml | Plan says 2.5 to 3 L |

Calorie target rules, implemented in `Store.kcalTarget(_:)`:

1. Plan week 13 is the diet-break week: target `FITLOG_DIET_BREAK_KCAL` (maintenance; placeholder 2,500 kcal).
2. Otherwise, if the 7-day average weight up to that day is at or below `FITLOG_REDUCED_KCAL_WEIGHT` (placeholder 73 kg): target `FITLOG_REDUCED_KCAL` (placeholder 1,900 kcal).
3. Otherwise `FITLOG_KCAL`.

The goal weight is `FITLOG_GOAL_WEIGHT` (placeholder 70 kg).

Protein, carbs and fat targets do not change.

### Meal presets

Three meals a day. Each meal offers options A to C, plus "Something else" (custom entry) and "Skipped". Macros are approximate and scale with the portion (¾, 1, 1¼ or 1½).

| Meal | Option | Name | kcal | Protein | Carbs | Fat |
|---|---|---|---|---|---|---|
| Breakfast | A | Moong dal paneer chilla | 600 | 38 | 61 | 22 |
| Breakfast | B | Sprout chaat and hung curd | 575 | 42 | 64 | 16 |
| Breakfast | C | Masala oats with soya | 535 | 34 | 66 | 15 |
| Lunch | A | Gujarati thali with soya shaak | 740 | 50 | 105 | 14 |
| Lunch | B | Rajma-soya and rice | 740 | 45 | 112 | 12 |
| Lunch | C | Khichdi, kadhi and sprouts | 765 | 39 | 115 | 16 |
| Dinner | A | Tofu bhurji and rotis | 595 | 38 | 65 | 22 |
| Dinner | B | Palak paneer and rotis | 640 | 36 | 67 | 27 |
| Dinner | C | Soya veg pulao and raita | 605 | 38 | 84 | 12 |

What each option contains (for reference when editing macros):

- Breakfast A: 2 chillas from 60 g dry moong dal with 50 g paneer and veg, 1 tsp oil; 200 g dahi; chai with 100 ml milk, no sugar.
- Breakfast B: 60 g sprouted whole moong with onion, tomato, cucumber, lemon, 15 g roasted peanuts; 200 g hung curd; chai.
- Breakfast C: 50 g oats and 25 g soya granules cooked with veg in 1 tsp oil; 250 ml milk; 100 g dahi.
- Lunch A: 2 rotis; toor dal from 40 g dry; soya-veg shaak (50 g dry soya chunks, 150 g veg); salad; chaas; 2 tsp oil in total.
- Lunch B: 70 g dry rajma and 25 g soya chunks in onion-tomato masala, 1.5 tsp oil; 150 g cooked rice; 200 g dahi.
- Lunch C: khichdi (50 g moong dal, 40 g rice, veg, 1 tsp ghee); kadhi (200 g dahi, 15 g besan, 1 tsp oil); 40 g sprouted moong salad.
- Dinner A: tofu bhurji (200 g extra-firm tofu, 150 g veg, 1 tsp oil); 2 rotis; 200 ml milk.
- Dinner B: palak paneer (80 g paneer, 200 g spinach, 1 tsp oil); 2 rotis; 150 g dahi.
- Dinner C: soya veg pulao (60 g dry rice, 40 g soya chunks, 150 g veg, 1.5 tsp oil); raita from 200 g dahi.

Quick extras (one tap to add):

| Name | kcal | Protein | Carbs | Fat |
|---|---|---|---|---|
| Chai, no sugar | 50 | 3 | 5 | 2 |
| Chai with sugar | 90 | 3 | 15 | 2 |
| Extra roti | 100 | 3.5 | 21 | 0.6 |
| Banana | 105 | 1.3 | 27 | 0.4 |
| Apple | 95 | 0.5 | 25 | 0.3 |
| Roasted chana, 30 g | 110 | 6 | 17 | 2 |
| Whey, 1 scoop | 120 | 24 | 3 | 1.5 |

Custom extras take a name (up to 80 characters), calories (required), and optional protein, carbs and fat.

### Training plan

Weekly schedule by weekday (`weekdayPlan`, index 0 is Sunday). Plan weeks run Monday to Sunday:

| Day | Session key | Session |
|---|---|---|
| Mon | `lowerA` | Lower A: squat focus |
| Tue | `upperA` | Upper A: horizontal push and pull |
| Wed | `walk` | Rest day: walk and mobility |
| Thu | `lowerB` | Lower B: hip and glute focus |
| Fri | `upperB` | Upper B: vertical push and pull |
| Sat | `cardio` | Zone 2 cardio, 30 to 40 min |
| Sun | `rest` | Full rest |

The user can switch the session for any day; the choice is saved in `workout.session`.

Exercises (id, name, base sets, reps, rest). Lifts are logged as weight in lb and reps unless noted.

| Session | Id | Exercise | Sets | Reps | Rest |
|---|---|---|---|---|---|
| lowerA | gsq | Goblet squat | 3 | 8-10 | 2 min |
| lowerA | drdl | Dumbbell Romanian deadlift | 3 | 10-12 | 90 sec |
| lowerA | rlunge | Reverse lunge | 2 | 8 each leg | 90 sec |
| lowerA | lcurl | Leg curl machine | 2 | 12-15 | 60 sec |
| lowerA | calf | Standing calf raise | 2 | 12-15 | 60 sec |
| lowerA | deadbug | Dead bug (reps only) | 3 | 8 each side | 45 sec |
| upperA | dbbench | Dumbbell bench press | 3 | 8-10 | 2 min |
| upperA | cablerow | Seated cable row | 3 | 10-12 | 90 sec |
| upperA | incdb | Incline dumbbell press | 2 | 10-12 | 90 sec |
| upperA | dbrow | One-arm dumbbell row | 2 | 10 each | 60 sec |
| upperA | facepull | Cable face pull | 2 | 15 | 60 sec |
| upperA | pushdown | Triceps pushdown | 2 | 12 | superset with the curl |
| upperA | dbcurl | Dumbbell curl | 2 | 12 | 60 sec after both |
| lowerB | legpress | Leg press | 3 | 10-12 | 2 min |
| lowerB | hipthrust | Hip thrust | 3 | 10-12 | 90 sec |
| lowerB | backext | 45° back extension | 3 | 12 | 90 sec |
| lowerB | stepup | Dumbbell step-up | 2 | 10 each leg | 90 sec |
| lowerB | legext | Leg extension | 2 | 12-15 | 60 sec |
| lowerB | sideplank | Side plank (seconds, no weight) | 3 | 20-30 sec each side | 45 sec |
| upperB | pulldown | Lat pulldown | 3 | 8-10 | 2 min |
| upperB | dbohp | Seated dumbbell shoulder press | 3 | 8-10 | 2 min |
| upperB | chestpress | Machine chest press | 2 | 10-12 | 90 sec |
| upperB | csrow | Chest-supported row | 2 | 10-12 | 90 sec |
| upperB | latraise | Dumbbell lateral raise | 2 | 12-15 | 60 sec |
| upperB | hammer | Hammer curl | 2 | 12 | superset with the extension |
| upperB | ohext | Overhead dumbbell triceps extension | 2 | 12 | 60 sec after both |

Phases and set counts (`DayKit.phaseText`, `DayKit.setCount`):

| Plan weeks | Phase | Sets shown |
|---|---|---|
| 1-2 | Learn | 2 sets of every exercise; light weights, 3 to 4 reps in reserve |
| 3-12 | Build | Base sets; 2 to 3 reps in reserve |
| 13 | Deload | Half the base sets, rounded up, same weights (also the diet-break week) |
| 14+ | Push | First exercise of each session gets one extra set; 1 to 2 reps in reserve on main lifts |

Progression (double progression): the user picks a weight that allows the bottom of the rep range, adds reps each session, and moves up a weight once every set reaches the top of the range. The app shows "last time" for each exercise and, when the most recent session hit the top of the range on at least as many sets as planned today, says to try the next weight up. Timed exercises never get this hint.

Cardio:

- Lifting days: 10 min zone 2 finisher. From week 14, Tuesday and Friday (upperA and upperB) default to bike intervals: 30 sec hard, 90 sec easy, 5 rounds. Types: Zone 2, Intervals.
- Wednesday walk: minutes plus a "Mobility done" toggle (hip flexor and hamstring stretches, thoracic rotations, child’s pose).
- Saturday: 30 to 40 min zone 2. Types: Brisk walk, Incline walk, Bike, Elliptical.
- Daily steps goal: 8,000 to 10,000.

Body tracking: morning weight (kg, daily), waist (cm, weekly at the belly button), steps, sleep (hours, aim 7 to 8), water glasses, notes.

## 3. Features by screen

Every tab opens with a gradient header in its own colour (Food amber, Training cyan, Body lime, Progress violet) holding a big headline, one or two pills and an optional progress bar. Content sits below in rounded cards. Each tab shows only its own numbers.

### Food, Training and Body tabs

All three share one selected day, held by `RootView`. Each is wrapped in `DayScreen`, which gives it:

- Day bar: previous and next day buttons around the long date, in a navigation bar coloured like the top of the header. It stays pinned while the header and content scroll. Navigation is limited to plan start through today. If the app opens on a new calendar day, every tab jumps to today. A "Jump to today" link shows when viewing another day.
- Notices: a start-date notice before Day 1, and any load or save error from the store, as cards with the tab’s colour stripe.

**Food tab**

- Header: "Day N. Fuel up!" with pills for days logged (days with at least one meal that isn’t skipped) and "Week N · Phase" (Learn, Build, Deload, Push).
- Summary card: a calorie ring (red when over) with kcal left or over in the centre, a protein callout, and carbs and fat bars showing "x of y g". A note appears when the calorie target differs from the daily target.
- One card per meal: status (kcal when logged, Skipped, or a prompt), three tiles with short meal names, and "Something else" and "Skipped" options. Presets show a portion picker; "Something else" shows custom fields. Short names are display only; the full names stay in accessibility labels and backups.
- Add meal: under the four "Something else" boxes, an "Add meal" button (disabled until there is a name or calories) closes them into a summary line (check, name, kcal and protein, Edit). Values still save as you type; a day whose meal has a name or calories opens on the summary. Saved data is unchanged.
- Extras: a horizontal row of quick adds, then a card with the logged list and an "Add your own extra" disclosure.
- AI estimate: beside "What you ate" (Something else) and "What you had" (Add your own extra), an "Estimate" button asks Apple’s on-device model to split the text into foods with assumed amounts. The app adds up their protein, carbs and fat, works out calories as 4 × protein + 4 × carbs + 9 × fat (rounded to 5), fills the four boxes, and shows the item list with the note “AI estimate. Check it and change anything that looks off.” Something else saves straight away, as typing does; an extra still needs "Add extra". On failure it shows “Couldn’t estimate this one. Try rewording it, or type the numbers in.” and leaves the numbers alone. The item list is never saved. The button needs iOS 26 or later with Apple Intelligence on and ready (iPhone 15 Pro or newer); otherwise it is hidden. At accessibility text sizes it shows only its sparkles icon.

**Training tab**

- Header: "<session>. <tagline>" (for example "Lower A. Squat day!"), pills "X of Y done" (lift days only; an exercise is done when every planned set has reps) and steps, with a progress bar on lift days.
- Week line: "Week N." plus the phase description, then the steps card (goal 8,000 to 10,000).
- Workout: session picker card and a planned-session note, then per session type:
  - Lift: a card per exercise with target sets × reps, rest, the last-time hint, and one row per set (weight in lb and reps, or seconds for the side plank) with a check when the set is filled. The first unfinished exercise has a coloured stripe. Then the cardio finisher.
  - Walk: the four mobility stretches, a "Mobility done" toggle and walk minutes. Cardio and rest show their own cards.
  - A full-width "Mark session done" button that turns into the gradient when done (hidden on rest days).
- How-to guides: an ⓘ button beside every exercise and stretch opens a sheet (medium and large detents) with 3 to 5 numbered steps, the muscles worked, an optional common mistake, and a "Watch a demo" button that opens a YouTube search for "<name> proper form". Guides live in `ExerciseGuides.swift`, keyed by exercise id; stretch ids (`hipflexor`, `hamstring`, `tspine`, `childpose`) exist only for guides and are never saved.
- Guide illustration: under the name, a RepDB picture of the movement with the credit “Illustration: RepDB (repdb.co)”. Exercises with a start and a peak frame switch between them every 1.2 s with a short crossfade; with Reduce Motion on, the start frame stays and a tap switches. If the pictures can’t load (offline, site down), the picture area disappears and the guide is text only.

**Body tab**

- Header: the day’s weight and the 7-day average change this week, or "Morning weigh-in". Pills "X of Y kg lost" and "Z kg to go" (or "+x kg since start", or "Goal reached 🎉"), with a bar for X of Y. X uses the 7-day average, the same as Progress.
- Weight and waist card with hints and a 7-day weight line once there are two weigh-ins.
- Water card: ten glasses to tap (tapping the last filled glass empties it), plus and minus buttons, and "N of 10". Above 10 the minus button shows and the count reads, for example, "12 of 10".
- Sleep card with a "✓ on target" mark for 7 to 8 hours.
- Notes card.

### Progress tab

- Header (no day buttons): "Week N of 26" in the pinned bar, a progress bar for N of 26, a headline from the on-track rule (see Calculations), and pills for days logged and workouts done.
- Stat tiles: start (first weigh-in), 7-day average today, lost (or gained) and to go, in kg. After a week without weighing in they keep the average from the last weigh-in. "·" where there’s no data yet. A gain shows only once it reaches 0.1 kg.
- Weight trend card: a Swift Charts chart of daily weigh-ins (grey points), the 7-day average (violet line) and the goal weight (dashed green rule). The x-axis spans at least the first 4 weeks.
- Week by week card: a horizontally scrollable table: average weight, change from the previous week (green when down), average kcal and protein (only days with food logged), lifting sessions marked done out of 4, average steps, and the last waist reading that week.
- Backup card: export (share sheet with a JSON file) and restore (file picker), with a note that the log is saved on this iPhone first. A person button opens the Account screen: Google name and email, the sync status line, Your plan, Sign out and Delete account.

## 4. Data model

Defined in `Models.swift`. JSON field names match the web tracker on purpose.

```json
{
  "date": "2026-12-28",
  "weight": 90.0,
  "waist": 100.0,
  "steps": 8200,
  "water": 7,
  "sleep": 7.5,
  "meals": {
    "breakfast": { "opt": "A", "portion": 1 },
    "lunch": { "opt": "other", "portion": 1, "custom": { "name": "Dosa and sambar", "kcal": 520, "p": 14, "c": 80, "f": 15 } },
    "dinner": { "opt": "skip", "portion": 1 }
  },
  "extras": [
    { "id": "3F2504E0-4F89-11D3-9A0C-0305E82C3301", "name": "Chai, no sugar", "kcal": 50, "p": 3, "c": 5, "f": 2 }
  ],
  "workout": {
    "session": "lowerA",
    "sets": { "gsq": [ { "w": 25, "r": 10 }, { "w": 25, "r": 9 } ] },
    "cardioMin": 10,
    "cardioType": "Zone 2",
    "mobility": false,
    "done": true
  },
  "notes": "Felt strong today."
}
```

Field rules:

- `date` is required. Every other field is optional when decoding and falls back to a default, so web tracker JSON (which has no extra `id` and adds an `updatedAt` field) decodes cleanly.
- `meals` keys are `breakfast`, `lunch`, `dinner`. A missing meal means not logged. `opt` is `A`, `B`, `C`, `other` or `skip`; `portion` applies only to presets.
- `workout.session` is null when the planned session was used. `sets` maps exercise id to an array indexed by set number; entries may have only `w` or only `r`.
- `steps` is stored as a number (Double). `water` is an integer.

## 5. Storage, sync, backups and import

### On the phone

- Each account has a folder, `Application Support/Accounts/<uid>/`, holding `daily-log.json` (written atomically), the sync state (which days are pending and when each was edited, and when the last download ran), `profile.json` (the cached plan numbers) and `account.json` (who the folder belongs to). `account.json` is written only when sign-in finishes, so a launch that finds a stored session without it (a sign-in killed part-way) shows sign-in again and keeps the folder for the same account.
- The log before sign-in lived at `Documents/daily-log.json`. On the first sign-in it is renamed to `daily-log-before-sign-in.json` (a timestamped name if that one exists) and is never deleted by the app, not even by Delete account.
- The refresh token is in the Keychain (this device only). The Firebase ID token stays in memory.
- Log format: `{ "version": 1, "exportedAt": "<ISO 8601>", "days": [DayLog, ...] }`, pretty-printed with sorted keys, days sorted by date.
- Saving: every `update` schedules a save 600 ms later (debounced). The app also saves immediately when it leaves the foreground and before an export.
- Load failure: an unreadable account log is renamed to `daily-log-unreadable-<unix time>.json`, a fresh log starts, and a notice explains it.
- Export: writes `daily-log-backup-YYYY-MM-DD.json` to the temp folder and opens the share sheet.
- Import: accepts the backup format or a bare array of days (`Backup.days(from:)`). Days in the file replace the same dates; other days stay. The store's `revision` increments so on-screen fields reload.
- Import checks: the whole file is rejected, and the log left unchanged, if any day’s key isn’t a real `yyyy-MM-dd` date in the fixed window from 2025-12-28 to 2036-12-31 (`DayKit.isValidKey`, `DayKit.earliestKey` and `DayKit.latestKey`). The window doesn’t move with the plan’s start date. Loading the saved file skips such days too.
- Number checks: every decoder keeps a number only if it’s finite and inside a generous range, otherwise it decodes as empty (or the field’s default). Ranges: weight 20 to 400 kg, waist 30 to 300 cm, steps up to 200,000, water up to 50 glasses, sleep up to 24 hours, portion up to 10, kcal up to 20,000, protein, carbs and fat up to 2,000 g, set weight up to 2,000 lb, reps up to 1,000, cardio up to 1,440 minutes. This keeps a damaged or hand-edited file from crashing the app or freezing the Progress table.

### In the account (Cloud Firestore)

- `users/{uid}`: the profile. `plan` is a map with `startKey` and the eight numbers (`kcal`, `protein`, `carbs`, `fat`, `goalWeight`, `dietBreakKcal`, `reducedKcal`, `reducedKcalWeight`), plus `schema` and `updatedAt`.
- `users/{uid}/days/{yyyy-MM-dd}`: one document per day with `log` (the day JSON from section 4, as one string), `editedAt` (when the day last changed on a phone), `savedAt` (set by the server) and `schema`.
- Rules (`firebase/firestore.rules`): only the signed-in owner of `users/{uid}` can read or write it and everything below. A day’s ID must look like `yyyy-MM-dd` and `log` must be a string under 100 KB. Everything else is denied.
- Setup: `docs/FIREBASE-SETUP.md`.

### Sync rules

- Local first. Every edit saves to the file as before and marks the day pending through the store’s edit hook. Uploads are debounced 3 s, and also run at launch, when the app leaves the foreground, and when the connection returns. A day stays pending until the server confirms it. A pending day with no stored day is never uploaded as blank.
- Downloads run at launch, on return to the app and right after sign-in. They ask for days whose `savedAt` is later than the server’s `readTime` from the last download minus 300 s, so a phone with a wrong clock doesn’t miss changes. A new phone downloads everything.
- Conflicts: the later `editedAt` wins. A day with unsent local edits newer than the downloaded one stays local and uploads. So a sync (at launch, on return to the app, when the connection returns, at sign out) downloads first and then uploads, one sync at a time: a newer remote day replaces an older unsent edit, which then never goes up. The debounced upload right after an edit doesn’t download first, because that edit is the newest.
- Restoring a backup counts as editing those days now.
- Days are never deleted one at a time; sync only adds and replaces. Deletion happens only with Delete account.
- Sync pauses during Delete account. If Firebase rejects the session, sync stops and the sign-in screen shows.

### First sign-in and migration

- A phone with the pre-sign-in log asks "Add the N days on this phone to <email>?" (Add or Don’t add), once per phone. If the account already holds some of the same days with different content, a second question asks which version to keep: this phone’s (the default) or the account’s. Added days are marked edited now so they upload and win on other phones.
- A new account goes to the Your plan screen, prefilled from the build values (owner builds) or the placeholders, with start 2026-12-28 when a log was adopted, otherwise the most recent Monday. The start date is picked once and can’t be changed afterwards.

### Account actions

- Sign out: syncs first (download, then upload); if changes are still unsent, it asks before discarding them. Then it removes this account’s folder and Keychain entry.
- Delete account: download (if that fails, nothing is deleted), upload pending, stop sync, delete the Firestore data, delete the Firebase account (signing in with Google once more if Google says the sign-in is too old), then local cleanup, including leftover `daily-log-backup-*.json` exports in the temp folder. If anything fails after the Firestore delete started, every local day and the plan are queued to upload again. The alert says a copy stays on this iPhone when `daily-log-before-sign-in.json` exists.

### Backups and moving from the web tracker

Moving data from the web tracker: the web tracker keeps one database document per day in the user's private claude.ai artifact storage (path `data/users/<id>/<yyyy-MM-dd>`). Claude Code can't reach it. To migrate, ask Claude in claude.ai to read those documents and produce a backup file in the format above, then restore it in the app. Web tracker: https://claude.ai/artifact/UgJ6uCqixwQoYbsi7ar8sY

## 6. Calculations

- Day keys: local `yyyy-MM-dd` via a Gregorian calendar in the current time zone. Dates are built at noon so day differences ignore DST.
- Day number: days since the plan’s start date (Day 1, always a Monday), plus 1. The start date comes from the account’s plan, picked once and then locked; it is 2026-12-28 for the log adopted from before sign-in.
- Plan week: floor(days since start / 7) + 1. Week 1 runs from the start Monday to the next Sunday (for the adopted log, Monday, December 28 to Sunday, January 3).
- Planned session: from the weekday of the date.
- 7-day average weight for a date: the mean of logged weights from 6 days before through that date.
- Weight progress (Body and Progress): first weigh-in minus the 7-day average, or minus the average at the last weigh-in when there is none in the past 7 days.
- Last time for an exercise: the most recent earlier date with at least one set that has a weight or reps.
- Top of rep range (`DayKit.topOf`): the second number in a range like "8-10", otherwise the first number ("10 each" gives 10).
- Weekly rows: weeks run from the plan start in 7-day blocks; weeks with no logged days are skipped.
- Days logged: days from the plan start with at least one meal that isn’t skipped. The Food pill counts through the day being viewed; Progress counts through today.
- Workouts done: days marked done whose session is a lift session.
- On track: "early" until 14 days separate the first weigh-in from today (or with no recent weigh-in). After that, with weeks = days since the first weigh-in / 7 and lost = first weigh-in − 7-day average: behind below 0.35 kg a week, ahead above 0.5 kg a week, otherwise on track.

## 7. Code architecture

- `FitLogApp` creates the `Session` (the app-level phase: signed out, signing in, adopting a log, needs plan, or ready), and `ScreenForPhase` shows the screen for that phase. Once signed in, the session opens that account’s `Store` and `SyncEngine`, and `ScreenForPhase` injects both into `RootView` with `environmentObject`. (Before accounts, `FitLogApp` held a single `Store` as a `@StateObject`.) `RootView` holds the four tabs and the selected day key, saves on any scene phase other than active, and jumps to today when the app becomes active on a new calendar day.
- `Store` is `@MainActor final class ... ObservableObject` with `@Published days: [String: DayLog]`, `revision` and `notice`. Views read `store.day(key)` and write through `store.update(key) { ... }`.
- Network layer: `Net/HTTP.swift` is the one `URLSession` wrapper. `Account/` holds the Google sign-in request (PKCE) and the Firebase auth client (REST); `Sync/Firestore.swift` is the Firestore REST client. They sit behind protocols so the session and sync logic are unit tested against fakes. This layer is `nonisolated` and `Sendable` and never touches `DayLog`, `Plan` or `Store`.
- `SyncEngine` watches the store’s edit hook, keeps the pending days, uploads and downloads, and applies remote days through `Store.applyRemote`. `SyncRules` holds the pure parts. `Session` owns sign-in, the adopt question, plan creation, sign out and Delete account.
- Plan numbers: `PlanNumbers` holds the start date and the eight numbers; `PlanBox` holds the current ones behind a lock so `Plan`, `Stats` and `DayKit` can read them from any thread. They come from the signed-in account’s profile. `Plan.kcal` and the other call sites are unchanged. The Your plan screen clamps each number to its range and shows "Saving…" while it saves.
- Views read and write by day key; they hold no copies of day data except text being typed.
- `DayScreen` takes the day key as a binding and gives each tab's content an `.id` of the key plus that day’s revision, `store.revision(for: key)`: the store-wide `revision` (bumped by a restore, an adopt or a plan change) plus the day’s own count (bumped by `applyRemote` when a download changes that day). Fields reload on day change, restore, plan change or a remote change to the day shown; a download that changes another day leaves them alone.
- Derived numbers live in `Stats` (pure functions over the days dictionary) and `Store` forwards them.
- Unit tests (Swift Testing) live in `FitLogTests/`: guide coverage, guide text style and the demo URL; the illustration table and image URLs; the food reference table; the AI estimate rules, retry and deadline; backup import safety; the derived numbers in `Stats`; colour contrast for every text colour in `Theme`; and that the built app has its icon. `FoodAccuracyCheck` is an opt-in report that runs 15 foods (7 of them not in the table) through the real model: `TEST_RUNNER_FITLOG_ACCURACY=1 xcodebuild test ... -only-testing:FitLogTests/FoodAccuracyCheck`. On December 27, 2026 it gave 11 of 15 within 25%, with chole bhature and paneer butter masala with 2 naan about half the reference.
- Plan data is plain global constants and an enum of static helpers, so editing the plan means editing `Plan.swift`.
- Exercise illustrations: `exerciseVisuals` in `ExerciseVisuals.swift` maps each exercise and stretch id to a RepDB id and whether it has two frames. Images load at run time from `RepDB.baseURL` (`https://exercise-dataset.com/`): `images/flat/<id>-start.webp` and `<id>-peak.webp` for two frames, `<id>-main.webp` for one. RepDB’s free licence allows showing them in the app with a visible credit; it forbids redistributing them as a dataset and using them for generative AI, so the repo commits only the id table, never images or the catalogue. Any exercise in RepDB’s catalogue can be added the same way.
- AI food estimate: `FoodReference.swift` holds about 60 common foods with per-serving macros (approximate, from IFCT 2017, USDA and chain nutrition pages); `renderFoodReference()` turns them into instruction text. `FoodEstimate.swift` holds the pure rules (`FoodEstimateRules`: text trimmed to 200 characters, at most 8 items, items without a name or with values below 0, above 300 g or not finite dropped, a total outside 1 to 6,000 kcal is a failure), `EstimateRunner` (one retry after a safety block, a 20 s deadline, `CancellationError` when the caller left), the instructions, and `OnDeviceFoodEstimator` behind `#if canImport(FoundationModels)` and iOS 26 checks. `availableFoodEstimator()` returns nil when the model can’t be used. `EstimateControl` in `FoodEstimateView.swift` wraps the text field and puts the button on its row: under the field it ended up behind the keyboard toolbar’s see-through band, which swallows taps. `EstimateRun` holds its state: one estimate at a time; clearing the text (as "Add extra" does) or leaving the screen stops it and forgets the item list. `EstimateFlow` drops a result that arrives after the user left and refuses totals outside the limits.

Visual design:

- Follows the iPhone light or dark setting. All colours are adaptive and defined in `Theme.swift`. Views use no literal colours, except translucent white or black washes on the gradient headers (pills) and `Color.clear`.
- Surfaces: dark background `#0F1117`, cards `#191C25`, inset fields `#222632`; light background `#F4F5F9`, white cards with a soft shadow, inset fields `#F1F2F6`.
- Tab colours (header gradient, top to bottom): Food `#FF8A00` to `#FFB020`, Training `#0891B2` to `#22D3EE`, Body `#65A30D` to `#A3E635`, Progress `#6D28D9` to `#7C3AED`. Header text is a near-black of each hue, white on Progress. The navigation bar takes the header’s top colour, and its colour scheme sets the status bar text to match the header text (dark on amber, cyan and lime, white on violet) in both modes. The tab bar and keyboard Done button use the tab’s small-text shade.
- Small coloured text uses a deeper shade in light mode so it reaches 4.5:1 contrast (Food `#B45309`, Training `#0E7490`); `ThemeTests` checks every pair.
- Status colours: success lime (`#A3E635` dark, `#4D7C0F` light), over target red (`#FF3D71` dark, `#E11D48` light), carbs `#FBBF24`, fat orange.
- Cards have an 18 pt corner radius; headers use a 24 pt heavy headline.

## 8. Known limitations and risks

- Compiles cleanly in Swift 5 and Swift 6 modes.
- Sign-in and sync need a Firebase project set up by the owner (`docs/FIREBASE-SETUP.md`) and are checked by hand against it. The Google sign-in project stays in Testing, so only listed test users can sign in. The owner can read testers’ data in the Firebase console, and the sign-in screen says so.
- "Later edit wins" depends on phone clocks for edit times. Downloads use server time, so nothing is missed, but a wrong clock can pick the wrong winner for the same day edited on two phones.
- Changes from another phone arrive on launch or return to the app, not live.
- Deleting the app, or signing out with unsent changes, can lose changes that never reached the account. Keep a backup before big moves.
- Free provisioning expires every 7 days; the app won't open until it's rebuilt.
- Exercise how-to is text, a RepDB illustration and a YouTube search. The illustration and demo need a connection, and the app depends on RepDB keeping its image URLs.
- The plan numbers come from the account, edited on the Your plan screen. The start date can’t be changed after it is picked. The `FITLOG_*` plan keys in the build are only a prefill for a new account. Meals and the weekday schedule are still in `Plan.swift`.
- No HealthKit: steps and weight are typed in.
- Views have no unit tests; they are checked by hand.
- AI estimates are approximate. Foods in the reference table come out close; others can be far off, most often too low for fried and restaurant dishes. The model sometimes ignores a count it wrote down ("naan, 2 pieces" with one naan’s numbers). It also answers for nonsense text instead of failing.
- The AI estimate needs Apple Intelligence (iPhone 15 Pro or newer, iOS 26+). Apple’s larger Private Cloud Compute model is in the iOS 27 SDK but needs a managed entitlement a free Personal Team can’t get; it could replace the on-device model later through the `FoodEstimator` protocol.

## 9. Ideas for next steps

Roughly in order of value:

1. Get it building and installed; fix anything found in the manual test checklist in `CLAUDE.md`.
2. Unit tests for `DayKit` (weeks, set counts, top of range), `Store` derived numbers, and decoding web tracker JSON.
3. Exercise demos: done as written steps, a YouTube search and RepDB illustrations (December 2026).
4. A rest timer between sets, possibly with a Live Activity.
5. Monthly milestones on the Progress tab, with the targets from section 2.
6. A settings screen for targets, meals and the weekday schedule. Partly done: the Your plan screen edits the eight numbers (December 2026). Meals, the schedule, the setup questions and removing the build prefill remain.
7. HealthKit for steps and body weight, if the free Personal Team allows it.
8. An automatic weekly backup reminder.
9. An app icon: done as the day ring in default, dark and tinted looks (December 2026).
