import Testing
@testable import FitLog

struct PlanStatsTests {
    func weighIns(_ pairs: [(String, Double)]) -> [String: DayLog] {
        Dictionary(uniqueKeysWithValues: pairs.map { key, w in
            var d = DayLog(date: key)
            d.weight = w
            return (key, d)
        })
    }

    @Test func trendUsesThePersonsPace() {   // band 0.7209 to 1.0814 kg over two weeks
        func t(_ v: Double) -> Trend {
            Stats.trend(weighIns([("2027-01-04", 93.0), ("2027-01-18", v)]), asOf: "2027-01-18", plan: People.planA())
        }
        #expect(t(92.2) == .onTrack)
        #expect(t(92.3) == .behind)
        #expect(t(91.9) == .ahead)
    }

    @Test func weighInsBeforeTheStartAreIgnored() {
        let days = weighIns([("2027-01-02", 98.0), ("2027-01-04", 93.0), ("2027-01-18", 92.2)])
        #expect(Stats.firstWeighIn(days, from: "2027-01-04")?.weight == 93.0)
        #expect(Stats.trend(days, asOf: "2027-01-18", plan: People.planA()) == .onTrack)
    }

    @Test func legacyTrendKeepsTheFixedBand() {
        var n = PlanNumbers.placeholders
        n.startKey = "2027-01-04"
        let days = weighIns([("2027-01-04", 90.0), ("2027-01-18", 89.3)])  // exactly 0.35 kg a week
        #expect(Stats.trend(days, asOf: "2027-01-18", plan: .legacy(n)) == .onTrack)
    }

    @Test func dietBreakFromTheAverageGoingIntoEachDeload() {
        let plan = People.planA()   // deloads in weeks 13 (from 2027-03-29) and 26 (from 2027-06-28)
        #expect(Stats.kcalTarget([:], "2027-03-31", plan: plan).value == 2530)
        let before13 = weighIns([("2027-03-24", 88.2), ("2027-03-27", 87.8)])
        #expect(Stats.kcalTarget(before13, "2027-03-31", plan: plan).value == 2540)
        #expect(Stats.kcalTarget(weighIns([("2027-06-25", 84.0)]), "2027-06-30", plan: plan).value == 2480)
        let note = Stats.kcalTarget(before13, "2027-03-31", plan: plan).note
        #expect(note == "Diet-break week: eat at maintenance, about \(fmt(2540)) kcal.")
    }

    @Test func reducedAndPlainTargets() {
        let plan = People.planA()
        let plain = Stats.kcalTarget([:], "2027-03-22", plan: plan)
        #expect(plain.value == 2110 && plain.note == nil)
        let low = Stats.kcalTarget(weighIns([("2027-03-22", 86.4)]), "2027-03-22", plan: plan)
        #expect(low.value == 2020)
        #expect(low.note == "Target is now \(fmt(2020)) kcal because your 7-day average is \(fmt1(86.5)) kg or less.")
    }

    @Test func legacyDietBreakUsesTheStoredNumber() {
        var n = PlanNumbers.placeholders
        n.startKey = "2027-01-04"
        #expect(Stats.kcalTarget([:], "2027-03-31", plan: .legacy(n)).value == n.dietBreakKcal)
        #expect(Stats.kcalTarget([:], "2027-06-30", plan: .legacy(n)).value == n.kcal)   // week 26: no deload
    }

    @Test func slowWeeksSuggestEatingLess() {
        let slow = weighIns([("2027-01-06", 92.0), ("2027-01-13", 91.9), ("2027-01-20", 91.8), ("2027-01-27", 91.7)])
        #expect(Stats.adjustment(slow, asOf: "2027-02-01", plan: People.planA()) == .eatLess(target: 2010))
        #expect(Stats.adjustment(slow, asOf: "2027-01-31", plan: People.planA()) == nil)   // week 4
    }

    /// Slow weeks 1 to 4 ending on a 7-day average of 86.4 kg on 2027-02-01, at or below planA’s 86.5 kg.
    var slowAtTheReducedWeight: [String: DayLog] {
        weighIns([("2027-01-06", 86.7), ("2027-01-13", 86.6), ("2027-01-20", 86.5), ("2027-01-27", 86.4)])
    }

    @Test func theSuggestionStartsFromTheReducedTargetWhenItIsInUse() {
        let plan = People.planA()   // kcal 2110, reduced 2020
        #expect(Stats.rollingAvg(slowAtTheReducedWeight, "2027-02-01") == 86.4)
        #expect(Stats.kcalTarget(slowAtTheReducedWeight, "2027-02-01", plan: plan).value == 2020)
        #expect(Stats.adjustment(slowAtTheReducedWeight, asOf: "2027-02-01", plan: plan) == .eatLess(target: 1920))
    }

    @Test func theFloorIsCheckedAgainstTheTargetInUse() {
        var plan = People.planA()   // a man: the floor is 1,500
        plan.numbers.kcal = 1700
        plan.numbers.reducedKcal = 1550
        // Reduced target in use: 1,550 − 100 is under the floor.
        #expect(Stats.adjustment(slowAtTheReducedWeight, asOf: "2027-02-01", plan: plan) == .moreSteps)
        // Above the reduced weight the daily target is in use: 1,700 − 100 is fine.
        let heavier = weighIns([("2027-01-06", 88.7), ("2027-01-13", 88.6), ("2027-01-20", 88.5), ("2027-01-27", 88.4)])
        #expect(Stats.adjustment(heavier, asOf: "2027-02-01", plan: plan) == .eatLess(target: 1600))
    }

