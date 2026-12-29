import Foundation
import os

enum SyncStatus: Equatable {
    case saved, saving, waiting
    /// The text is for developers. Never shown, never holds personal data or day content.
    case failed(String)
}

/// Keeps the phone's log and the account in step: remembers which days changed, uploads them,
/// and applies newer remote days.
@MainActor
final class SyncEngine: ObservableObject {
    @Published private(set) var status: SyncStatus
    @Published private(set) var longFailure = false

    /// Called once when the server rejects the session. The engine then makes no more remote calls.
    var onSessionRejected: (() -> Void)?

    private let store: Store
    private let remote: RemoteStore
    private let stateURL: URL
    private let profileURL: URL?
    private let now: () -> Date
    private let uploadDelay: Duration

    private var state: SyncState
    private var rejected = false
    /// Set by `stop()`, cleared by `resume()`. Unlike `rejected`, it doesn't last.
    private var stopped = false
    private var uploadTask: Task<Bool, Never>?
    private var syncTask: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var profileCacheURL: URL?
    private var latestProfile: RemoteProfile?
    private var storageFailure: String?

    init(store: Store, remote: RemoteStore, stateURL: URL, now: @escaping () -> Date = Date.init,
         uploadDelay: Duration = .seconds(3), profileURL: URL? = nil) {
        self.store = store
        self.remote = remote
        self.stateURL = stateURL
        self.profileURL = profileURL
        self.now = now
        self.uploadDelay = uploadDelay
        let loaded = (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder().decode(SyncState.self, from: $0) }
            ?? SyncState()
        state = loaded
        status = (loaded.pending.isEmpty && !loaded.profilePending) ? .saved : .waiting
        longFailure = SyncRules.longFailure(oldestPending: loaded.oldestFailureSince, now: now())
        // A log that failed to load leaves the store empty while the old pull time says it is current.
        if store.days.isEmpty && state.lastPull != nil {
            state.lastPull = nil
            persist()
        }
        store.onEdit = { [weak self] key in self?.noteEdit(key) }
    }

    var hasPendingChanges: Bool { !state.pending.isEmpty || state.profilePending }

    // MARK: Edits

    func noteEdit(_ key: String) {
        state.pending[key] = now()
        persist()
        if status == .saved { status = .waiting }
        guard !stopped else { return }
        scheduleUpload()
    }

