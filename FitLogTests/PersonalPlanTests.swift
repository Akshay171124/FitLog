import Testing
import Foundation
@testable import FitLog

struct PersonalPlanTests {
    func setup(weeks: Int, pace: Double = 0.45, experience: Experience = .new) -> PlanSetup {
        PlanSetup(version: 1, answers: People.answers(People.a, days: 4, goal: 80, experience: experience),
                  timeline: PlanTimeline(startWeight: 93, pace: pace, weeks: weeks))
    }

    @Test func phasesForABeginnerWithDeloadsEvery13Weeks() {
        let r = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29)).phases
        let expected: [Int: Phase] = [1: .learn, 2: .learn, 3: .build, 12: .build, 13: .deload,
                                      14: .push, 25: .push, 26: .deload, 27: .push, 29: .push]
        for (w, p) in expected { #expect(r.phase(w) == p, "week \(w)") }
    }

    @Test func experiencedSkipsLearn() {
        let r = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29, experience: .experienced)).phases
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
        let personal = PersonalPlan(numbers: .placeholders, setup: setup(weeks: 29, pace: 0.5))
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
}
