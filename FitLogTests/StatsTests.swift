import Testing
import Foundation
@testable import FitLog

struct StatsTests {
    /// The legacy plan started on the dates these tests use, so 2026-12-28 is week 1.
    let plan = People.legacy(start: "2026-12-28")

    func day(_ key: String, weight: Double? = nil, meal: String? = nil, done: Bool = false, session: String? = nil) -> DayLog {
        var d = DayLog(date: key)
        d.weight = weight
        if let meal { d.meals["breakfast"] = MealEntry(opt: meal) }
        d.workout.done = done
        d.workout.session = session
        return d
    }

    func log(_ ds: [DayLog]) -> [String: DayLog] {
        Dictionary(uniqueKeysWithValues: ds.map { ($0.date, $0) })
    }

    @Test func planStartsMondayAndWeeksRunMondayToSunday() {
        #expect(Plan.startKey == "2026-12-28")
        #expect(DayKit.calendar.component(.weekday, from: DayKit.dateFor(Plan.startKey)) == 2) // Monday
        #expect(Copy.foodHeadline("2026-12-28", today: "2026-12-28", startKey: Plan.startKey) == "Day 1. Fuel up!")
        #expect(DayKit.week("2027-01-03") == 1)   // Sunday ends week 1
        #expect(DayKit.week("2027-01-04") == 2)   // Monday starts week 2
        #expect(plan.plannedSession(Plan.startKey) == "lowerA")
        #expect(plan.plannedSession("2027-01-03") == "rest")
    }

    @Test func daysLoggedCountsOnlyDaysWithAMeal() {
        let days = log([
            day("2026-12-27", meal: "A"),   // before Day 1
            day("2026-12-28", meal: "B"),
            day("2026-12-29", meal: "skip"),
            day("2026-12-30"),
            day("2026-12-31", meal: "C")
        ])
        #expect(Stats.daysLogged(days, through: "2026-12-31") == 2)
        #expect(Stats.daysLogged(days, through: "2026-12-28") == 1)
    }

    @Test func workoutsDoneCountsLiftSessionsOnly() {
        let days = log([
            day("2026-12-28", done: true),                    // Monday, lowerA
            day("2026-12-30", done: true),                    // Wednesday, walk
            day("2026-12-31", done: true, session: "upperA")  // Thursday switched to a lift
        ])
        #expect(Stats.workoutsDone(days, through: "2026-12-31", plan: plan) == 2)
    }

    @Test func workoutsDoneUsesTheRecordedSession() {
        // A Monday, lowerA on the plan, recorded as a walk day.
        let walk = DayTraining.stamped(day("2026-12-28", done: true, session: "walk"), plan: plan)
        #expect(walk.workout.exercises == [])
        #expect(Stats.workoutsDone(log([walk]), through: "2026-12-28", plan: plan) == 0)
        // A Wednesday, walk on the plan, recorded as Upper A before the plan changed.
        var lift = day("2026-12-30", done: true, session: "upperA")
        lift.workout.exercises = [LoggedExercise(id: "dbbench", sets: 2, reps: "8-10", rest: "Rest 2 min", slot: nil)]
        #expect(Stats.workoutsDone(log([lift]), through: "2026-12-30", plan: People.planB(start: "2026-12-28")) == 1)
    }

    @Test func exercisesDoneUsesPlannedSetsForTheWeek() {
        var monday = day("2026-12-28") // lowerA, week 1: 2 sets each
        monday.workout.sets["gsq"] = [SetEntry(r: 8), SetEntry(r: 8)]
        monday.workout.sets["drdl"] = [SetEntry(r: 10)]
        let result = Stats.exercisesDone(monday, plan: plan)
        #expect(result.done == 1)
        #expect(result.total == 6)
        let rest = Stats.exercisesDone(day("2026-12-27"), plan: plan)
        #expect(rest.done == 0 && rest.total == 0)
    }

    @Test func exercisesDoneFollowsTheRecord() {
        var monday = day("2027-01-25")   // week 5 would plan 3 sets of six exercises
        monday.workout.session = "lowerA"
        monday.workout.exercises = [LoggedExercise(id: "gsq", sets: 2, reps: "8-10", rest: "Rest 2 min", slot: "lowerA-1"),
                                    LoggedExercise(id: "zz-new", sets: 1, reps: "8", rest: "Rest 60 sec", slot: nil)]
        monday.workout.sets["gsq"] = [SetEntry(r: 8), SetEntry(r: 8)]
        let result = Stats.exercisesDone(monday, plan: plan)
        #expect(result.done == 1 && result.total == 2)
    }

    @Test func trendIsEarlyWithoutEnoughData() {
        #expect(Stats.trend(log([day("2027-01-11")]), asOf: "2027-01-11", plan: .signedOut) == .early)
        let days = log([day("2026-12-28", weight: 90), day("2027-01-10", weight: 89)])
        #expect(Stats.trend(days, asOf: "2027-01-10", plan: .signedOut) == .early) // 13 days
    }

    @Test func trendBoundaries() {
        func trend(_ value: Double) -> Trend {
            Stats.trend(log([day("2026-12-28", weight: 90.0), day("2027-01-11", weight: value)]), asOf: "2027-01-11", plan: .signedOut)
        }
        #expect(trend(89.3) == .onTrack) // exactly 0.35 kg a week
        #expect(trend(89.0) == .onTrack) // exactly 0.5 kg a week
        #expect(trend(89.4) == .behind)
        #expect(trend(88.9) == .ahead)
    }

