import Foundation

// The workout a day shows. A day records what it showed (`workout.exercises`) the first time it gets training
// data, and Session stamps every unrecorded day before a plan change takes effect, so history never moves.
// A day without a record shows the plan. Pure, so the rules are unit tested in DayTrainingTests.

nonisolated struct ShownExercise: Equatable, Sendable {
    /// `exercise.slot` carries the slot id.
    let exercise: Exercise
    /// The sets planned that day: the record's, or the plan's for the day's phase.
    let setCount: Int
}

nonisolated struct ShownWorkout: Equatable, Sendable {
    let sessionKey: String
    let name: String
    let kind: SessionKind
    let exercises: [ShownExercise]
    /// True when it comes from the day's record rather than the plan.
    let frozen: Bool
}

/// The cardio finisher after a lift session.
nonisolated enum Finisher: Equatable, Sendable { case zone2, intervals }

enum DayTraining {
    /// Any set with a weight or reps, done, cardio minutes or mobility.
    static func hasTrainingData(_ w: Workout) -> Bool {
        w.done || w.mobility || w.cardioMin != nil
            || w.sets.values.contains { sets in sets.contains { $0.w != nil || $0.r != nil } }
    }

    static func shown(_ day: DayLog, plan: PersonalPlan) -> ShownWorkout {
        shown(day, plan: plan, training: plan.trainingPlan)
    }

    /// `training` is `plan.trainingPlan`, passed in so a loop over days builds it once.
    static func shown(_ day: DayLog, plan: PersonalPlan, training: TrainingPlan) -> ShownWorkout {
        let key = sessionKey(day, training: training)
        if let record = day.workout.exercises {
            let exercises = record.map { entry in
                let known = ExerciseLibrary.exercise(entry.id)
                let exercise = Exercise(id: entry.id, name: known?.name ?? entry.id, sets: entry.sets,
                                        reps: entry.reps, rest: entry.rest, load: known?.load ?? true,
                                        timed: known?.timed ?? false, slot: entry.slot)
                return ShownExercise(exercise: exercise, setCount: entry.sets)
            }
            let kind = TrainingTemplates.kind(key) ?? (record.isEmpty ? .rest : .lift)
            return ShownWorkout(sessionKey: key, name: TrainingTemplates.name(key), kind: kind,
                                exercises: exercises, frozen: true)
        }
        let session = TrainingBuilder.session(key, in: training)
        let phase = plan.phases.phase(plan.week(day.date))
        let exercises = session.exercises.enumerated().map { i, exercise in
            ShownExercise(exercise: exercise, setCount: DayKit.setCount(exercise.sets, index: i, phase: phase))
        }
        return ShownWorkout(sessionKey: key, name: session.name, kind: session.kind,
                            exercises: exercises, frozen: false)
    }

    /// Records what the day shows, once it has training data and no record yet. Other days come back unchanged.
    static func stamped(_ day: DayLog, plan: PersonalPlan) -> DayLog {
        guard needsStamp(day) else { return day }
        return stamped(day, plan: plan, training: plan.trainingPlan)
    }

    /// `training` is `plan.trainingPlan`, passed in so a loop over days builds it once.
    static func stamped(_ day: DayLog, plan: PersonalPlan, training: TrainingPlan) -> DayLog {
        guard needsStamp(day) else { return day }
        return recording(day, shown(day, plan: plan, training: training))
    }

    /// A recorded day whose session is a lift session in the new plan's week takes the new plan's exercises
    /// (a Swap on today, say). Logged sets stay, and an old exercise that has logged sets stays on the card list
    /// when the new session lacks it. Any other day comes back unchanged.
    static func restamped(_ day: DayLog, plan: PersonalPlan) -> DayLog {
        restamped(day, plan: plan, training: plan.trainingPlan)
    }

    /// `training` is `plan.trainingPlan`, passed in so a loop over days builds it once.
    static func restamped(_ day: DayLog, plan: PersonalPlan, training: TrainingPlan) -> DayLog {
        guard let oldRecord = day.workout.exercises, isPlanned(day, training: training) else { return day }
        var fresh = day
        fresh.workout.session = sessionKey(day, training: training)
        fresh.workout.exercises = nil
        var result = recording(fresh, shown(fresh, plan: plan, training: training))
        result.workout.exercises = carryingLoggedSets(from: oldRecord, into: result.workout.exercises ?? [], day: day)
        return result
    }

    /// The new record plus every old entry that has logged sets and isn't in it, so a swap or a new training
    /// never hides a set. A carried entry keeps its id, sets, reps and rest and loses its slot, so slot ids stay
    /// unique and Swap stays off it. It goes before the new entry of the first old entry (itself or a later one)
    /// whose slot is in the new record, else at the end, in old order. Restamping the result again gives the same
    /// record: a carried entry has no slot, so it finds the same later entry.
    private static func carryingLoggedSets(from old: [LoggedExercise], into new: [LoggedExercise],
                                           day: DayLog) -> [LoggedExercise] {
        let newIds = Set(new.map(\.id))
        let newSlots = Set(new.compactMap(\.slot))
        var before: [String: [LoggedExercise]] = [:]   // by the slot of the new entry they go before
        var atEnd: [LoggedExercise] = []
        for (i, entry) in old.enumerated() where !newIds.contains(entry.id) && hasLoggedSets(day.workout.sets[entry.id]) {
            var carried = entry
            carried.slot = nil
            if let anchor = old[i...].compactMap(\.slot).first(where: newSlots.contains) {
                before[anchor, default: []].append(carried)
            } else {
                atEnd.append(carried)
            }
        }
        guard !before.isEmpty || !atEnd.isEmpty else { return new }
        var merged: [LoggedExercise] = []
        for entry in new {
            if let slot = entry.slot, let carried = before[slot] { merged += carried }
            merged.append(entry)
        }
        return merged + atEnd
    }

