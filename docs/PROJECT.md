# FitLog: project documentation

This is the complete reference for FitLog: who it's for, the fitness and nutrition plan it encodes, every feature, the data format, how the code is organized, and what's left to do. Short working rules for Claude Code are in `CLAUDE.md` at the repo root.

The formulas in section 2 are standard estimates, and the owner’s own plan came from a planning conversation with Claude in December 2026. They’re not medical advice.

## 1. Purpose

FitLog is a private, single-user iPhone app for logging food and training every day against a personal plan of 8 to 52 weeks. Each person who signs in gets their own log and plan numbers (the owner plus a few testers). It replaces a web tracker built earlier (a claude.ai artifact) and keeps the same data format so logs can move between them.

Design goals, in order:

1. Fast daily logging with the plan built in: meals are picked from presets, workouts load by weekday, set counts follow the training phase.
2. Coaching nudges, not just storage: calories left, protein progress, what you lifted last time, and when to add weight.
3. Works offline, saved to your account. The phone keeps a full copy and every edit saves locally first; a Google sign-in and a Firebase account hold a copy that other phones can download. Manual JSON backups still work.

## 2. The user and the plan

A person’s plan is a `PersonalPlan`: the eight plan numbers plus, for a personal plan, the setup answers and the timeline (`PlanSetup`). An account with no setup answers has a legacy plan (the owner’s, described under "The legacy plan"). Training is built for each person from their answers (see "Training plan"); meals are written for each person by Gemini (see "Meals"); the meal presets below are the legacy plan’s, built into `Plan.swift`, and stay for old days.

### Who it’s for

- An adult (18 to 80) who wants to lose fat over 8 to 52 weeks. The setup questions are about the person (sex, age, height, weight, daily life), a goal weight, training (days, which weekdays, minutes, equipment, experience, sore spots) and food (diet, allergies, dislikes, cuisines, kitchen, cooking skill, time, budget).
- Not offered a plan: under 18, pregnant or breastfeeding, a BMI under 20, or a person with less than 250 kcal between maintenance and the calorie floor. Each gets a plain message instead.

### Setup

After sign-in, an account with no plan goes through: About you, Your goal, Training, Food, then the review screen, "Your plan", which shows the goal and timeline, the targets, the training week (each session with its exercises) and a Meals card. The meals start being written as soon as the review screen shows, and Start doesn’t wait for them. The start date is picked there from the Mondays within 4 weeks either side of today (this week’s Monday is the default; a phone that adopted an old log can also pick 2026-12-28, which is then the default). Start saves the plan to the account and opens the tabs. Answers are kept locally in `setup-draft.json` after each screen, so a kill resumes on the same screen, with the answers as typed; the draft is removed when the plan starts. Until a weight is typed, About you prefills it from the log’s 7-day average, rounded to 0.1 kg.

Account, Your plan (`PlanSheet`) shows the same summary cards and the actions: Adjust numbers, Change training, Change food, New meal ideas (when the plan has meals) and Start a new plan, plus a target card when the calorie target has moved (see "Meals"). Adjust numbers edits the plan numbers and leaves the timeline alone: all eight for a legacy plan, seven for a personal plan (its diet-break target is computed for each deload week, so it isn’t typed in). Start a new plan runs the questions again, prefilled (About you with the log’s latest 7-day average as the weight), with a new start Monday; earlier days stay in the log and stay reachable with Previous day. Change training asks setup’s training questions again, prefilled with the plan’s answers, and Save training builds the week again from them: swaps don’t carry over, and the numbers and timeline stay. Days before today keep their workouts (see "Frozen days"). All three can be cancelled without writing anything.

### Targets (`PlanRules`)

All of these run on the phone, as pure functions. Rounding is to the nearest whole number or 10 as noted.

- Resting burn (Mifflin-St Jeor) = 10 × kg + 6.25 × cm − 5 × age, then + 5 (male) or − 161 (female).
- Activity factor: daily life gives a level (sitting 1.2, some time on feet 1.375, mostly on feet 1.55, physical work 1.725); 2 to 4 training days move it up one level and 5 days two levels, capped at 1.725.
- Maintenance = resting burn × activity factor.
- Target kcal = maintenance − 500, but at least 75% of maintenance and at least 1,500 (male) or 1,200 (female), rounded to 10.
- Protein = 1.8 g × goal weight, but at most 35% of target kcal ÷ 4. Fat = 25% of target kcal ÷ 9. Carbs = the rest of the calories ÷ 4. All rounded, and every number is clamped to its range.
- Pace = (maintenance − target) × 7 ÷ 7,700 kg a week.
- Suggested goal: above BMI 23, the weight at BMI 23 rounded down, but no more than 15% below today’s weight; at BMI 23 or below, 5% below today’s weight and not below BMI 20. The goal can be set from BMI 18.5 up to 1 kg below today’s weight.
- Plan length = (weight − goal) ÷ pace, rounded up and clamped to 8 to 52 weeks. If the goal needs more than 52 weeks, the goal screen offers the weight reachable in 52 weeks.
- Diet-break kcal = maintenance at the weight going into the deload week, rounded to 10. Reduced kcal = the target formula at the halfway weight, and the reduced-kcal weight is halfway between start weight and goal. Together with the target and macros these are the eight plan numbers.
- Milestones: the expected weight every 4 weeks and at the end, shown on Progress as "Next milestone: X kg by date".

### Phases