    @Test func weightProgressHandlesGainAndGoal() throws {
        func progress(_ value: Double) -> WeightProgress? {
            Stats.weightProgress(log([day("2026-12-28", weight: 90.0), day("2027-01-11", weight: value)]), asOf: "2027-01-11", plan: .signedOut)
        }
        let p = try #require(progress(89.6))
        #expect(abs(p.total - (90 - PersonalPlan.signedOut.numbers.goalWeight)) < 1e-9)
        #expect(abs(p.lost - 0.4) < 1e-9)
        #expect(abs(p.toGo - (89.6 - PersonalPlan.signedOut.numbers.goalWeight)) < 1e-9)
        #expect(abs(try #require(progress(90.3)).lost + 0.3) < 1e-9)
        #expect(try #require(progress(PersonalPlan.signedOut.numbers.goalWeight - 0.2)).toGo <= 0)
        let before = Stats.weightProgress(log([day("2027-01-11", weight: 90)]), asOf: "2027-01-06", plan: .signedOut)
        #expect(before == nil)
    }

    @Test func waterTapRules() {
        #expect(Stats.waterAfterTap(glass: 6, current: 0) == 6)
        #expect(Stats.waterAfterTap(glass: 6, current: 6) == 5)
        #expect(Stats.waterAfterTap(glass: 3, current: 6) == 3)
        #expect(Stats.waterAfterTap(glass: 10, current: 10) == 9)
        #expect(Stats.waterAfterTap(glass: 10, current: 12) == 10)
        #expect(Stats.waterAfterTap(glass: 4, current: 12) == 4)
        #expect(Stats.waterAfterTap(glass: 1, current: 1) == 0)
    }

    @Test func trainingHeadlinesMatchTheSpec() {
        #expect(Copy.trainingHeadline("lowerA") == "Lower A. Squat day!")
        #expect(Copy.trainingHeadline("upperA") == "Upper A. Push and pull!")
        #expect(Copy.trainingHeadline("lowerB") == "Lower B. Glute day!")
        #expect(Copy.trainingHeadline("upperB") == "Upper B. Pull-down day!")
        #expect(Copy.trainingHeadline("walk") == "Walk and stretch day")
        #expect(Copy.trainingHeadline("cardio") == "Cardio day. Get moving!")
        #expect(Copy.trainingHeadline("rest") == "Rest day. Recharge.")
        #expect(Copy.trainingHeadline("fullB") == "Full body B. Hinge and press!")
    }

    @Test func trendHeadlinesMatchTheSpec() {
        #expect(Copy.trendHeadline(.early) == "Keep logging 💪")
        #expect(Copy.trendHeadline(.behind) == "Keep going. Small steps add up.")
        #expect(Copy.trendHeadline(.onTrack) == "You’re on track 🚀")
        #expect(Copy.trendHeadline(.ahead) == "Ahead of plan. Make sure you eat enough.")
    }

    @Test func setCountsByPhase() {
        #expect(DayKit.setCount(3, index: 0, phase: .learn) == 2)
        #expect(DayKit.setCount(3, index: 0, phase: .deload) == 2)
        #expect(DayKit.setCount(4, index: 1, phase: .deload) == 2)
        #expect(DayKit.setCount(1, index: 0, phase: .deload) == 1)
        #expect(DayKit.setCount(3, index: 0, phase: .push) == 4)
        #expect(DayKit.setCount(3, index: 1, phase: .push) == 3)
        #expect(DayKit.setCount(3, index: 0, phase: .build) == 3)
    }

    @Test func phaseNames() {
        let expected = [1: "Learn", 2: "Learn", 3: "Build", 12: "Build", 13: "Deload", 14: "Push", 26: "Push"]
        for (week, name) in expected { #expect(Copy.phaseName(PhaseRules.legacy.phase(week)) == name, "week \(week)") }
    }

    @Test func shortMealNames() {
        for slot in legacyMealSlots {
            for o in slot.options {
                #expect(!o.short.isEmpty && o.short.count <= 16, "\(slot.id) \(o.id): \(o.short)")
            }
        }
        #expect(legacyMealSlots[0].options[0].short == "Moong dal chilla")
    }

    // Review fix: a week without weighing in kept progress, using the average at the last weigh-in.
    @Test func weightProgressSurvivesAWeekWithoutWeighing() throws {
        let days = log([day("2026-12-28", weight: 90.0), day("2027-01-11", weight: 89.0)])
        let p = try #require(Stats.weightProgress(days, asOf: "2027-01-26", plan: .signedOut))
        #expect(abs(p.lost - 1.0) < 1e-9)
        #expect(Stats.latestAvg(days, asOf: "2027-01-26") == 89.0)
        #expect(Stats.latestAvg(days, asOf: "2026-12-26") == nil)
    }

    // Review fix: a gain that rounds to 0.0 kg is not shown as a gain.
    @Test func tinyGainsDoNotCountAsGained() {
        #expect(WeightProgress(total: 20, lost: -0.033, toGo: 20.033).gained == false)
        #expect(WeightProgress(total: 20, lost: -0.2, toGo: 20.2).gained == true)
        #expect(WeightProgress(total: 20, lost: 0.5, toGo: 19.5).gained == false)
    }

    // Body headline shows "−0.4 this week", without a second "kg".
    @Test func signedNumbers() {
        #expect(signed1(-0.4) == "−0.4")
        #expect(signed1(0.5) == "+0.5")
        #expect(signed1(0.02) == "0")
        #expect(signedKg(-0.4) == "−0.4 kg")
    }
}
