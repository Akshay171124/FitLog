import Foundation

// The tagged exercise library the training builder picks from. Plan text only:
// never saved in the log. Ids are a public contract: never rename them.

nonisolated enum Movement: String, Codable, CaseIterable, Equatable, Sendable {
    case squat, hinge, lunge, horizontalPush, horizontalPull, verticalPush, verticalPull
    case hamstring, quad, glute, calf, rearDelt, lateralRaise, biceps, triceps, core
}

nonisolated enum Gear: String, CaseIterable, Hashable, Sendable { case barbell, machine, cable, dumbbell, bench, bodyweight }

nonisolated extension Equipment {
    /// Each level holds everything the one below it has.
    var gear: Set<Gear> {
        switch self {
        case .bodyweight: return [.bodyweight]
        case .home: return [.bodyweight, .dumbbell, .bench]
        case .basicGym: return [.bodyweight, .dumbbell, .bench, .machine, .cable]
        case .fullGym: return Set(Gear.allCases)
        }
    }
}

nonisolated struct LibraryExercise: Equatable, Sendable {
    let id: String
    let name: String
    let movement: Movement
    let gear: Set<Gear>
    let joints: Set<SoreSpot>
    /// The noun in "Superset with the …": "curl", "extension".
    let short: String
    var load: Bool = true
    var timed: Bool = false
    /// Timed exercises only: shown in place of the slot's reps, such as "30-45 sec".
    var holdTime: String? = nil
    /// "each leg", "each side" or "each"; nil when both sides work together.
    var perSide: String? = nil

    var needsExperience: Bool { gear.contains(.barbell) }
}