    private static func hasLoggedSets(_ sets: [SetEntry]?) -> Bool {
        sets?.contains { $0.w != nil || $0.r != nil } ?? false
    }

    /// True when the day's record is the one `plan` records for it: a lift session in the plan's week, with the
    /// exercises and sets the plan shows that day. False for a day stamped under another plan, such as today kept
    /// on the old plan while a new plan waits to start, and for a day without a record.
    /// `training` is `plan.trainingPlan`, passed in so a loop over days builds it once.
    static func recordShowsPlan(_ day: DayLog, plan: PersonalPlan, training: TrainingPlan) -> Bool {
        guard day.workout.exercises != nil, isPlanned(day, training: training) else { return false }
        return restamped(day, plan: plan, training: training) == day
    }

    // MARK: Session picker and finisher

    /// The plan's lift sessions in week order, then walk, cardio, rest; `current` added at the end if missing.
    static func sessionChoices(_ plan: PersonalPlan, current: String) -> [String] {
        sessionChoices(plan.trainingPlan, current: current)
    }

    /// `training` is `plan.trainingPlan`, passed in so a view reads it once.
    static func sessionChoices(_ training: TrainingPlan, current: String) -> [String] {
        var keys: [String] = []
        for key in training.week where TrainingTemplates.kind(key) == .lift && !keys.contains(key) {
            keys.append(key)
        }
        keys += ["walk", "cardio", "rest"]
        if !keys.contains(current) { keys.append(current) }
        return keys
    }

    /// nil on 45-minute plans; intervals in the Push phase on the plan's interval sessions; else zone 2.
    static func finisher(_ plan: PersonalPlan, sessionKey: String, dayKey: String) -> Finisher? {
        finisher(plan, sessionKey: sessionKey, dayKey: dayKey, training: plan.trainingPlan)
    }

    /// `training` is `plan.trainingPlan`, passed in so a view reads it once.
    static func finisher(_ plan: PersonalPlan, sessionKey: String, dayKey: String, training: TrainingPlan) -> Finisher? {
        guard TrainingBuilder.hasFinisher(minutes: plan.trainingAnswers.minutes) else { return nil }
        let push = plan.phases.phase(plan.week(dayKey)) == .push
        return push && TrainingBuilder.intervalSessions(training).contains(sessionKey) ? .intervals : .zone2
    }

    // MARK: Swap

    /// Swap shows on today or later, for an exercise with a slot that the plan's session still has and whose
    /// current exercise is the one on the card, so a pick changes the card.
    static func canSwap(_ exercise: Exercise, sessionKey: String, dayKey: String, today: String, plan: PersonalPlan) -> Bool {
        canSwap(exercise, sessionKey: sessionKey, dayKey: dayKey, today: today, training: plan.trainingPlan)
    }

    /// `training` is `plan.trainingPlan`, passed in so a view reads it once.
    static func canSwap(_ exercise: Exercise, sessionKey: String, dayKey: String, today: String,
                        training: TrainingPlan) -> Bool {
        guard dayKey >= today, let slotId = exercise.slot else { return false }
        return plannedSlot(training, sessionKey: sessionKey, slotId: slotId)?.exercise == exercise.id
    }

    /// The slot as the training stores it. Unlike `TrainingBuilder.session`, never builds a session the
    /// training lacks, so a 2-day plan has no Lower A slots.
    static func plannedSlot(_ training: TrainingPlan, sessionKey: String, slotId: String) -> PlannedSlot? {
        training.sessions.first { $0.key == sessionKey }?.slots.first { $0.id == slotId }
    }

    /// The week's entry for the day's weekday. Reads `training.week`, like `plan.plannedSession`, without
    /// rebuilding the training on each call.
    static func plannedSession(_ dayKey: String, training: TrainingPlan) -> String {
        let index = DayKit.mondayIndex(dayKey)
        return training.week.indices.contains(index) ? training.week[index] : "rest"
    }

    // MARK: Helpers

    /// The day's session is a lift session in the training's week.
    private static func isPlanned(_ day: DayLog, training: TrainingPlan) -> Bool {
        let key = sessionKey(day, training: training)
        return TrainingTemplates.kind(key) == .lift && training.week.contains(key)
    }

    private static func needsStamp(_ day: DayLog) -> Bool {
        day.workout.exercises == nil && hasTrainingData(day.workout)
    }

    /// The day's chosen session, else the week's entry for its weekday.
    private static func sessionKey(_ day: DayLog, training: TrainingPlan) -> String {
        day.workout.session ?? plannedSession(day.date, training: training)
    }

    /// The day with `shown` as its record, bounded like the decoder so the record reads back the same.
    private static func recording(_ day: DayLog, _ shown: ShownWorkout) -> DayLog {
        var d = day
        d.workout.session = shown.sessionKey
        d.workout.exercises = shown.exercises.map { item in
            let slot = clampText(item.exercise.slot ?? "", 40)
            return LoggedExercise(id: clampText(item.exercise.id, 40), sets: min(max(item.setCount, 0), 10),
                                  reps: clampText(item.exercise.reps, 40), rest: clampText(item.exercise.rest, 40),
                                  slot: slot.isEmpty ? nil : slot)
        }
        return d
    }
}
