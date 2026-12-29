import Testing
import Foundation
@testable import FitLog

private struct Row: Equatable {
    let id, name: String; let sets: Int; let reps, rest: String; let load, timed: Bool
    init(_ e: Exercise) { id = e.id; name = e.name; sets = e.sets; reps = e.reps; rest = e.rest; load = e.load; timed = e.timed }
}

private func answers(_ days: Int, _ eq: Equipment = .basicGym, _ exp: Experience = .new,
                     minutes: Int = 60, sore: [SoreSpot] = []) -> TrainingAnswers {
    TrainingAnswers(days: days, weekdays: TrainingAnswers.defaultWeekdays(days), minutes: minutes,
                    equipment: eq, experience: exp, soreSpots: sore)
}

private func ids(_ key: String, _ plan: TrainingPlan) -> [String] { TrainingBuilder.session(key, in: plan).exercises.map(\.id) }

struct TrainingBuilderTests {
    @Test func legacyAnswersAreTheOwnerLikeOnes() {
        #expect(TrainingAnswers.legacy == answers(4))
        #expect(TrainingAnswers.legacy.weekdays == [1, 2, 4, 5])
    }

    @Test func ownerLikeAnswersReproduceTodaysSessions() {
        let plan = TrainingBuilder.build(.legacy)
        for legacy in LegacyTraining.sessions {
            let built = TrainingBuilder.session(legacy.key, in: plan)
            #expect(built.name == legacy.name)
            #expect(built.kind == .lift)
            #expect(built.exercises.map(Row.init) == legacy.exercises.map(Row.init), "\(legacy.key)")
        }
    }

    @Test func ownerLikeAnswersReproduceTodaysWeek() {
        #expect(TrainingBuilder.build(.legacy).week == LegacyTraining.weekMondayFirst)
    }

    @Test func splitsByDays() {
        #expect(TrainingTemplates.split(days: 2) == ["fullA", "fullB"])
        #expect(TrainingTemplates.split(days: 3) == ["fullA", "fullB", "fullC"])
        #expect(TrainingTemplates.split(days: 4) == ["lowerA", "upperA", "lowerB", "upperB"])
        #expect(TrainingTemplates.split(days: 5) == ["lowerA", "upperA", "lowerB", "upperB", "fullA"])
    }

    @Test func everyEquipmentLevelFillsEverySlot() throws {
        for eq in Equipment.allCases { for exp in Experience.allCases { for days in 2...5 { for minutes in [45, 60, 75] {
            let plan = TrainingBuilder.build(answers(days, eq, exp, minutes: minutes))
            for key in TrainingTemplates.split(days: days) {
                let template = try #require(TrainingTemplates.template(key))
                let expected = TrainingBuilder.slots(for: template, minutes: minutes).reduce(0) { $0 + $1.parts.count }
                let shown = ids(key, plan)
                #expect(shown.count == expected, "\(eq) \(exp) \(days) days \(minutes) min \(key): \(shown)")
                #expect(Set(shown).count == shown.count, "repeat in \(key)")
            }
        } } } }
    }