Learn (weeks 1 and 2, beginners only; experienced people start at Build), Build, Deload in week 13 and every 13th week after, and Push from week 14 (a 4th set on each session’s first exercise). Every deload week is also a diet-break week. A deload that would fall in the plan’s last week is skipped, so plans shorter than 14 weeks have none. `PhaseRules` holds this, reached through `Plan.phases`.

### The legacy plan

An account with a plan but no setup answers (the owner’s, from before setup existed) skips setup and keeps what it has: its stored numbers, 26 weeks, one deload in week 13 (also its diet-break week, at the stored diet-break kcal), the 0.35 to 0.5 kg a week trend band, the four sessions on their weekdays (the training builder’s `TrainingAnswers.legacy` reproduces them exactly, so the plan holds no stored training until the owner swaps an exercise, changes training or starts a new plan) and the nine meal presets. Learn is weeks 1 and 2. It has no timeline, so Progress shows no milestone line and no adjustment card.

### Daily nutrition targets

Calories, protein, carbs, fat and the goal weight come from the account’s plan. The placeholders below are only what a signed-out build shows.

| Nutrient | Placeholder | Notes |
|---|---|---|
| Calories | 2,000 kcal | About a 500 kcal deficit |
| Protein | 120 g | |
| Carbs | 250 g | |
| Fat | 65 g | The bar turns red above 115% |
| Water | 10 glasses of 250 ml | About 2.5 L |

Calorie target rules, implemented in `Stats.kcalTarget(_:_:plan:)`:

1. A deload week (13 and every 13th after, but 13 only for a legacy plan) is the diet-break week. A personal plan computes the target from the 7-day average at the start of that week (or the expected weight if there are no weigh-ins). A legacy plan uses its stored diet-break kcal.
2. Otherwise, if the 7-day average weight up to that day is at or below the reduced-kcal weight, the target is the reduced kcal.
3. Otherwise the plan’s calories.

Protein, carbs and fat targets do not change.

### Trend and adjustment

- On track compares weight lost with the person’s own pace: between 80% and 120% of pace × weeks. Below is behind, above is ahead. A legacy plan keeps 0.35 to 0.5 kg a week.
- From week 5, if the weekly averages dropped by less than half the pace in each of the last 3 weeks (and none was a deload week), Progress suggests eating 100 kcal less, or adding 2,000 daily steps when that would go below the calorie floor. Neither is suggested once the latest 7-day average is at or below the goal weight, or after the plan’s last week. If they dropped by more than 1 kg a week for 2 weeks in a row, it suggests 100 kcal more.
- A suggestion starts from the target in use that day, leaving diet-break weeks aside: the reduced target once the 7-day average is at or below its weight, else the daily target. The floor is checked against that target, and the card shows the new one. "Adjust your plan" opens with the daily target (macros worked out again) and the reduced target both moved by 100 kcal, each kept in its range and never cut below the calorie floor; nothing changes without Save.
- After a Save from the card, this phone makes no new suggestion until the 4 weeks it averages all come after the week of the Save (so a Save in week 6 means nothing before week 11). A new plan start clears this. "Not now" hides the card for that week. Legacy plans get no suggestion.

### What is built

Plan 1 of part 2 (the plan foundation) is built: the setup questions, the targets, timeline, phases, the legacy plan, `setupJson` and the foreground plan download. Plan 2 (the training builder) is built: the exercise library, the templates and the rules, frozen days, Swap, Change training and `trainingJson`. Plan 3 (the meals) is built: options written by Gemini through Firebase AI Logic and checked by the app, Not for me, Write more, New meal ideas, Change food, the target card, and `mealsJson` (see "Meals"). The legacy plan keeps its presets.

Monthly focus of the legacy plan (not shown in the app):

| Month | Focus | Milestones |
|---|---|---|
| 1 | Foundation | 12 workouts done, food logged 5+ days a week, 7,000 average steps |
| 2 | Consistency | Every lift heavier than week 1, protein target hit 5 of 7 days |
| 3 | Build | 10,000 average steps; diet break at maintenance in the last week |
| 4 | Push | One interval session a week |
| 5 | Refine | Walk/jog 5 km without stopping |
| 6 | Arrive | Waist down 8-10 cm, then reassess |

### Meals

A personal plan’s meals are written by Google’s Gemini models through Firebase AI Logic (the Gemini Developer API on the free tier, with no billing account). The app asks for one slot at a time, checks every answer itself, and keeps only what passes. Setup for the console and the two build values: `docs/FIREBASE-SETUP.md`, section 8.

**Slots.** `breakfast`, `lunch` and `dinner`, plus `snack` when the food answers ask for "3 meals and a snack". Each slot gets a share of the day’s calories and protein: 30%, 35% and 35% for three meals; 25%, 30%, 15% (the snack) and 30% with a snack. Each slot holds up to three options, shown as A, B and C.

**Writing.** `MealWriting` runs one job (`MealJob`) for each slot that still wants options, in the background, so the person can keep using the app. A job asks for the missing options, runs `MealCheck` on each, asks again (up to 3 answers a model) for the ones that failed, telling the model what was wrong, and moves down the model chain when a model keeps failing (`MealModels.chain`: `gemini-3.6-flash`, then `gemini-3-flash-preview`). A call times out after 120 seconds. A busy answer (429 or 503) waits 10 seconds and tries once more. The chain comes from the `scripts/meal-check/` results. A request cut off because the app left the screen counts as cancelled, never failed, so its slot is written again when the app is back; a flaky link (no connection, mobile data or roaming off, a host that can’t be reached, a failed secure connection) counts as offline. When the meals get a new generation (Change food, New meal ideas, a rewrite or a plan downloaded from the other phone), the old generation’s jobs are cancelled, so they don’t spend the free tier’s requests.

