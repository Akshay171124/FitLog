# Energetic visual redesign

Date: 2026-12-27. Status: proposed, waiting for approval.

## Why

The user finds the app bland. It uses a quiet paper-logbook style: white background, grey labels, thin rules, muted colours. They want opening FitLog to feel **motivating and energetic, with more colour**, and they want each screen to make better use of its space. They’re a beginner on a 6-month fat-loss plan (Day 1 is 2026-12-27) and use the app daily at home and at the gym.

## Goals

- A bold, colourful look in the “Electric” direction: a bright gradient header on each tab, rounded cards, and one accent colour per tab.
- The look follows the iPhone’s light or dark setting. Both palettes are defined below.
- Each tab fills its screen with its own content and nothing from other tabs.
- Encouraging, specific headlines and a few new derived numbers (days logged, exercises done, on-track status) that make progress visible.

## Non-goals

- No change to `DayLog`, any JSON field, or any persisted id. All new numbers are computed from data that already exists. Web tracker compatibility and old backups are unaffected.
- No new tabs; no summary or dashboard tiles on the Food tab (the user rejected those).
- No animations beyond SwiftUI defaults, no haptics, no app icon, no streak rewards or badges. These can be later changes.
- No change to plan logic: targets, set counts, phases, the “try the next weight up” rule and its wording stay as they are.

## Anti-goals

- Text that’s hard to read: every text and accent colour must be legible on its background in both light and dark mode.
- Food, Training or Body showing another tab’s data (except Training’s steps, which belong to Training).
- Breaking the existing input rules: `NumberField`/`TextInput` keep their own text state, and `DayScreen`’s `.id("\(key)-\(store.revision)")` still resets fields on day change and restore.
- Invented numbers presented as advice, such as a specific next weight the app can’t know.

## Approaches considered

Visual direction (shown as mockups):
- A. Spice market: warm chilli and saffron on cream, keeps the Indian kitchen identity.
- B. Night training: dark, lime and hot pink, sporty.
- **C. Colour per tab (chosen layout):** gradient header, rounded cards, each tab its own colour.

Palette for the chosen layout:
- 1. Citrus and ocean. 2. Saffron and peacock.
- **3. Electric (chosen):** amber, cyan, lime, violet.

Use of space: a row of day-summary tiles on Food was proposed and **rejected** by the user; each tab instead fills its space with its own content.

Light and dark:
- A. Always dark: one palette, exactly the approved mockups.
- **B. Follow the iPhone setting (chosen by the user):** dark palette as approved, plus a light palette shown and approved as a mockup.

## Design

**Spec and mockups.** The mockups (in `.superpowers/brainstorm/`, not committed) set the style: colours, header, cards, density. Where they differ in content, this document wins. Their numbers are sample data, and they leave things out to fit a phone frame: every exercise gets a full card (the mockup’s “Next up” card is dropped), the steps field and week line stay on Training, “Something else” and “Skipped” show on every meal card, and quick add shows all 7 extras in a horizontal scroll.

### Colours

One accent per tab. Values are `#RRGGBB`.

| Role | Dark mode | Light mode |
|---|---|---|
| Screen background | `#0F1117` | `#F4F5F9` |
| Card | `#191C25` | `#FFFFFF` (shadow `#151821` at 6%) |
| Inset (fields, unselected options, chips) | `#222632` | `#F1F2F6` |
| Track (empty bar or ring) | `#262A36` | `#ECEEF3` |
| Primary text | `#F2F3F7` | `#151821` |
| Secondary text | `#7D8294` | `#6E7487` |
| Divider | `#252935` | `#E8EAF0` |
| Success (ticks, wins) | `#A3E635` | `#4D7C0F` |

| Tab | Header gradient (both modes, 135°) | Text on header | Accent, dark | Accent, light |
|---|---|---|---|---|
| Food | `#FF8A00` → `#FFB020` | `#1A1205` | `#FFB020` | `#D97706` |
| Training | `#0891B2` → `#22D3EE` | `#04212A` | `#22D3EE` | `#0891B2` |
| Body | `#65A30D` → `#A3E635` | `#142004` | `#A3E635` | `#4D7C0F` |
| Progress | `#6D28D9` → `#7C3AED` | `#FFFFFF` | `#A78BFA` | `#7C3AED` |

Macro colours (both modes unless noted): carbs `#FBBF24`, fat `#EA580C` (dark `#FF8A00`). Over-target states (kcal over, fat above 115%) use `#FF3D71`.