nonisolated enum ExerciseLibrary {
    /// In the table's order: fallbacks pick in this order.
    static let all: [LibraryExercise] = [
        LibraryExercise(id: "gsq", name: "Goblet squat", movement: .squat, gear: [.dumbbell], joints: [.knees], short: "squat"),
        LibraryExercise(id: "drdl", name: "Dumbbell Romanian deadlift", movement: .hinge, gear: [.dumbbell], joints: [.lowerBack], short: "deadlift"),
        LibraryExercise(id: "rlunge", name: "Reverse lunge", movement: .lunge, gear: [.dumbbell], joints: [.knees], short: "lunge", perSide: "each leg"),
        LibraryExercise(id: "lcurl", name: "Leg curl machine", movement: .hamstring, gear: [.machine], joints: [], short: "curl"),
        LibraryExercise(id: "calf", name: "Standing calf raise", movement: .calf, gear: [.bodyweight], joints: [], short: "raise"),
        LibraryExercise(id: "deadbug", name: "Dead bug", movement: .core, gear: [.bodyweight], joints: [], short: "dead bug", load: false, perSide: "each side"),
        LibraryExercise(id: "dbbench", name: "Dumbbell bench press", movement: .horizontalPush, gear: [.dumbbell, .bench], joints: [.shoulders], short: "press"),
        LibraryExercise(id: "cablerow", name: "Seated cable row", movement: .horizontalPull, gear: [.cable], joints: [], short: "row"),
        LibraryExercise(id: "incdb", name: "Incline dumbbell press", movement: .horizontalPush, gear: [.dumbbell, .bench], joints: [.shoulders], short: "press"),
        LibraryExercise(id: "dbrow", name: "One-arm dumbbell row", movement: .horizontalPull, gear: [.dumbbell, .bench], joints: [], short: "row", perSide: "each"),
        LibraryExercise(id: "facepull", name: "Cable face pull", movement: .rearDelt, gear: [.cable], joints: [], short: "face pull"),
        LibraryExercise(id: "pushdown", name: "Triceps pushdown", movement: .triceps, gear: [.cable], joints: [], short: "pushdown"),
        LibraryExercise(id: "dbcurl", name: "Dumbbell curl", movement: .biceps, gear: [.dumbbell], joints: [], short: "curl"),
        LibraryExercise(id: "legpress", name: "Leg press", movement: .squat, gear: [.machine], joints: [.knees], short: "press"),
        LibraryExercise(id: "hipthrust", name: "Hip thrust", movement: .glute, gear: [.dumbbell, .bench], joints: [], short: "thrust"),
        LibraryExercise(id: "backext", name: "45° back extension", movement: .hinge, gear: [.machine], joints: [.lowerBack], short: "extension"),
        LibraryExercise(id: "stepup", name: "Dumbbell step-up", movement: .lunge, gear: [.dumbbell, .bench], joints: [.knees], short: "step-up", perSide: "each leg"),
        LibraryExercise(id: "legext", name: "Leg extension", movement: .quad, gear: [.machine], joints: [.knees], short: "extension"),
        LibraryExercise(id: "sideplank", name: "Side plank", movement: .core, gear: [.bodyweight], joints: [], short: "plank", load: false, timed: true, holdTime: "20-30 sec", perSide: "each side"),
        LibraryExercise(id: "pulldown", name: "Lat pulldown", movement: .verticalPull, gear: [.cable], joints: [], short: "pulldown"),
        LibraryExercise(id: "dbohp", name: "Seated dumbbell shoulder press", movement: .verticalPush, gear: [.dumbbell, .bench], joints: [.shoulders], short: "press"),
        LibraryExercise(id: "chestpress", name: "Machine chest press", movement: .horizontalPush, gear: [.machine], joints: [], short: "press"),
        LibraryExercise(id: "csrow", name: "Chest-supported row", movement: .horizontalPull, gear: [.dumbbell, .bench], joints: [], short: "row"),
        LibraryExercise(id: "latraise", name: "Dumbbell lateral raise", movement: .lateralRaise, gear: [.dumbbell], joints: [.shoulders], short: "raise"),
        LibraryExercise(id: "hammer", name: "Hammer curl", movement: .biceps, gear: [.dumbbell], joints: [], short: "curl"),
        LibraryExercise(id: "ohext", name: "Overhead dumbbell triceps extension", movement: .triceps, gear: [.dumbbell, .bench], joints: [.shoulders], short: "extension"),
        LibraryExercise(id: "bbsquat", name: "Barbell back squat", movement: .squat, gear: [.barbell], joints: [.knees, .lowerBack], short: "squat"),
        LibraryExercise(id: "bbbench", name: "Barbell bench press", movement: .horizontalPush, gear: [.barbell, .bench], joints: [.shoulders], short: "press"),
        LibraryExercise(id: "bbohp", name: "Barbell overhead press", movement: .verticalPush, gear: [.barbell], joints: [.shoulders, .lowerBack], short: "press"),
        LibraryExercise(id: "bbrdl", name: "Barbell Romanian deadlift", movement: .hinge, gear: [.barbell], joints: [.lowerBack], short: "deadlift"),
        LibraryExercise(id: "bwsquat", name: "Bodyweight squat", movement: .squat, gear: [.bodyweight], joints: [.knees], short: "squat", load: false),
        LibraryExercise(id: "splitsq", name: "Split squat", movement: .lunge, gear: [.bodyweight], joints: [.knees], short: "split squat", perSide: "each leg"),
        LibraryExercise(id: "bss", name: "Bulgarian split squat", movement: .lunge, gear: [.dumbbell, .bench], joints: [.knees], short: "split squat", perSide: "each leg"),
        LibraryExercise(id: "bwlunge", name: "Bodyweight reverse lunge", movement: .lunge, gear: [.bodyweight], joints: [.knees], short: "lunge", load: false, perSide: "each leg"),
        LibraryExercise(id: "bwgm", name: "Bodyweight good morning", movement: .hinge, gear: [.bodyweight], joints: [.lowerBack], short: "good morning", load: false),
        LibraryExercise(id: "slrdl", name: "Single-leg Romanian deadlift", movement: .hamstring, gear: [.bodyweight], joints: [.lowerBack], short: "deadlift", perSide: "each leg"),
        LibraryExercise(id: "glutebridge", name: "Glute bridge", movement: .glute, gear: [.bodyweight], joints: [], short: "bridge", load: false),
        LibraryExercise(id: "slbridge", name: "Single-leg glute bridge", movement: .glute, gear: [.bodyweight], joints: [], short: "bridge", load: false, perSide: "each leg"),
        LibraryExercise(id: "wallsit", name: "Wall sit", movement: .quad, gear: [.bodyweight], joints: [.knees], short: "wall sit", load: false, timed: true, holdTime: "30-45 sec"),
        LibraryExercise(id: "pushup", name: "Push-up", movement: .horizontalPush, gear: [.bodyweight], joints: [.wrists], short: "push-up", load: false),
        LibraryExercise(id: "inclinepu", name: "Incline push-up", movement: .horizontalPush, gear: [.bodyweight], joints: [.wrists], short: "push-up", load: false),
        LibraryExercise(id: "invrow", name: "Inverted row", movement: .horizontalPull, gear: [.bodyweight], joints: [], short: "row", load: false),
        LibraryExercise(id: "fevrow", name: "Feet-elevated inverted row", movement: .horizontalPull, gear: [.bodyweight], joints: [], short: "row", load: false),
        LibraryExercise(id: "widerow", name: "Wide-grip inverted row", movement: .rearDelt, gear: [.bodyweight], joints: [], short: "row", load: false),
        LibraryExercise(id: "uhrow", name: "Underhand inverted row", movement: .biceps, gear: [.bodyweight], joints: [], short: "row", load: false),
        LibraryExercise(id: "pikepu", name: "Pike push-up", movement: .verticalPush, gear: [.bodyweight], joints: [.shoulders, .wrists], short: "push-up", load: false),
        LibraryExercise(id: "superman", name: "Superman pull", movement: .verticalPull, gear: [.bodyweight], joints: [.lowerBack], short: "pull", load: false),
        LibraryExercise(id: "dbpullover", name: "Dumbbell pullover", movement: .verticalPull, gear: [.dumbbell, .bench], joints: [.shoulders], short: "pullover"),
        LibraryExercise(id: "dbrevfly", name: "Dumbbell reverse fly", movement: .rearDelt, gear: [.dumbbell], joints: [], short: "fly"),
        LibraryExercise(id: "machrevfly", name: "Machine reverse fly", movement: .rearDelt, gear: [.machine], joints: [], short: "fly"),
        LibraryExercise(id: "bwlatraise", name: "Bodyweight lateral raise", movement: .lateralRaise, gear: [.bodyweight], joints: [.shoulders], short: "raise", load: false),
        LibraryExercise(id: "cablelat", name: "Cable lateral raise", movement: .lateralRaise, gear: [.cable], joints: [.shoulders], short: "raise", perSide: "each side"),
        LibraryExercise(id: "diamondpu", name: "Diamond push-up", movement: .triceps, gear: [.bodyweight], joints: [.wrists], short: "push-up", load: false),
        LibraryExercise(id: "benchdip", name: "Bench dip", movement: .triceps, gear: [.bench], joints: [.shoulders, .wrists], short: "dip", load: false),
        LibraryExercise(id: "cablecurl", name: "Cable curl", movement: .biceps, gear: [.cable], joints: [], short: "curl"),
        LibraryExercise(id: "machrow", name: "Chest-supported machine row", movement: .horizontalPull, gear: [.machine], joints: [], short: "row"),
        LibraryExercise(id: "plank", name: "Plank", movement: .core, gear: [.bodyweight], joints: [], short: "plank", load: false, timed: true, holdTime: "30-45 sec"),
        LibraryExercise(id: "birddog", name: "Bird dog", movement: .core, gear: [.bodyweight], joints: [], short: "bird dog", load: false, perSide: "each side"),
        LibraryExercise(id: "pallof", name: "Cable Pallof press", movement: .core, gear: [.cable], joints: [], short: "press", perSide: "each side")
    ]

    static func exercise(_ id: String) -> LibraryExercise? {
        all.first { $0.id == id }
    }
}