**Checks** (`MealCheck.problems`). Calories within 10% of the slot’s target; protein at least 5 g under its target at the lowest; the macros (4 × protein + 4 × carbs + 9 × fat) within 15% of the calories; 2 to 15 ingredients, each with grams from 1 to 1000 and sane numbers; a prep time, within the person’s cooking time limit; a name no other meal has; at least one step; and none of the foods their diet, allergies, rules or dislikes block (`BlockedWords`: word lists with safe phrases, so "Eggplant" and "Coconut milk" pass for a vegan). A word typed under "Anything else" that names a listed allergen ("nuts", "dairy", "lactose", "seafood", "celiac" and the like) also applies that allergen’s whole list and safe phrases, so "nuts" blocks almonds and "lactose" blocks paneer while almond milk passes; natural phrasings count too ("nut allergies", "lactose intolerance", "celiac disease", "dairy products", "sea food"). A safe phrase that is a food name ("peanut butter", "salmon steak") covers only its own words, so "Peanut butter milk smoothie" still has milk for someone who can’t have milk; a qualifier ("vegan", "gluten free") covers its whole part of the text. The meal’s name, steps and plan-ahead note are checked too, for a blocked food no ingredient line names, except the words that are also cooking verbs or kitchen nouns ("mince", "wrap"), which count only in the name and the ingredient lines, so "Mince the garlic" in a step blocks nothing. The prompt asks Gemini for a tighter 5% on calories than the check enforces.

**Meal numbers.** A meal’s calories and macros are the sum of its ingredient lines, so the numbers always match what the recipe shows. The recipe sheet scales the grams to the day’s portion. The sheet warns that a person with a food allergy must check every ingredient.

**What the person sees.** The Food tab shows each slot’s options with their calories and protein, and a line under them: "Writing…" (or "Writing new ideas…" while old options are still shown), "Your meals will be written when you’re online.", "Meal writing isn’t set up in this build.", "Couldn’t write your meals right now." with Try again whenever the slot failed, even with options (for example after a failed rewrite), or Write more when a slot has one or two options. The setup review screen and Your plan show each slot’s option names in their Meals card, "Writing…" while a slot is written, or the failed line with Try again; offline or not set up, the card’s caption says so.

**Actions.**

- Not for me (on the recipe sheet): asks why (takes too long, I don’t like an ingredient, too expensive, too hard to make, other), then Replace this meal removes the option and writes one more. The reason is kept (the last 20) and goes into the prompt for later meals.
- Write more or Try again: asks for the missing options of one slot. After a failed New meal ideas or Rewrite, Try again asks for three new options again, the old ones shown until they arrive.
- New meal ideas (Your plan): writes all slots again; the old options stay on screen until the new ones arrive.
- Change food (Your plan): setup’s food questions, prefilled; Save food writes new meals for the answers. "Forget the meals I turned down" clears the reasons. The numbers stay.
- Target card: when the calorie target has moved more than 10% from the one the meals were written for, Your plan and the Food tab offer Rewrite (new meals for the target, old ones shown until they arrive) or Keep (stop asking for this target).

**Setup.** The meals start being written when the review screen shows, and are kept in `setup-meals.json` in the account folder so a relaunch carries on. Start saves the plan and hands the meals to it; results that land after Start go into the plan’s meals. Cancelling Start a new plan drops them. Start a new plan keeps no draft, so if it was killed, its meals are dropped the next time the account opens on the tabs; meals Start already saved with the plan are handed over instead.

**Logging.** Choosing a written meal saves its name and numbers at portion 1 with the day (`MealEntry.meal`). The day’s totals use that snapshot, so changing or replacing the plan’s meals never changes a logged day. If the logged option is no longer offered, the slot shows it as a "Logged" row. A past day that logged a slot the plan no longer has (a snack after the snack was dropped) still shows that slot, with its row, Something else or Skipped. The legacy presets stay for old days and the legacy plan; picking one clears any written meal’s snapshot on the day.

**Background.** Writing pauses when the app leaves the screen and starts again when it comes back. Going online starts only what is waiting; a slot that fails offline waits for a reconnect, a return to the app, a meal action or another slot’s result, so a connection that looks up but fails (a captive portal) doesn’t loop.

**Privacy.** The food answers (diet, allergies, dislikes and the rest) go to Gemini in the prompt. On the free tier Google may use what is sent to improve its products, and the Food questions screen says so. Logs never hold prompts or answers. App Check is on, with its debug provider: each device makes its own token, which the owner adds in the Firebase console from the Account screen’s Meal writing card. Firebase’s log level is errors only, so the token never reaches the device log.

### Meal presets (the legacy plan)

Three meals a day. Each meal offers options A to C, plus "Something else" (custom entry) and "Skipped". Macros are approximate and scale with the portion (¾, 1, 1¼ or 1½). These presets (`legacyMealSlots` in `Plan.swift`) belong to the legacy plan and to old days, and stay for good.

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

Each personal plan holds its own training (`TrainingPlan`, built by `TrainingBuilder` from the training answers, stored in the profile as `trainingJson`). Everything is plan text: it is never saved in the log except as a day’s record (see "Frozen days").

**The library.** `ExerciseLibrary.all` holds 59 exercises. Each is tagged with a movement (squat, hinge, lunge, horizontal push, horizontal pull, vertical push, vertical pull, hamstring, quad, glute, calf, rear delt, lateral raise, biceps, triceps, core), the gear it needs (barbell, machine, cable, dumbbell, bench, bodyweight), the sore spots it loads (knees, lower back, shoulders, wrists) and a short noun used in the superset line ("Superset with the curl"). Timed exercises (side plank, wall sit, plank) show their own hold time instead of reps and have no weight. Some carry per-side text ("each leg", "each side", "each"). Every exercise needs a guide and a RepDB picture.

