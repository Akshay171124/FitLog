import Foundation

// The session templates the training builder fills from the exercise library. Plan text only: never saved
// in the log. Session keys are a public contract: never rename them.

nonisolated enum SlotRole: String, Equatable, Sendable { case main, second, small, core }

nonisolated struct SlotPart: Equatable, Sendable {
    let movement: Movement
    /// Exercise ids to try first, in order.
    let preferred: [String]
}

nonisolated struct SlotTemplate: Equatable, Sendable {
    let role: SlotRole
    /// One part, or two for a superset.
    let parts: [SlotPart]
    let sets: Int
    let reps: String
    let rest: String
}

nonisolated struct SessionTemplate: Equatable, Sendable {
    let key: String
    let name: String
    let slots: [SlotTemplate]
    /// Added just before the last slot on 75-minute days.
    let extra: SlotTemplate
}

private nonisolated extension SlotTemplate {
    static func one(_ role: SlotRole, _ movement: Movement, _ sets: Int, _ reps: String, _ rest: String,
                    _ preferred: [String]) -> SlotTemplate {
        SlotTemplate(role: role, parts: [SlotPart(movement: movement, preferred: preferred)],
                     sets: sets, reps: reps, rest: rest)
    }

    static func superset(_ role: SlotRole, _ first: Movement, _ firstPreferred: [String],
                         _ second: Movement, _ secondPreferred: [String],
                         _ sets: Int, _ reps: String, _ rest: String) -> SlotTemplate {
        SlotTemplate(role: role,
                     parts: [SlotPart(movement: first, preferred: firstPreferred),
                             SlotPart(movement: second, preferred: secondPreferred)],
                     sets: sets, reps: reps, rest: rest)
    }
}

