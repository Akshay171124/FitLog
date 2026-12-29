import Testing
import Foundation
@testable import FitLog

struct SyncRulesTests {
    let t1 = Date(timeIntervalSince1970: 1_800_000_000)
    var t2: Date { t1.addingTimeInterval(60) }

    @Test func shouldApplyTable() {
        #expect(SyncRules.shouldApply(remoteEditedAt: t1, pendingEditedAt: nil))
        #expect(SyncRules.shouldApply(remoteEditedAt: t2, pendingEditedAt: t1))
        #expect(!SyncRules.shouldApply(remoteEditedAt: t1, pendingEditedAt: t1))
        #expect(!SyncRules.shouldApply(remoteEditedAt: t1, pendingEditedAt: t2))
    }

    @Test func pullSinceSubtractsFiveMinutes() {
        #expect(SyncRules.pullSince(nil) == nil)
        #expect(SyncRules.pullSince(t1) == t1.addingTimeInterval(-300))
    }

    @Test func remainingAfterUploadKeepsEditsMadeDuringUpload() {
        let left = SyncRules.remainingAfterUpload(pending: ["a": t2, "b": t1], sent: ["a": t1, "b": t1])
        #expect(left == ["a": t2])
    }

    @Test func batchesSplitAt500() {
        let sizes = SyncRules.batches(Array(0..<1201)).map(\.count)
        #expect(sizes == [500, 500, 201])
        #expect(SyncRules.batches([Int]()).isEmpty)
    }

    @Test func newerProfileIsStrictlyLater() {
        #expect(SyncRules.newerProfile(remote: t1, local: nil))
        #expect(SyncRules.newerProfile(remote: t2, local: t1))
        #expect(!SyncRules.newerProfile(remote: t1, local: t1))
        #expect(!SyncRules.newerProfile(remote: t1, local: t2))
    }

    @Test func longFailureIsMoreThanADay() {
        #expect(!SyncRules.longFailure(oldestPending: nil, now: t1))
        #expect(!SyncRules.longFailure(oldestPending: t1, now: t1.addingTimeInterval(24 * 3600)))
        #expect(SyncRules.longFailure(oldestPending: t1, now: t1.addingTimeInterval(24 * 3600 + 1)))
    }

    @Test func stateDecodesWithMissingFields() throws {
        let s = try JSONDecoder().decode(SyncState.self, from: Data("{}".utf8))
        #expect(s == SyncState())
    }

    @MainActor
    @Test func differingAndAdoptedDays() {
        func day(_ key: String, _ water: Int) -> DayLog {
            var d = DayLog(date: key)
            d.water = water
            return d
        }
        let phone = ["2026-12-28": day("2026-12-28", 1), "2026-12-29": day("2026-12-29", 2)]
        let account = ["2026-12-29": day("2026-12-29", 5), "2026-12-30": day("2026-12-30", 3)]
        #expect(Migration.differingDays(phone: phone, account: account) == ["2026-12-29"])
        let keep = Migration.daysToAdopt(phone: phone, account: account, keepPhone: true)
        #expect(keep.map(\.date) == ["2026-12-28", "2026-12-29"])
        #expect(keep.last?.water == 2)
        let drop = Migration.daysToAdopt(phone: phone, account: account, keepPhone: false)
        #expect(drop.map(\.date) == ["2026-12-28"])
    }
}

@MainActor
struct SyncEngineTests {
    /// Main-actor bound, so a `@Sendable` hook can move it with `MainActor.run`.
    @MainActor
    final class Clock {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    let key = "2026-12-28"
    let folder = StoreTests.Folder()
    let clock = Clock()
    let remote = FakeRemote()
    var stateURL: URL { folder.url.appendingPathComponent("sync.json") }
    var cacheURL: URL { folder.url.appendingPathComponent("profile.json") }

    func makeEngine(profileURL: URL? = nil, delay: Duration = .seconds(3600),
                    stateURL: URL? = nil) -> (SyncEngine, Store) {
        let store = Store(fileURL: folder.file)
        let clock = clock
        let engine = SyncEngine(store: store, remote: remote, stateURL: stateURL ?? self.stateURL, now: { clock.now },
                                uploadDelay: delay, profileURL: profileURL)
        return (engine, store)
    }

