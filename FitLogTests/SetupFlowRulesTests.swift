import Foundation
import Testing
@testable import FitLog

struct SetupFlowRulesTests {
    @Test func stepsRunInOrderAndBuildTheirPath() {
        #expect(SetupStep.about.next == .goal)
        #expect(SetupStep.goal.next == .training)
        #expect(SetupStep.food.next == .review)
        #expect(SetupStep.review.next == .review)
        #expect(SetupStep.about.path == [])
        #expect(SetupStep.training.path == [.goal, .training])
        #expect(SetupStep.review.path == [.goal, .training, .food, .review])
    }

    @Test func resumeStopsAtTheFirstMissingAnswer() {
        let training = People.training(days: 3)
        var noDiet = People.food
        noDiet.diet = nil
        #expect(SetupDraft().resumeStep == .about)
        #expect(SetupDraft(step: .goal).resumeStep == .about)
        #expect(SetupDraft(step: .training, about: People.a, goalWeight: 80).resumeStep == .training)
        #expect(SetupDraft(step: .review, about: People.a, goalWeight: 80).resumeStep == .training)
        #expect(SetupDraft(step: .review, about: People.a, goalWeight: 80, training: training, food: noDiet)
            .resumeStep == .food)
        #expect(SetupDraft(step: .review, about: People.a, goalWeight: 80, training: training, food: People.food)
            .resumeStep == .review)
        // A saved step before the furthest reachable screen is kept.
        #expect(SetupDraft(step: .goal, about: People.a, goalWeight: 80, training: training, food: People.food)
            .resumeStep == .goal)
    }

    @Test func aboutNeedsEveryFieldAndBoundsTheAge() {
        #expect(SetupFlowRules.about(sex: nil, age: 33, heightCm: 180, weightKg: 93, dailyLife: .sitting) == nil)
        #expect(SetupFlowRules.about(sex: .male, age: nil, heightCm: 180, weightKg: 93, dailyLife: .sitting) == nil)
        #expect(SetupFlowRules.about(sex: .male, age: 33, heightCm: nil, weightKg: 93, dailyLife: .sitting) == nil)
        #expect(SetupFlowRules.about(sex: .male, age: 33, heightCm: 180, weightKg: nil, dailyLife: .sitting) == nil)
        #expect(SetupFlowRules.about(sex: .male, age: 33, heightCm: 180, weightKg: 93, dailyLife: nil) == nil)
        #expect(SetupFlowRules.about(sex: .male, age: 33, heightCm: 180, weightKg: 93, dailyLife: .sitting) == People.a)
        #expect(SetupFlowRules.about(sex: .male, age: 33.9, heightCm: 180, weightKg: 93, dailyLife: .sitting)?.age == 33)
        // A huge typed age must not trap when it becomes an Int; it still fails the age check.
        let huge = SetupFlowRules.about(sex: .male, age: 1e20, heightCm: 180, weightKg: 93, dailyLife: .sitting)
        #expect(huge?.age == 200)
        #expect(huge.flatMap { SetupFlowRules.problem($0, pregnant: false) } == .ageRange)
    }

    @Test func pregnancyOnlyCountsForWomen() {
        #expect(SetupFlowRules.problem(People.b, pregnant: false) == nil)
        #expect(SetupFlowRules.problem(People.b, pregnant: true) == .pregnant)
        #expect(SetupFlowRules.problem(People.a, pregnant: true) == nil)
        #expect(SetupFlowRules.problem(People.d, pregnant: false) == .lowBMI)
    }

    @Test func weightPrefillsFromTheDraftElseTheHintRounded() {
        var typed = People.a
        typed.weightKg = 85
        // A resumed setup shows the weight typed in, not the log’s average.
        #expect(SetupFlowRules.prefillWeight(hint: 90, draft: typed) == 85)
        #expect(SetupFlowRules.prefillWeight(hint: 90, draft: nil) == 90)
        #expect(SetupFlowRules.prefillWeight(hint: 91.2857, draft: nil) == 91.3)
        #expect(SetupFlowRules.prefillWeight(hint: nil, draft: People.a) == 93)
        #expect(SetupFlowRules.prefillWeight(hint: nil, draft: nil) == nil)
    }

    @Test func goalStartsFromTheDraftOnlyWhenItIsInRange() {
        #expect(SetupFlowRules.initialGoal(85, about: People.a) == 85)
        #expect(SetupFlowRules.initialGoal(93, about: People.a) == 80)   // not 1 kg below today
        #expect(SetupFlowRules.initialGoal(59, about: People.a) == 80)   // below BMI 18.5
        #expect(SetupFlowRules.initialGoal(nil, about: People.a) == 80)
    }

    @Test func goalPreviewOnTheMainExample() {
        let p = GoalPreview(about: People.a, goal: 80, trainingDays: 2, startKey: "2027-01-04")
        #expect(p.range == 60...92)
        #expect(p.inRange)
        #expect(abs(p.pace - 0.450568) < 1e-4)
        #expect(p.weeks == 29)
        #expect(p.endKey == "2027-07-25")
        #expect(!p.tooFar)
    }

    @Test func goalPreviewUsesTheTrainingDays() {
        let two = GoalPreview(about: People.a, goal: 80, trainingDays: 2, startKey: "2027-01-04")
        let five = GoalPreview(about: People.a, goal: 80, trainingDays: 5, startKey: "2027-01-04")
        #expect(abs(five.pace - 0.452045) < 1e-4)
        #expect(abs(two.pace - five.pace) > 1e-3)
    }

    @Test func goalPreviewPastAYearOffersTheWeightReachableIn52Weeks() {
        let p = GoalPreview(about: People.a, goal: 60, trainingDays: 2, startKey: "2027-01-04")
        #expect(p.inRange)
        #expect(p.tooFar)
        #expect(p.weeks == 52)
        #expect(p.reachable == 70)
        #expect(p.endKey == DayKit.add("2027-01-04", days: 7 * 52 - 1))
        let fixed = GoalPreview(about: People.a, goal: p.reachable, trainingDays: 2, startKey: "2027-01-04")
        #expect(!fixed.tooFar && fixed.inRange)
    }

    @Test func goalPreviewNeverTrapsOnAHugeTypedGoal() {
        for goal in [1e20, -1e20] {
            let p = GoalPreview(about: People.a, goal: goal, trainingDays: 2, startKey: "2027-01-04")
            #expect(!p.inRange, "\(goal)")
        }
    }

    @Test func goalOutsideTheRangeOrMissingIsFlagged() {
        #expect(!GoalPreview(about: People.a, goal: 59, trainingDays: 2, startKey: "2027-01-04").inRange)
        #expect(!GoalPreview(about: People.a, goal: 92.5, trainingDays: 2, startKey: "2027-01-04").inRange)
        #expect(!GoalPreview(about: People.a, goal: nil, trainingDays: 2, startKey: "2027-01-04").inRange)
    }

    @Test func newFoodAnswersUseTheSetupDefaults() {
        let f = SetupFlowRules.newFood
        #expect(f.diet == nil)
        #expect(f.skill == .comfortable && f.cookMinutes == 30 && f.budget == .moderate && !f.snack)
    }

    @Test func toggledKeepsTheChoiceOrder() {
        let order = Allergy.allCases
        #expect(SetupFlowRules.toggled([], .soy, in: order) == [.soy])
        #expect(SetupFlowRules.toggled([.soy], .peanuts, in: order) == [.peanuts, .soy])
        #expect(SetupFlowRules.toggled([.peanuts, .soy], .peanuts, in: order) == [.soy])
        #expect(SetupFlowRules.toggled([5, 1], 3, in: Array(1...7)) == [1, 3, 5])
    }

    @Test func startChoicesKeepTheOpeningKey() {
        #expect(SetupFlowRules.startChoices(["2027-01-04", "2027-01-11"], keeping: "2027-01-11")
            == ["2027-01-04", "2027-01-11"])
        #expect(SetupFlowRules.startChoices(["2027-01-04"], keeping: "2026-12-28") == ["2026-12-28", "2027-01-04"])
    }

    @Test func reviewPlanKeepsAdjustedNumbersButTheComputedDietBreakAndTheStart() {
        let answers = People.answers(People.a, days: 4, goal: 80)
        let base = PlanRules.makePlan(answers, startKey: "2027-01-11")
        #expect(SetupFlowRules.reviewPlan(answers, startKey: "2027-01-11", adjusted: nil) == base)
        var edited = base.numbers
        edited.kcal = 2000
        edited.dietBreakKcal = 1234
        edited.startKey = "2027-01-04"
        let plan = SetupFlowRules.reviewPlan(answers, startKey: "2027-01-11", adjusted: edited)
        #expect(plan.numbers.kcal == 2000)
        #expect(plan.numbers.dietBreakKcal == base.numbers.dietBreakKcal)
        #expect(plan.numbers.startKey == "2027-01-11")
        #expect(plan.setup == base.setup)
    }

    @Test func adjustNumbersLeavesOutTheDietBreakOnlyForAPersonalPlan() {
        #expect(SetupFlowRules.adjustFields(.signedOut) == PlanField.allCases)
        let personal = SetupFlowRules.adjustFields(People.planA())
        #expect(!personal.contains(.dietBreakKcal))
        #expect(personal.count == PlanField.allCases.count - 1)
    }

    @Test func eachNewPlanRunCarriesItsStartAndIsItsOwnItem() {
        let start = SetupStart(draft: SetupDraft(step: .about, about: People.a), startChoices: ["2027-03-08"],
                               defaultStart: "2027-03-08", weightHint: 91)
        let first = NewPlanRun(start: start)
        let second = NewPlanRun(start: start)
        #expect(first.start == start)
        // A new id each tap, so the cover opens a fresh flow rather than reusing the last one.
        #expect(first.id != second.id)
    }
}
