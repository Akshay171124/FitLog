import Testing
import Foundation
@testable import FitLog

struct DayTrainingTests {
    let legacy = People.legacy()   // starts Monday 2027-01-04
    func day(_ key: String, _ change: (inout DayLog) -> Void = { _ in }) -> DayLog {
        var d = DayLog(date: key)
        change(&d)
        return d
    }

    @Test func trainingDataIsSetsDoneCardioOrMobility() {
        #expect(!DayTraining.hasTrainingData(Workout()))
        #expect(!DayTraining.hasTrainingData(Workout(sets: ["gsq": [SetEntry()]])))
        #expect(DayTraining.hasTrainingData(Workout(sets: ["gsq": [SetEntry(w: nil, r: 8)]])))
        #expect(DayTraining.hasTrainingData(Workout(done: true)))
        #expect(DayTraining.hasTrainingData(Workout(cardioMin: 10)))
        #expect(DayTraining.hasTrainingData(Workout(mobility: true)))
    }

    @Test func firstSetStampsTheSessionAndExercises() throws {
        let d = DayTraining.stamped(day("2027-01-04") { $0.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)] }, plan: legacy)
        #expect(d.workout.session == "lowerA")
        let list = try #require(d.workout.exercises)
        #expect(list.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        #expect(list[0] == LoggedExercise(id: "gsq", sets: 2, reps: "8-10", rest: "Rest 2 min", slot: "lowerA-1"))  // week 1 is Learn
    }

    @Test func noTrainingDataNoStamp() {
        let d = day("2027-01-04") { $0.meals["breakfast"] = MealEntry(opt: "A") }
        #expect(DayTraining.stamped(d, plan: legacy) == d)
    }

    @Test func stampKeepsAChosenSession() {
        let d = DayTraining.stamped(day("2027-01-04") { $0.workout.session = "upperB"; $0.workout.done = true }, plan: legacy)
        #expect(d.workout.exercises?.first?.id == "pulldown")
    }

    @Test func frozenDayKeepsItsExercisesAfterThePlanChanges() {
        let d = DayTraining.stamped(day("2027-01-04") { $0.workout.done = true }, plan: legacy)
        let shown = DayTraining.shown(d, plan: People.planB())
        #expect(shown.frozen && shown.sessionKey == "lowerA" && shown.name == "Lower A: squat focus")
        #expect(shown.exercises.map(\.exercise.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        #expect(shown.exercises.map(\.setCount) == [2, 2, 2, 2, 2, 2])
    }

    @Test func anUnstampedDayShowsThePlan() {
        let shown = DayTraining.shown(day("2027-01-25"), plan: legacy)   // week 4, a Monday
        #expect(!shown.frozen && shown.kind == .lift)
        #expect(shown.exercises.first?.setCount == 3 && shown.exercises.first?.exercise.slot == "lowerA-1")
    }

    @Test func unknownIdsShowSafely() {
        let d = day("2027-01-04") {
            $0.workout.session = "zzKey"
            $0.workout.exercises = [LoggedExercise(id: "zz-new", sets: 3, reps: "8", rest: "Rest 60 sec", slot: nil)]
        }
        let shown = DayTraining.shown(d, plan: legacy)
        #expect(shown.name == "Training session" && shown.kind == .lift)
        #expect(shown.exercises[0].exercise.name == "zz-new" && shown.exercises[0].exercise.load)
    }

    @Test func damagedExercisesDecodeSafely() throws {
        let long = String(repeating: "x", count: 80)
        let json = #"{"date":"2027-01-04","workout":{"exercises":[{"id":"gsq","sets":99,"reps":"\#(long)","rest":5},{"sets":2},"junk"]}}"#
        let d = try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
        #expect(d.workout.exercises == [LoggedExercise(id: "gsq", sets: 0, reps: String(repeating: "x", count: 40), rest: "", slot: nil)])
        let wrong = try JSONDecoder().decode(DayLog.self, from: Data(#"{"date":"2027-01-04","workout":{"exercises":"junk"}}"#.utf8))
        #expect(wrong.workout.exercises == nil)
    }

    @Test func restampedTodayShowsTheSwap() {
        let today = DayTraining.stamped(day("2027-01-04") { $0.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)] }, plan: legacy)
        var swapped = legacy
        swapped.training = TrainingBuilder.swapped(legacy.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        let d = DayTraining.restamped(today, plan: swapped)
        // gsq has a logged set, so it stays (without its slot) before the swapped-in exercise.
        #expect(d.workout.exercises?.map(\.id).prefix(2) == ["gsq", "legpress"])
        #expect(d.workout.exercises?.first { $0.id == "legpress" }?.slot == "lowerA-1")
        #expect(d.workout.sets["gsq"] != nil)
    }

    // MARK: Restamping keeps logged sets

    func swappedPlan(to id: String, slot: String = "lowerA-1") -> PersonalPlan {
        var p = legacy
        p.training = TrainingBuilder.swapped(legacy.trainingPlan, sessionKey: "lowerA", slotId: slot, to: id)
        return p
    }

    @Test func aSwapAfterASetKeepsTheOldExerciseWithItsSet() throws {
        let today = DayTraining.stamped(day("2027-01-04") { $0.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)] }, plan: legacy)
        let d = DayTraining.restamped(today, plan: swappedPlan(to: "legpress"))
        let list = try #require(d.workout.exercises)
        #expect(list.map(\.id) == ["gsq", "legpress"] + LegacyTraining.sessions[0].exercises.dropFirst().map(\.id))
        #expect(list[0] == LoggedExercise(id: "gsq", sets: 2, reps: "8-10", rest: "Rest 2 min", slot: nil))
        #expect(list[1].slot == "lowerA-1")
        #expect(Set(list.compactMap(\.slot)).count == list.compactMap(\.slot).count)
        #expect(d.workout.sets["gsq"] == [SetEntry(w: 20, r: 10)])
    }

    @Test func anExerciseWithNoLoggedSetsIsNotCarried() throws {
        // An empty set row is no logged set.
        let today = DayTraining.stamped(day("2027-01-04") {
            $0.workout.done = true
            $0.workout.sets["gsq"] = [SetEntry()]
        }, plan: legacy)
        let d = DayTraining.restamped(today, plan: swappedPlan(to: "legpress"))
        #expect(d.workout.exercises?.map(\.id).contains("gsq") == false)
        #expect(d.workout.exercises?.first?.id == "legpress")
    }

    @Test func changeTrainingKeepsALoggedExerciseTheNewSessionLacks() throws {
        var answers = TrainingAnswers.legacy
        answers.equipment = .bodyweight
        let bodyweight = legacy.withTraining(answers)
        let newIds = TrainingBuilder.session("lowerA", in: bodyweight.trainingPlan).exercises.map(\.id)
        let missing = try #require(LegacyTraining.sessions[0].exercises.map(\.id).first { !newIds.contains($0) })
        let finished = DayTraining.stamped(day("2027-01-04") {
            $0.workout.done = true
            $0.workout.sets[missing] = [SetEntry(w: 10, r: 8), SetEntry(w: 10, r: 8)]
        }, plan: legacy)
        let d = DayTraining.restamped(finished, plan: bodyweight)
        let list = try #require(d.workout.exercises)
        #expect(list.map(\.id).filter { newIds.contains($0) } == newIds)
        let carried = try #require(list.first { $0.id == missing })
        #expect(carried.slot == nil)
        let shown = DayTraining.shown(d, plan: bodyweight)
        #expect(shown.exercises.count == newIds.count + 1)
        #expect(Stats.exercisesDone(d, shown: shown).done == 1)
    }

    @Test func restampingAgainGivesTheSameRecord() throws {
        let today = DayTraining.stamped(day("2027-01-04") {
            $0.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)]
            $0.workout.sets["drdl"] = [SetEntry(w: 30, r: 10)]
        }, plan: legacy)
        var plan = swappedPlan(to: "legpress")
        plan.training = TrainingBuilder.swapped(plan.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-3", to: "bwgm")
        let once = DayTraining.restamped(today, plan: plan)
        #expect(once.workout.exercises?.map(\.id).contains("gsq") == true)
        #expect(DayTraining.restamped(once, plan: plan) == once)
        #expect(DayTraining.recordShowsPlan(once, plan: plan, training: plan.trainingPlan))
        // The next plan change keeps working from the carried record.
        let back = DayTraining.restamped(once, plan: legacy)
        #expect(back.workout.exercises?.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        #expect(DayTraining.restamped(back, plan: legacy) == back)
    }

    @Test func swapShowsOnTodayForAPlanSlot() {
        let e = legacy.session("lowerA").exercises[0]
        #expect(DayTraining.canSwap(e, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: legacy))
        #expect(!DayTraining.canSwap(e, sessionKey: "lowerA", dayKey: "2027-01-03", today: "2027-01-04", plan: legacy))
        var noSlot = e
        noSlot.slot = nil
        #expect(!DayTraining.canSwap(noSlot, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: legacy))
        #expect(!DayTraining.canSwap(e, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: People.planB()))
    }

    @Test func swapHidesOnACardThePickWouldNotChange() {
        let e = legacy.session("lowerA").exercises[0]
        var waiting = legacy
        waiting.training = TrainingBuilder.swapped(legacy.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        // Today's card still shows the old plan's exercise while the waiting plan's slot holds another.
        #expect(!DayTraining.canSwap(e, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: waiting))
        let matching = waiting.session("lowerA").exercises[0]
        #expect(matching.id == "legpress")
        #expect(DayTraining.canSwap(matching, sessionKey: "lowerA", dayKey: "2027-01-04", today: "2027-01-04", plan: waiting))
    }

    @Test func restampLeavesASessionTheNewPlanLacks() {
        let today = DayTraining.stamped(day("2027-01-05") { $0.workout.done = true }, plan: legacy)   // Tuesday, upperA
        #expect(DayTraining.restamped(today, plan: People.planB()) == today)
    }

    @Test func sessionChoicesFollowTheWeek() {
        #expect(DayTraining.sessionChoices(legacy, current: "lowerA") == ["lowerA", "upperA", "lowerB", "upperB", "walk", "cardio", "rest"])
        #expect(DayTraining.sessionChoices(People.planB(), current: "upperA") == ["fullA", "fullB", "walk", "cardio", "rest", "upperA"])
    }

    @Test func finisherFollowsMinutesPhaseAndDay() {
        #expect(DayTraining.finisher(legacy, sessionKey: "upperA", dayKey: "2027-04-06") == .intervals)   // week 14
        #expect(DayTraining.finisher(legacy, sessionKey: "upperA", dayKey: "2027-03-30") == .zone2)       // week 13, deload
        #expect(DayTraining.finisher(legacy, sessionKey: "lowerA", dayKey: "2027-04-05") == .zone2)
        var short = TrainingAnswers.legacy
        short.minutes = 45
        #expect(DayTraining.finisher(legacy.withTraining(short), sessionKey: "upperA", dayKey: "2027-04-06") == nil)
    }

    @Test func personalPlanDeloadsKeepTheEasyFinisher() {
        var long = People.planA()
        long.setup?.timeline.weeks = 52
        let deload = DayKit.add(long.numbers.startKey, days: 7 * 25 + 1)   // week 26, the Tuesday
        #expect(long.phases.isDeload(26))
        #expect(DayTraining.finisher(long, sessionKey: "upperA", dayKey: deload) == .zone2)
        #expect(DayTraining.finisher(long, sessionKey: "upperA", dayKey: DayKit.add(deload, days: 7)) == .intervals)
    }

    @Test func newSessionsHaveHeadlines() {
        #expect(Copy.trainingHeadline("fullA") == "Full body A. Squat and push!")
        #expect(Copy.trainingHeadline("fullC") == "Full body C. Legs and pull!")
    }

    // Not in the brief: the day JSON leaves the key out until a day is stamped, and a record round-trips.
    @Test func exercisesKeyIsLeftOutUntilStamped() throws {
        let plain = String(decoding: try JSONEncoder().encode(day("2027-01-04") { $0.workout.done = true }), as: UTF8.self)
        #expect(!plain.contains("exercises"))
        let stamped = DayTraining.stamped(day("2027-01-04") { $0.workout.done = true }, plan: legacy)
        let again = try JSONDecoder().decode(DayLog.self, from: try JSONEncoder().encode(stamped))
        #expect(again == stamped)
    }
}