    @Test func atTheFloorItSuggestsSteps() {
        let slow = weighIns([("2027-01-06", 62.0), ("2027-01-13", 61.9), ("2027-01-20", 61.8), ("2027-01-27", 61.7)])
        #expect(Stats.adjustment(slow, asOf: "2027-02-01", plan: People.planB()) == .moreSteps)
    }

    @Test func fastWeeksSuggestEatingMore() {
        let fast = weighIns([("2027-01-13", 92.0), ("2027-01-20", 90.8), ("2027-01-27", 89.6)])
        #expect(Stats.adjustment(fast, asOf: "2027-02-01", plan: People.planA()) == .eatMore(target: 2210))
    }

    func monday(ofWeek week: Int) -> String { DayKit.add("2027-01-04", days: 7 * (week - 1)) }

    /// Weighed each Wednesday from week 1 to week 10, 0.1 kg less each week: slow every week.
    var tenSlowWeeks: [String: DayLog] {
        weighIns((1...10).map { (DayKit.add("2027-01-06", days: 7 * ($0 - 1)), 92.0 - 0.1 * Double($0)) })
    }

    @Test func afterASaveTheNextSuggestionWaitsForFourWeeksAfterIt() {
        let plan = People.planA()
        let slow = tenSlowWeeks
        for week in 6...11 {
            #expect(Stats.adjustment(slow, asOf: monday(ofWeek: week), plan: plan) != nil, "week \(week)")
        }
        // Saved in week 6: nothing in weeks 6 to 10, and a suggestion can appear again in week 11.
        for week in 6...10 {
            #expect(Stats.adjustment(slow, asOf: monday(ofWeek: week), plan: plan, acceptedWeek: 6) == nil, "week \(week)")
        }
        #expect(Stats.adjustment(slow, asOf: monday(ofWeek: 11), plan: plan, acceptedWeek: 6) != nil)
    }

    @Test func noEatLessOrStepsAtOrBelowTheGoal() {
        let plan = People.planA()   // goal 80 kg
        let atGoal = weighIns([("2027-01-06", 80.3), ("2027-01-13", 80.2), ("2027-01-20", 80.1), ("2027-01-27", 80.0)])
        #expect(Stats.adjustment(atGoal, asOf: "2027-02-01", plan: plan) == nil)
        let justAbove = weighIns([("2027-01-06", 80.4), ("2027-01-13", 80.3), ("2027-01-20", 80.2), ("2027-01-27", 80.1)])
        #expect(Stats.adjustment(justAbove, asOf: "2027-02-01", plan: plan) == .eatLess(target: 1920))
        // At the floor it would be more steps; none at the goal either.
        let atGoalB = weighIns([("2027-01-06", 57.3), ("2027-01-13", 57.2), ("2027-01-20", 57.1), ("2027-01-27", 57.0)])
        #expect(Stats.adjustment(atGoalB, asOf: "2027-02-01", plan: People.planB()) == nil)   // goal 57 kg
        // Eating more is still suggested.
        let fastToGoal = weighIns([("2027-01-13", 82.5), ("2027-01-20", 81.3), ("2027-01-27", 80.0)])
        #expect(Stats.adjustment(fastToGoal, asOf: "2027-02-01", plan: plan) == .eatMore(target: 2120))
    }

    @Test func noEatLessOrStepsPastThePlansLastWeek() {
        var plan = People.planA()
        plan.setup?.timeline.weeks = 31   // deloads in weeks 13 and 26
        // Weighed each Wednesday of weeks 27 to 31, 0.1 kg less each week.
        let slow = weighIns((27...31).map { (DayKit.add(monday(ofWeek: $0), days: 2), 85.0 - 0.1 * Double($0 - 27)) })
        #expect(Stats.adjustment(slow, asOf: monday(ofWeek: 31), plan: plan) == .eatLess(target: 1920))   // the last week
        #expect(Stats.adjustment(slow, asOf: monday(ofWeek: 32), plan: plan) == nil)   // past it
        // Eating more is still suggested.
        let fast = weighIns((29...31).map { (DayKit.add(monday(ofWeek: $0), days: 2), 86.0 - 1.2 * Double($0 - 29)) })
        #expect(Stats.adjustment(fast, asOf: monday(ofWeek: 32), plan: plan) == .eatMore(target: 2120))
    }

    @Test func noSuggestionWhenAStreakBreaksAWeekIsMissingOrADeloadIsInside() {
        let plan = People.planA()
        let broken = weighIns([("2027-01-06", 92.0), ("2027-01-13", 91.9), ("2027-01-20", 91.4), ("2027-01-27", 91.3)])
        #expect(Stats.adjustment(broken, asOf: "2027-02-01", plan: plan) == nil)
        let gap = weighIns([("2027-01-06", 92.0), ("2027-01-13", 91.9), ("2027-01-27", 91.7)])
        #expect(Stats.adjustment(gap, asOf: "2027-02-01", plan: plan) == nil)
        let deload = weighIns([("2027-03-17", 88.0), ("2027-03-24", 87.9), ("2027-03-31", 87.8), ("2027-04-07", 87.7)])
        #expect(Stats.adjustment(deload, asOf: "2027-04-12", plan: plan) == nil)
        #expect(Stats.adjustment(broken, asOf: "2027-02-01", plan: .legacy(.placeholders)) == nil)
    }
}
