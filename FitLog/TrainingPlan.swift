import Foundation

// The person's training as the plan stores it: the week, and for each lift session its slots with the
// exercise the rules picked and any swap. TrainingBuilder builds it and turns it into the sessions shown.
// Decodes leniently, like PlanSetup, so a damaged copy can't crash the app.

nonisolated struct PlannedSlot: Codable, Equatable, Sendable {
    /// "<session key>-<n>"; superset halves end in "a" and "b".
    var id: String
    var movement: Movement
    var sets: Int
    /// Without the per-side text.
    var reps: String
    /// The slot's rest; a superset's first half shows the partner line instead.
    var rest: String
    /// The exercise the rules picked.
    var suggested: String
    /// The person's choice.
    var swap: String?
    /// The first half of a superset.
    var pairedWithNext: Bool

    var exercise: String { swap ?? suggested }
}

nonisolated extension PlannedSlot {
    enum CodingKeys: String, CodingKey { case id, movement, sets, reps, rest, suggested, swap, pairedWithNext }

    /// Throws, so a list drops the slot, without an id, a known movement or a suggested exercise.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = c.lenientText(.id, limit: 40)
        let suggested = c.lenientText(.suggested, limit: 40)
        guard !id.isEmpty, !suggested.isEmpty, let movement: Movement = c.lenient(.movement) else {
            throw DecodingError.dataCorruptedError(
                forKey: .id, in: c, debugDescription: "A planned slot needs an id, a known movement and an exercise.")
        }
        let swap = c.lenientText(.swap, limit: 40)
        self.init(
            id: id,
            movement: movement,
            sets: c.lenientInt(.sets, 1...10, default: 2),
            reps: c.lenientText(.reps, limit: 40),
            rest: c.lenientText(.rest, limit: 40),
            suggested: suggested,
            swap: swap.isEmpty ? nil : swap,
            pairedWithNext: c.lenient(.pairedWithNext) ?? false)
    }
}

nonisolated struct PlannedSession: Codable, Equatable, Sendable {
    var key: String
    var slots: [PlannedSlot]
}

nonisolated extension PlannedSession {
    enum CodingKeys: String, CodingKey { case key, slots }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(key: try c.decode(String.self, forKey: .key), slots: c.lenientList(.slots))
    }
}

nonisolated struct TrainingPlan: Codable, Equatable, Sendable {
    var version: Int
    var answers: TrainingAnswers
    /// Monday first: index 0 is Monday, 6 is Sunday.
    var week: [String]
    var sessions: [PlannedSession]

    /// 7 week entries, each a known key, and every lift key in the week has a session with at least one slot.
    var isUsable: Bool {
        guard week.count == 7 else { return false }
        let planned = Set(sessions.filter { !$0.slots.isEmpty }.map(\.key))
        return week.allSatisfy { key in
            switch TrainingTemplates.kind(key) {
            case .lift: return planned.contains(key)
            case .some: return true
            case nil: return false
            }
        }
    }
}

nonisolated extension TrainingPlan {
    enum CodingKeys: String, CodingKey { case version, answers, week, sessions }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            version: c.lenientInt(.version, 1...1_000_000, default: 1),
            answers: c.lenient(.answers) ?? .legacy,
            week: c.lenient(.week) ?? [],
            sessions: c.lenientList(.sessions))
    }
}

nonisolated extension TrainingAnswers {
    /// The answers that reproduce the training from before the builder: Lower A, Upper A, Lower B and
    /// Upper B on Monday, Tuesday, Thursday and Friday, an hour each, in a basic gym.
    static let legacy = TrainingAnswers(days: 4, weekdays: [1, 2, 4, 5], minutes: 60,
                                        equipment: .basicGym, experience: .new, soreSpots: [])
}