**Equipment levels.** Each level holds everything the one below it has: bodyweight (bodyweight only), home (adds dumbbells and a bench), basic gym (adds machines and cables), full gym (adds barbells). An exercise fits when all its gear is in the person’s level, none of its joints is a sore spot, and barbell exercises only for experienced people.

**Splits.** The days a week give the split: 1 or 2 days, Full body A and B (`fullA`, `fullB`); 3 days, Full body A, B and C (`fullC` added); 4 days, Lower A, Upper A, Lower B, Upper B; 5 days, those four plus Full body A. The training days take the sessions in order on the weekdays picked.

**Templates.** `TrainingTemplates` holds the seven session templates, one per session key (`lowerA`, `upperA`, `lowerB`, `upperB`, `fullA`, `fullB`, `fullC`). A template is a list of slots (a movement, preferred exercises in order, sets, reps, rest), with a main lift first, then second lifts, smaller lifts, a core slot last, and sometimes a superset slot (two exercises, the first one’s rest line says "Superset with the …", the second’s "… after both"). Each template also has one extra slot for 75-minute plans.

**Filling.** For each slot the builder takes the first preferred exercise that fits and isn’t already in the session; if none does, the first library exercise with the slot’s movement that fits and isn’t used, in library order. A superset with one half missing keeps the other as a plain slot. A slot nothing fits is dropped.

**Minutes.** 60 minutes is the template as written. 45 drops the last slot (the core slot) and has no cardio finisher. 75 adds the template’s extra slot just before the last slot. A lift day’s cardio finisher is 10 minutes of zone 2 on 60 and 75 minute plans; in the Push phase, the 2nd and 4th training days of the week default to bike intervals instead.

**The week and free days.** The week lists Monday to Sunday. Of the free days, the one nearest before the first training day (wrapping from Monday to Sunday) is a full rest day (`rest`), the latest of the others is zone 2 cardio (`cardio`) and the remaining ones are walk and mobility days (`walk`).

**Swap.** An exercise card on today or a later day has a Swap button when the plan’s session still has that exercise’s slot. The sheet lists the exercises with the slot’s movement that fit the person and aren’t already in the session, each with the reps the card would show and a how-to button, plus "Use the suggested exercise" when the slot has a swap. Swap shows only when the slot’s current exercise is the one on the card, so a pick always changes the card. A row saves the choice into the plan (`Session.swapExercise`), so it applies to every later week of that session. Swaps are cleared by Change training.

**Frozen days.** A day records what it showed (`workout.session` and `workout.exercises`) the first time it gets training data (a set, done, cardio minutes or mobility), only through `Store.update`; downloads, adopt and restore never stamp. A day with a record shows the record; a day without one shows the plan (`DayTraining.shown`). Before a plan change that changes what logged days show (the training, the start date or the phases), the days with training data and no record are recorded with the plan in use. That runs on a save (`Session.savePlan`, which syncs first so a stale copy can’t overwrite a newer edit) and when a plan downloaded from another device is applied. After the change, records are rewritten with the new plan’s exercises from today when the start date is unchanged (Swap, Change training), or from the later of today and the new start when it changes. Only days whose record still shows the plan in use before the change are rewritten, and logged sets stay: an old exercise that has logged sets but isn’t in the new session stays on the day’s list, without its slot, before the exercise that took its place (so Swap doesn’t show on it). Adjust numbers changes none of these, so it freezes and rewrites nothing; its numbers go onto the plan in use after the sync.

**The legacy plan’s sessions** (what `TrainingAnswers.legacy` builds: 4 days, Monday, Tuesday, Thursday and Friday, 60 minutes, basic gym, new to lifting). Plan weeks run Monday to Sunday:

| Day | Session key | Session |
|---|---|---|
| Mon | `lowerA` | Lower A: squat focus |
| Tue | `upperA` | Upper A: horizontal push and pull |
| Wed | `walk` | Rest day: walk and mobility |
| Thu | `lowerB` | Lower B: hip and glute focus |
| Fri | `upperB` | Upper B: vertical push and pull |
| Sat | `cardio` | Zone 2 cardio, 30 to 40 min |
| Sun | `rest` | Full rest |

The user can switch the session for any day; the choice is saved in `workout.session`. The picker offers the plan’s lift sessions, walk, cardio and rest.

The legacy sessions’ exercises (id, name, base sets, reps, rest). Lifts are logged as weight in lb and reps unless noted.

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

- Lifting days: 10 min zone 2 finisher (none on 45-minute plans). From week 14, the 2nd and 4th training days of the week default to bike intervals: 30 sec hard, 90 sec easy, 5 rounds (for the legacy plan, Tuesday and Friday). Types: Zone 2, Intervals.
- Walk day (Wednesday on the legacy plan): minutes plus a "Mobility done" toggle (hip flexor and hamstring stretches, thoracic rotations, child’s pose).
- Saturday: 30 to 40 min zone 2. Types: Brisk walk, Incline walk, Bike, Elliptical.
- Daily steps goal: 8,000 to 10,000.

Body tracking: morning weight (kg, daily), waist (cm, weekly at the belly button), steps, sleep (hours, aim 7 to 8), water glasses, notes.

## 3. Features by screen

Every tab opens with a gradient header in its own colour (Food amber, Training cyan, Body lime, Progress violet) holding a big headline, one or two pills and an optional progress bar. Content sits below in rounded cards. Each tab shows only its own numbers.

