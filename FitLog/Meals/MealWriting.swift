import Foundation
import os

/// Writes meals in the background: one job per slot that still wants options, for setup's meals before Start and
/// for the plan's meals after it. A result merges only into the meals with the same generation, so one that
/// arrives after the meals changed under it is dropped. Jobs stop when the app leaves the screen and start again
/// when it's back or online.
@MainActor
final class MealWriting: ObservableObject {
    /// Setup's meals until Start hands them to the plan. Saved in `setup-meals.json`, so a relaunch carries on.
    @Published private(set) var setupMeals: MealPlan?
    /// The running jobs, as `"<generation>/<slotId>"`.
    @Published private(set) var inFlight: Set<String> = []
    @Published private(set) var online: Bool
    /// Bumped when the plan's meals change, so the screens showing them redraw without resetting their fields.
    @Published private(set) var revision = 0

    var configured: Bool { writer.isConfigured }

    private struct Job {
        let generation: String
        let task: Task<Void, Never>
    }

    private let writer: any MealWriter
    private let models: [String]
    private let setupURL: URL?
    private let isOnline: () -> Bool
    private let sleep: @Sendable (Duration) async throws -> Void
    private let newID: @Sendable () -> String
    private let planMeals: () -> MealPlan?
    private let mergeIntoPlan: @MainActor (String, String, MealJobResult) async -> Void
    private let replacePlanMeals: @MainActor (MealPlan) async -> Void

    private var jobs: [String: Job] = [:]
    private var paused = false
    /// Jobs cancelled by `pause()` that haven't ended yet. One that ends after `resume()` starts its slot again,
    /// because `resume()` found it still running and passed it by.
    private var pausedKeys: Set<String> = []
    /// The hand-over of setup's meals to the plan while it runs. Only one runs at a time.
    private var handingOver: Task<Void, Never>?

    /// `planMeals` reads the plan in use. `mergeIntoPlan` saves a job's result into the plan's meals, and
    /// `replacePlanMeals` saves setup's meals as the plan's, each only while the plan still has their generation.
    init(writer: any MealWriter, models: [String], setupURL: URL?, isOnline: @escaping () -> Bool,
         sleep: @escaping @Sendable (Duration) async throws -> Void, newID: @escaping @Sendable () -> String,
         planMeals: @escaping () -> MealPlan?,
         mergeIntoPlan: @escaping @MainActor (String, String, MealJobResult) async -> Void,
         replacePlanMeals: @escaping @MainActor (MealPlan) async -> Void) {
        self.writer = writer
        self.models = models
        self.setupURL = setupURL
        self.isOnline = isOnline
        self.sleep = sleep
        self.newID = newID
        self.planMeals = planMeals
        self.mergeIntoPlan = mergeIntoPlan
        self.replacePlanMeals = replacePlanMeals
        online = isOnline()
        setupMeals = setupURL.flatMap(Self.read)
    }

    func isWriting(_ slotId: String, generation: String) -> Bool {
        inFlight.contains(Self.key(generation, slotId))
    }

    // MARK: Setup

    /// Setup's meals for these answers and targets. The same answers and targets keep the meals already there
    /// (a relaunch carries on with them); anything else starts them again.
    func prepareSetup(food: FoodAnswers, kcal: Double, protein: Double) {
        let food = food.cleaned()
        if let meals = setupMeals, meals.food == food, meals.dailyKcal == kcal, meals.dailyProtein == protein {
            kick()
            return
        }
        cancelSetupJobs()
        setupMeals = MealPlan.fresh(food: food, kcal: kcal, protein: protein, reasons: planMeals()?.reasons ?? [],
                                    generation: newID())
        saveSetupMeals()
        kick()
    }

    /// Write more, or Try again, on the review screen.
    func writeMoreSetup(_ slotId: String) {
        guard let meals = setupMeals else { return }
        setupMeals = meals.requestingMore(slotId)
        saveSetupMeals()
        kick()
    }

    /// After Start: hands setup's meals, with every result that landed since, to the plan, then lets them go.
    /// A call while a hand-over runs waits for it.
    func finishSetup() async {
        if let running = handingOver { await running.value }
        guard setupMeals != nil else { return }
        await handOverTask().value
    }

    /// Start a new plan was cancelled: setup's meals and their results go nowhere.
    func discardSetup() {
        cancelSetupJobs()
        setupMeals = nil
        removeSetupMeals()
    }

    // MARK: Jobs

    /// Starts a job for each slot that wants options and has none running, and cancels the jobs of meals that are
    /// gone. Does nothing while paused, and writes nothing offline or in a build without meal writing.
    func kick() {
        guard !paused else { return }
        let plan = planMeals()
        cancelStaleJobs(live: [setupMeals?.generation, plan?.generation])
        // Start saved the plan with setup's meals, but they were never handed over (the app was killed in between).
        if let setup = setupMeals, setup.generation == plan?.generation { _ = handOverTask() }
        online = isOnline()
        guard configured, online else { return }
        // Until the hand-over, every result of that generation lands in setup's meals, so they're the ones that know
        // which slots are still to write. The plan's slots share their keys, so none is written twice.
        if let setup = setupMeals { startJobs(setup) }
        if let plan, plan.generation != setupMeals?.generation { startJobs(plan) }
    }

    /// The app left the screen: every job is cancelled, and the slots stay pending.
    func pause() {
        paused = true
        for (key, job) in jobs {
            job.task.cancel()
            pausedKeys.insert(key)
        }
    }

