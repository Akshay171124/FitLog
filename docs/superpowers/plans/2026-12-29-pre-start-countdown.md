# Pre-start countdown Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Before a plan’s Day 1, the Food headline, the Training week line and the Progress bar title count down to Day 1 instead of showing "Day -5", "Week 0" or "Week 1 of 26".

**Architecture:** One pure `nonisolated` helper in `DayKit` gives the pre-start text for a day (or nil from Day 1). Two pure `Copy` functions build the Food headline and the Progress title from it, so the texts the screens show are unit tested. The three screens call them with the day they show, today and their plan’s start date.

**Tech Stack:** Swift, SwiftUI, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-29-pre-start-countdown-design.md`

## Global Constraints

- Builds with no errors or warnings in Swift 5, Swift 6 (`FITLOG_SWIFT_VERSION=6`) and Swift 6 with default MainActor isolation (`FITLOG_ACTOR_ISOLATION=MainActor`); never pass `SWIFT_VERSION=6`.
- Pure functions take the start date as a parameter; tests never call `ActivePlan.shared.set`. New helpers are `nonisolated` and call only DayKit’s nonisolated date helpers (`diff`).
- Copy: sentence case, no em dashes. Exact texts: "N days to go", "1 day to go", "Before Day 1", "Day N. Fuel up!", "Week X of N".
- No data or stored-format changes; colours unchanged.

## Review Focus

1. Each screen passes the right day: Food and Training pass the day shown and `DayKit.today`; Progress passes today for both. A swap counts down from the wrong day.
2. Training uses its own plan’s start (`plan.numbers.startKey`), as its `plan.week(key)` already does; Food and Progress use `Plan.startKey`.
3. After "Start a new plan" with a later start, earlier logged days read "Before Day 1" (past) and the days from today up to the start count down.
4. "Before Day 1. Fuel up!" is the longest headline; it must wrap, not truncate, at the largest text size (manual check).
5. The Food week pill disappears only before Day 1 and is back from Day 1.

---

### Task 1: The countdown texts

**Files:**
- Modify: `FitLog/Plan.swift` (`DayKit`, `Copy`)
- Test: `FitLogTests/DayNavigationTests.swift`

**Interfaces:**
- Produces: `DayKit.countdown(_ key: String, today: String, startKey: String) -> String?` (`nonisolated static`); `Copy.foodHeadline(_ key: String, today: String, startKey: String) -> String` and `Copy.progressTitle(today: String, startKey: String, week: Int, weeks: Int) -> String` (both `nonisolated static`).

- [ ] **Step 1: Write the failing tests** in `DayNavigationTests` (its `today` is 2027-03-10):

```swift
@Test func beforeDayOneTheDaysFromTodayCountDown() {
    let start = "2027-03-15"
    #expect(DayKit.countdown(today, today: today, startKey: start) == "5 days to go")
    #expect(DayKit.countdown("2027-03-12", today: today, startKey: start) == "3 days to go")
    #expect(DayKit.countdown("2027-03-14", today: today, startKey: start) == "1 day to go")
}

@Test func aPreStartDayAlreadyPastReadsBeforeDayOne() {
    let start = "2027-03-15"
    #expect(DayKit.countdown("2027-03-09", today: today, startKey: start) == "Before Day 1")
    // An old plan’s day after Start a new plan.
    #expect(DayKit.countdown("2027-01-04", today: today, startKey: start) == "Before Day 1")
}

@Test func fromDayOneThereIsNoCountdown() {
    #expect(DayKit.countdown("2027-03-15", today: today, startKey: "2027-03-15") == nil)
    #expect(DayKit.countdown(today, today: today, startKey: "2027-03-08") == nil)
    #expect(DayKit.countdown("2027-03-09", today: today, startKey: "2027-03-08") == nil)
}

@Test func theFoodHeadlineAndProgressTitleUseTheCountdown() {
    #expect(Copy.foodHeadline(today, today: today, startKey: "2027-03-15") == "5 days to go. Fuel up!")
    #expect(Copy.foodHeadline("2027-03-09", today: today, startKey: "2027-03-15") == "Before Day 1. Fuel up!")
    #expect(Copy.foodHeadline("2027-03-15", today: today, startKey: "2027-03-15") == "Day 1. Fuel up!")
    #expect(Copy.foodHeadline(today, today: today, startKey: "2027-03-08") == "Day 3. Fuel up!")
    #expect(Copy.progressTitle(today: today, startKey: "2027-03-15", week: 1, weeks: 26) == "5 days to go")
    #expect(Copy.progressTitle(today: today, startKey: "2027-03-08", week: 1, weeks: 26) == "Week 1 of 26")
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/DayNavigationTests`
Expected: FAIL to compile (`countdown`, `foodHeadline`, `progressTitle` don’t exist).

- [ ] **Step 3: Implement** `DayKit.countdown` (nil when `key >= startKey`; "Before Day 1" when `key < today`; else N = `diff(key, startKey)`, "1 day to go" or "N days to go"), then `Copy.foodHeadline` (countdown, else "Day \(diff(startKey, key) + 1)", then ". Fuel up!") and `Copy.progressTitle` (countdown of today, else "Week \(week) of \(weeks)"). Keys compare as `yyyy-MM-dd` strings, as `openingDay` does.

- [ ] **Step 4: Run them to verify they pass** (same command). Expected: PASS.

- [ ] **Step 5: Commit**: `git add FitLog/Plan.swift FitLogTests/DayNavigationTests.swift && git commit -m "feat: countdown texts for the days before a plan’s Day 1"`

### Task 2: The screens use the countdown

**Files:**
- Modify: `FitLog/TodayView.swift` (`FoodTab`), `FitLog/TrainingAndBody.swift` (`TrainingTab`), `FitLog/ProgressScreen.swift`
- Modify: `CLAUDE.md` (the `Plan.swift` files-table row names `countdown`; the manual checklist’s start-date item adds the countdown), `docs/PROJECT.md` only if it describes these headers

**Interfaces:**
- Consumes: Task 1’s three functions.

- [ ] **Step 1: Food:** headline `Copy.foodHeadline(key, today: DayKit.today, startKey: Plan.startKey)`; the "Week N · Phase" pill only when `DayKit.countdown(key, today: DayKit.today, startKey: Plan.startKey) == nil`.
- [ ] **Step 2: Training:** the line under the header is `"\(DayKit.countdown(key, today: DayKit.today, startKey: plan.numbers.startKey) ?? "Week \(week)"). \(DayKit.phaseText(plan.phases.phase(week)))"`.
- [ ] **Step 3: Progress:** `BarTitle(text: Copy.progressTitle(today: today, startKey: Plan.startKey, week: week, weeks: weeks), …)`; the header’s `progress` is 0 when `DayKit.countdown(today, today: today, startKey: Plan.startKey) != nil`, else `Double(week) / Double(weeks)` as now.
- [ ] **Step 4: Docs** as listed above.
- [ ] **Step 5: Verify:** the full suite passes; the four builds under Build and run in `CLAUDE.md` have no errors and no warnings in our sources; install over the simulator app, launch, screenshot: today (before the owner’s Day 1) the Food headline reads "N days to go. Fuel up!" with no week pill.
- [ ] **Step 6: Commit**: `git add -A FitLog CLAUDE.md docs && git commit -m "feat: Food, Training and Progress count down to Day 1"`
