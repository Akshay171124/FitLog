import Foundation

nonisolated struct MealJobResult: Equatable, Sendable {
    var meals: [PlannedMeal]
    var error: MealWriteError?
}

/// Asks for one slot's options, checks them, asks again for the ones that failed, and moves down the model chain.
nonisolated enum MealJob {
    static let timeout: TimeInterval = 120
    static let answersPerModel = 3
    static let busyWait: Duration = .seconds(10)
    static let maxFailureLines = 6
    static let unreadable = "The last answer wasn’t the JSON asked for."

    static func write(_ request: MealRequest, writer: any MealWriter, models: [String],
                      sleep: @escaping @Sendable (Duration) async throws -> Void,
                      newID: @escaping @Sendable () -> String) async -> MealJobResult {
        guard writer.isConfigured else { return MealJobResult(meals: [], error: .notSetUp) }
        var passing: [PlannedMeal] = []
        var failures: [String] = []

        for model in models {
            var answered = 0
            var busyRetried = false
            attempts: while answered < answersPerModel && passing.count < request.count {
                if Task.isCancelled { return MealJobResult(meals: passing, error: .cancelled) }
                let prompt = MealPrompt.text(request, count: request.count - passing.count,
                                             taken: passing.map(\.name), failures: failures)
                let answer: String
                do {
                    answer = try await writer.write(prompt: prompt, system: MealPrompt.system, model: model, timeout: timeout)
                } catch is CancellationError {
                    return MealJobResult(meals: passing, error: .cancelled)
                } catch let error as MealWriteError {
                    switch error {
                    case .offline, .notSetUp, .cancelled:
                        return MealJobResult(meals: passing, error: error)
                    case .busy:
                        if busyRetried { break attempts }
                        busyRetried = true
                        try? await sleep(busyWait)
                        continue attempts
                    case .timedOut, .blocked, .failed:
                        // A cancelled request can end in any error: it's still a cancellation, never a failure.
                        if Task.isCancelled { return MealJobResult(meals: passing, error: .cancelled) }
                        break attempts
                    }
                } catch {
                    break attempts
                }

                answered += 1
                guard let written = MealResponse.decode(answer) else {
                    failures = [unreadable]
                    continue
                }
                var lines: [String] = []
                for meal in written {
                    let context = MealCheckContext(food: request.food, kcal: request.kcal, protein: request.protein,
                                                   takenNames: request.slotNames + request.otherNames + passing.map(\.name))
                    let problems = MealCheck.problems(meal, context)
                    if problems.isEmpty {
                        if passing.count < request.count { passing.append(planned(meal, id: newID())) }
                    } else {
                        lines.append("\(meal.name): " + problems.map(\.text).joined(separator: "; "))
                    }
                }
                failures = Array(lines.prefix(maxFailureLines))
                if passing.count == request.count { return MealJobResult(meals: passing, error: nil) }
            }
        }
        return MealJobResult(meals: passing, error: Task.isCancelled ? .cancelled : .failed)
    }

    private static func planned(_ meal: WrittenMeal, id: String) -> PlannedMeal {
        let ahead = meal.planAhead?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let minutes = min(max(meal.prepMinutes ?? 0, 0), 1_440)
        return PlannedMeal(
            id: id,
            name: meal.name.trimmingCharacters(in: .whitespacesAndNewlines),
            prepMinutes: Int(minutes.rounded()),
            planAhead: ahead.isEmpty ? nil : ahead,
            ingredients: meal.ingredients.map {
                MealIngredient(name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines), grams: $0.grams ?? 0,
                               kcal: $0.kcal ?? 0, protein: $0.protein ?? 0, carbs: $0.carbs ?? 0, fat: $0.fat ?? 0)
            },
            steps: meal.steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
    }
}

// MARK: - Merging a result

nonisolated extension MealPlan {
    /// The plan with a job's result applied to one slot. Never touches another slot.
    func merging(_ result: MealJobResult, into slotId: String) -> MealPlan {
        var plan = self
        guard let i = plan.slots.firstIndex(where: { $0.id == slotId }) else { return self }
        var slot = plan.slots[i]
        let have = Set(slot.options.map { Self.mergeKey($0.name) })
        var seen = have
        let fresh = result.meals.filter { seen.insert(Self.mergeKey($0.name)).inserted }
        let failedNow = result.error == .failed

        if slot.replacing {
            if !fresh.isEmpty {
                slot.options = Array(fresh.prefix(3))
                slot.replacing = false
                slot.wanted = failedNow ? 0 : 3 - slot.options.count
                slot.failed = failedNow
            } else if failedNow {
                // The old options stay, and `replacing` too: Try again writes the replacement, not more of the same.
                slot.wanted = 0
                slot.failed = true
            }
        } else {
            let appended = Array(fresh.prefix(max(0, 3 - slot.options.count)))
            slot.options += appended
            if failedNow {
                slot.wanted = 0
                slot.failed = true
            } else {
                slot.wanted = max(0, min(slot.wanted - appended.count, 3 - slot.options.count))
                if result.error == nil { slot.failed = false }
            }
        }
        plan.slots[i] = slot
        return plan
    }

    private static func mergeKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