    func resume() {
        paused = false
        kick()
    }

    /// The plan's meals changed.
    func planChanged() {
        revision += 1
    }

    private func startJobs(_ meals: MealPlan) {
        // Without a diet the request would say "no restrictions" and the checks would block nothing. Plan meals have
        // already taken the setup's food when it has a diet (`PersonalPlan`), so these are a legacy plan's damaged
        // meals: the options there still show, and Change food is the way out.
        guard meals.food.diet != nil else { return }
        for slot in meals.slots where slot.wanted > 0 {
            let key = Self.key(meals.generation, slot.id)
            guard jobs[key] == nil, let request = MealRequest.make(meals, slotId: slot.id) else { continue }
            let generation = meals.generation, slotId = slot.id
            let writer = writer, models = models, sleep = sleep, newID = newID
            let task = Task { [weak self] in
                let result = await MealJob.write(request, writer: writer, models: models, sleep: sleep, newID: newID)
                await self?.finish(generation: generation, slotId: slotId, result: result)
            }
            jobs[key] = Job(generation: generation, task: task)
            inFlight.insert(key)
        }
    }

    /// Merges a result into the meals with its generation, setup's first, then lets the job go. The key leaves
    /// `inFlight` only after the merge, so nothing in flight means every result has landed.
    /// A job `pause()` cancelled that ends `.failed` counts as cancelled: the request was cut off, so the slot stays
    /// pending rather than failed.
    /// An offline result doesn't kick: the path monitor can say online while every request fails offline (captive
    /// Wi-Fi, a DNS outage), and kicking would retry in a tight loop. The slot stays pending until `resume()`
    /// (a reconnect or a return to the app), a meal action, or another slot's result kicks. A paused job's offline
    /// or cancelled result kicks once, because the `resume()` that came while it ran passed its slot by.
    private func finish(generation: String, slotId: String, result: MealJobResult) async {
        let key = Self.key(generation, slotId)
        var result = result
        if result.error == .failed && pausedKeys.contains(key) { result.error = .cancelled }
        if result.error == .offline { online = false }
        if let setup = setupMeals, setup.generation == generation {
            let merged = setup.merging(result, into: slotId)
            if merged != setup {
                setupMeals = merged
                saveSetupMeals()
            }
        } else if let plan = planMeals(), plan.generation == generation {
            // A result that changes nothing (offline or cancelled before any option) isn't saved.
            if plan.merging(result, into: slotId) != plan {
                await mergeIntoPlan(generation, slotId, result)
                revision += 1
            }
        }
        jobs[key] = nil
        inFlight.remove(key)
        let resumed = pausedKeys.remove(key) != nil
        switch result.error {
        case .offline, .cancelled: if resumed { kick() }
        default: kick()
        }
    }

    /// Cancels the jobs of every generation other than these. Change food, New meal ideas, a rewrite or a downloaded
    /// plan gives the meals a new generation, and the old jobs' results would be dropped: left running, they'd spend
    /// the free tier's requests a minute. Their results arrive as cancelled, which doesn't kick.
    private func cancelStaleJobs(live: [String?]) {
        let keep = Set(live.compactMap { $0 })
        for job in jobs.values where !keep.contains(job.generation) {
            job.task.cancel()
        }
    }

    /// Cancels the jobs of setup's meals, unless the plan has the same meals (after Start), whose jobs carry on.
    private func cancelSetupJobs() {
        guard let generation = setupMeals?.generation, generation != planMeals()?.generation else { return }
        for job in jobs.values where job.generation == generation {
            job.task.cancel()
        }
    }

    // MARK: Hand-over

    private func handOverTask() -> Task<Void, Never> {
        if let running = handingOver { return running }
        let task = Task { [weak self] in
            guard let self else { return }
            await handOver()
        }
        handingOver = task
        return task
    }

    /// Saves setup's meals as the plan's while the plan has their generation, again if a result landed during the
    /// save, then lets them go. A save that didn't take (the plan isn't in use yet, or it changed) keeps them.
    private func handOver() async {
        defer { handingOver = nil }
        while let latest = setupMeals, let plan = planMeals(), plan.generation == latest.generation {
            if plan != latest {
                await replacePlanMeals(latest)
                if setupMeals != latest { continue }
                guard planMeals() == latest else { return }
            }
            // No wait between the last check and the clear, so no result can land in between.
            setupMeals = nil
            removeSetupMeals()
            kick()
            return
        }
    }

    // MARK: The setup meals file

    private static func key(_ generation: String, _ slotId: String) -> String {
        "\(generation)/\(slotId)"
    }

    /// nil when the file is missing or unreadable.
    private static func read(_ url: URL) -> MealPlan? {
        guard let data = try? Data(contentsOf: url),
              let meals = try? JSONDecoder().decode(MealPlan.self, from: data),
              !meals.generation.isEmpty else { return nil }
        return meals
    }

    private func saveSetupMeals() {
        guard let setupURL, let setupMeals else { return }
        do {
            try JSONEncoder().encode(setupMeals).write(to: setupURL, options: .atomic)
        } catch {
            Logger(subsystem: "FitLog", category: "Meals").error("Setup meals not saved")
        }
    }

    private func removeSetupMeals() {
        guard let setupURL else { return }
        try? FileManager.default.removeItem(at: setupURL)
    }
}