    func record(_ water: Int, at editedAt: Date, key: String? = nil) throws -> DayRecord {
        var d = DayLog(date: key ?? self.key)
        d.water = water
        return DayRecord(key: d.date, json: try DayCodec.json(d), editedAt: editedAt, savedAt: nil)
    }

    @Test func editMarksPendingAndPersists() {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 2 }
        #expect(engine.hasPendingChanges)
        #expect(engine.status == .waiting)
        let (second, _) = makeEngine()
        #expect(second.hasPendingChanges)
    }

    @Test func freshEngineIsSaved() {
        let (engine, _) = makeEngine()
        #expect(!engine.hasPendingChanges)
        #expect(engine.status == .saved)
    }

    @Test func pendingSurvivesRestartAndUploadsOnSync() async {
        do {
            let (first, store) = makeEngine()
            store.update(key) { $0.water = 4 }
            store.saveNow()
            #expect(first.hasPendingChanges)
        }
        let (engine, _) = makeEngine()
        await engine.syncNow()
        let uploaded = remote.saved[key].flatMap {
            DayCodec.day(DayRecord(key: $0.key, json: $0.json, editedAt: $0.editedAt, savedAt: nil))
        }
        #expect(uploaded?.water == 4)
        #expect(!engine.hasPendingChanges)
        #expect(engine.status == .saved)
    }

