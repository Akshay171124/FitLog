# Setup questions and plan builder: design

Date: December 28, 2026. Part 2 of 2 of "accounts and a personal plan". Part 1 is `2026-12-28-sign-in-and-sync-design.md` (sign-in, accounts, sync), merged to main.

## Intent

Today every account gets the owner's hand-made plan: the same calorie targets entered by hand, the same nine meal presets and the same four gym sessions. The owner built that plan by answering three sets of questions in an AI chat (about you, training, food) and copying the answers into the app.

Part 2 makes the app do that for anyone. After signing in, a new person answers setup questions and gets their own plan: calorie and macro targets, a goal and timeline, a weekly training split with exercises, and three meal options per meal with recipes. The owner's words: the app has to be generic, so that tomorrow anyone could use it, and "tell me what to eat" matters because the owner didn't know what to eat.

It stays private for now (the owner plus 2 or 3 testers), but it is built like a production app, and it stays free.

## Goals

- A setup flow after sign-in that asks about the person, their training and their food, then shows the plan for review before it starts.
- Targets from established formulas, computed on the phone.
- A training plan built by rules from the person's days, minutes, equipment, experience and sore spots, using only exercises that have a guide and a picture.
- Meal options written by Google's Gemini (free tier) from the person's food answers and targets, checked by the app before they're shown, with recipes.
- Each logged meal keeps its own name and numbers, so changing the plan never changes past days.
- "Not for me" on any meal option and "Swap" on any exercise.
- The owner's current plan carries over unchanged.
- The build stops carrying the owner's plan numbers (`PlanSetting` and the eight `FITLOG_*` plan keys go away).

## Non-goals