### Food, Training and Body tabs

All three share one selected day, held by `RootView`. Each is wrapped in `DayScreen`, which gives it:

- Day bar: previous and next day buttons around the long date, in a navigation bar coloured like the top of the header. It stays pinned while the header and content scroll. Previous day goes back to the plan start, or to the earliest logged day when that comes sooner, so days logged before a new plan’s start stay reachable. Next day goes up to today, or to the plan start when it’s later. The tabs open on today; only when the plan starts later and nothing is logged before the start do they open on Day 1 instead. If the app opens on a new calendar day, every tab jumps to that day by the same rule. A "Jump to today" link, which goes to that same day, shows when viewing another day.
- Notices: a start-date notice before Day 1, and any load or save error from the store, as cards with the tab’s colour stripe.

**Food tab**

- Header: "Day N. Fuel up!" with pills for days logged (days with at least one meal that isn’t skipped) and "Week N · Phase" (Learn, Build, Deload, Push). Before Day 1 the headline counts down from the day shown, today or later ("6 days to go. Fuel up!", "1 day to go" the day before) and the week pill is hidden; a day before Day 1 that is already past (an old plan’s day after Start a new plan) reads "Before Day 1. Fuel up!".
- Summary card: a calorie ring (red when over) with kcal left or over in the centre, a protein callout, and carbs and fat bars showing "x of y g". A note appears when the calorie target differs from the daily target.
- One card per meal: status (kcal when logged, Skipped, or a prompt), three tiles with short meal names, and "Something else" and "Skipped" options. A personal plan’s tiles are its written meals (name, kcal and protein, and a recipe button), then a line for writing, Write more or Try again. Presets and written meals show a portion picker once one is logged; "Something else" shows custom fields. Short names are display only; the full names stay in accessibility labels and backups.
- Add meal: under the four "Something else" boxes, an "Add meal" button (disabled until there is a name or calories) closes them into a summary line (check, name, kcal and protein, Edit). Values still save as you type; a day whose meal has a name or calories opens on the summary. Saved data is unchanged.
- Extras: a horizontal row of quick adds, then a card with the logged list and an "Add your own extra" disclosure.
- AI estimate: beside "What you ate" (Something else) and "What you had" (Add your own extra), an "Estimate" button asks Apple’s on-device model to split the text into foods with assumed amounts. The app adds up their protein, carbs and fat, works out calories as 4 × protein + 4 × carbs + 9 × fat (rounded to 5), fills the four boxes, and shows the item list with the note “AI estimate. Check it and change anything that looks off.” Something else saves straight away, as typing does; an extra still needs "Add extra". On failure it shows “Couldn’t estimate this one. Try rewording it, or type the numbers in.” and leaves the numbers alone. The item list is never saved. The button needs iOS 26 or later with Apple Intelligence on and ready (iPhone 15 Pro or newer); otherwise it is hidden. At accessibility text sizes it shows only its sparkles icon.

**Training tab**

- The tab shows `DayTraining.shown`: the day’s record on a recorded day, the plan’s session otherwise.
- Header: "<session>. <tagline>" (for example "Lower A. Squat day!"), pills "X of Y done" (lift days only; an exercise is done when every planned set has reps) and steps, with a progress bar on lift days.
- Week line: "Week N." plus the phase description ("6 days to go." or "Before Day 1." instead of the week before Day 1, as on Food), then the steps card (goal 8,000 to 10,000).
- Workout: session picker card and a planned-session note, then per session type:
  - Lift: a card per exercise with target sets × reps, rest, the last-time hint, and one row per set (weight in lb and reps, or seconds for a timed exercise) with a check when the set is filled, and a Swap button on the card for today and later days. The first unfinished exercise has a coloured stripe. Then the cardio finisher.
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

- Header (no day buttons): "Week N of M" in the pinned bar (M is the plan’s length; before Day 1, today’s countdown such as "6 days to go"), a progress bar for N of M (empty before Day 1), a "Next milestone" line (personal plans), the adjustment card (personal plans, see Trend and adjustment), a headline from the on-track rule (see Calculations), and pills for days logged and workouts done.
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
    "exercises": [ { "id": "gsq", "sets": 3, "reps": "8-10", "rest": "Rest 2 min", "slot": "lowerA-1" } ],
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
- `meals` keys are `breakfast`, `lunch`, `dinner` and `snack` (only a plan with a snack uses it). A missing meal means not logged. `opt` is `A`, `B`, `C`, `other` or `skip`; `portion` applies to presets and written meals.
- `meals.<slot>.meal` is an optional `MealSnapshot`: `{ id, name, kcal, p, c, f }`, the numbers of a written meal at portion 1, saved when it is logged. It is left out for presets, "other" and "skip", and the web tracker ignores it. The day’s totals use it. A day with `opt` A, B or C and no `meal` reads the legacy preset.
- `workout.session` is null until the day is recorded or a session is picked. Session keys: `lowerA`, `upperA`, `lowerB`, `upperB`, `fullA`, `fullB`, `fullC`, `walk`, `cardio`, `rest`.
- `workout.exercises` is a list of `LoggedExercise`: `id`, `sets` (0 to 10), `reps`, `rest` (text up to 40 characters) and an optional `slot` (the plan slot it came from, so Swap still finds it). It is the workout the day showed, recorded the first time the day got training data. It is not in the web tracker’s format, which ignores it; the field is absent on older days, and a damaged entry is dropped when a day is read.
- `sets` maps exercise id to an array indexed by set number; entries may have only `w` or only `r`.
- `steps` is stored as a number (Double). `water` is an integer.