**Legibility (my call).** Small text (under 17 pt bold) must reach 4.5:1 contrast. The approved accents are used as shown for fills, rings, bars, icons, selected tiles and large text. Small coloured text in light mode uses a deeper text shade of the same hue: Food `#B45309`, Training `#0E7490`, over-target `#E11D48`; Body `#4D7C0F` and Progress `#7C3AED` already pass. The Progress header gradient becomes `#6D28D9` → `#7C3AED`, so its white text passes. That is a slightly deeper violet than the mockup.

In dark mode the calorie ring gets a soft glow in the Food accent (shadow radius about 9 pt, 35% opacity). No glow in light mode.

### Shared header (`DayScreen`)

Replaces the navigation-bar toolbar on Food, Training and Body. A full-width gradient block at the top of the scroll content, with the gradient extending under the status bar:
- Row 1: ‹ button, long date, › button (same enable rules as today: no earlier than Day 1, no later than today).
- Row 2: the tab’s headline, heavy 24 pt.
- Row 3: one or two pills (small rounded labels on 12% black, or 20% white on Progress).
- Optional thin progress bar.

The store notice, start-date notice and “Jump to today” link sit just below the header. The keyboard “Done” button must still appear on every tab.

### Food tab (amber)

- **Header:** “Day N. Fuel up!”; pills “🔥 X days logged” and “Week N · <phase name>” (Learn, Build, Deload, Push).
- **Summary card:** calorie ring on the left (accent fill, “kcal left” or “kcal over” in the centre). On the right: a callout “💪 70 g protein to go”, or “💪 Protein goal hit ✓” once reached; then carbs and fat bars. The kcal-target note, when present, stays under the bars. The B/L/D katori dots are dropped from the ring; each meal card shows its own logged state.
- **One card per meal:** title, with a status on the right (“✓ 600 kcal” in success colour when logged, “Skipped”, or “tap one to log”). The three options sit in one row of equal tiles (short name, “kcal · protein”); the logged one is filled with the accent. Below: “Something else” and “Skipped”. The portion picker and custom fields keep today’s behaviour, styled to match.
- **Short names (my call):** `MealOption` gets a display-only `short` property, a plan constant that’s never saved: Moong dal chilla, Sprout chaat, Masala oats; Gujarati thali, Rajma-soya rice, Khichdi, kadhi; Tofu bhurji, Palak paneer, Soya pulao. Tiles use `short`; the full name stays in accessibility labels and in Progress and backups.
- **Quick add:** the horizontal row of extras chips, then the logged extras list and “Add your own extra”, styled as cards.

### Training tab (cyan)

- **Header:** “<session short name>. <tagline>” using the table below; pills “X of Y done” and “👟 6,240 steps” (or “👟 Add steps”); a progress bar for X of Y on lift days only.
- An exercise is **done** when every planned set for the day has reps entered.
- The steps field and week and phase line stay at the top of the content, under the header.
- **Session picker (my call):** stays, as a card right under the steps field: “Session” with the menu picker in the accent colour, and “Planned for today: …” under it when the session was changed. The header, the X of Y count and the bar all follow the current session.
- **Exercise cards:** name with the ⓘ, the “2 × 8-10” chip, then the existing “last time” line (success colour when it suggests the next weight), set rows with a ✓ at the end of a row once that set has reps, then rest. The card for the first not-done exercise gets a 4 pt accent stripe on its left edge.
- Walk, cardio and rest blocks, the cardio finisher, and the “Mark session done” button are restyled as cards in the accent colour.

| Session key | Header headline |
|---|---|
| lowerA | Lower A. Squat day! |
| upperA | Upper A. Push and pull! |
| lowerB | Lower B. Glute day! |
| upperB | Upper B. Pull-down day! |
| walk | Walk and stretch day |
| cardio | Cardio day. Get moving! |
| rest | Rest day. Recharge. |

Non-lift headers show only the steps pill, no progress bar.

### Body tab (lime)

- **Header:** the day’s weight as the headline (“89.6 kg”), with the change in the 7-day average from 7 days earlier (“−0.4 this week”) when both averages exist. With no weight that day: “Morning weigh-in”. Pills “X of Y kg lost” and “Z kg to go”, and a bar for X/Y. No pills before the first weigh-in.
  - **Same numbers as Progress (my call):** “first weigh-in” is the earliest weigh-in ever logged. Y = first weigh-in − `Plan.goalWeight`. X = first weigh-in − `rollingAvg(key)`, the 7-day average, so Body and Progress always agree. Z = Y − X.
  - If X is negative, the pill reads “+0.3 kg since start” and the bar is empty. If Z ≤ 0, one pill reads “Goal reached 🎉” and the bar is full.
