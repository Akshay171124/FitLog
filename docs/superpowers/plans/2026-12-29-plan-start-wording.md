# "Starts" before a plan’s start date Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Your plan’s legacy goal card says "Starts …" before the plan’s start date and "Started …" from it.

**Architecture:** A pure `nonisolated` `Copy.planStartLine` picks the word from the start date and today and joins the formatted date the caller passes; `PlanSummaryCards` shows it.

**Tech Stack:** Swift, SwiftUI, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-29-plan-start-wording-design.md`

## Global Constraints

- Builds with no errors or warnings in Swift 5, Swift 6 (`FITLOG_SWIFT_VERSION=6`) and Swift 6 with default MainActor isolation (`FITLOG_ACTOR_ISOLATION=MainActor`); never pass `SWIFT_VERSION=6`.
- The helper is `nonisolated` and takes the start date, today and the formatted date as parameters (`DayKit.longDate` isn’t `nonisolated`). Tests never call `ActivePlan.shared.set`.
- Copy: "Starts \(date)" and "Started \(date)"; sentence case, no em dashes. No data changes.

## Review Focus

1. The start day itself reads "Started" (Day 1 has begun), not "Starts".
2. The card passes the plan’s own start (`plan.numbers.startKey`) and `DayKit.today`, not `Plan.startKey`: the review screen and the plan sheet show the plan they are given.
3. A personal plan’s goal card is unchanged.

---

### Task 1: "Starts" or "Started" on the goal card

**Files:**
- Modify: `FitLog/Plan.swift` (`Copy`), `FitLog/Setup/PlanReviewView.swift` (`PlanSummaryCards.goalCard`), `CLAUDE.md` (manual checklist: `Account, Your plan shows "Started …"`)
- Test: `FitLogTests/DayNavigationTests.swift`

**Interfaces:**
- Produces: `Copy.planStartLine(startKey: String, today: String, longDate: String) -> String` (`nonisolated static`).

- [ ] **Step 1: Write the failing test** in `DayNavigationTests` (its `today` is 2027-03-10):

```swift
@Test func yourPlanSaysStartsBeforeTheStartAndStartedFromIt() {
    #expect(Copy.planStartLine(startKey: "2027-03-15", today: today, longDate: "Monday, March 15") == "Starts Monday, March 15")
    #expect(Copy.planStartLine(startKey: today, today: today, longDate: "Wednesday, March 10") == "Started Wednesday, March 10")
    #expect(Copy.planStartLine(startKey: "2027-03-08", today: today, longDate: "Monday, March 8") == "Started Monday, March 8")
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/DayNavigationTests`
Expected: FAIL to compile (`planStartLine` doesn’t exist).

- [ ] **Step 3: Implement** `Copy.planStartLine` ("Starts" when `startKey > today`, else "Started", then a space and `longDate`). In `goalCard`’s legacy branch, show `Copy.planStartLine(startKey: plan.numbers.startKey, today: DayKit.today, longDate: DayKit.longDate(plan.numbers.startKey))`. In CLAUDE.md’s checklist, `Your plan shows "Started …"` becomes `Your plan shows "Starts …" before the plan’s start date and "Started …" from it`.

- [ ] **Step 4: Run it to verify it passes** (same command). Expected: PASS. Then the full suite and the four builds under Build and run in CLAUDE.md: no errors, no warnings in our sources.

- [ ] **Step 5: Commit**: `git add FitLog/Plan.swift FitLog/Setup/PlanReviewView.swift FitLogTests/DayNavigationTests.swift CLAUDE.md && git commit -m "fix: Your plan says Starts before the plan’s start date"`