## 5. Storage, sync, backups and import

### On the phone

- Each account has a folder, `Application Support/Accounts/<uid>/`, holding `daily-log.json` (written atomically), the sync state (which days are pending and when each was edited, and when the last download ran), `profile.json` (the cached plan, with its setup, training and meals), `setup-draft.json` and `setup-meals.json` while setup is open (the half-finished answers and the meals written so far) and `account.json` (who the folder belongs to). `account.json` is written only when sign-in finishes, so a launch that finds a stored session without it (a sign-in killed part-way) shows sign-in again and keeps the folder for the same account.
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

- `users/{uid}`: the profile. `plan` is a map with `startKey` and the eight numbers (`kcal`, `protein`, `carbs`, `fat`, `goalWeight`, `dietBreakKcal`, `reducedKcal`, `reducedKcalWeight`), plus `schema` and `updatedAt`. `setupJson` is a string holding a JSON `PlanSetup`: `{ version, answers: { about, goalWeight, training, food }, timeline: { startWeight, pace, weeks } }`. It is absent for a legacy plan. `trainingJson` is a string holding a JSON `TrainingPlan`: `{ version, answers, week, sessions: [{ key, slots: [{ id, movement, sets, reps, rest, suggested, swap, pairedWithNext }] }] }`. It is absent for a legacy plan that has not swapped or changed its training (it is then built from `TrainingAnswers.legacy`), and a stored copy that is unusable is replaced by training built from the answers. Both are written with the rest of the profile in one whole-document write, so a build without `trainingJson` that saves the profile drops it, and drops `workout.exercises` from the days it edits: both devices must run the same build. `mealsJson` is a string holding a JSON `MealPlan`: `{ version, generation, food, dailyKcal, dailyProtein, slots: [{ id, kcal, protein, options: [{ id, name, prepMinutes, planAhead, ingredients: [{ name, grams, kcal, protein, carbs, fat }], steps }], wanted, replacing, failed }], reasons, keptKcal }`. It is absent until the plan’s meals are first saved (a legacy plan gets meals through Change food), and it follows the same whole-document rule: an older build that saves the profile drops `mealsJson` too, so both devices must run the same build. Decoding is lenient: a missing or wrong-typed value takes its default. Meals with no usable slot read as no meals, and meals whose food lost its diet take the setup’s food (with no diet anywhere, nothing new is written for them). The day documents gain only `meals.<slot>.meal`.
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
- A new account (no plan in the account) goes through setup. The start choices are the Mondays within 4 weeks either side of today, and 2026-12-28 as well when a log was adopted. The default is this week’s Monday, or 2026-12-28 when a log was adopted. Start a new plan offers only this week’s Monday and the four Mondays after it. The start is picked on the review screen and can only change through Start a new plan.
- Plan changes sync like days, with one rule: a plan is never uploaded over a newer one in the account (`SyncRules.newerProfile`). On return to the app, `SyncEngine.refreshProfile` downloads the profile and a newer plan replaces the local one, so Adjust numbers on one phone reaches the other.

### Account actions

- Sign out: syncs first (download, then upload); if changes are still unsent, it asks before discarding them. Then it removes this account’s folder and Keychain entry.
- Delete account: download (if that fails, nothing is deleted), upload pending, stop sync, delete the Firestore data, delete the Firebase account (signing in with Google once more if Google says the sign-in is too old), then local cleanup, including leftover `daily-log-backup-*.json` exports in the temp folder. If anything fails after the Firestore delete started, every local day and the plan are queued to upload again. The alert says a copy stays on this iPhone when `daily-log-before-sign-in.json` exists.

### Backups and moving from the web tracker

Moving data from the web tracker: the web tracker keeps one database document per day in the user's private claude.ai artifact storage (path `data/users/<id>/<yyyy-MM-dd>`). Claude Code can't reach it. To migrate, ask Claude in claude.ai to read those documents and produce a backup file in the format above, then restore it in the app. Web tracker: https://claude.ai/artifact/UgJ6uCqixwQoYbsi7ar8sY

## 6. Calculations

- Day keys: local `yyyy-MM-dd` via a Gregorian calendar in the current time zone. Dates are built at noon so day differences ignore DST.
- Day number: days since the plan’s start date (Day 1, always a Monday), plus 1. The start date comes from the account’s plan (picked on the setup review screen, or by Start a new plan); it is 2026-12-28 for the log adopted from before sign-in.
- Plan week: floor(days since start / 7) + 1 (`plan.week(_:)`; code that takes a plan never uses `DayKit.week`). Week 1 runs from the start Monday to the next Sunday (for the adopted log, Monday, December 28 to Sunday, January 3).
- Planned session: the plan’s week entry for the weekday of the date (`plan.plannedSession`; `DayKit.plannedSession` forwards to it).
- 7-day average weight for a date: the mean of logged weights from 6 days before through that date.
- Weight progress (Body and Progress): first weigh-in minus the 7-day average, or minus the average at the last weigh-in when there is none in the past 7 days.
- Last time for an exercise: the most recent earlier date with at least one set that has a weight or reps.
- Top of rep range (`DayKit.topOf`): the second number in a range like "8-10", otherwise the first number ("10 each" gives 10).
- Weekly rows: weeks run from the plan start in 7-day blocks; weeks with no logged days are skipped.
- Days logged: days from the plan start with at least one meal that isn’t skipped. The Food pill counts through the day being viewed; Progress counts through today.
- Workouts done: days marked done whose session is a lift session.
- On track: "early" until 14 days separate the first weigh-in from today (or with no recent weigh-in). After that, with weeks = days since the first weigh-in / 7 and lost = first weigh-in − 7-day average: behind below the plan’s trend band, ahead above it, otherwise on track. The band is 80% to 120% of the plan’s pace for a personal plan and 0.35 to 0.5 kg a week for a legacy plan.

