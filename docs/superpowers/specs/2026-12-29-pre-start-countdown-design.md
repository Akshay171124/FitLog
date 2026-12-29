# Pre-start countdown (short design)

Date: December 29, 2026. Size: a small change.

## Intent

Before a plan’s Day 1, the screens count from the start date and read oddly: the Food headline says "Day -5. Fuel up!" (and "Day 0" the day before the start), the Food pill says "Week 0 · Learn", the Training line says "Week 0. Learn phase: …" and Progress says "Week 1 of 26". After "Start a new plan", every earlier day is before the new Day 1, so ten weeks in those days would read "Day -70" and "Week -9". The owner wants a countdown instead, on every screen.

## Approaches

- **A. Countdown, with a fallback for past days (picked: "go with the countdown everywhere").** Today and days after it count down to Day 1; a pre-start day already past reads "Before Day 1", so an old plan’s days don’t count down to a plan they were never part of.
- **B. "Before Day 1" on every pre-start day.** Simpler and the same everywhere, but no countdown.

## Design

- One pure helper, `nonisolated` in `DayKit`: `countdown(_ key: String, today: String, startKey: String) -> String?`.
  - nil when `key` is on or after `startKey` (the screens show what they show today).
  - "N days to go" when `key` is today or later, with N the days from `key` to `startKey` ("1 day to go" for one day).
  - "Before Day 1" when `key` is before today.
- Food tab: the headline is "\(countdown). Fuel up!" before the start, else "Day N. Fuel up!" as now. The "Week N · Phase" pill shows only from Day 1; the start notice below already gives the date.
- Training tab: the line under the header is "\(countdown). \(phase text)" before the start, else "Week N. \(phase text)" as now. The phase text doesn’t change: pre-start days follow the plan’s first phase, as now.
- Progress: the bar title is today’s countdown before the start ("6 days to go"), else "Week X of N" as now; the header’s progress bar is empty before the start instead of showing week 1.
- Each screen passes its own start date: Food and Progress the active plan’s (`Plan.startKey`), Training its plan’s (`plan.numbers.startKey`).

## Not changing

- Days after the plan’s last week, the start notice, set counts and everything a day stores. No data changes.

## Tests

- Unit tests for `countdown` with made-up dates: a future pre-start day, today before the start, the day before the start (singular), a past pre-start day, Day 1 and a later day (both nil). They pass the start date in, never `ActivePlan.shared.set`.

## Left to the builder

- Where the helper’s callers live is fixed by the screens above; formatting follows the house style (sentence case, no em dashes).