- Muscle gain, maintenance or any goal other than fat loss. The app's deficit, diet break and weight trend are built around losing fat.
- Choosing units. Body weight stays kg, height cm, lifts lb.
- A grocery list, budget swaps and weekly prep notes (from the owner's coach chat). Later.
- Gemini for training. Rules only.
- Replacing the REST sign-in, auth or sync with Firebase SDKs.
- Distributing to testers any other way than the owner's Mac (free Personal Team).

## Anti-goals

- A plan that silently breaks a person's diet or allergy. A meal that fails the checks is never shown.
- Setup that can't finish because Gemini is slow or down. Targets and training never wait on Gemini.
- Past days whose totals change because the plan changed.
- An exercise in a plan that has no guide or picture.
- The owner's numbers, profile or diet details in the repo, the docs or a tester's build.

## Constraints

- Free: Firebase Spark plan, no billing account linked, Gemini Developer API free tier through Firebase AI Logic. No card on any service.
- Firebase and Google SDKs are now allowed (the owner removed the no-SDK rule on December 28, 2026). This design adds only Firebase AI Logic and what it needs. Other third-party packages still need a stated reason.
- iOS 17.0+, SwiftUI, Swift Charts. Must build without warnings in Swift 5, `SWIFT_VERSION=6`, and `SWIFT_VERSION=6` with default MainActor isolation.
- Free Personal Team: no paid capabilities. Free provisioning lasts 7 days.
- Persisted identifiers are a public contract: meal options `A`, `B`, `C`, `other`, `skip`; slots `breakfast`, `lunch`, `dinner`; exercise ids; session keys. Add new ones, never rename.
- The day JSON stays compatible with the web tracker. New fields decode with `decodeIfPresent` and a default, and numbers go through `sane(_:_:)` with a range.
- The repo is public. No real weights, targets, profile details or Firebase values in code, tests, docs or examples. Tests use made-up people.

## Approaches

### Meals

1. **A meal library written once by AI at build time, picked by rules.** Free forever, private, offline, testable. Covers only the cuisines written; every new cuisine means writing more meals.
2. **Gemini at setup, free tier (picked).** Any cuisine and diet, very personal, the way the owner's coach chat worked. Costs: free-tier speed and availability vary, Google may use what's sent to improve its products (people may read it), and it needs Firebase's SDK.
3. **Apple's on-device model.** Free and private, but only on iPhones with Apple Intelligence, and too small to write a week of meals reliably. Rejected.

Also rejected: an AI key inside the app (anyone can extract it), and asking people to paste a prompt into their own AI chat (clunky).

The owner picked Gemini after a test (below), on the condition that it's free.

### Training

1. **Rules (picked).** Exercises tagged by movement, equipment and joints; splits by days per week; slots filled by the person's equipment and sore spots. Instant, offline, consistent, testable.
2. **Gemini picks from the exercise list.** Better at unusual cases, but slow, uneven and hard to test, and beginners get standard splits anyway. Rejected.
3. **Gemini writes freely.** Could name exercises with no guide or picture. Rejected.

## Evidence: the Gemini test

Six made-up people (vegetarian without eggs, vegan with a peanut allergy, meat eater with lactose intolerance, pescatarian with celiac disease, vegetarian with eggs on a 15-minute limit, halal with two dislikes), each with targets from the formulas below. Each model wrote 3 options per meal. Every ingredient's numbers were checked against USDA FoodData Central (SR Legacy, matched by hand where needed); foods USDA lacks (paneer, seitan, gochujang) were taken as claimed, about 7% of calories.

| | 3.6 Flash | 3 Flash Preview | 3.5 Flash-Lite |
|---|---|---|---|
| Meals within 15% of USDA calories | 57/57 | 57/57 | 56/57 |
| Median calorie error | 1.4% | 1.4% | 2.2% |
| Meals within 10% of the meal's calorie target | 57/57 | 55/57 | 31/57 |
| Protein target met | 57/57 | 55/57 | 46/57 |
| Diet or allergy slips | 1 | 0 | 0 |
| Seconds per full plan | 28 to 425 | 36 to 59 | 8 to 13 |

What went wrong, and what this design does about each:

- Kimchi for the vegan (usually contains fish sauce): the blocked-ingredient check.
- Paneer swapped for American cottage cheese with cottage cheese numbers (paneer has about three times the calories): a prompt rule to name ingredients as the person would buy them where they live.
- "15-minute" meals with dry beans that need soaking overnight: a plan-ahead field and a prompt rule.
- Flash-Lite ignoring targets: not used; the target check catches it anyway.
- Free-tier availability: during the test two models answered "high demand", one never answered, and full Flash models took about 50 seconds to answer a one-word question. Hence background writing, per-slot requests, retries and a model chain.

## Design

### Flow

```
Sign in → (adopt old log, part 1) → About you → Your goal → Training → Food → Your plan → tabs
```

- A new account (no plan in the account) goes through setup. Answers are saved locally after each screen, so a kill resumes where it stopped.
- **Your plan** (the review screen) shows the goal and timeline, the daily targets, the training week, and the meals' status. It has **Adjust numbers** (today's `PlanNumbersView`, renamed "Adjust your plan"), the start-date picker (part 1's rules), and **Start**. Start saves the plan to the account and opens the tabs.
- Targets and training are built on the phone immediately. Meal writing starts when the Food screen is finished and runs in the background; the review screen and the Food tab show its progress. Start never waits for meals.
- An existing account with a plan but no setup answers (the owner's) is a **legacy plan**: it skips setup and keeps today's numbers, today's four sessions on today's weekdays, and today's nine meal presets.
- **Changing the plan later** (Account → Your plan) has four actions. *(Designer's call: part 1 left restarting open. Splitting the actions keeps the timeline intact for everyday changes, and lets someone who stopped for months start fresh.)*
  - **Adjust numbers:** today's screen. The timeline is unchanged.
  - **Change training:** the training questions again, prefilled. Rebuilds the training only. The timeline, numbers and meals are unchanged.
  - **Change food:** the food questions again, prefilled. Rewrites the meals. Saved "Not for me" reasons are kept; a toggle clears them.
  - **Start a new plan:** all the questions again, prefilled. The start date is a Monday from this week to 4 weeks ahead. A new timeline begins from the weight entered, and the numbers, training and meals are all rebuilt. Progress and Body count from the new start, so the first weigh-in is the first on or after the new start. Earlier days stay in the log and in backups.
- Before Change training or Start a new plan replaces anything, every past day is frozen as it was logged (see "Each logged day keeps its workout").

### Setup questions

**About you**
- Sex (male or female), labelled as what the calorie formula uses.
- Age (18 to 80), height (130 to 220 cm), weight (35 to 250 kg).
- Daily life: mostly sitting; on your feet some of the day; on your feet most of the day; physical work.
- Pregnant or breastfeeding (asked only if female). Not stored or sent.

Not eligible, with a plain message and no plan *(designer's call)*:
- under 18;
- pregnant or breastfeeding;
- BMI under 20: "FitLog makes fat-loss plans, and losing more at your weight isn’t advised.";
- maintenance less than 250 kcal above the calorie floor, so there's room for almost no deficit: "At your numbers, eating less isn’t advised. A doctor or dietitian can help you plan."

**Your goal:** the suggested goal weight, weekly pace and end date (rules below). The goal can be changed: at least 1 kg below today's weight and not below a BMI of 18.5.

**Training**
- Days per week: 2 to 5.
- Which weekdays: chips, prefilled (2: Mon Thu; 3: Mon Wed Fri; 4: Mon Tue Thu Fri; 5: Mon Tue Wed Fri Sat). Exactly that many must be picked.
- Minutes per workout: 45, 60 or 75.
- Equipment: full gym; basic gym (dumbbells, cables, common machines); home with dumbbells (and a bench or sturdy chair); bodyweight only.
- Experience: new to lifting; lifted regularly for 6 months or more.
- Sore spots, any of: knees, lower back, shoulders, wrists.

**Food**
- Diet: vegetarian (no eggs), vegetarian (eggs are fine), vegan, pescatarian, eats meat.
- Other food rules, free text (for example halal, kosher, Jain, no beef).
- Allergies and intolerances, any of: peanuts, tree nuts, milk or lactose, eggs, gluten (celiac), soy, fish, shellfish, sesame; plus free text.
- Dislikes, free text.
- Cuisines they like: chips for common cuisines plus free text.
- Where they live: country and city, free text. (It decides shops, brands and the names people buy things under.)
- Kitchen, any of: pressure cooker, oven, microwave, blender, air fryer.
- Cooking skill: beginner, comfortable, confident.
- Cooking time per meal: 15, 30, 45 minutes, or no limit.
- Budget: tight, moderate, no limit.
- Meals per day: 3, or 3 plus a snack.
- Foods or dishes they love, free text, optional.

Free text fields are trimmed and capped at 200 characters each.

One line on the Food screen: "Your food answers go to Google’s Gemini to write your meals. On its free tier, Google may use them to improve its products." *(Designer's call: the owner dropped privacy as a safeguard; telling testers is still right.)* Name and email are never sent; they don't help the meals.

### Numbers

All on the phone, pure functions in a new `PlanRules` (unit tested):

```
Resting burn (Mifflin-St Jeor) = 10 × kg + 6.25 × cm − 5 × age + 5 (male) or − 161 (female)
Activity factor  = daily-life level, moved up one level for 2 to 4 training days, two levels for 5
                   levels: 1.2, 1.375, 1.55, 1.725 (capped at 1.725)
Maintenance      = resting burn × activity factor
Target kcal      = maintenance − 500, but at least 75% of maintenance and at least 1,500 (male) or 1,200 (female); rounded to 10
Protein          = 1.8 g × goal weight, but at most 35% of target kcal ÷ 4; rounded
Fat              = 25% of target kcal ÷ 9; rounded
Carbs            = (target kcal − 4 × protein − 9 × fat) ÷ 4; rounded
```

- *Activity mapping (designer's call):* the standard multipliers tend to overestimate for people who sit most of the day, and the adjustment rule below corrects what's left.
- *Protein ceiling (designer's call):* the test showed small, low-calorie people otherwise get 36 to 39% of calories from protein.
- **Pace** = (maintenance − target) × 7 ÷ 7,700 kg a week.
- **Suggested goal** = the weight at BMI 23, rounded down to a whole kg, but no more than 15% below today's weight. If today's BMI is 23 or less, 5% below today's weight, not below BMI 20.
- **Plan length** = (weight − goal) ÷ pace, rounded up, clamped to 8 to 52 weeks. Past 52, the goal screen offers the weight reachable in 52 weeks as the goal. The plan length replaces today's fixed 26 weeks (Progress shows "Week X of N").
- **Diet-break kcal** = maintenance at the weight going into each deload week, rounded to 10, with the same activity factor. That weight is the 7-day average at the start of the week, or the expected weight if there are no weigh-ins. `PlanRules` computes it live for each deload. The synced `dietBreakKcal` holds the week-13 value for compatibility, and the label drops "(week 13)". A legacy plan uses its stored number.
- **Reduced kcal** = the target formula at the halfway weight; **reduced-kcal weight** = halfway between start weight and goal. These fill today's `dietBreakKcal`, `reducedKcal` and `reducedKcalWeight`, so the existing logic keeps working.
- **Milestones:** expected weight every 4 weeks, shown on Progress as "Next milestone: X kg by date".
- **On-track trend:** `Stats.trend` compares weight lost with the person's own pace. On track means between 80% and 120% of pace × weeks; below is behind, above is ahead. A legacy plan keeps today's 0.35 to 0.5 kg a week.
- **Adjustment suggestion** (in `Stats`, pure):
  - After week 4, if the weekly average dropped by less than half the pace in each of 3 weeks in a row, Progress suggests eating 100 kcal less.
  - If that would go below the calorie floor, it suggests adding 2,000 daily steps instead.
  - If the average dropped by more than 1 kg a week for 2 weeks in a row, it suggests 100 kcal more.
  - The notice opens Adjust your plan with the suggested target. Nothing changes without Save.
- **A legacy plan** is 26 weeks long. Its start weight is the first weigh-in on or after its start date, as today.

### Phases

Learn (weeks 1 and 2, beginners only; experienced people start at Build), Build, Deload in week 13 and every 13th week after, Push from week 14 (a 4th set on each session's first exercise). Every deload week is also a diet-break week. A deload that would fall in the plan's last week is skipped, so plans shorter than 14 weeks have none. A legacy plan keeps today's rule: one deload, in week 13. `DayKit.setCount`, `phaseText` and `Copy.phaseName` take the person's experience and plan length.

### Training

**Exercise library.** Each exercise gains tags:
- movement: squat, hinge, lunge, horizontal push, horizontal pull, vertical push, vertical pull, hamstring, quad, glute, calf, rear delt, lateral raise, biceps, triceps, core;
- equipment needed, as a set: barbell, machine, cable, dumbbell, bench, bodyweight;
- joints it loads: knees, lower back, shoulders, wrists (any);
- flags already present: weighted, timed, and a new one-sided flag (reps read "each leg" or "each side").

Equipment levels map to sets: bodyweight = {bodyweight}; home = {bodyweight, dumbbell, bench}; basic gym = home + {machine, cable}; full gym = basic gym + {barbell}. A bench at home can be a sturdy chair.

About 30 new exercises cover every slot below at the home and bodyweight levels, plus barbell main lifts for experienced full-gym users. Each needs an `exerciseGuides` entry and an `exerciseVisuals` RepDB id (the existing tests enforce both).

**Templates.** The number of days picks the split. A session is an ordered list of slots. Each slot has a movement (or a superset of two), a role, sets, a rep range, rest, and an ordered list of preferred exercises.

```
2 days   Full A · Full B
3 days   Full A · Full B · Full C
4 days   Lower A · Upper A · Lower B · Upper B
5 days   Lower A · Upper A · Lower B · Upper B · Full A
```

- Roles: main (first, heaviest), second, small, core. A superset slot holds two exercises.
- Minutes decide how many slots each session uses: 45 minutes drops the last slot, 60 uses the template as written, 75 adds the template's extra slot.
- The four existing sessions are the 60-minute Lower A, Upper A, Lower B and Upper B at the basic-gym level with no sore spots. The owner-like answers (4 days, 60 minutes, basic gym, new to lifting, no sore spots, Mon Tue Thu Fri) must produce exactly today's sessions, exercises, sets, reps and rest, and today's week. A test pins this.
- Filling a slot: the first preferred exercise whose equipment the person has and that loads none of their sore joints. If none fits, the first exercise of that movement that does. If still none, the slot is dropped.
- The slot carries the prescription, not the exercise, so a swapped exercise keeps the slot's sets, reps and rest. One-sided exercises add "each leg" or "each side".
- New session keys: `fullA`, `fullB`, `fullC`, with headlines in `Copy.trainingHeadline`.

**The week.** Training days come from the picked weekdays, in template order from Monday. Free days:
- the free day just before the week's first training day is full rest;
- the latest other free day is the longer cardio day (30 to 40 minutes easy);
- the rest are walk and 10 minutes of stretching.

This gives today's week for the owner-like answers. The week replaces the global `weekdayPlan`.

**Cardio.** Daily steps building to 8,000 to 10,000. A 10-minute easy finisher on 60- and 75-minute training days. From week 14, the finisher on the 2nd and 4th training day of the week (the 2nd only, on 2-day plans) becomes intervals (30 seconds hard, 90 easy, 5 times).

**Swap.** On each exercise: the other exercises with the same movement that fit the person's equipment and sore spots and aren't already in that session. The choice is saved per session slot, and "Use the suggested exercise" undoes it. Past days are frozen first (below).

**Each logged day keeps its workout.** Today a day usually has `workout.session` nil, and its session, exercises, set counts and the workout stats are all worked out from the current plan. Once the plan can change, that would rewrite history. So:
- `Workout` gains an optional `exercises` list: each entry is an exercise id plus the sets, reps text and rest text shown that day. It decodes with `decodeIfPresent`; sets go through `sane` (0 to 10), and the text fields are capped at 40 characters.
- When a day first gets any training data (a set, the done toggle, cardio minutes or mobility), the app writes the day's session key into `workout.session` and fills `workout.exercises` from what the day showed.
- Before a Swap, Change training or Start a new plan takes effect, the app stamps every past day that has training data but no `exercises` list, using what it showed under the old plan. The days are saved through `store.update`, so they sync.
- A day with an `exercises` list shows that list, and `Stats.workoutsDone`, `Stats.exercisesDone` and the weekly lifts column use it. A day without one (nothing logged) shows the current plan.

### Meals

**What Gemini gets.** One request per meal slot, the slots in parallel:
- the food answers;
- that slot's calorie and protein target (the daily target split 30/35/35 for breakfast, lunch, dinner, or 25/30/15/30 with a snack);
- the other slots' option names, so meals don't repeat;
- every saved "Not for me" reason.

Rules in the prompt:
- 3 options, each within 5% of the calories and at least the protein minus 5 g;
- ingredients in grams as bought (raw or dry weight), with oil, ghee and butter measured;
- ingredient names as the person would buy them where they live;
- 3 to 6 steps;
- `prepMinutes` is active time; soaking or marinating goes in `planAhead` and the first step;
- follow the diet, food rules, allergies and dislikes strictly.

Structured output with a response schema. The test's prompt and schema in `scripts/meal-check/scripts/gen.py` are the starting point.

**What comes back**, per option: name, prepMinutes, planAhead (optional), ingredients (name, grams, kcal, protein, carbs, fat), steps.

**Checks**, in a pure `MealCheck` (unit tested). The app computes each option's totals from its ingredient lines and ignores any totals Gemini states. An option passes only if all of these hold:
- calories within 10% of the slot target;
- protein at least the slot target minus 5 g;
- 4 × protein + 4 × carbs + 9 × fat within 15% of the calories;
- 2 to 15 ingredients, grams between 1 and 1,000 each, every number finite and in range;
- prepMinutes within the person's cooking-time limit;
- a name different from the slot's other options;
- no blocked ingredient. Word lists per diet and per allergy are checked against ingredient names. For example: meat and fish words for vegetarians; also eggs, dairy, honey, ghee, fish sauce, and kimchi unless it says vegan, for vegans; wheat, barley, rye, couscous, bulgur, semolina, seitan, soy sauce unless tamari or gluten-free, and oats unless gluten-free, for celiac. The lists must not flag eggplant as egg, halal turkey bacon as pork, peanut-free products, or rice crackers as gluten. The test's checker (`scripts/meal-check/scripts/check.py`) has the first lists and their false positives.

Free-text food rules (halal, Jain) have no word list. They rely on the prompt.

**Retries and the model chain.**
- A slot with fewer than 3 passing options is asked again, naming the failures, up to 2 more times per model.
- Then the next model in the chain: `gemini-3.6-flash`, then `gemini-3-flash-preview`. The list lives in one place; the builder confirms both names work through Firebase AI Logic.
- Each request times out at 120 seconds. "High demand" errors back off and retry once before moving on.
- If a slot still has 1 or 2 passing options, they're kept and the slot offers "Write more". If it has none, the Food tab shows "Something else" for that slot with "Try again".
- Meal writing is a persisted job. If the app is closed, it resumes on the next launch.

**Not for me.** A sheet with reasons (takes too long, don't like an ingredient, too expensive, too hard to make, other text). It asks for one new option for that slot, with the other two options' names and all saved reasons. The reason is saved (newest 20 kept) and sent with every later request. The old option is replaced; past days are unaffected.

**New meal ideas** (Your plan screen): rewrites every slot.

**When the targets change.** `MealPlan` records the daily target and slot split it was written for. Not for me and Write more check against those recorded slot targets, so a slot's options stay at one calorie level. When the daily target changes:
- before Start (Adjust numbers on the review screen), the meals are rewritten automatically, because they aren't in use yet;
- after Start, if the new target is within 10% of the recorded one, the meals stay and portions cover the difference. This is the usual case for diet-break weeks, the reduced-calorie switch and the 100 kcal suggestion;
- if it's more than 10% away, the Food tab and Your plan show "Your target changed. Rewrite your meals for the new target?" with Rewrite and Keep. Never automatic.

*(Designer's call: people get attached to meals they like, and portions already absorb small changes.)*

**The Food tab.** Each slot shows its 3 options as today's A/B/C rows, with kcal and protein at the chosen portion. The portion choices (¾ to 1½), "Something else", skip and extras stay. A chevron opens the recipe sheet: ingredients with grams × portion, the plan-ahead note, steps, macros. A legacy plan shows today's presets, with no recipe sheet.

**Each logged meal keeps its numbers.** `MealEntry` gains an optional `meal` snapshot: option id, name, and kcal, protein, carbs, fat at portion 1. It decodes with `decodeIfPresent`, and each number goes through `sane` (kcal 0 to 5,000; macros 0 to 500 g). Choosing an option writes the snapshot. `DayLog.macros(for:)` uses snapshot × portion when present; otherwise it uses today's built-in presets for `A`/`B`/`C`, which stay in the code as the legacy table forever. So old days, adopted days and the owner's days keep their totals whatever the plan becomes.
- `opt` keeps its saved values: `A`, `B` and `C` are positions in the slot's current list. The snapshot is the record of what was eaten. Every option gets a unique id when it's written.
- A past day shows the snapshot's name and numbers as the chosen row. That holds even when the option at that position has been replaced, or the slot no longer exists (a snack after the snack was dropped).
- Editing a past day shows the current options, and picking one replaces the snapshot.
- The recipe sheet opens for a past day only if the snapshot's option id is still in the plan.
- The web tracker and older builds read `A`/`B`/`C` as today's preset numbers. Accepted: the owner logs in one tracker only, and older builds are replaced at each install.
- The snack slot is a new persisted slot id, `snack`.

### The personal plan value

`PersonalPlan` (Codable, Sendable, versioned) replaces `PlanNumbers` as what `ActivePlan.shared` holds:
- `numbers`: today's `PlanNumbers` (start date and the eight numbers), kept so `Plan.kcal` and the rest keep working;
- `answers`: `SetupAnswers?`, nil for a legacy plan;
- `timeline`: start weight, pace and plan length in weeks;
- `training`: the week (7 session keys), the filled slots per session, the swaps, experience and minutes;
- `meals`: `MealPlan?`, nil for a legacy plan. It holds the options per slot (each with a unique id), the daily target and split they were written for, the saved reasons and the writing job's state.

`Plan`'s static accessors read from it, as they read `PlanNumbers` today. `sessionFor`, `plannedSession` and the meal slot list come from the plan instead of global constants. The legacy plan is built from today's constants, so nothing changes for the owner until they change their training or food, or start a new plan.

### Storage and sync

- Locally: the account folder gets `plan.json` (the whole `PersonalPlan`) next to the existing profile files.
- In Firestore: the `users/{uid}` profile document keeps today's `plan` map (start date and numbers) and gains three string fields, `setupJson`, `trainingJson` and `mealsJson`, holding JSON in the same way the day's `log` string does. The rules already cover the document. Delete account deletes it, as today.
- Upload: the existing plan upload, extended to the three fields, on every plan change.
- Download: at sign-in, as today, and also whenever the app returns to the foreground. This fixes part 1's known issue that a second device never sees plan changes.
- Conflict rule: the newer `updatedAt` wins for the whole plan. Plan edits are rare and come from one person.

### Firebase AI Logic

- Swift Package Manager: `firebase-ios-sdk`, the AI Logic product (`FirebaseAILogic` in current releases; the builder confirms the name and the minimum version). Declared in `project.yml`.
- No `GoogleService-Info.plist`. `FirebaseApp.configure(options:)` with `FirebaseOptions` built from Info.plist values:
  - the API key and project ID part 1 already has;
  - two new values, `FITLOG_FIREBASE_APP_ID` (the iOS app's Google app ID) and `FITLOG_FIREBASE_SENDER_ID` (the project number).
  
  Both live only in `Config/Personal.xcconfig`, flow through `Config/Info.plist` like the other three, and get lines in `Personal.example.xcconfig`. Without them, meal writing reports "Meal writing isn’t set up in this build." and the rest of the app works.
- Console steps (added to `docs/FIREBASE-SETUP.md`):
  - AI Logic → Get started → Gemini Developer API, with no billing;
  - add "Firebase AI Logic API" to the iOS key's allowed APIs;
  - App Check with App Attest, if a free Personal Team can get the entitlement. If it can't, App Check stays off. The risk: someone who extracts the API key could use up the project's free Gemini allowance. No money is at risk, because no billing account exists.
- The Gemini key AI Logic creates stays in the Firebase project. Nothing AI-keyed ships in the app.
- All AI Logic calls sit behind a `MealWriter` protocol (nonisolated, Sendable) in one file. Tests use a fake. The rest of the network-layer rule holds: it returns plain values and never touches `DayLog`, `Plan` or `Store`.

### States and errors

- Offline during setup: targets and training are built. Meals wait with "Your meals will be written when you’re online." The Food tab works with "Something else" meanwhile.
- Writing: "Writing your meals… This can take a minute or two." on the review screen and the Food tab.
- All models failed: "Couldn’t write your meals right now." with "Try again".
- A slot with 1 or 2 options: "Write more" under them.

### Removing the build prefill

Delete `PlanSetting`, the eight `FITLOG_*` plan keys from `Config/Info.plist` and `Config/FitLog.xcconfig`, and their lines in `Personal.example.xcconfig`. `PlanNumbers`' neutral placeholders stay as the fallback. The owner's numbers already live in the owner's account. Tell the owner to delete the eight lines from their own `Personal.xcconfig`. Rewrite "Adding a tester" in `docs/FIREBASE-SETUP.md`: blanking plan keys is no longer needed.

### Tests (Swift Testing, made-up people only)

- `PlanRules`:
  - the formulas on made-up people;
  - floors, the 25% cap and the protein ceiling;
  - activity mapping;
  - goal suggestion at BMI above and below 23;
  - plan length clamping;
  - diet-break and reduced numbers;
  - the eligibility cases, including too little room above the floor;
  - the diet-break number from the weight going into each deload;
  - the on-track band from the person's pace, and the adjustment suggestion stopping at the floor.
- Phases: experienced skips Learn, deloads every 13th week, no deload in the plan's last week, a legacy plan keeps one deload in week 13.
- Each logged day keeps its workout:
  - the first set stamps the session and the exercise list;
  - a swap, Change training or Start a new plan freezes past days first;
  - a frozen day keeps its exercises and counts after the plan changes;
  - damaged `exercises` entries decode safely.
- `TrainingBuilder`:
  - the owner-like answers reproduce today's sessions and week exactly;
  - every equipment level fills every slot of every template;
  - sore spots never yield an exercise loading that joint;
  - 45 and 75 minutes change the slot count;
  - weekday mapping and free-day rules;
  - swap options;
  - every library exercise has a guide and a RepDB id.
- `MealCheck`:
  - each rule, using fixtures from the test's real outputs in `scripts/meal-check/results/`;
  - the kimchi and cottage-cheese cases;
  - the false-positive cases (eggplant, halal turkey bacon, rice crackers, peanut-free).
- Prompt building: includes every answer and reason, never a name or email.
- Response decoding: tolerant of missing or extra fields.
- `MealEntry` snapshot: macros from the snapshot; legacy fallback for old days; decoding of damaged numbers; a past day shows its snapshot after its option is replaced or its slot is gone.
- Target changes: the rewrite happens before Start, meals stay within 10%, the prompt appears beyond 10%, and Not for me checks against the recorded targets.
- `PersonalPlan` encode and decode round trip; a legacy plan from part 1's profile.
- The meal-writing job with a fake `MealWriter`: retries, the model chain, partial slots, resume after relaunch.

### The Gemini test files

`scripts/meal-check/` holds the test's scripts (`scripts/`) and its 18 plans (`results/`).
- They're the starting point for the prompt, the schema, the word lists and the `MealCheck` fixtures.
- Re-run them when Gemini models change: build the USDA table, generate, match, check.
- The key comes from `GEMINI_API_KEY`, or from a git-ignored `gemini.key` file. The USDA data downloads into the git-ignored `usda/` and `out/` folders. Never commit the key or the data.
- Plan 3 adds a short README with the run order.

### Docs to update

- `CLAUDE.md`: status, constraints (the AI Logic SDK), the files table, the rules (plan values, the meal snapshot, the exercise tags, new tests), and the manual checklist.
- `docs/PROJECT.md`: plan logic now comes from formulas and rules; the data format (meal snapshot, `snack`, new session keys).
- `docs/FIREBASE-SETUP.md`: the AI Logic steps, the two new values, the key restriction, "Adding a tester".

## Build order

Three plans, each merged on its own. Testers wait for the third.

1. **Plan foundation:**
   - `PersonalPlan` and `PlanRules`;
   - the setup screens and the review screen (the meals section shows "Coming soon");
   - storage and sync;
   - the legacy plan;
   - variable plan length and phases;
   - Adjust numbers and Start a new plan;
   - removing the prefill.
   
   Training stays the legacy four sessions for everyone. Start a new plan in this plan rebuilds the numbers and timeline only.
2. **Training builder:**
   - each logged day keeps its workout, and the freeze before plan changes;
   - the tags, about 30 new exercises with guides and pictures;
   - the templates, the week and cardio;
   - Swap and Change training.
3. **Meals:**
   - Firebase AI Logic, `MealWriter`, `MealCheck` and the writing job;
   - the Food tab and recipe sheet, and the snapshot;
   - Not for me, Write more, New meal ideas and Change food;
   - the target-change rules.

## Decided by the owner

- Setup questions decide the plan; the app must be generic.
- "Tell me what to eat" is required.
- Gemini for meals, free tier, after the test.
- The no-SDK rule is removed.
- Privacy is not a safeguard by itself: send whatever improves the meals.
- Rules for training.
- Four extra food questions (where they live, kitchen, skill, favourite foods).
- Not for me with saved reasons.
- Snapshot in logged meals.
- The owner's plan carries over.
- Four equipment levels, four sore spots.
- Swap on exercises.
- The formulas as listed (confirmed against the owner's coach chat).

## Designer's calls

- The eligibility rules (under 18, pregnancy, BMI under 20).
- The activity mapping.
- The protein ceiling.
- The goal suggestion.
- The 8 to 52 week clamp.
- Deloads every 13th week.
- The free-day rules.
- The meal split percentages.
- The check thresholds.
- The model chain and timeouts.
- Per-slot requests.
- The Gemini notice line.
- Four ways to change the plan (Adjust numbers, Change training, Change food, Start a new plan) instead of one redo.
- Freezing past training days before any plan change, and the new `workout.exercises` field.
- Meals stay within 10% of a target change; beyond that the app asks before rewriting.
- `A`/`B`/`C` stay positions; past days show their snapshot.
- Each deload's diet-break number from the weight going into it.
- The on-track band at 80% to 120% of the person's own pace; the floor-aware adjustment suggestion.
- The fourth eligibility rule (less than 250 kcal of room above the floor).
- A legacy plan is 26 weeks with today's single deload.
- The storage layout.
- Foreground plan download.

## Left to the builder

- Exact template slots and preferred-exercise orders beyond the owner reproduction.
- Which 30 exercises, and their guides and RepDB ids.
- The blocked-word lists.
- Screen layouts in the existing visual style.
- The prompt wording.
- Firebase AI Logic product names and versions.
- Whether App Attest works on a free team.

## Risks

- **Free-tier changes:** models retire (2.5 Flash closed to new users during the test), and limits change. The model list is one constant; `scripts/meal-check/` re-tests a new model.
- **Speed:** a slow model can take minutes. Per-slot parallel requests, background writing and resume keep setup moving.
- **Without App Check,** the free allowance can be drained by someone who extracts the key. Inconvenient, not costly.
- **Word lists miss things:** free-text rules aren't checked at all. The prompt is strict and every recipe is editable by logging "Something else".
- **Firebase SDK build time** and its Swift 6 behaviour in all three build modes.
