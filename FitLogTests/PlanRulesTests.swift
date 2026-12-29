import Testing
import Foundation
@testable import FitLog

struct PlanRulesTests {
    func close(_ x: Double, _ y: Double, _ tol: Double = 1e-4) -> Bool { abs(x - y) < tol }

    @Test func formulasOnTheMainExample() {
        let a = People.a
        #expect(PlanRules.restingBurn(a) == 1895)
        #expect(PlanRules.activityFactor(.sitting, trainingDays: 4) == 1.375)
        let m = PlanRules.maintenance(a, trainingDays: 4)
        #expect(close(m, 2605.625))
        #expect(PlanRules.targetKcal(maintenance: m, sex: .male) == 2110)
        let mac = PlanRules.macros(kcal: 2110, goalWeight: 80)
        #expect(mac.protein == 144 && mac.fat == 59 && mac.carbs == 251)
        #expect(close(PlanRules.pace(maintenance: m, target: 2110), 0.450568))
        #expect(PlanRules.suggestedGoal(a) == 80)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: 80, pace: 0.450568) == 29)
    }

    @Test func activityMapping() {
        #expect(PlanRules.activityFactor(.sitting, trainingDays: 2) == 1.375)
        #expect(PlanRules.activityFactor(.sitting, trainingDays: 5) == 1.55)
        #expect(PlanRules.activityFactor(.someOnFeet, trainingDays: 4) == 1.55)
        #expect(PlanRules.activityFactor(.mostlyOnFeet, trainingDays: 5) == 1.725)
        #expect(PlanRules.activityFactor(.physicalWork, trainingDays: 3) == 1.725)
    }

    @Test func floorCapAndProteinCeiling() {
        let b = PlanRules.maintenance(People.b, trainingDays: 2)
        #expect(PlanRules.targetKcal(maintenance: b, sex: .female) == 1200)          // the floor
        let g = PlanRules.maintenance(People.g, trainingDays: 2)
        #expect(close(g, 1875.5))
        #expect(PlanRules.targetKcal(maintenance: g, sex: .female) == 1410)          // 75% of maintenance
        #expect(PlanRules.macros(kcal: 1380, goalWeight: 68).protein == 121)         // ceiling, not 122
        #expect(PlanRules.floor(.male) == 1500 && PlanRules.floor(.female) == 1200)
    }

    @Test func goalSuggestionAboveAndBelowBMI23() {
        #expect(PlanRules.suggestedGoal(People.a) == 80)   // 15% cap beats BMI 23
        #expect(PlanRules.suggestedGoal(People.e) == 68)   // 5% below
        #expect(PlanRules.goalRange(People.a) == 60...92)
    }

    @Test func planLengthClamps() {
        #expect(PlanRules.weeksNeeded(weightKg: 93, goal: 60, pace: 0.450568) == 74)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: 60, pace: 0.450568) == 52)
        #expect(PlanRules.reachableIn52Weeks(weightKg: 93, pace: 0.450568) == 70)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: 92, pace: 0.450568) == 8)
    }

    @Test func weeksNeededNeverTrapsOnHugeNumbers() {
        // A goal far above today's weight counts as done, like any goal above it.
        #expect(PlanRules.weeksNeeded(weightKg: 93, goal: 1e20, pace: 0.450568) == 1)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: 1e20, pace: 0.450568) == 8)
        // A goal far below is more than a year away.
        #expect(PlanRules.weeksNeeded(weightKg: 93, goal: -1e20, pace: 0.450568) > 52)
        #expect(PlanRules.planWeeks(weightKg: 93, goal: -1e20, pace: 0.450568) == 52)
        // So is any goal at a pace too small to divide by.
        #expect(PlanRules.weeksNeeded(weightKg: 93, goal: 60, pace: Double.leastNonzeroMagnitude) > 52)
    }

    @Test func eligibility() {
        #expect(PlanRules.problem(People.a, pregnant: false) == nil)
        #expect(PlanRules.problem(People.about(.male, 17, 180, 93), pregnant: false) == .under18)
        #expect(PlanRules.problem(People.about(.male, 81, 180, 93), pregnant: false) == .ageRange)
        #expect(PlanRules.problem(People.b, pregnant: true) == .pregnant)
        #expect(PlanRules.problem(People.d, pregnant: false) == .lowBMI)
        #expect(PlanRules.problem(People.c, pregnant: false) == .noRoom)
        #expect(PlanRules.problem(People.b, pregnant: false) == nil)
        #expect(SetupProblem.noRoom.isIneligible && !SetupProblem.ageRange.isIneligible)
        #expect(SetupProblem.lowBMI.message == "FitLog makes fat-loss plans, and losing more at your weight isn’t advised.")
    }

    @Test func makePlanFillsNumbersAndTimeline() throws {
        let plan = People.planA()
        let n = plan.numbers
        #expect(n.startKey == "2027-01-04")
        #expect(n.kcal == 2110 && n.protein == 144 && n.carbs == 251 && n.fat == 59 && n.goalWeight == 80)
        #expect(n.reducedKcalWeight == 86.5 && n.reducedKcal == 2020)
        #expect(n.dietBreakKcal == 2530)
        let t = try #require(plan.setup?.timeline)
        #expect(t.startWeight == 93 && t.weeks == 29 && close(t.pace, 0.450568))
        #expect(plan.setup?.version == 1)
    }

    @Test func extremeAnswersStayInsideEveryRange() {
        let plan = PlanRules.makePlan(People.answers(People.h, days: 5, goal: 213), startKey: "2027-01-04")
        #expect(plan.numbers == plan.numbers.sanitized())
        #expect(plan.numbers.kcal == 5000 && plan.numbers.protein == 300)
        for f in PlanField.allCases { #expect(f.range.contains(plan.numbers[f]), "\(f)") }
    }

    @Test func dietBreakFromTheWeightGoingIn() throws {
        let setup = try #require(People.planA().setup)
        #expect(PlanRules.dietBreakKcal(setup, weightKg: 88.0) == 2540)
        #expect(PlanRules.dietBreakKcal(setup, weightKg: 84.0) == 2480)
        #expect(close(try #require(PlanRules.expectedWeight(People.planA(), atStartOfWeek: 13)), 87.5932))
        #expect(PlanRules.expectedWeight(.legacy(.placeholders), atStartOfWeek: 13) == nil)
    }

    @Test func withKcalRecomputesMacros() {
        let n = PlanRules.withKcal(People.planA().numbers, kcal: 2210)
        #expect(n.kcal == 2210 && n.protein == 144 && n.fat == 61 && n.carbs == 271)
    }

    @Test func milestonesEveryFourWeeksThenTheGoal() {
        let plan = People.planA()
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-01-01") == Milestone(weight: 91.2, dateKey: "2027-01-31"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-01-31") == Milestone(weight: 91.2, dateKey: "2027-01-31"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-02-01") == Milestone(weight: 89.4, dateKey: "2027-02-28"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-07-20") == Milestone(weight: 80, dateKey: "2027-07-25"))
        #expect(PlanRules.nextMilestone(plan, asOf: "2027-07-26") == nil)
        #expect(PlanRules.nextMilestone(.legacy(.placeholders), asOf: "2027-01-01") == nil)
    }
}