    @Test func soreSpotsNeverLoadThatJoint() throws {
        let subsets = (0..<16).map { mask in SoreSpot.allCases.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element) }
        for sore in subsets { for eq in Equipment.allCases { for days in 2...5 {
            let a = answers(days, eq, .experienced, sore: sore)
            let plan = TrainingBuilder.build(a)
            #expect(plan.week.filter { TrainingTemplates.kind($0) == .lift }.count == days)
            for key in TrainingTemplates.split(days: days) {
                let shown = TrainingBuilder.session(key, in: plan).exercises
                #expect(!shown.isEmpty, "\(sore) \(eq) \(key) is empty")
                for e in shown {
                    let ex = try #require(ExerciseLibrary.exercise(e.id))
                    #expect(ex.joints.isDisjoint(with: sore), "\(e.id) loads \(sore)")
                }
            }
        } } }
    }

    @Test func barbellLiftsOnlyForExperiencedFullGym() {
        let exp = TrainingBuilder.build(answers(4, .fullGym, .experienced))
        #expect(ids("lowerA", exp).first == "bbsquat")
        #expect(ids("upperA", exp).first == "bbbench")
        #expect(ids("upperB", exp)[1] == "bbohp")
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, .fullGym, .new))).first == "gsq")
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, .basicGym, .experienced))).first == "gsq")
    }

    @Test func minutesChangeTheSlotCount() {
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, minutes: 45))) == ["gsq", "drdl", "rlunge", "lcurl", "calf"])
        #expect(ids("lowerA", TrainingBuilder.build(answers(4, minutes: 75))) == ["gsq", "drdl", "rlunge", "lcurl", "calf", "legext", "deadbug"])
        #expect(ids("upperA", TrainingBuilder.build(answers(4, minutes: 45))) == ["dbbench", "cablerow", "incdb", "dbrow", "facepull"])
        #expect(ids("upperA", TrainingBuilder.build(answers(4, minutes: 75))) ==
                ["dbbench", "cablerow", "incdb", "dbrow", "facepull", "latraise", "pushdown", "dbcurl"])
    }

    @Test func weekPutsSessionsOnThePickedDays() {
        let full3 = TrainingTemplates.split(days: 3)
        #expect(TrainingBuilder.week(weekdays: [1, 3, 5], split: full3) == ["fullA", "walk", "fullB", "walk", "fullC", "cardio", "rest"])
        #expect(TrainingBuilder.week(weekdays: [1, 4], split: ["fullA", "fullB"]) == ["fullA", "walk", "walk", "fullB", "walk", "cardio", "rest"])
        #expect(TrainingBuilder.week(weekdays: [2, 4], split: ["fullA", "fullB"]) == ["rest", "fullA", "walk", "fullB", "walk", "walk", "cardio"])
        let five = TrainingTemplates.split(days: 5)
        #expect(TrainingBuilder.week(weekdays: [1, 2, 3, 5, 6], split: five) == ["lowerA", "upperA", "lowerB", "cardio", "upperB", "fullA", "rest"])
        // Sunday trains, so the rest day wraps back to Thursday.
        #expect(TrainingBuilder.week(weekdays: [1, 3, 5, 6, 7], split: five) == ["lowerA", "cardio", "upperA", "rest", "lowerB", "upperB", "fullA"])
    }

    @Test func intervalsOnTheSecondAndFourthTrainingDays() {
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(.legacy)) == ["upperA", "upperB"])
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(answers(2))) == ["fullB"])
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(answers(3))) == ["fullB"])
        #expect(TrainingBuilder.intervalSessions(TrainingBuilder.build(answers(5))) == ["upperA", "upperB"])
    }

    @Test func finisherOnlyOnSixtyAndSeventyFiveMinuteDays() {
        #expect(!TrainingBuilder.hasFinisher(minutes: 45))
        #expect(TrainingBuilder.hasFinisher(minutes: 60))
        #expect(TrainingBuilder.hasFinisher(minutes: 75))
    }

    @Test func swapOptionsShareTheMovementAndFit() {
        let plan = TrainingBuilder.build(.legacy)
        #expect(TrainingBuilder.swapOptions(plan, sessionKey: "lowerA", slotId: "lowerA-1") == ["legpress", "bwsquat"])
        var sore = TrainingAnswers.legacy
        sore.soreSpots = [.wrists]
        #expect(TrainingBuilder.swapOptions(TrainingBuilder.build(sore), sessionKey: "upperB", slotId: "upperB-3") == ["dbbench", "incdb"])
    }

    @Test func swapKeepsTheSlotsPrescription() {
        let plan = TrainingBuilder.swapped(TrainingBuilder.build(.legacy), sessionKey: "lowerA", slotId: "lowerA-3", to: "bwlunge")
        let e = TrainingBuilder.session("lowerA", in: plan).exercises[2]
        #expect(Row(e) == Row(Exercise(id: "bwlunge", name: "Bodyweight reverse lunge", sets: 2, reps: "8 each leg",
                                       rest: "Rest 90 sec", load: false)))
        #expect(e.slot == "lowerA-3")
        #expect(TrainingBuilder.swapOptions(plan, sessionKey: "lowerA", slotId: "lowerA-3").contains("rlunge") == false)
        let back = TrainingBuilder.swapped(plan, sessionKey: "lowerA", slotId: "lowerA-3", to: "rlunge")
        #expect(back == TrainingBuilder.build(.legacy))
    }

    @Test func swapPreviewShowsWhatTheCardWouldShow() {
        let plan = TrainingBuilder.build(.legacy)
        #expect(TrainingBuilder.preview(plan, sessionKey: "lowerA", slotId: "lowerA-3", to: "bwlunge")?.reps == "8 each leg")
        #expect(TrainingBuilder.preview(plan, sessionKey: "lowerA", slotId: "lowerA-6", to: "sideplank")?.reps == "20-30 sec each side")
        #expect(TrainingBuilder.preview(plan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")?.reps == "8-10")
        let swapped = TrainingBuilder.swapped(plan, sessionKey: "lowerA", slotId: "lowerA-6", to: "sideplank")
        let suggested = TrainingBuilder.preview(swapped, sessionKey: "lowerA", slotId: "lowerA-6", to: nil)
        #expect(suggested?.id == "deadbug" && suggested?.reps == "8 each side")
        #expect(TrainingBuilder.preview(plan, sessionKey: "lowerA", slotId: "lowerA-9", to: "legpress") == nil)
    }

    @Test func supersetRestNamesThePartner() {
        let plan = TrainingBuilder.build(.legacy)
        #expect(TrainingBuilder.session("upperA", in: plan).exercises[5].rest == "Superset with the curl")
        let rowed = TrainingBuilder.swapped(plan, sessionKey: "upperA", slotId: "upperA-6b", to: "uhrow")
        #expect(TrainingBuilder.session("upperA", in: rowed).exercises[5].rest == "Superset with the row")
        #expect(TrainingBuilder.session("upperA", in: rowed).exercises[6].rest == "Rest 60 sec after both")
    }

    @Test func timedExercisesShowTheirHoldTime() {
        let plan = TrainingBuilder.swapped(TrainingBuilder.build(.legacy), sessionKey: "lowerA", slotId: "lowerA-6", to: "plank")
        let e = TrainingBuilder.session("lowerA", in: plan).exercises[5]
        #expect(e.reps == "30-45 sec" && e.timed && !e.load)
    }

    @Test func anUntimedExerciseInATimedSlotShowsRepsNotATime() {
        let base = TrainingBuilder.build(.legacy)
        #expect(TrainingBuilder.session("lowerB", in: base).exercises.last?.reps == "20-30 sec each side")
        for id in ["deadbug", "birddog"] {
            let plan = TrainingBuilder.swapped(base, sessionKey: "lowerB", slotId: "lowerB-6", to: id)
            let e = TrainingBuilder.session("lowerB", in: plan).exercises[5]
            #expect(e.id == id && e.reps == "8-12 each side" && !e.timed, "\(id)")
            let preview = TrainingBuilder.preview(base, sessionKey: "lowerB", slotId: "lowerB-6", to: id)
            #expect(preview?.reps == "8-12 each side", "\(id)")
        }
        // A timed exercise in a rep slot keeps its hold time.
        let rep = TrainingBuilder.swapped(base, sessionKey: "lowerA", slotId: "lowerA-6", to: "plank")
        #expect(TrainingBuilder.session("lowerA", in: rep).exercises[5].reps == "30-45 sec")
    }

    @Test func unknownExerciseInAPlanShowsItsId() {
        var plan = TrainingBuilder.build(.legacy)
        plan.sessions[0].slots[0].suggested = "zz-future"
        let e = TrainingBuilder.session("lowerA", in: plan).exercises[0]
        #expect(e.name == "zz-future" && e.load && !e.timed)
        #expect(TrainingBuilder.session("zzKey", in: plan) == TrainingSession(key: "zzKey", name: "Training session", kind: .rest))
    }

    @Test func droppedSlotsLeaveGapsAndALoneSupersetHalfIsPlain() {
        // Bodyweight with sore wrists: no push fits, and only the curl half of the superset is left.
        let plan = TrainingBuilder.build(answers(4, .bodyweight, sore: [.wrists]))
        let slots = plan.sessions.first { $0.key == "upperA" }?.slots ?? []
        #expect(slots.map(\.id) == ["upperA-2", "upperA-4", "upperA-5", "upperA-6"])
        #expect(slots.last?.suggested == "uhrow" && slots.last?.pairedWithNext == false)
        #expect(TrainingBuilder.session("upperA", in: plan).exercises.last?.rest == "Rest 60 sec")
    }

    @Test func aTemplateKeyThePlanLacksIsBuiltFromItsAnswers() {
        let plan = TrainingBuilder.build(answers(3))
        #expect(ids("lowerA", plan) == ids("lowerA", TrainingBuilder.build(.legacy)))
    }

    @Test func trainingPlanRoundTripsAndDecodesLeniently() throws {
        let plan = TrainingBuilder.build(.legacy)
        #expect(try JSONDecoder().decode(TrainingPlan.self, from: JSONEncoder().encode(plan)) == plan)
        let json = #"{"version":"x","week":["lowerA"],"sessions":[{"key":"lowerA","slots":[{"id":"s1","movement":"squat","suggested":"gsq","sets":99,"reps":"\#(String(repeating: "r", count: 60))"},{"id":"s2","movement":"nope","suggested":"gsq"},{"movement":"squat","suggested":"gsq"},7]}]}"#
        let damaged = try JSONDecoder().decode(TrainingPlan.self, from: Data(json.utf8))
        #expect(damaged.version == 1 && damaged.answers == .legacy)
        #expect(damaged.sessions[0].slots.map(\.id) == ["s1"])
        #expect(damaged.sessions[0].slots[0].sets == 2)
        #expect(damaged.sessions[0].slots[0].reps.count == 40)
        #expect(!damaged.isUsable)
        #expect(plan.isUsable)
    }
}
