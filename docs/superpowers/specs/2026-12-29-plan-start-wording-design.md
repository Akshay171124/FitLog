# "Starts" before a plan’s start date (short design)

Date: December 29, 2026. Size: a small change. Approved by the owner ("yes, approved, build it").

## Intent

Your plan’s first card on a legacy plan says "Started Monday, January 4" even when that date is still ahead. Before the start it should say "Starts".

## Approaches

- **"Starts" before the start date, "Started" from it (picked).** One word changes with the date; the rest of the card stays.
- **Add the countdown to this card too.** Not taken: Food, Training and Progress already show it, and this card summarises the plan.

## Design

- A pure helper, `nonisolated` in `Copy`: `planStartLine(startKey: String, today: String, longDate: String) -> String`. It returns "Starts \(longDate)" when `startKey` is after `today`, else "Started \(longDate)" (on the start day itself too: Day 1 has begun). The caller passes the formatted date, because `DayKit.longDate` isn’t `nonisolated`.
- `PlanSummaryCards`’ goal card for a legacy plan shows `Copy.planStartLine(startKey: plan.numbers.startKey, today: DayKit.today, longDate: DayKit.longDate(plan.numbers.startKey))`. "26-week plan" stays under it.
- Only legacy plans show this line; a personal plan’s goal card is unchanged.
- CLAUDE.md’s manual checklist says "Starts …" before the start date and "Started …" from it.

## Tests

- `planStartLine` with made-up dates: a start after today ("Starts …"), the start day ("Started …") and a start before today ("Started …").
