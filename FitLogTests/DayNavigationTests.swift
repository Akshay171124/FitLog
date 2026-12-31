import Testing
@testable import FitLog

/// The days around the plan’s start: which days the Food, Training and Body tabs open on and can reach, the countdown
/// before Day 1 (`DayKit.countdown`) and where it shows (Food’s headline, Training’s week line, Progress’s bar title),
/// and Your plan’s “Starts” or “Started” line. Today is 2027-03-10, a Wednesday.
struct DayNavigationTests {
    let today = "2027-03-10"

    @Test func anEmptyLogWithAFutureStartOpensOnTheStartAndStopsThere() {
        let start = "2027-03-15"
        #expect(DayKit.openingDay(today: today, startKey: start, earliestLogged: nil) == start)
        #expect(DayKit.firstDay(startKey: start, earliestLogged: nil) == start)
        #expect(!DayKit.canGoBack(from: start, startKey: start, earliestLogged: nil))
        #expect(!DayKit.canGoForward(from: start, today: today, startKey: start))
    }

    @Test func aLoggedDayBeforeAFutureStartOpensOnTodayAndReachesBackToIt() {
        let start = "2027-03-15"
        let earliest = "2027-01-04"
        #expect(DayKit.openingDay(today: today, startKey: start, earliestLogged: earliest) == today)
        #expect(DayKit.firstDay(startKey: start, earliestLogged: earliest) == earliest)
        #expect(DayKit.canGoBack(from: today, startKey: start, earliestLogged: earliest))
        #expect(DayKit.canGoBack(from: "2027-01-05", startKey: start, earliestLogged: earliest))
        #expect(!DayKit.canGoBack(from: earliest, startKey: start, earliestLogged: earliest))
        // Next day still runs on to the future Day 1.
        #expect(DayKit.canGoForward(from: today, today: today, startKey: start))
        #expect(!DayKit.canGoForward(from: start, today: today, startKey: start))
    }

    @Test func movingTheStartPastLoggedDaysKeepsThemReachable() {
        let start = "2027-03-08"   // this week’s Monday, after days logged since January
        let earliest = "2027-01-04"
        #expect(DayKit.openingDay(today: today, startKey: start, earliestLogged: earliest) == today)
        #expect(DayKit.canGoBack(from: start, startKey: start, earliestLogged: earliest))
        #expect(DayKit.canGoBack(from: "2027-02-01", startKey: start, earliestLogged: earliest))
        #expect(!DayKit.canGoBack(from: earliest, startKey: start, earliestLogged: earliest))
    }

    @Test func todayAfterTheStartOpensOnTodayAsBefore() {
        let start = "2027-01-04"
        #expect(DayKit.openingDay(today: today, startKey: start, earliestLogged: nil) == today)
        #expect(DayKit.openingDay(today: today, startKey: start, earliestLogged: "2027-01-06") == today)
        #expect(DayKit.firstDay(startKey: start, earliestLogged: "2027-01-06") == start)
        #expect(!DayKit.canGoBack(from: start, startKey: start, earliestLogged: "2027-01-06"))
        #expect(DayKit.canGoBack(from: "2027-01-05", startKey: start, earliestLogged: nil))
        #expect(!DayKit.canGoForward(from: today, today: today, startKey: start))
        #expect(DayKit.canGoForward(from: "2027-03-09", today: today, startKey: start))
    }

    // Before Day 1 the screens count down instead of showing "Day -5" or "Week 0".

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

    @Test func theTrainingWeekLabelUsesTheCountdown() {
        #expect(Copy.trainingWeekLabel(today, today: today, startKey: "2027-03-15", week: 0) == "5 days to go")
        #expect(Copy.trainingWeekLabel("2027-03-09", today: today, startKey: "2027-03-15", week: 0) == "Before Day 1")
        #expect(Copy.trainingWeekLabel(today, today: today, startKey: "2027-03-08", week: 1) == "Week 1")
        #expect(Copy.trainingWeekLabel("2027-03-22", today: today, startKey: "2027-03-08", week: 3) == "Week 3")
    }

    @Test func yourPlanSaysStartsBeforeTheStartAndStartedFromIt() {
        #expect(Copy.planStartLine(startKey: "2027-03-15", today: today, longDate: "Monday, March 15") == "Starts Monday, March 15")
        #expect(Copy.planStartLine(startKey: today, today: today, longDate: "Wednesday, March 10") == "Started Wednesday, March 10")
        #expect(Copy.planStartLine(startKey: "2027-03-08", today: today, longDate: "Monday, March 8") == "Started Monday, March 8")
    }
}