- **Weight card:** weight and waist fields side by side, then a small line chart of daily weights over the 7 days ending on the selected day, with the goal as a dashed line only if it fits the y-range, and the caption “Last 7 days”.
- **Water card:** “💧 Water” and “N of 10”; a row of ten glass shapes. Tapping glass k sets water to k; tapping the highest filled glass sets water to k − 1. A small + button adds glasses beyond 10, and the count shows the real number.
  - **Above 10 (my call):** a − button appears next to + once water is over 10. While water is over 10, tapping glass 10 sets water to 10, not 9.
- **Sleep card:** the sleep field shown large; “✓ on target” in success colour when the value is from 7 to 8 hours.
- **Notes card:** today’s `NotesField`.

### Progress tab (violet)

Not a day tab: no ‹ › buttons, but the same gradient header style.
- **Header:** “Week N of 26” (N = `DayKit.week(today)`, at least 1); headline from the on-track rule below; pills “🔥 X days logged” and “🏋️ Y workouts”; a bar for N/26.
- **Stat tiles row:** Start, 7-day avg, Lost, To go (kg), using the first weigh-in and `rollingAvg(today)`. Show “·” where there’s no data yet.
- **Weight chart, week-by-week table and backup** keep their content, restyled: daily points in secondary grey, 7-day average line in the accent, goal line in success colour, table columns tinted (change in success colour when negative).

### New derived numbers (in `Store`, unit tested)

- `daysLogged(through key: String) -> Int`: days from `Plan.startKey` through `key` whose `DayLog.hasFood` is true (at least one meal chosen that isn’t “skip”).
- `workoutsDone(through key: String) -> Int`: days through `key` with `workout.done` and a lift session (same rule as the weekly table’s lifts column).
- `exercisesDone(_ key: String) -> (done: Int, total: Int)`: for the day’s current session, using `DayKit.setCount` for planned sets.
- `trend(asOf key: String) -> Trend`, where `enum Trend { case early, behind, onTrack, ahead }`:
  - `early` if there’s no weigh-in, `rollingAvg(key)` is nil, or fewer than 14 days separate the first weigh-in from `key`.
  - Otherwise, with `weeks` = days between first weigh-in and `key` divided by 7, and `lost` = first weigh-in − `rollingAvg(key)`: `behind` if `lost < 0.35 × weeks`, `ahead` if `lost > 0.5 × weeks`, else `onTrack`.
  - Headlines: early “Keep logging 💪”; behind “Keep going. Small steps add up.”; onTrack “You’re on track 🚀”; ahead “Ahead of plan. Make sure you eat enough.”

### Code structure (builder’s call within this)

- New `FitLog/Theme.swift`: the colours above as adaptive colours (resolved per light or dark trait), and a per-tab theme (gradient, text on header, accent). Computed properties or functions, never non-Sendable `static let`.
- `Palette` is replaced by the theme; update every use.
- `RootView` uses `TabView(selection:)` and tints the tab bar with the selected tab’s accent.
- Remove `SectionTitle` uses on restyled screens in favour of card titles.

### Files touched

`Theme.swift` (new), `FitLogApp.swift`, `Components.swift`, `TodayView.swift`, `TrainingAndBody.swift`, `ProgressScreen.swift`, `Store.swift`, `Plan.swift` (short meal names), `ExerciseGuides.swift` (sheet colours), `FitLogTests/` (tests for the derived numbers), `CLAUDE.md` and `docs/PROJECT.md` (visual design and screens sections).

## Constraints

From `CLAUDE.md`: iOS 17+; builds with no errors or warnings in Swift 5, Swift 6, and Swift 6 with default MainActor isolation; data changes only through `store.update`, `setWeight`, `setReps`; explicit `init` for views with parameters and `@State`; no non-Sendable `static let`; UI text in sentence case, no em dashes, ’ for apostrophes. Free Personal Team only.

## Left to the builder

- Exact spacing, corner radii (cards about 18 pt, tiles about 12 pt), font sizes other than those stated, and the glass shape drawing.
- How the header gradient reaches under the status bar and how the navigation bar is hidden, as long as the keyboard Done button still works.
- Accessibility labels for new controls (water glasses, pills), following the existing style.

## Done when

- All unit tests pass, including new ones for `daysLogged`, `workoutsDone`, `exercisesDone`, every `trend` case and boundary (exactly 0.35 and 0.5 kg a week, 13 versus 14 days), the Body lost and to-go numbers (gain, goal passed), and the water tap rules.
- The three compiler modes build with no errors or warnings.
- Simulator screenshots of all four tabs in both light and dark mode match the mockups’ style (header, cards, colours, density), with content as this document describes. Body and Progress in light mode follow the same rules as the light Food and Training mockup.
- Existing behaviour still works: day navigation, the field reset on day change and restore, meal options, portions, extras, sets, guides, water, notes, export and restore.