## 7. Code architecture

- `FitLogApp` creates the `Session` (the app-level phase: signed out, signing in, adopting a log, setup, or ready), and `ScreenForPhase` shows the screen for that phase. Once signed in, the session opens that account’s `Store` and `SyncEngine`, and `ScreenForPhase` injects both into `RootView` with `environmentObject`. (Before accounts, `FitLogApp` held a single `Store` as a `@StateObject`.) `RootView` holds the four tabs and the selected day key, saves on any scene phase other than active, and jumps to the opening day when the app becomes active on a new calendar day. The opening day and the reach of Previous and Next day are pure `DayKit` rules (`openingDay`, `firstDay`, `lastDay`), fed by the store’s earliest logged day.
- `Store` is `@MainActor final class ... ObservableObject` with `@Published days: [String: DayLog]`, `revision` and `notice`. Views read `store.day(key)` and write through `store.update(key) { ... }`.
- Network layer: `Net/HTTP.swift` is the one `URLSession` wrapper. `Account/` holds the Google sign-in request (PKCE) and the Firebase auth client (REST); `Sync/Firestore.swift` is the Firestore REST client. They sit behind protocols so the session and sync logic are unit tested against fakes. This layer is `nonisolated` and `Sendable` and never touches `DayLog`, `Plan` or `Store`.
- `SyncEngine` watches the store’s edit hook, keeps the pending days, uploads and downloads, and applies remote days through `Store.applyRemote`. `SyncRules` holds the pure parts. `Session` owns sign-in, the adopt question, plan creation, sign out and Delete account.
- Plan numbers: `PlanNumbers` holds the start date and the eight numbers; `PlanBox` holds the current `PersonalPlan` (numbers, an optional setup and an optional training) behind a lock so `Plan`, `Stats` and `DayKit` can read it from any thread. It comes from the signed-in account’s profile, never from the build. `PlanRules` (pure, in `PlanRules.swift`) builds a plan from `SetupAnswers`; `SetupAnswers.swift` and `PersonalPlan.swift` hold the types and the phases; `Setup/` holds the screens. Adjust your plan clamps each number to its range and shows "Saving…" while it saves.
- Training: `ExerciseLibrary`, `TrainingTemplates`, `TrainingPlan` and `TrainingBuilder` are pure, `nonisolated` and `Sendable`. `PersonalPlan.trainingPlan` is the stored training when usable, else built from the answers. `DayTraining` decides what a day shows and stamps or restamps records; `Store` applies it (`update` stamps with its `planProvider`, `freezeTraining` and `restamp` run around a plan change); `Session.usePlan` calls them, from `savePlan` and from a downloaded plan.
- Views read and write by day key; they hold no copies of day data except text being typed.
- `DayScreen` takes the day key as a binding and gives each tab's content an `.id` of the key plus that day’s revision, `store.revision(for: key)`: the store-wide `revision` (bumped by a restore, an adopt or a plan change) plus the day’s own count (bumped by `applyRemote` when a download changes that day). Fields reload on day change, restore, plan change or a remote change to the day shown; a download that changes another day leaves them alone.
- Derived numbers live in `Stats` (pure functions over the days dictionary) and `Store` forwards them.
- Unit tests (Swift Testing) live in `FitLogTests/`: guide coverage, guide text style and the demo URL; the exercise library, the legacy training fixture, the training builder and day training (what a day shows, frozen days, Swap); the illustration table and image URLs; the food reference table; the AI estimate rules, retry and deadline; backup import safety; the derived numbers in `Stats`; colour contrast for every text colour in `Theme`; and that the built app has its icon. `FoodAccuracyCheck` is an opt-in report that runs 15 foods (7 of them not in the table) through the real model: `TEST_RUNNER_FITLOG_ACCURACY=1 xcodebuild test ... -only-testing:FitLogTests/FoodAccuracyCheck`. On December 27, 2026 it gave 11 of 15 within 25%, with chole bhature and paneer butter masala with 2 naan about half the reference.
- Meals: `MealPlan`, `MealPrompt`, `MealCheck`, `MealJob` and `MealDisplay` (all in `FitLog/Meals/`) are pure, `nonisolated` and `Sendable`. `MealWriter` is the one seam to the model, and `FirebaseMealWriter` is the only file that imports Firebase AI Logic. `MealWriting` is the `@MainActor` object that runs the jobs and hands setup’s meals to the plan; `Session` owns it and saves meal changes with `savePlan(mealsOnly:)`. `PersonalPlan.meals` holds the stored meals, and `MealDisplay` turns them (or the legacy presets) into what the Food tab shows.
- Only the legacy meal presets, quick extras and portions are plain global constants in `Plan.swift`. Training comes from the exercise library, the session templates and the builder, and the plan numbers come from the account.
- Exercise illustrations: `exerciseVisuals` in `ExerciseVisuals.swift` maps each exercise and stretch id to a RepDB id and whether it has two frames. Images load at run time from `RepDB.baseURL` (`https://exercise-dataset.com/`): `images/flat/<id>-start.webp` and `<id>-peak.webp` for two frames, `<id>-main.webp` for one. RepDB’s free licence allows showing them in the app with a visible credit; it forbids redistributing them as a dataset and using them for generative AI, so the repo commits only the id table, never images or the catalogue. Any exercise in RepDB’s catalogue can be added the same way.
- AI food estimate: `FoodReference.swift` holds about 60 common foods with per-serving macros (approximate, from IFCT 2017, USDA and chain nutrition pages); `renderFoodReference()` turns them into instruction text. `FoodEstimate.swift` holds the pure rules (`FoodEstimateRules`: text trimmed to 200 characters, at most 8 items, items without a name or with values below 0, above 300 g or not finite dropped, a total outside 1 to 6,000 kcal is a failure), `EstimateRunner` (one retry after a safety block, a 20 s deadline, `CancellationError` when the caller left), the instructions, and `OnDeviceFoodEstimator` behind `#if canImport(FoundationModels)` and iOS 26 checks. `availableFoodEstimator()` returns nil when the model can’t be used. `EstimateControl` in `FoodEstimateView.swift` wraps the text field and puts the button on its row: under the field it ended up behind the keyboard toolbar’s see-through band, which swallows taps. `EstimateRun` holds its state: one estimate at a time; clearing the text (as "Add extra" does) or leaving the screen stops it and forgets the item list. `EstimateFlow` drops a result that arrives after the user left and refuses totals outside the limits.

