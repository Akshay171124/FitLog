import Foundation

// The rules-based training builder: pure functions from the training answers to a TrainingPlan, and from
// a plan to the sessions shown. Unit tested in TrainingBuilderTests, which also checks that the owner-like
// answers (TrainingAnswers.legacy) reproduce the training from before the builder exactly.

nonisolated enum TrainingBuilder {
    static func build(_ answers: TrainingAnswers) -> TrainingPlan {
        let split = TrainingTemplates.split(days: answers.days)
        let sessions = split.compactMap { key in TrainingTemplates.template(key).map { fill($0, answers) } }
        return TrainingPlan(version: 1, answers: answers,
                            week: week(weekdays: answers.weekdays, split: split), sessions: sessions)
    }

    static func fits(_ exercise: LibraryExercise, _ answers: TrainingAnswers) -> Bool {
        exercise.gear.isSubset(of: answers.equipment.gear)
            && exercise.joints.isDisjoint(with: answers.soreSpots)
            && (!exercise.needsExperience || answers.experience == .experienced)
    }

    /// 60 minutes is the template as written; 45 drops the last slot; 75 puts the extra just before the last.
    static func slots(for template: SessionTemplate, minutes: Int) -> [SlotTemplate] {
        var slots = template.slots
        switch minutes {
        case 45:
            if !slots.isEmpty { slots.removeLast() }
        case 75:
            slots.insert(template.extra, at: max(slots.count - 1, 0))
        default:
            break
        }
        return slots
    }

    /// Weekdays run 1 (Monday) to 7 (Sunday). Training days take the split's keys in order. Of the free days,
    /// the nearest one before the first training day (wrapping round) is "rest", the latest other one is
    /// "cardio", and the rest are "walk".
    static func week(weekdays: [Int], split: [String]) -> [String] {
        let picked = Array(Set(weekdays.filter { (1...7).contains($0) })).sorted()
        let training = Array(picked.prefix(split.count))
        var week = Array(repeating: "", count: 7)
        for (day, key) in zip(training, split) { week[day - 1] = key }
        let free = (1...7).filter { week[$0 - 1].isEmpty }
        let first = training.first ?? 1
        // Step back from the first training day, wrapping from Monday to Sunday.
        let before = (1...7).map { ((first - 1 - $0) % 7 + 7) % 7 + 1 }
        guard let rest = before.first(where: { free.contains($0) }) else { return week }
        week[rest - 1] = "rest"
        let others = free.filter { $0 != rest }
        if let cardio = others.last { week[cardio - 1] = "cardio" }
        for day in others.dropLast() { week[day - 1] = "walk" }
        return week
    }

    /// The session as shown. A template key the plan lacks is built from the plan's answers; walk, cardio and rest
    /// have no exercises; an unknown key gives an empty .rest session named "Training session".
    static func session(_ key: String, in plan: TrainingPlan) -> TrainingSession {
        let name = TrainingTemplates.name(key)
        guard let kind = TrainingTemplates.kind(key) else { return TrainingSession(key: key, name: name, kind: .rest) }
        guard kind == .lift, let planned = planned(key, in: plan) else {
            return TrainingSession(key: key, name: name, kind: kind)
        }
        return TrainingSession(key: key, name: name, kind: .lift, exercises: shown(planned.slots))
    }

    /// Library exercises with the slot's movement that fit the plan's answers and aren't shown anywhere in the
    /// session, in library order. A swapped slot leaves out its suggested exercise, which has its own row.
    static func swapOptions(_ plan: TrainingPlan, sessionKey: String, slotId: String) -> [String] {
        guard let session = planned(sessionKey, in: plan),
              let slot = session.slots.first(where: { $0.id == slotId }) else { return [] }
        let inSession = Set(session.slots.map(\.exercise))
        return ExerciseLibrary.all.filter { ex in
            ex.movement == slot.movement && fits(ex, plan.answers) && !inSession.contains(ex.id)
                && !(slot.swap != nil && ex.id == slot.suggested)
        }.map(\.id)
    }

    /// Sets the slot's swap; the suggested id or nil clears it. A template session the plan lacks is added
    /// when the swap changes it.
    static func swapped(_ plan: TrainingPlan, sessionKey: String, slotId: String, to exerciseId: String?) -> TrainingPlan {
        guard var session = planned(sessionKey, in: plan),
              let index = session.slots.firstIndex(where: { $0.id == slotId }) else { return plan }
        let wanted = exerciseId.flatMap { $0.isEmpty || $0 == session.slots[index].suggested ? nil : $0 }
        guard wanted != session.slots[index].swap else { return plan }
        session.slots[index].swap = wanted
        var result = plan
        if let s = result.sessions.firstIndex(where: { $0.key == sessionKey }) {
            result.sessions[s] = session
        } else {
            result.sessions.append(session)
        }
        return result
    }

    /// The slot as the session would show it with `exerciseId` swapped in (nil: the suggested exercise), for the
    /// Swap sheet's rows. nil when the session has no such slot.
    static func preview(_ plan: TrainingPlan, sessionKey: String, slotId: String, to exerciseId: String?) -> Exercise? {
        session(sessionKey, in: swapped(plan, sessionKey: sessionKey, slotId: slotId, to: exerciseId))
            .exercises.first { $0.slot == slotId }
    }

    /// Keys on the 2nd and 4th training days of the week, in week order.
    static func intervalSessions(_ plan: TrainingPlan) -> [String] {
        let lifts = plan.week.filter { TrainingTemplates.kind($0) == .lift }
        return [1, 3].compactMap { lifts.indices.contains($0) ? lifts[$0] : nil }
    }

    static func hasFinisher(minutes: Int) -> Bool {
        minutes == 60 || minutes == 75
    }

    // MARK: Filling and showing

    /// The plan's session for a template key, or one built from the plan's answers; nil for other keys.
    private static func planned(_ key: String, in plan: TrainingPlan) -> PlannedSession? {
        guard let template = TrainingTemplates.template(key) else { return nil }
        return plan.sessions.first { $0.key == key } ?? fill(template, plan.answers)
    }

    /// Slot ids number the positions of `slots(for:minutes:)` from 1, so a dropped slot leaves a gap. A superset
    /// with one part dropped keeps the other as a plain slot with the slot's rest.
    private static func fill(_ template: SessionTemplate, _ answers: TrainingAnswers) -> PlannedSession {
        var used: Set<String> = []
        var planned: [PlannedSlot] = []
        for (position, slot) in slots(for: template, minutes: answers.minutes).enumerated() {
            var picks: [(part: SlotPart, id: String)] = []
            for part in slot.parts {
                guard let id = pick(part, answers, excluding: used) else { continue }
                used.insert(id)
                picks.append((part, id))
            }
            let base = "\(template.key)-\(position + 1)"
            for (n, pick) in picks.enumerated() {
                planned.append(PlannedSlot(
                    id: picks.count > 1 ? base + letter(n) : base, movement: pick.part.movement, sets: slot.sets, reps: slot.reps, rest: slot.rest,
                    suggested: pick.id, swap: nil, pairedWithNext: n < picks.count - 1))
            }
        }
        return PlannedSession(key: template.key, slots: planned)
    }

    /// "a", "b" and so on for the parts of a superset.
    private static func letter(_ n: Int) -> String {
        String(Character(Unicode.Scalar(UInt8(97 + n % 26))))
    }

    /// The first preferred id that fits and isn't used yet; else the first library exercise of the movement,
    /// in library order, that fits and isn't used yet; else nil.
    private static func pick(_ part: SlotPart, _ answers: TrainingAnswers, excluding used: Set<String>) -> String? {
        let usable = { (ex: LibraryExercise) in fits(ex, answers) && !used.contains(ex.id) }
        if let id = part.preferred.first(where: { ExerciseLibrary.exercise($0).map(usable) ?? false }) { return id }
        return ExerciseLibrary.all.first { $0.movement == part.movement && usable($0) }?.id
    }

    /// What a rep exercise reads in a timed slot (a core slot that asks for a hold).
    private static let untimedReps = "8-12"

    /// A slot's reps that are a time, such as "20-30 sec".
    private static func isTimeTarget(_ reps: String) -> Bool { reps.contains("sec") }

    private static func shown(_ slots: [PlannedSlot]) -> [Exercise] {
        slots.indices.map { i in
            let slot = slots[i]
            let ex = ExerciseLibrary.exercise(slot.exercise)
            let timed = ex?.timed ?? false
            var reps = timed ? (ex?.holdTime ?? slot.reps) : (isTimeTarget(slot.reps) ? untimedReps : slot.reps)
            if let side = ex?.perSide { reps += " " + side }
            let rest: String
            if slot.pairedWithNext, i + 1 < slots.count {
                let partner = ExerciseLibrary.exercise(slots[i + 1].exercise)
                rest = "Superset with the \(partner?.short ?? "next exercise")"
            } else if i > 0, slots[i - 1].pairedWithNext {
                rest = "\(slot.rest) after both"
            } else {
                rest = slot.rest
            }
            return Exercise(id: slot.exercise, name: ex?.name ?? slot.exercise, sets: slot.sets, reps: reps,
                            rest: rest, load: ex?.load ?? true, timed: timed, slot: slot.id)
        }
    }
}
