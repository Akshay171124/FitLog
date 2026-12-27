import Foundation

// Pictures for the how-to guides, from RepDB's free exercise illustrations
// (repdb.co). This table is plan text only: it is never saved in the log.
// The images load from RepDB's site when a guide opens. Their licence allows
// showing them in the app with a visible credit, but not redistributing them,
// so never commit RepDB images or its exercises.json to this repo.

nonisolated struct RepDBVisual: Equatable, Sendable {
    /// RepDB's exercise slug, such as "db-goblet-squat".
    let id: String
    /// True when RepDB has a start and a peak frame; false when it has one main image.
    let twoFrames: Bool
}

nonisolated enum RepDB {
    static var baseURL: URL { URL(string: "https://exercise-dataset.com/")! }

    /// `[start, peak]` for two-frame exercises, `[main]` otherwise.
    static func imageURLs(for visual: RepDBVisual) -> [URL] {
        let names = visual.twoFrames ? ["start", "peak"] : ["main"]
        return names.map { baseURL.appendingPathComponent("images/flat/\(visual.id)-\($0).webp") }
    }
}

/// Our exercise and stretch ids mapped to RepDB slugs.
let exerciseVisuals: [String: RepDBVisual] = [
    // Lower A
    "gsq": RepDBVisual(id: "db-goblet-squat", twoFrames: true),
    "drdl": RepDBVisual(id: "dumbbell-romanian-deadlift", twoFrames: true),
    "rlunge": RepDBVisual(id: "reverse-lunge", twoFrames: true),
    "lcurl": RepDBVisual(id: "seated-leg-curl", twoFrames: true),
    "calf": RepDBVisual(id: "standing-calf-raise", twoFrames: true),
    "deadbug": RepDBVisual(id: "dead-bug", twoFrames: true),
    // Upper A
    "dbbench": RepDBVisual(id: "db-bench-press", twoFrames: true),
    "cablerow": RepDBVisual(id: "seated-cable-row", twoFrames: true),
    "incdb": RepDBVisual(id: "incline-db-press", twoFrames: true),
    "dbrow": RepDBVisual(id: "single-arm-db-row", twoFrames: true),
    "facepull": RepDBVisual(id: "face-pull", twoFrames: true),
    "pushdown": RepDBVisual(id: "tricep-pushdown", twoFrames: true),
    "dbcurl": RepDBVisual(id: "bicep-curl", twoFrames: true),
    // Lower B
    "legpress": RepDBVisual(id: "leg-press", twoFrames: true),
    "hipthrust": RepDBVisual(id: "dumbbell-hip-thrust", twoFrames: true),
    "backext": RepDBVisual(id: "back-extension", twoFrames: true),
    "stepup": RepDBVisual(id: "db-step-up-to-balance", twoFrames: true),
    "legext": RepDBVisual(id: "leg-extension", twoFrames: true),
    "sideplank": RepDBVisual(id: "side-plank", twoFrames: false),
    // Upper B
    "pulldown": RepDBVisual(id: "lat-pulldown", twoFrames: true),
    "dbohp": RepDBVisual(id: "seated-db-press", twoFrames: true),
    "chestpress": RepDBVisual(id: "chest-press-machine", twoFrames: true),
    "csrow": RepDBVisual(id: "chest-supported-db-row", twoFrames: true),
    "latraise": RepDBVisual(id: "lateral-raise", twoFrames: true),
    "hammer": RepDBVisual(id: "hammer-curl", twoFrames: true),
    "ohext": RepDBVisual(id: "seated-dumbbell-tricep-extension", twoFrames: true),
    // Mobility
    "hipflexor": RepDBVisual(id: "kneeling-hip-flexor-stretch", twoFrames: false),
    "hamstring": RepDBVisual(id: "banded-hamstring-stretch", twoFrames: false),
    "tspine": RepDBVisual(id: "thread-the-needle", twoFrames: false),
    "childpose": RepDBVisual(id: "childs-pose", twoFrames: false)
]