Visual design:

- Follows the iPhone light or dark setting. All colours are adaptive and defined in `Theme.swift`. Views use no literal colours, except translucent white or black washes on the gradient headers (pills) and `Color.clear`.
- Surfaces: dark background `#0F1117`, cards `#191C25`, inset fields `#222632`; light background `#F4F5F9`, white cards with a soft shadow, inset fields `#F1F2F6`.
- Tab colours (header gradient, top to bottom): Food `#FF8A00` to `#FFB020`, Training `#0891B2` to `#22D3EE`, Body `#65A30D` to `#A3E635`, Progress `#6D28D9` to `#7C3AED`. Header text is a near-black of each hue, white on Progress. The navigation bar takes the header’s top colour, and its colour scheme sets the status bar text to match the header text (dark on amber, cyan and lime, white on violet) in both modes. The tab bar and keyboard Done button use the tab’s small-text shade.
- Small coloured text uses a deeper shade in light mode so it reaches 4.5:1 contrast (Food `#B45309`, Training `#0E7490`); `ThemeTests` checks every pair.
- Status colours: success lime (`#A3E635` dark, `#4D7C0F` light), over target red (`#FF3D71` dark, `#E11D48` light), carbs `#FBBF24`, fat orange.
- Cards have an 18 pt corner radius; headers use a 24 pt heavy headline.

Demo mode (the README screenshots):

- A Debug build launched with `-FitLogDemo YES` opens a made-up person instead of an account. `-FitLogDemoTab` picks the tab (`food`, `training`, `body` or `progress`) and `-FitLogDemoSheet` opens Your plan (`plan`) or today’s recipe (`recipe`) on top. A Release build has none of it.
- The person comes from `DemoData`: made-up setup answers through `PlanRules.makePlan`, nine hand-written Mediterranean and Mexican meals scaled to the plan’s slot targets, and a fixed log from the plan’s start (the Monday five weeks before this week’s) to today, which is half done. The same day always gives the same data.
- `DemoServices` writes that account into `tmp/FitLogDemo` at each launch and hands `Session` services with nothing real behind them: an in-memory vault, a server that never goes online and a meal writer that refuses. Firebase isn’t started.
- `scripts/demo-screenshots.sh` takes the 12 screenshots in `docs/screenshots/` (six screens, light and dark) on a simulator of its own, `FitLog Demo`.

## 8. Known limitations and risks

- Compiles cleanly in Swift 5 and Swift 6 modes.
- Sign-in and sync need a Firebase project set up by the owner (`docs/FIREBASE-SETUP.md`) and are checked by hand against it. The Google sign-in project stays in Testing, so only listed test users can sign in. The owner can read testers’ data in the Firebase console, and the sign-in screen says so.
- "Later edit wins" depends on phone clocks for edit times. Downloads use server time, so nothing is missed, but a wrong clock can pick the wrong winner for the same day edited on two phones.
- Changes from another phone arrive on launch or return to the app, not live.
- Deleting the app, or signing out with unsent changes, can lose changes that never reached the account. Keep a backup before big moves.
- Free provisioning expires every 7 days; the app won't open until it's rebuilt.
- Exercise how-to is text, a RepDB illustration and a YouTube search. The illustration and demo need a connection, and the app depends on RepDB keeping its image URLs.
- The plan numbers come from the account: built from the setup answers, and edited with Adjust numbers. The start date changes only with Start a new plan. The estimates are standard formulas for a typical adult, not medical advice, and the plan stops at the calorie floor. The legacy meal presets stay in `Plan.swift`.
- Meals depend on Gemini and the free tier: writing needs a connection and can be slow (up to a minute or two a slot), a model can be busy or retired, and the free allowance can run out for the whole project. The app checks the numbers, the diet and the allergy words, but the word lists can’t know every food: a person with an allergy must check every ingredient. Gemini’s numbers for a food can be off (the checks only keep each meal consistent with itself), and what the person sends can be used by Google on the free tier.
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
6. Plan 3 of part 2: meals written by Gemini through Firebase AI Logic. Done: the setup questions, the formula targets and Adjust numbers, the training builder and the meals (December 2026).
7. HealthKit for steps and body weight, if the free Personal Team allows it.
8. An automatic weekly backup reminder.
9. An app icon: done as the day ring in default, dark and tinted looks (December 2026).
