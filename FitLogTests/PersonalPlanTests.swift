import Testing
import Foundation
@testable import FitLog

struct PersonalPlanTests {
    func setup(weeks: Int, pace: Double = 0.45, experience: Experience = .new) -> PlanSetup {
        PlanSetup(version: 1, answers: People.answers(People.a, days: 4, goal: 80, experience: experience),
                  timeline: PlanTimeline(startWeight: 93, pace: pace, weeks: weeks))
    }

    @Test func phasesForABeginnerWithDeloadsEvery13Weeks() {
        let r = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29), training: nil, meals: nil).phases
        let expected: [Int: Phase] = [1: .learn, 2: .learn, 3: .build, 12: .build, 13: .deload,
                                      14: .push, 25: .push, 26: .deload, 27: .push, 29: .push]
        for (w, p) in expected { #expect(r.phase(w) == p, "week \(w)") }
    }

    @Test func experiencedSkipsLearn() {
        let r = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29, experience: .experienced), training: nil, meals: nil).phases
        #expect(r.phase(1) == .build)
        #expect(r.phase(2) == .build)
    }

    @Test func noDeloadInThePlansLastWeekOrAfterIt() {
        #expect(PhaseRules(weeks: 26, learns: true, isLegacy: false).phase(26) == .push)
        #expect(PhaseRules(weeks: 13, learns: true, isLegacy: false).phase(13) == .build)
        #expect(PhaseRules(weeks: 10, learns: true, isLegacy: false).phase(13) == .build)
        #expect(PhaseRules(weeks: 10, learns: true, isLegacy: false).phase(14) == .push)
    }

    @Test func noDeloadBeforeThePlanStarts() {
        let r = PhaseRules(weeks: 29, learns: false, isLegacy: false)
        #expect(r.phase(0) == .build)
        #expect(r.phase(-13) == .build)
        #expect(!r.isDeload(0))
        #expect(!r.isDeload(-13))
        #expect(r.phase(13) == .deload)
    }

    @Test func legacyPhasesMatchToday() {
        let r = PersonalPlan.legacy(.placeholders).phases
        #expect(r == .legacy)
        let expected: [Int: Phase] = [1: .learn, 2: .learn, 3: .build, 12: .build, 13: .deload, 14: .push, 26: .push, 39: .push]
        for (w, p) in expected { #expect(r.phase(w) == p, "week \(w)") }
    }

    @Test func legacyAndPersonalPlanValues() {
        let legacy = PersonalPlan.legacy(.placeholders)
        #expect(legacy.isLegacy && legacy.weeks == 26 && legacy.trendBand == 0.35...0.5)
        let personal = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29, pace: 0.5), training: nil, meals: nil)
        #expect(!personal.isLegacy && personal.weeks == 29)
        #expect(abs(personal.trendBand.lowerBound - 0.4) < 1e-9 && abs(personal.trendBand.upperBound - 0.6) < 1e-9)
        #expect(PersonalPlan.signedOut == .legacy(.placeholders))
    }

    @Test func weekCountsFromThePlansOwnStart() {
        var n = PlanNumbers.placeholders
        n.startKey = "2027-01-04"
        let plan = PersonalPlan.legacy(n)
        #expect(plan.week("2027-01-04") == 1)
        #expect(plan.week("2027-01-10") == 1)
        #expect(plan.week("2027-01-11") == 2)
        #expect(plan.week("2027-01-03") == 0)
    }

    @Test func legacyPlanResolvesTheOwnerLikeTraining() {
        #expect(People.legacy().training == nil)
        #expect(People.legacy().trainingPlan == TrainingBuilder.build(.legacy))
    }

    @Test func makePlanBuildsTheTrainingFromTheAnswers() {
        #expect(People.planA().training == TrainingBuilder.build(People.training(days: 4)))
        #expect(People.planB().trainingPlan.week.filter { TrainingTemplates.kind($0) == .lift }.count == 2)
    }

    @Test func aPlanWithoutStoredTrainingBuildsItFromTheAnswers() {
        var p = People.planB()
        p.training = nil
        #expect(p.trainingPlan == TrainingBuilder.build(p.setup!.answers.training))
    }

    @Test func unusableStoredTrainingRebuilds() {
        var p = People.planA()
        p.training = TrainingPlan(version: 1, answers: .legacy, week: ["lowerA"], sessions: [])
        #expect(p.trainingPlan == TrainingBuilder.build(p.trainingAnswers))
    }

    @Test func storedTrainingWithAnEmptyLiftSessionRebuilds() {
        var p = People.planA()
        var stored = TrainingBuilder.build(p.trainingAnswers)
        #expect(stored.isUsable)
        let lift = stored.week.first { TrainingTemplates.kind($0) == .lift }
        let index = stored.sessions.firstIndex { $0.key == lift }
        stored.sessions[index ?? 0].slots = []
        #expect(!stored.isUsable)
        p.training = stored
        #expect(p.trainingPlan == TrainingBuilder.build(p.trainingAnswers))
        #expect(p.numbers == People.planA().numbers && p.setup == People.planA().setup)
    }

    @Test func plannedSessionFollowsTheWeek() {
        #expect(People.legacy().plannedSession("2027-01-04") == "lowerA")   // a Monday
        #expect(People.legacy().plannedSession("2027-01-06") == "walk")     // Wednesday
        #expect(People.legacy().plannedSession("2027-01-10") == "rest")     // Sunday
        #expect(People.planB().plannedSession("2027-01-04") == "fullA")
    }

    @Test func mondayIndexRunsMondayToSunday() {
        let days = (0..<7).map { DayKit.mondayIndex(DayKit.add("2027-01-04", days: $0)) }   // from a Monday
        #expect(days == [0, 1, 2, 3, 4, 5, 6])
        #expect(DayKit.mondayIndex("2027-01-11") == 0)
    }

    @Test func phasesLearnFromTheTrainingAnswers() {
        var exp = TrainingAnswers.legacy
        exp.experience = .experienced
        let legacy = People.legacy().withTraining(exp)
        #expect(legacy.isLegacy)
        #expect(legacy.phases.phase(1) == .build)
        #expect(legacy.phases.isDeload(13) && !legacy.phases.isDeload(26))
        #expect(People.legacy().phases.phase(1) == .learn)
    }

    @Test func withNumbersKeepsSetupAndTraining() {
        let p = People.planA().withTraining(People.training(days: 3))
        var n = p.numbers
        n.kcal -= 100
        let q = p.withNumbers(n)
        #expect(q.numbers.kcal == p.numbers.kcal - 100 && q.setup == p.setup && q.training == p.training)
    }

    @Test func withTrainingRebuildsTrainingOnly() {
        let p = People.planA()
        let q = p.withTraining(People.training(days: 2))
        #expect(q.numbers == p.numbers && q.setup?.timeline == p.setup?.timeline)
        #expect(q.setup?.answers.training == People.training(days: 2))
        #expect(q.training == TrainingBuilder.build(People.training(days: 2)))
    }

    @Test func setupRoundTripsThroughJSON() throws {
        let s = setup(weeks: 29)
        #expect(try JSONDecoder().decode(PlanSetup.self, from: JSONEncoder().encode(s)) == s)
    }

    @Test func damagedSetupDecodesWithDefaults() throws {
        let long = String(repeating: "x", count: 250)
        let json = """
        {"answers":{"about":{"sex":"other","age":"old","heightCm":9999,"weightKg":80},
          "goalWeight":75,
          "training":{"days":9,"weekdays":[1,9,"x"],"minutes":50,"soreSpots":["knees","elbows"]},
          "food":{"diet":"carnivore","rules":"\(long)","cookMinutes":20,"allergies":["peanuts","kiwi"]}},
         "timeline":{"startWeight":80,"pace":-1,"weeks":99}}
        """
        let s = try JSONDecoder().decode(PlanSetup.self, from: Data(json.utf8))
        #expect(s.version == 1)
        #expect(s.answers.about == AboutYou(sex: .female, age: 30, heightCm: 170, weightKg: 80, dailyLife: .sitting))
        #expect(s.answers.goalWeight == 75)
        #expect(s.answers.training.days == 3)
        #expect(s.answers.training.weekdays == [1, 3, 5])
        #expect(s.answers.training.minutes == 60)
        #expect(s.answers.training.soreSpots == [.knees])
        #expect(s.answers.food.diet == nil)
        #expect(s.answers.food.rules.count == 200)
        #expect(s.answers.food.cookMinutes == 30)
        #expect(s.answers.food.allergies == [.peanuts])
        #expect(s.timeline == PlanTimeline(startWeight: 80, pace: 0.45, weeks: 26))
    }

    @Test func missingCookMinutesMeansNoLimit() throws {
        let s = try JSONDecoder().decode(FoodAnswers.self, from: Data(#"{"diet":"vegan"}"#.utf8))
        #expect(s.diet == .vegan && s.cookMinutes == nil && s.skill == .comfortable && s.budget == .moderate)
    }

    @Test func cleanedTrimsAndCaps() {
        var f = People.food
        f.place = "  Pune  "
        f.dislikes = String(repeating: "y", count: 300)
        let c = f.cleaned()
        #expect(c.place == "Pune")
        #expect(c.dislikes.count == 200)
    }

    @Test func draftAnswersNeedEveryPartAndADiet() {
        var d = SetupDraft(step: .review, about: People.a, goalWeight: 80, training: People.training(days: 4), food: People.food)
        #expect(d.answers == People.answers(People.a, days: 4, goal: 80))
        d.food?.diet = nil
        #expect(d.answers == nil)
        #expect(SetupDraft().answers == nil)
    }

    // MARK: Meals

    private func oldMeals(for plan: PersonalPlan) -> MealPlan {
        MealPlan.fresh(food: People.food, kcal: plan.numbers.kcal, protein: plan.numbers.protein,
                       reasons: ["X: too long"], generation: "g1")
    }

    @Test func withNumbersAndWithTrainingKeepTheMeals() {
        let plan = People.planA()
        let meals = oldMeals(for: plan)
        let withMeals = plan.withMeals(meals)
        #expect(withMeals.withNumbers(plan.numbers).meals == meals)
        #expect(withMeals.withTraining(.legacy).meals == meals)
        #expect(withMeals.sanitized().meals == meals)
    }

    @Test func withFoodRewritesTheMeals() {
        let plan = People.planA()
        let withOld = plan.withMeals(oldMeals(for: plan))
        var newFood = People.food
        newFood.snack = !newFood.snack
        let kept = withOld.withFood(newFood, clearReasons: false, generation: "g9")
        #expect(kept.setup?.answers.food == newFood.cleaned())
        #expect(kept.meals?.food == newFood.cleaned())
        #expect(kept.meals?.generation == "g9")
        #expect(kept.meals?.dailyKcal == plan.numbers.kcal)
        let slots = kept.meals?.slots ?? []
        #expect(!slots.isEmpty)
        #expect(slots.allSatisfy { $0.wanted == 3 && $0.options.isEmpty })
        #expect(kept.meals?.reasons == ["X: too long"])
        let cleared = withOld.withFood(newFood, clearReasons: true, generation: "g9")
        #expect(cleared.meals?.reasons == [])
    }

    @Test func changeFoodKeepsALegacyPlanLegacy() {
        let plan = People.legacy().withFood(People.food, clearReasons: false, generation: "g1")
        #expect(plan.setup == nil)
        #expect(plan.isLegacy)
        #expect(plan.meals?.dailyKcal == plan.numbers.kcal)
        #expect(plan.meals?.dailyProtein == plan.numbers.protein)
    }

    @Test func mealsRoundTripThroughTheProfile() throws {
        let plan = People.planA()
        let profile = RemoteProfile(plan: plan.numbers, setup: plan.setup, training: plan.training,
                                    meals: oldMeals(for: plan), updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let back = try JSONDecoder().decode(RemoteProfile.self, from: JSONEncoder().encode(profile))
        #expect(back == profile)
        #expect(back.personalPlan.meals == profile.meals)

        let json = #"{"plan":{"startKey":"2027-01-04","kcal":1800,"protein":120,"carbs":200,"fat":60,"goalWeight":70,"dietBreakKcal":2400,"reducedKcal":1700,"reducedKcalWeight":75},"meals":"oops","updatedAt":0}"#
        let damaged = try JSONDecoder().decode(RemoteProfile.self, from: Data(json.utf8))
        #expect(damaged.meals == nil)
        #expect(damaged.plan.kcal == 1800 && damaged.plan.startKey == "2027-01-04")
    }
}
