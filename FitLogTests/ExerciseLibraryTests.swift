import Testing
import Foundation
@testable import FitLog

struct ExerciseLibraryTests {
    static let todays = ["gsq", "drdl", "rlunge", "lcurl", "calf", "deadbug", "dbbench", "cablerow", "incdb",
                         "dbrow", "facepull", "pushdown", "dbcurl", "legpress", "hipthrust", "backext", "stepup",
                         "legext", "sideplank", "pulldown", "dbohp", "chestpress", "csrow", "latraise", "hammer", "ohext"]

    @Test func libraryHoldsTodaysExercisesAndTheNewOnes() {
        #expect(ExerciseLibrary.all.count == 59)
        #expect(Set(ExerciseLibrary.all.map(\.id)).count == 59)
        #expect(Array(ExerciseLibrary.all.prefix(26).map(\.id)) == Self.todays)
    }

    @Test func everyExerciseHasAGuideAndAPicture() {
        for ex in ExerciseLibrary.all {
            #expect(exerciseGuides[ex.id] != nil, "missing guide: \(ex.id)")
            #expect(exerciseVisuals[ex.id] != nil, "missing visual: \(ex.id)")
        }
    }

    @Test func timedExercisesHaveAHoldTimeAndNoLoad() {
        for ex in ExerciseLibrary.all {
            #expect(ex.timed == (ex.holdTime != nil), "\(ex.id)")
            if ex.timed { #expect(!ex.load, "\(ex.id)") }
        }
        #expect(ExerciseLibrary.exercise("sideplank")?.holdTime == "20-30 sec")
    }

    @Test func perSideTextIsOneOfThree() {
        for ex in ExerciseLibrary.all {
            #expect([nil, "each leg", "each side", "each"].contains(ex.perSide), "\(ex.id)")
        }
        #expect(ExerciseLibrary.exercise("dbrow")?.perSide == "each")
        #expect(ExerciseLibrary.exercise("deadbug")?.perSide == "each side")
    }

    @Test func equipmentLevelsNest() {
        #expect(Equipment.bodyweight.gear == [.bodyweight])
        #expect(Equipment.home.gear == [.bodyweight, .dumbbell, .bench])
        #expect(Equipment.basicGym.gear == [.bodyweight, .dumbbell, .bench, .machine, .cable])
        #expect(Equipment.fullGym.gear == Set(Gear.allCases))
    }

    @Test func everyMovementHasABodyweightExercise() {
        for m in Movement.allCases {
            #expect(ExerciseLibrary.all.contains { $0.movement == m && $0.gear == [.bodyweight] }, "\(m)")
        }
    }

    @Test func barbellExercisesNeedExperience() {
        let barbell = ExerciseLibrary.all.filter(\.needsExperience).map(\.id)
        #expect(barbell == ["bbsquat", "bbbench", "bbohp", "bbrdl"])
    }

    @Test func todaysExercisesKeepTheirNamesAndFlags() {
        let gsq = ExerciseLibrary.exercise("gsq")
        #expect(gsq?.name == "Goblet squat" && gsq?.load == true && gsq?.timed == false)
        #expect(ExerciseLibrary.exercise("deadbug")?.load == false)
        #expect(ExerciseLibrary.exercise("backext")?.name == "45° back extension")
        #expect(ExerciseLibrary.exercise("dbcurl")?.short == "curl")
        #expect(ExerciseLibrary.exercise("ohext")?.short == "extension")
    }

    @Test func stretchIdsDoNotCollideWithExercises() {
        #expect(Set(ExerciseLibrary.all.map(\.id)).isDisjoint(with: mobilityStretches.map(\.id)))
    }
}