nonisolated enum TrainingTemplates {
    static let all: [SessionTemplate] = [
        SessionTemplate(key: "lowerA", name: "Lower A: squat focus", slots: [
            .one(.main, .squat, 3, "8-10", "Rest 2 min", ["bbsquat", "gsq", "bwsquat"]),
            .one(.second, .hinge, 3, "10-12", "Rest 90 sec", ["drdl", "bwgm"]),
            .one(.small, .lunge, 2, "8", "Rest 90 sec", ["rlunge", "bwlunge"]),
            .one(.small, .hamstring, 2, "12-15", "Rest 60 sec", ["lcurl", "slrdl"]),
            .one(.small, .calf, 2, "12-15", "Rest 60 sec", ["calf"]),
            .one(.core, .core, 3, "8", "Rest 45 sec", ["deadbug"])
        ], extra: .one(.small, .quad, 2, "12-15", "Rest 60 sec", ["legext", "wallsit"])),

        SessionTemplate(key: "upperA", name: "Upper A: horizontal push and pull", slots: [
            .one(.main, .horizontalPush, 3, "8-10", "Rest 2 min", ["bbbench", "dbbench", "pushup"]),
            .one(.second, .horizontalPull, 3, "10-12", "Rest 90 sec", ["cablerow", "csrow", "invrow"]),
            .one(.small, .horizontalPush, 2, "10-12", "Rest 90 sec", ["incdb", "inclinepu"]),
            .one(.small, .horizontalPull, 2, "10", "Rest 60 sec", ["dbrow", "fevrow"]),
            .one(.small, .rearDelt, 2, "15", "Rest 60 sec", ["facepull", "dbrevfly", "widerow"]),
            .superset(.small, .triceps, ["pushdown", "ohext", "diamondpu"], .biceps, ["dbcurl", "cablecurl", "uhrow"],
                      2, "12", "Rest 60 sec")
        ], extra: .one(.small, .lateralRaise, 2, "12-15", "Rest 60 sec", ["latraise", "bwlatraise"])),

        SessionTemplate(key: "lowerB", name: "Lower B: hip and glute focus", slots: [
            .one(.main, .squat, 3, "10-12", "Rest 2 min", ["legpress", "gsq", "bwsquat"]),
            .one(.second, .glute, 3, "10-12", "Rest 90 sec", ["hipthrust", "slbridge", "glutebridge"]),
            .one(.second, .hinge, 3, "12", "Rest 90 sec", ["backext", "drdl", "bwgm"]),
            .one(.small, .lunge, 2, "10", "Rest 90 sec", ["stepup", "bss", "splitsq"]),
            .one(.small, .quad, 2, "12-15", "Rest 60 sec", ["legext", "wallsit"]),
            .one(.core, .core, 3, "20-30 sec", "Rest 45 sec", ["sideplank"])
        ], extra: .one(.small, .hamstring, 2, "12-15", "Rest 60 sec", ["lcurl", "slrdl"])),

        SessionTemplate(key: "upperB", name: "Upper B: vertical push and pull", slots: [
            .one(.main, .verticalPull, 3, "8-10", "Rest 2 min", ["pulldown", "dbpullover", "superman"]),
            .one(.second, .verticalPush, 3, "8-10", "Rest 2 min", ["bbohp", "dbohp", "pikepu"]),
            .one(.small, .horizontalPush, 2, "10-12", "Rest 90 sec", ["chestpress", "pushup"]),
            .one(.small, .horizontalPull, 2, "10-12", "Rest 90 sec", ["csrow", "invrow"]),
            .one(.small, .lateralRaise, 2, "12-15", "Rest 60 sec", ["latraise", "bwlatraise"]),
            .superset(.small, .biceps, ["hammer", "cablecurl", "uhrow"], .triceps, ["ohext", "pushdown", "diamondpu"],
                      2, "12", "Rest 60 sec")
        ], extra: .one(.small, .rearDelt, 2, "15", "Rest 60 sec", ["facepull", "dbrevfly", "widerow"])),

        SessionTemplate(key: "fullA", name: "Full body A: squat and push", slots: [
            .one(.main, .squat, 3, "8-10", "Rest 2 min", ["bbsquat", "gsq", "bwsquat"]),
            .one(.second, .horizontalPush, 3, "8-10", "Rest 2 min", ["bbbench", "dbbench", "pushup"]),
            .one(.second, .horizontalPull, 3, "10-12", "Rest 90 sec", ["cablerow", "csrow", "invrow"]),
            .one(.small, .hinge, 2, "10-12", "Rest 90 sec", ["drdl", "bwgm"]),
            .one(.small, .calf, 2, "12-15", "Rest 60 sec", ["calf"]),
            .one(.core, .core, 3, "8", "Rest 45 sec", ["deadbug"])
        ], extra: .one(.small, .lateralRaise, 2, "12-15", "Rest 60 sec", ["latraise", "bwlatraise"])),

        SessionTemplate(key: "fullB", name: "Full body B: hinge and press", slots: [
            .one(.main, .hinge, 3, "8-10", "Rest 2 min", ["bbrdl", "drdl", "bwgm"]),
            .one(.second, .verticalPush, 3, "8-10", "Rest 2 min", ["bbohp", "dbohp", "pikepu"]),
            .one(.second, .verticalPull, 3, "10-12", "Rest 90 sec", ["pulldown", "dbpullover", "superman"]),
            .one(.small, .lunge, 2, "8", "Rest 90 sec", ["rlunge", "bwlunge"]),
            .one(.small, .glute, 2, "10-12", "Rest 90 sec", ["hipthrust", "glutebridge"]),
            .one(.core, .core, 3, "20-30 sec", "Rest 45 sec", ["sideplank"])
        ], extra: .superset(.small, .biceps, ["dbcurl", "cablecurl", "uhrow"], .triceps, ["pushdown", "ohext", "diamondpu"],
                            2, "12", "Rest 60 sec")),

        SessionTemplate(key: "fullC", name: "Full body C: legs and pull", slots: [
            .one(.main, .squat, 3, "10-12", "Rest 2 min", ["legpress", "gsq", "bwsquat"]),
            .one(.second, .horizontalPush, 3, "10-12", "Rest 90 sec", ["chestpress", "incdb", "inclinepu"]),
            .one(.second, .horizontalPull, 3, "10-12", "Rest 90 sec", ["machrow", "dbrow", "invrow"]),
            .one(.small, .hamstring, 2, "12-15", "Rest 60 sec", ["lcurl", "slrdl"]),
            .one(.small, .rearDelt, 2, "15", "Rest 60 sec", ["facepull", "dbrevfly", "widerow"]),
            .one(.core, .core, 3, "30-45 sec", "Rest 45 sec", ["plank"])
        ], extra: .one(.small, .calf, 2, "12-15", "Rest 60 sec", ["calf"]))
    ]

    static func template(_ key: String) -> SessionTemplate? {
        all.first { $0.key == key }
    }

    /// The session keys for a week of `days` lift days, in training order.
    static func split(days: Int) -> [String] {
        switch days {
        case ...2: return ["fullA", "fullB"]
        case 3: return ["fullA", "fullB", "fullC"]
        case 4: return ["lowerA", "upperA", "lowerB", "upperB"]
        default: return ["lowerA", "upperA", "lowerB", "upperB", "fullA"]
        }
    }

    /// Template names, plus "Rest day: walk and mobility", "Zone 2 cardio, 30 to 40 min", "Full rest"; unknown keys "Training session".
    static func name(_ key: String) -> String {
        if let template = template(key) { return template.name }
        switch key {
        case "walk": return "Rest day: walk and mobility"
        case "cardio": return "Zone 2 cardio, 30 to 40 min"
        case "rest": return "Full rest"
        default: return "Training session"
        }
    }

    /// .walk, .cardio, .rest for those keys; .lift for template keys; nil for unknown keys.
    static func kind(_ key: String) -> SessionKind? {
        if template(key) != nil { return .lift }
        switch key {
        case "walk": return .walk
        case "cardio": return .cardio
        case "rest": return .rest
        default: return nil
        }
    }
}