    private func scheduleUpload() {
        debounceTask?.cancel()
        let delay = uploadDelay
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            _ = await self?.uploadPending()
        }
    }

    // MARK: Upload

    /// Uploads the pending days and profile. Uploads never overlap: a call during an upload waits for it,
    /// then runs another pass if anything is still pending. True when nothing is left.
    func uploadPending() async -> Bool {
        while let running = uploadTask { _ = await running.value }
        guard !rejected else { return false }
        guard !stopped else { return !hasPendingChanges }
        guard hasPendingChanges else {
            if state.oldestFailureSince != nil {
                state.oldestFailureSince = nil
                persist()
            }
            return true
        }
        // The task clears itself, so a waiter that resumes first never sees a finished task still stored.
        let task = Task {
            let result = await self.runUploadPass()
            self.uploadTask = nil
            return result
        }
        uploadTask = task
        return await task.value
    }

    private func runUploadPass() async -> Bool {
        status = .saving
        do {
            try await uploadDays()
            try await uploadProfile()
        } catch {
            fail(error)
            return false
        }
        let done = !hasPendingChanges
        if done {
            state.oldestFailureSince = nil
            persist()
        }
        status = done ? .saved : .waiting
        if let failure = storageFailure { status = .failed(failure) }
        return done
    }

    private func uploadDays() async throws {
        let sent = state.pending
        guard !sent.isEmpty else { return }
        var uploads: [DayUpload] = []
        for key in sent.keys.sorted() {
            guard let editedAt = sent[key] else { continue }
            guard store.days[key] != nil else {
                // The day isn't in the log (it failed to load). A blank day must never overwrite the account's.
                state.pending[key] = nil
                state.lastPull = nil
                persist()
                continue
            }
            uploads.append(DayUpload(key: key, json: try DayCodec.json(store.day(key)), editedAt: editedAt))
        }
        for batch in SyncRules.batches(uploads) {
            guard !rejected else { throw RemoteError.sessionRejected }
            try await remote.saveDays(batch)
            let batchSent = Dictionary(uniqueKeysWithValues: batch.map { ($0.key, $0.editedAt) })
            state.pending = SyncRules.remainingAfterUpload(pending: state.pending, sent: batchSent)
            persist()
        }
    }

    private func uploadProfile() async throws {
        guard state.profilePending else { return }
        guard let profile = latestProfile ?? readProfile() else {
            // The cache file is gone, so there is nothing to send. The user can save the plan again.
            state.profilePending = false
            persist()
            return
        }
        guard !rejected else { throw RemoteError.sessionRejected }
        // Never write over a strictly newer plan in the account. The pending copy is dropped and the cache is
        // left alone, so the next `refreshProfile()` brings the account's plan in. A failed fetch throws, and
        // the plan stays pending.
        let account = try await remote.fetchProfile()
        if let account, SyncRules.newerProfile(remote: account.updatedAt, local: profile.updatedAt) {
            if latestProfile == nil || latestProfile == profile {
                state.profilePending = false
                latestProfile = nil
                persist()
            }
            return
        }
        guard !rejected else { throw RemoteError.sessionRejected }
        try await remote.saveProfile(profile)
        // A newer save during the upload keeps its own pending upload.
        if latestProfile == nil || latestProfile == profile {
            state.profilePending = false
            latestProfile = nil
            persist()
        }
    }

    private func readProfile() -> RemoteProfile? {
        guard let url = profileCacheURL ?? profileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RemoteProfile.self, from: data)
    }

    // MARK: Download

    func download() async throws {
        guard !rejected, !stopped else { return }
        let batch: DayBatch
        do {
            batch = try await remote.fetchDays(since: SyncRules.pullSince(state.lastPull))
        } catch {
            fail(error)
            throw error
        }
        guard !rejected else { return }
        var applied: [DayLog] = []
        for record in batch.records {
            guard let day = DayCodec.day(record),
                  SyncRules.shouldApply(remoteEditedAt: record.editedAt, pendingEditedAt: state.pending[record.key])
            else { continue }
            applied.append(day)
        }
        // The days reach the disk before lastPull moves, or a crash would skip them for good.
        if !store.applyRemote(applied).isEmpty { store.saveNow() }
        for day in applied { state.pending[day.date] = nil }
        if let readTime = batch.readTime { state.lastPull = readTime }
        persist()
    }

    /// Downloads, then uploads what is still pending. Downloading first keeps the later `editedAt`:
    /// a newer remote day replaces an older local edit and clears it from pending, so it never goes up.
    /// Syncs never overlap: a call during a sync waits for it, then runs once more if anything is pending.
    func syncNow() async {
        if syncTask != nil {
            while let running = syncTask { await running.value }
            guard hasPendingChanges else { return }
        }
        // The task clears itself, so a waiter that resumes first never sees a finished task still stored.
        let task = Task {
            await self.runSync()
            self.syncTask = nil
        }
        syncTask = task
        await task.value
    }

    private func runSync() async {
        guard !rejected, !stopped else { return }
        do {
            try await download()
        } catch {
            // download() already set the status. Nothing goes up without knowing what the account holds.
            return
        }
        let uploaded = await uploadPending()
        if uploaded && !hasPendingChanges { status = .saved }
    }

    // MARK: Stopping

    /// Makes no more remote calls until `resume()`: cancels the scheduled upload and waits for a running one.
    /// Edits and plan saves are still recorded, so they upload after `resume()`.
    func stop() async {
        stopped = true
        debounceTask?.cancel()
        debounceTask = nil
        while let running = uploadTask { _ = await running.value }
    }

    /// Lifts `stop()` and schedules an upload if anything is pending. A rejected session stays rejected.
    func resume() {
        stopped = false
        if hasPendingChanges && !rejected { scheduleUpload() }
    }

    /// Marks every day in the log, and the cached plan if there is one, as edited now, so the next upload
    /// sends them all. Used when the account's copy may have been emptied.
    func markAllPending() {
        let stamp = now()
        for key in store.days.keys { state.pending[key] = stamp }
        if latestProfile != nil || readProfile() != nil { state.profilePending = true }
        persist()
        if hasPendingChanges && status == .saved { status = .waiting }
    }

    // MARK: Plan

    /// Fetches the account's plan and, when it is strictly newer than the local one (cached or pending),
    /// caches it, clears the pending flag and returns it. Otherwise returns nil and changes nothing.
    /// A failed fetch leaves `status` alone: the days sync already reported the connection.
    func refreshProfile() async -> RemoteProfile? {
        guard !rejected, !stopped else { return nil }
        guard let fetched = try? await remote.fetchProfile() else { return nil }
        // Read after the fetch: a plan saved meanwhile is local, and wins if it is newer.
        guard !rejected, !stopped,
              SyncRules.newerProfile(remote: fetched.updatedAt, local: (latestProfile ?? readProfile())?.updatedAt),
              let url = profileCacheURL ?? profileURL else { return nil }
        do {
            try JSONEncoder().encode(fetched).write(to: url, options: .atomic)
        } catch {
            Logger(subsystem: "FitLog", category: "Sync").error("Plan cache write failed: \(String(describing: type(of: error)))")
            return nil
        }
        profileCacheURL = url
        latestProfile = nil
        state.profilePending = false
        persist()
        if !hasPendingChanges && status == .waiting { status = .saved }
        return fetched
    }

    func savePlan(_ plan: PersonalPlan, cacheURL: URL) async {
        let profile = RemoteProfile(plan: plan.numbers, setup: plan.setup, training: plan.training, meals: plan.meals, updatedAt: now())
        do {
            try JSONEncoder().encode(profile).write(to: cacheURL, options: .atomic)
            if storageFailure == "plan cache not saved" { storageFailure = nil }
        } catch {
            storageFailure = "plan cache not saved"
            status = .failed("plan cache not saved")
            Logger(subsystem: "FitLog", category: "Sync").error("Plan cache write failed: \(String(describing: type(of: error)))")
        }
        profileCacheURL = cacheURL
        latestProfile = profile
        state.profilePending = true
        persist()
        if status == .saved { status = .waiting }
        if let failure = storageFailure { status = .failed(failure) }
        _ = await uploadPending()
    }

    // MARK: State

    private func fail(_ error: Error) {
        if state.oldestFailureSince == nil { state.oldestFailureSince = now() }
        persist()
        switch error as? RemoteError {
        case .sessionRejected:
            status = .failed("session rejected")
            if !rejected {
                rejected = true
                onSessionRejected?()
            }
        case .offline:
            status = .waiting
        case let remoteError?:
            status = .failed(String(describing: remoteError))
        case nil:
            status = .failed(String(describing: type(of: error)))
        }
        if rejected { return }
        if let failure = storageFailure { status = .failed(failure) }
    }

    private func updateLongFailure() {
        longFailure = SyncRules.longFailure(oldestPending: state.oldestFailureSince, now: now())
    }

    private func persist() {
        do {
            try JSONEncoder().encode(state).write(to: stateURL, options: .atomic)
            if storageFailure == "state not saved" { storageFailure = nil }
        } catch {
            storageFailure = "state not saved"
            status = .failed("state not saved")
            Logger(subsystem: "FitLog", category: "Sync").error("State write failed: \(String(describing: type(of: error)))")
        }
        updateLongFailure()
    }
}