    @Test func uploadFailureKeepsPendingAndWaits() async {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 1 }
        remote.offline = true
        let ok = await engine.uploadPending()
        #expect(!ok)
        #expect(engine.hasPendingChanges)
        #expect(engine.status == .waiting)
    }

    @Test func serverErrorFailsWithDiagnostic() async {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 1 }
        remote.failure = .server(503)
        #expect(await engine.uploadPending() == false)
        #expect(engine.status == .failed("server(503)"))
        #expect(engine.hasPendingChanges)
    }

    @Test func editDuringUploadStaysPending() async {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 1 }
        let clock = clock
        let key = key
        remote.onSaveDays = {
            await MainActor.run {
                clock.now = clock.now.addingTimeInterval(10)
                engine.noteEdit(key)
            }
        }
        #expect(await engine.uploadPending() == false)
        #expect(engine.hasPendingChanges)
    }

    @Test func uploadsNeverOverlap() async {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 1 }
        remote.onSaveDays = { try? await Task.sleep(for: .milliseconds(50)) }
        async let a = engine.uploadPending()
        async let b = engine.uploadPending()
        let results = await [a, b]
        #expect(results == [true, true])
        #expect(remote.maxInFlightSaves == 1)
        #expect(remote.saveBatches.count == 1)
    }

    @Test func debouncedUploadRuns() async throws {
        let (engine, store) = makeEngine(delay: .milliseconds(20))
        store.update(key) { $0.water = 1 }
        for _ in 0..<100 where engine.hasPendingChanges { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!engine.hasPendingChanges)
        #expect(remote.saved[key] != nil)
    }

    @Test func stoppedEngineMakesNoRemoteCallsAndResumeUploads() async throws {
        let (engine, store) = makeEngine(profileURL: cacheURL, delay: .milliseconds(20))
        await engine.stop()
        store.update(key) { $0.water = 3 }
        try await Task.sleep(for: .milliseconds(100))
        #expect(await engine.uploadPending() == false)
        await engine.syncNow()
        try await engine.download()
        var plan = PlanNumbers.placeholders
        plan.kcal = 1900
        await engine.savePlan(.legacy(plan), cacheURL: cacheURL)
        #expect(remote.calls == 0)
        #expect(engine.hasPendingChanges)
        let cached = try JSONDecoder().decode(RemoteProfile.self, from: Data(contentsOf: cacheURL))
        #expect(cached.plan == plan)

        engine.resume()
        for _ in 0..<100 where engine.hasPendingChanges { try await Task.sleep(for: .milliseconds(20)) }
        #expect(remote.saved[key] != nil)
        #expect(remote.profile?.plan == plan)
        #expect(!engine.hasPendingChanges)
    }

    @Test func stopWaitsForTheRunningUpload() async throws {
        let (engine, store) = makeEngine()
        remote.onSaveDays = { try? await Task.sleep(for: .milliseconds(50)) }
        store.update(key) { $0.water = 1 }
        let upload = Task { await engine.uploadPending() }
        for _ in 0..<200 where remote.saveBatches.isEmpty { try await Task.sleep(for: .milliseconds(2)) }
        await engine.stop()
        #expect(remote.saved[key] != nil)
        #expect(await upload.value)
    }

    @Test func resumeKeepsARejectedEngineQuiet() async {
        let (engine, store) = makeEngine()
        remote.failure = .sessionRejected
        store.update(key) { $0.water = 1 }
        _ = await engine.uploadPending()
        let calls = remote.calls
        engine.resume()
        #expect(await engine.uploadPending() == false)
        await engine.syncNow()
        #expect(remote.calls == calls)
    }

    @Test func markAllPendingQueuesEveryDayAndTheCachedPlan() async throws {
        let (engine, store) = makeEngine(profileURL: cacheURL)
        var first = DayLog(date: key)
        first.water = 1
        var second = DayLog(date: "2026-12-29")
        second.water = 2
        store.applyRemote([first, second])
        #expect(!engine.hasPendingChanges)
        try JSONEncoder().encode(RemoteProfile(plan: .placeholders, updatedAt: clock.now)).write(to: cacheURL)
        engine.markAllPending()
        #expect(engine.hasPendingChanges)
        #expect(await engine.uploadPending())
        #expect(remote.saved.keys.sorted() == [key, "2026-12-29"])
        #expect(remote.saved[key]?.editedAt == clock.now)
        #expect(remote.profile?.plan == .placeholders)
    }

    @Test func markAllPendingWithoutACachedPlanQueuesOnlyDays() async {
        let (engine, store) = makeEngine(profileURL: cacheURL)
        store.applyRemote([DayLog(date: key)])
        engine.markAllPending()
        #expect(await engine.uploadPending())
        #expect(remote.saved.keys.sorted() == [key])
        #expect(remote.profileSaves == 0)
    }

    private func cachedProfile(at date: Date, kcal: Double = 1800) throws -> RemoteProfile {
        var plan = PlanNumbers.placeholders
        plan.kcal = kcal
        let profile = RemoteProfile(plan: plan, updatedAt: date)
        try JSONEncoder().encode(profile).write(to: cacheURL)
        return profile
    }

    @Test func refreshAppliesANewerAccountPlan() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        _ = try cachedProfile(at: clock.now)
        var plan = PlanNumbers.placeholders
        plan.kcal = 1750
        let newer = RemoteProfile(plan: plan, setup: People.planA().setup, updatedAt: clock.now.addingTimeInterval(60))
        remote.profile = newer
        #expect(await engine.refreshProfile() == newer)
        let cached = try JSONDecoder().decode(RemoteProfile.self, from: Data(contentsOf: cacheURL))
        #expect(cached == newer)
        #expect(!engine.hasPendingChanges)
    }

    @Test func refreshIgnoresAnOlderOrEqualAccountPlan() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        let local = try cachedProfile(at: clock.now)
        var plan = PlanNumbers.placeholders
        plan.kcal = 1700
        remote.profile = RemoteProfile(plan: plan, updatedAt: clock.now)
        #expect(await engine.refreshProfile() == nil)
        remote.profile = RemoteProfile(plan: plan, updatedAt: clock.now.addingTimeInterval(-60))
        #expect(await engine.refreshProfile() == nil)
        let cached = try JSONDecoder().decode(RemoteProfile.self, from: Data(contentsOf: cacheURL))
        #expect(cached == local)
    }

    @Test func refreshKeepsANewerPendingLocalPlan() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        remote.offline = true
        clock.now = clock.now.addingTimeInterval(120)
        var mine = PlanNumbers.placeholders
        mine.kcal = 1900
        await engine.savePlan(.legacy(mine), cacheURL: cacheURL)
        remote.offline = false
        var theirs = PlanNumbers.placeholders
        theirs.kcal = 1600
        remote.profile = RemoteProfile(plan: theirs, updatedAt: clock.now.addingTimeInterval(-60))
        #expect(await engine.refreshProfile() == nil)
        #expect(engine.hasPendingChanges)
        #expect(await engine.uploadPending())
        #expect(remote.profile?.plan == mine)
    }

    @Test func refreshReplacesAnOlderPendingLocalPlan() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        remote.offline = true
        clock.now = clock.now.addingTimeInterval(60)
        var mine = PlanNumbers.placeholders
        mine.kcal = 1900
        await engine.savePlan(.legacy(mine), cacheURL: cacheURL)
        remote.offline = false
        var theirs = PlanNumbers.placeholders
        theirs.kcal = 1600
        let newer = RemoteProfile(plan: theirs, updatedAt: clock.now.addingTimeInterval(60))
        remote.profile = newer
        let saves = remote.profileSaves
        #expect(await engine.refreshProfile() == newer)
        #expect(!engine.hasPendingChanges)
        #expect(remote.profile == newer)
        #expect(remote.profileSaves == saves)
        #expect(await engine.uploadPending())
        #expect(remote.profileSaves == saves)
    }

    @Test func uploadNeverOverwritesANewerAccountPlan() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        remote.offline = true
        clock.now = clock.now.addingTimeInterval(60)
        var mine = PlanNumbers.placeholders
        mine.kcal = 1900
        await engine.savePlan(.legacy(mine), cacheURL: cacheURL)
        remote.offline = false
        var theirs = PlanNumbers.placeholders
        theirs.kcal = 1600
        let newer = RemoteProfile(plan: theirs, updatedAt: clock.now.addingTimeInterval(60))
        remote.profile = newer
        let saves = remote.profileSaves
        #expect(await engine.uploadPending())
        #expect(remote.profileSaves == saves)
        #expect(!engine.hasPendingChanges)
        #expect(remote.profile == newer)
        #expect(await engine.refreshProfile() == newer)
    }

    @Test func refreshOfflineReturnsNil() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        _ = try cachedProfile(at: clock.now)
        remote.profile = RemoteProfile(plan: .placeholders, updatedAt: clock.now.addingTimeInterval(60))
        remote.offline = true
        #expect(await engine.refreshProfile() == nil)
        #expect(engine.status == .saved)
    }

    @Test func downloadAppliesRemoteWhenNoLocalEdit() async throws {
        let (engine, store) = makeEngine()
        remote.served = [try record(7, at: clock.now)]
        try await engine.download()
        #expect(store.day(key).water == 7)
    }

    @Test func downloadSkipsUndecodableRecords() async throws {
        let (engine, store) = makeEngine()
        let bad = DayRecord(key: key, json: "nope", editedAt: clock.now, savedAt: nil)
        remote.served = [bad, try record(3, at: clock.now, key: "2026-12-29")]
        try await engine.download()
        #expect(store.days[key] == nil)
        #expect(store.day("2026-12-29").water == 3)
    }

    @Test func downloadKeepsNewerLocalEdit() async throws {
        let (engine, store) = makeEngine()
        let older = clock.now
        clock.now = older.addingTimeInterval(60)
        store.update(key) { $0.water = 3 }
        remote.served = [try record(9, at: older)]
        try await engine.download()
        #expect(store.day(key).water == 3)
        #expect(engine.hasPendingChanges)
    }

    @Test func downloadAppliesNewerRemoteAndClearsPending() async throws {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 3 }
        remote.served = [try record(9, at: clock.now.addingTimeInterval(60))]
        try await engine.download()
        #expect(store.day(key).water == 9)
        #expect(!engine.hasPendingChanges)
    }

    @Test func syncDoesNotUploadAnOlderLocalEditOverANewerRemoteOne() async throws {
        let (engine, store) = makeEngine()
        // Edited on this phone at t1, while another phone saved the same day at t2.
        store.update(key) { $0.water = 3 }
        let newer = try record(9, at: clock.now.addingTimeInterval(60))
        remote.served = [newer]
        await engine.syncNow()
        #expect(remote.saved[key] == nil)
        #expect(remote.saveBatches.isEmpty)
        #expect(store.day(key) == DayCodec.day(newer))
        #expect(!engine.hasPendingChanges)
    }

    @Test func syncNowIsSingleFlight() async {
        let (engine, _) = makeEngine()
        remote.onFetchDays = { try? await Task.sleep(for: .milliseconds(50)) }
        async let a: Void = engine.syncNow()
        async let b: Void = engine.syncNow()
        _ = await (a, b)
        #expect(remote.maxInFlightFetches == 1)
        // Nothing was pending after the first sync, so the waiting call didn't run another.
        #expect(remote.fetchSinces.count == 1)
    }

    @Test func firstDownloadFetchesEverythingThenUsesServerTime() async throws {
        let (engine, _) = makeEngine()
        let readTime = clock.now
        remote.readTime = readTime
        clock.now = readTime.addingTimeInterval(3 * 3600)
        try await engine.download()
        try await engine.download()
        #expect(remote.fetchSinces == [nil, readTime.addingTimeInterval(-300)])
    }

    @Test func missingReadTimeKeepsOldLastPull() async throws {
        let (engine, _) = makeEngine()
        let readTime = clock.now
        remote.readTime = readTime
        try await engine.download()
        remote.readTime = nil
        try await engine.download()
        try await engine.download()
        #expect(remote.fetchSinces.last == readTime.addingTimeInterval(-300))
    }

    @Test func unchangedRemoteDayDoesNotBumpRevision() async throws {
        let (engine, store) = makeEngine()
        var d = DayLog(date: key)
        d.water = 5
        store.applyRemote([d])
        let before = store.revision(for: key)
        remote.served = [try record(5, at: clock.now)]
        try await engine.download()
        #expect(store.revision(for: key) == before)
    }

    @Test func planSavedOfflineUploadsLater() async {
        let (engine, _) = makeEngine()
        remote.offline = true
        await engine.savePlan(.signedOut, cacheURL: cacheURL)
        #expect(engine.hasPendingChanges)
        #expect(engine.status == .waiting)
        #expect(remote.profile == nil)
        remote.offline = false
        #expect(await engine.uploadPending())
        #expect(remote.profile == RemoteProfile(plan: .placeholders, updatedAt: clock.now))
        #expect(!engine.hasPendingChanges)
    }

    @Test func profileCacheKeepsTraining() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        remote.offline = true
        let plan = People.planB()
        let training = try #require(plan.training)
        await engine.savePlan(plan, cacheURL: cacheURL)
        let cached = try JSONDecoder().decode(RemoteProfile.self, from: Data(contentsOf: cacheURL))
        #expect(cached.training == training)
        #expect(cached.personalPlan.training == training)
        remote.offline = false
        #expect(await engine.uploadPending())
        #expect(remote.profile?.training == training)
    }

    @Test func savePlanUploadsTheMeals() async throws {
        let (engine, _) = makeEngine(profileURL: cacheURL)
        let base = People.planA()
        let meals = MealPlan.fresh(food: People.food, kcal: base.numbers.kcal, protein: base.numbers.protein,
                                   reasons: [], generation: "g1")
        await engine.savePlan(base.withMeals(meals), cacheURL: cacheURL)
        #expect(remote.profile?.meals == meals)
        let cached = try JSONDecoder().decode(RemoteProfile.self, from: Data(contentsOf: cacheURL))
        #expect(cached.meals == meals)
    }

    @Test func aWrongTypedCachedTrainingReadsAsNil() throws {
        let json = #"{"plan":{"startKey":"2027-01-04","kcal":1800,"protein":120,"carbs":200,"fat":60,"goalWeight":70,"dietBreakKcal":2400,"reducedKcal":1700,"reducedKcalWeight":75},"training":7,"updatedAt":0}"#
        let p = try JSONDecoder().decode(RemoteProfile.self, from: Data(json.utf8))
        #expect(p.training == nil)
        #expect(p.plan.kcal == 1800 && p.plan.startKey == "2027-01-04")
    }

    @Test func pendingPlanUploadsAfterRestart() async {
        do {
            let (engine, _) = makeEngine()
            remote.offline = true
            await engine.savePlan(.signedOut, cacheURL: cacheURL)
        }
        remote.offline = false
        let (engine, _) = makeEngine(profileURL: cacheURL)
        #expect(engine.hasPendingChanges)
        #expect(await engine.uploadPending())
        #expect(remote.profile?.plan == .placeholders)
        #expect(!engine.hasPendingChanges)
    }

    @Test func rejectedSessionIsReported() async {
        let (engine, store) = makeEngine()
        var reports = 0
        engine.onSessionRejected = { reports += 1 }
        store.update(key) { $0.water = 1 }
        remote.failure = .sessionRejected
        await engine.syncNow()
        #expect(reports == 1)
        #expect(remote.calls == 1)
        #expect(await engine.uploadPending() == false)
        try? await engine.download()
        #expect(reports == 1)
        #expect(remote.calls == 1)
    }

    @Test func longFailureAfterADay() async {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 1 }
        remote.offline = true
        _ = await engine.uploadPending()
        #expect(!engine.longFailure)
        clock.now = clock.now.addingTimeInterval(24 * 3600 + 60)
        _ = await engine.uploadPending()
        #expect(engine.longFailure)
        remote.offline = false
        #expect(await engine.uploadPending())
        #expect(!engine.longFailure)
    }

    @Test func missingLocalDayIsNotUploadedAsBlank() async throws {
        do {
            let (first, store) = makeEngine()
            store.update(key) { $0.water = 4 }
            #expect(first.hasPendingChanges)
        }
        remote.readTime = clock.now
        let (engine, store) = makeEngine()
        var other = DayLog(date: "2026-12-30")
        other.water = 1
        store.applyRemote([other])
        try await engine.download()
        // The first engine's pending day was never saved, so this store has no such day.
        store.update("2026-12-30") { $0.water = 2 }
        #expect(await engine.uploadPending())
        #expect(remote.saved[key] == nil)
        #expect(!engine.hasPendingChanges)
        try await engine.download()
        #expect(remote.fetchSinces.last! == nil)
    }

    @Test func emptyStoreDownloadsEverything() async throws {
        remote.readTime = clock.now
        do {
            let (engine, _) = makeEngine()
            try await engine.download()
        }
        let (engine, store) = makeEngine()
        #expect(store.days.isEmpty)
        try await engine.download()
        #expect(remote.fetchSinces.last! == nil)
    }

    @Test func staleFailureTimeDoesNotWarn() async {
        let (engine, _) = makeEngine()
        remote.offline = true
        await engine.syncNow()
        clock.now = clock.now.addingTimeInterval(25 * 3600)
        remote.offline = false
        await engine.syncNow()
        #expect(!engine.longFailure)
        let (second, _) = makeEngine()
        #expect(!second.longFailure)
    }

    @Test func appliedDaysAreOnDiskBeforeLastPullMoves() async throws {
        let (engine, _) = makeEngine()
        remote.served = [try record(7, at: clock.now)]
        remote.readTime = clock.now
        try await engine.download()
        let reloaded = Store(fileURL: folder.file)
        #expect(reloaded.day(key).water == 7)
    }

    @Test func unwritableStateIsReported() {
        let blocker = folder.url.appendingPathComponent("blocker")
        FileManager.default.createFile(atPath: blocker.path, contents: Data())
        let (engine, store) = makeEngine(stateURL: blocker.appendingPathComponent("sync.json"))
        store.update(key) { $0.water = 1 }
        #expect(engine.status == .failed("state not saved"))
    }

    @Test func unwritablePlanCacheIsReported() async {
        let blocker = folder.url.appendingPathComponent("blocker")
        FileManager.default.createFile(atPath: blocker.path, contents: Data())
        let (engine, _) = makeEngine()
        remote.offline = true
        await engine.savePlan(.signedOut, cacheURL: blocker.appendingPathComponent("p.json"))
        #expect(engine.status == .failed("plan cache not saved"))
    }

    @Test func rejectionDuringUploadStopsLaterCalls() async {
        let (engine, store) = makeEngine()
        store.update(key) { $0.water = 1 }
        let remote = remote
        remote.onSaveDays = {
            remote.failure = .sessionRejected
            try? await engine.download()
        }
        await engine.savePlan(.signedOut, cacheURL: cacheURL)
        #expect(remote.profileSaves == 0)
        #expect(remote.calls == 2) // saveDays, then the rejected fetch
    }
}
