# Tabs and exercise how-to guides

Date: 2026-12-26. Status: proposed, waiting for approval.

## Why

The Today tab is one long scrolling page: summary, food, training, body and notes. The user wants each area in its own tab so it’s quicker to reach what they’re logging. They are a beginner lifter (plan week 1 starts 2026-12-27) and want to see how to do each exercise while at the gym.

## Goals

- Split the Today tab into separate tabs: Food, Training, Body, plus the existing Progress.
- Steps move to the Training tab, next to the workout.
- Every exercise and every Wednesday mobility stretch gets a how-to: short written steps in the app plus a “Watch a demo” button.
- The how-to opens as a card from the bottom of the screen (a sheet) so the user keeps their place in the set rows.

## Non-goals

- No change to the saved data format, field names or persisted ids. The web tracker stays compatible. Old backups still restore.
- No images, bundled videos or picked video links.
- No exercise history page, rest timer or settings screen (later ideas, see `docs/PROJECT.md` section 9).
- Fixing the uneven meal-card layout in the lunch row is a separate change.

## Anti-goals

- Picking a different day in one tab and seeing another day in the next tab. All day tabs show the same day.
- Instructions that can’t be read without signal. The written steps must work offline.
- Breaking the existing typing behavior of `NumberField`/`TextInput` or the `.id("\(key)-\(store.revision)")` reset.

## Approaches considered

How the how-to opens on the Training tab:

- **A. Sheet from the bottom (chosen by the user).** An ⓘ button on each exercise card opens a half-height sheet (`.presentationDetents([.medium, .large])`). Swiping it down returns to the same scroll position. Quickest to check between sets.
- B. Separate page pushed in a navigation stack. Room for history later, but more back and forth mid-workout and easy to open by accident.
- C. Expand in place under each card. Simplest, but brings back the long scrolling page the user wants to get away from.

How the how-to content is delivered: the user chose written steps plus a demo button (over steps only or video only).

## Design

### Tabs

```
[ Food ]  [ Training ]  [ Body ]  [ Progress ]
```

- **Food:** `SummaryCard` (ring and macro bars), the three `MealRow`s, `ExtrasSection`.
- **Training:** the week and phase line, “Steps” field (goal 8,000 to 10,000), `TrainingSection` (session picker, exercise cards, cardio, done button).
- **Body:** weight, waist, sleep, water counter, notes.
- **Progress:** unchanged.

Tab icons (SF Symbols, my call): `fork.knife`, `dumbbell`, `figure.stand`, `chart.line.uptrend.xyaxis`.

### Shared day (my call)

`RootView` owns the selected day key and the “new calendar day” jump that `TodayView` has today, and passes a `Binding<String>` to each day tab. A shared wrapper view, `DayScreen`, gives every day tab the same `NavigationStack`, the ‹ Day N › toolbar, the keyboard Done button, the store notice and start-date notice, the “Jump to today” link, and the `.id("\(key)-\(store.revision)")` reset on its content. `TodayView` is replaced by `FoodTab`, `TrainingTab` and `BodyTab`.

### How-to guides

- New file `FitLog/ExerciseGuides.swift` holds `struct ExerciseGuide { let steps: [String]; let muscles: String; let tip: String? }` and `let exerciseGuides: [String: ExerciseGuide]`, keyed by exercise id (`gsq`, `drdl`, ...). Mobility stretches get their own ids (`hipflexor`, `hamstring`, `tspine`, `childpose`) used only for guides, never saved in the log.
- Each guide: 3 to 5 short steps, the main muscles worked, and an optional common-mistake tip. Plain wording, sentence case, no em dashes, ’ for apostrophes.
- `ExerciseCard` gets an ⓘ “How to” button next to the name. The walk day block lists the four stretches, each with the same button.
- `ExerciseGuideSheet` shows the name, numbered steps, muscles, tip, and a “Watch a demo” button. The button opens a YouTube search for `<exercise name> proper form` with `openURL` (YouTube app if installed, otherwise Safari). A search instead of a fixed video link so it never breaks.
- Missing guide for an id: the ⓘ button is hidden, so a new exercise never shows an empty sheet.

### Files touched

- `FitLogApp.swift`: four tabs, shared day state.
- `TodayView.swift`: split into `DayScreen`, `FoodTab`, keeps `SummaryCard`, `MealRow`, `CustomMealFields`, `ExtrasSection`.
- `TrainingAndBody.swift`: `TrainingTab`, `BodyTab`; steps field moves out of `BodySection`; ⓘ button on `ExerciseCard`; stretches list on the walk day.
- New `ExerciseGuides.swift`: guide data and `ExerciseGuideSheet`.
- `docs/PROJECT.md` and `CLAUDE.md`: update the screens and files sections.

## Constraints

From `CLAUDE.md`: iOS 17+, compiles cleanly in Swift 5, Swift 6, and Swift 6 with default MainActor isolation; data changes only through `store.update`; views with parameters and `@State` get an explicit `init`; no non-Sendable `static let`.

## Left to the builder

- Exact wording of the guides, within the style rules above.
- Spacing, sheet styling and button placement, matching the existing `Palette` and components.

## Done when

- All three compiler modes build with no errors or new warnings.
- In the simulator: switching tabs keeps the same day; ‹ › works from every day tab; every exercise in all four lift sessions and every stretch opens a guide; the sheet swipes away without losing scroll position; the demo button opens a search; values logged before the change still show in the right tab.
