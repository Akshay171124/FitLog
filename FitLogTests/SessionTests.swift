import AuthenticationServices
import Foundation
import Testing
@testable import FitLog

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@MainActor
struct SessionTests {
    /// Stands in for Google's sign-in sheet: answers with a code and the state from the URL it was given.
    @MainActor
    final class Authenticator {
        var calls = 0
        var error: Error?

        func answer(_ url: URL, _ scheme: String) async throws -> URL {
            calls += 1
            if let error { throw error }
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                .first { $0.name == "state" }?.value ?? ""
            return URL(string: "\(testConfig.googleRedirectURI)?state=\(state)&code=abc")!
        }
    }

    /// Fakes and temp folders for one test. Nothing here touches the Keychain, the network or `ActivePlan`.
    @MainActor
    final class Env {
        let folder = StoreTests.Folder()
        let auth = FakeAuth()
        let vault = FakeVault()
        let planBox = PlanBox(.signedOut)
        let authenticator = Authenticator()
        let mealWriter = FakeMealWriter()
        var config: AppConfig? = testConfig
        var isTestHost = false
        var online = true
        private var remotes: [String: FakeRemote] = [:]

        var accountsRoot: URL { folder.url.appendingPathComponent("Accounts") }
        var documents: URL { folder.url.appendingPathComponent("Documents") }
        var legacyURL: URL { documents.appendingPathComponent("daily-log.json") }
        var keptLegacyURL: URL { documents.appendingPathComponent("daily-log-before-sign-in.json") }
        var exports: URL { folder.url.appendingPathComponent("Exports") }

        func remote(_ uid: String) -> FakeRemote {
            if let r = remotes[uid] { return r }
            let r = FakeRemote()
            remotes[uid] = r
            return r
        }

        func files(_ uid: String) -> AccountFiles { AccountFiles(root: accountsRoot, uid: uid) }

        func deps() -> SessionDeps {
            SessionDeps(config: config, auth: auth, google: FakeGoogle(),
                        makeRemote: { [unowned self] uid, _ in self.remote(uid) },
                        vault: vault, accountsRoot: accountsRoot, legacyFileURL: legacyURL, exportsFolder: exports, planBox: planBox,
                        today: { "2027-03-10" }, now: { t0 }, isOnline: { [weak self] in self?.online ?? false },
                        isTestHost: isTestHost, mealWriter: mealWriter, mealModels: MealModels.chain,
                        mealSleep: { _ in })
        }

        func authenticate(_ url: URL, _ scheme: String) async throws -> URL {
            try await authenticator.answer(url, scheme)
        }

        /// A session left by an earlier launch: the vault entry and the account folder.
        func storeSession(_ uid: String, profile: PlanNumbers? = nil) throws {
            let user = SessionTests.user(uid)
            try vault.save(StoredSession(user: user, refreshToken: "r-\(uid)"))
            let files = files(uid)
            try FileManager.default.createDirectory(at: files.folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(user).write(to: files.account)
            if let profile {
                try JSONEncoder().encode(RemoteProfile(plan: profile, updatedAt: t0)).write(to: files.profile)
            }
        }

        /// A session left by an earlier launch whose cached plan is `plan`, with its setup, training and meals.
        func storeSession(_ uid: String, plan: PersonalPlan) throws {
            try storeSession(uid)
            try JSONEncoder().encode(RemoteProfile(plan: plan.numbers, setup: plan.setup, training: plan.training,
                                                   meals: plan.meals, updatedAt: t0)).write(to: files(uid).profile)
        }

        func writeLegacy(_ days: [DayLog]) throws {
            try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
            try Backup.encoder().encode(Backup(version: 1, exportedAt: t0, days: days)).write(to: legacyURL)
        }
    }

    static func user(_ uid: String, email: String = "a@b.c") -> FirebaseUser {
        FirebaseUser(uid: uid, email: email, displayName: "A")
    }

    static func result(_ uid: String, email: String = "a@b.c", idToken: String? = nil) -> SignInResult {
        SignInResult(session: StoredSession(user: user(uid, email: email), refreshToken: "r-\(uid)"),
                     idToken: IDToken(value: idToken ?? "id-\(uid)", expiresAt: t0.addingTimeInterval(3600)))
    }

    func day(_ key: String, water: Int) -> DayLog {
        var d = DayLog(date: key)
        d.water = water
        return d
    }

    func record(_ key: String, water: Int) throws -> DayRecord {
        DayRecord(key: key, json: try DayCodec.json(day(key, water: water)), editedAt: t0, savedAt: nil)
    }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    func makeSession(_ env: Env) -> Session {
        let session = Session(deps: env.deps())
        session.start()
        return session
    }

    func signIn(_ session: Session, _ env: Env, uid: String = "u1", email: String = "a@b.c") async {
        env.auth.queueSignIn(.success(Self.result(uid, email: email)))
        await session.signIn(authenticate: env.authenticate)
    }

    /// Waits for the sync that `start()` runs in the background to give up offline,
    /// so it never writes after the test's folder is gone.
    func waitForLaunchSync(_ session: Session) async {
        var tries = 0
        while session.sync?.status != .waiting && tries < 400 {
            tries += 1
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    var newSetupStart: SetupStart {
        SetupStart(draft: SetupDraft(), startChoices: PlanNumbers.startChoices(today: "2027-03-10", adoptedLog: false),
                   defaultStart: "2027-03-08", weightHint: nil)
    }

    var accountPlan: PlanNumbers {
        var plan = PlanNumbers.placeholders
        plan.kcal = 1700
        plan.startKey = "2027-01-04"
        return plan
    }

    // MARK: Launch

    @Test func testHostTouchesNothing() throws {
        #expect(AppEnvironment.isTestHost)
        let env = Env()
        env.isTestHost = true
        try env.storeSession("u1", profile: accountPlan)
        let loadsBefore = env.vault.loadCalls
        let session = makeSession(env)
        #expect(session.phase == .signedOut(nil))
        #expect(env.vault.loadCalls == loadsBefore)
        #expect(env.auth.signInCalls == 0)
        #expect(env.auth.refreshCalls == 0)
        #expect(env.remote("u1").calls == 0)
        #expect(session.store == nil)
        #expect(env.planBox.current == .signedOut)
    }

    @Test func noConfigShowsNotSetUp() {
        let env = Env()
        env.config = nil
        let session = makeSession(env)
        #expect(session.phase == .signedOut(.notConfigured))
        #expect(env.vault.loadCalls == 0)
    }

    @Test func storedSessionOpensReadyWithoutNetwork() async throws {
        let env = Env()
        var plan = PlanNumbers.placeholders
        plan.kcal = 1800
        try env.storeSession("u1", profile: plan)
        env.remote("u1").offline = true
        let session = makeSession(env)
        #expect(session.phase == .ready)
        #expect(env.planBox.current.numbers.kcal == 1800)
        #expect(session.user?.uid == "u1")
        #expect(session.store != nil)
        // The sync runs in the background, after start() has returned.
        #expect(env.remote("u1").calls == 0)
        await waitForLaunchSync(session)
        #expect(env.remote("u1").calls > 0)
        #expect(session.phase == .ready)
    }

    /// A ready session from a stored account, its launch sync done offline, then the remote online with `remote`'s plan.
    private func readySession(remoteStamp: Date) async throws -> (Env, Session, RemoteProfile) {
        let env = Env()
        try env.storeSession("u1", profile: accountPlan)
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        var plan = accountPlan
        plan.kcal = 1750
        let served = RemoteProfile(plan: plan, setup: People.planA().setup, updatedAt: remoteStamp)
        env.remote("u1").profile = served
        env.remote("u1").offline = false
        return (env, session, served)
    }

    @Test func appBecameActiveAppliesANewerAccountPlan() async throws {
        let (env, session, served) = try await readySession(remoteStamp: t0.addingTimeInterval(60))
        let store = try #require(session.store)
        let revision = store.revision
        await session.appBecameActive()
        #expect(env.planBox.current == served.personalPlan.sanitized())
        #expect(store.revision == revision + 1)
        let cached = try #require(env.files("u1").readProfile())
        #expect(cached == served)
    }

    @Test func appBecameActiveDoesNotUploadAnOlderPendingPlanOverANewerOne() async throws {
        let (env, session, served) = try await readySession(remoteStamp: t0.addingTimeInterval(120))
        env.remote("u1").offline = true
        var mine = accountPlan
        mine.kcal = 1900
        await session.savePlan(.legacy(mine))
        #expect(session.sync?.hasPendingChanges == true)
        env.remote("u1").offline = false
        let saves = env.remote("u1").profileSaves
        await session.appBecameActive()
        #expect(env.remote("u1").profileSaves == saves)
        #expect(env.planBox.current == served.personalPlan.sanitized())
        #expect(try #require(env.files("u1").readProfile()) == served)
    }

    @Test func appBecameActiveKeepsTheSamePlan() async throws {
        let (env, session, _) = try await readySession(remoteStamp: t0)
        let store = try #require(session.store)
        let revision = store.revision
        let before = env.planBox.current
        await session.appBecameActive()
        #expect(env.planBox.current == before)
        #expect(store.revision == revision)
    }

    @Test func storedSessionWithoutProfileGoesToSetup() async throws {
        let env = Env()
        try env.storeSession("u1")
        env.remote("u1").offline = true
        let session = makeSession(env)
        #expect(session.phase == .setup(newSetupStart))
        #expect(session.store != nil)
        await waitForLaunchSync(session)
        #expect(session.sync?.status == .waiting)
    }

    @Test func storedSessionWithoutItsFolderSignsOut() throws {
        // The Keychain outlives a deleted app; its folder doesn't.
        let env = Env()
        try env.vault.save(StoredSession(user: Self.user("u1"), refreshToken: "r-u1"))
        let session = makeSession(env)
        #expect(session.phase == .signedOut(nil))
        #expect(env.vault.load() == nil)
        #expect(session.store == nil)
        #expect(!exists(env.files("u1").folder))
    }

    @Test func vaultWithoutAccountFileSignsOutAndKeepsFolder() throws {
        // A sign-in killed before it finished leaves the vault entry and a folder without account.json.
        let env = Env()
        try env.vault.save(StoredSession(user: Self.user("u1"), refreshToken: "r-u1"))
        let files = env.files("u1")
        try files.create()
        try Backup.encoder().encode(Backup(version: 1, exportedAt: t0, days: [day("2027-01-04", water: 3)]))
            .write(to: files.log)
        let session = makeSession(env)
        #expect(session.phase == .signedOut(nil))
        #expect(env.vault.load() == nil)
        #expect(session.store == nil)
        #expect(exists(files.folder))
        #expect(exists(files.log))
    }

    @Test func killedDuringAdoptOffersTheLogAgain() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1), day("2027-01-05", water: 2)])
        let question = AdoptQuestion(dayCount: 2, email: "a@b.c", differing: 0)
        let first = makeSession(env)
        await signIn(first, env)
        #expect(first.phase == .adopt(question))
        #expect(!exists(env.files("u1").account))
        // The app is killed at the question. The next launch builds a new session on the same phone.
        let relaunched = makeSession(env)
        #expect(relaunched.phase == .signedOut(nil))
        #expect(env.vault.load() == nil)
        #expect(exists(env.legacyURL))
        #expect(exists(env.files("u1").folder))
        await signIn(relaunched, env)
        #expect(relaunched.phase == .adopt(question))
    }

    @Test func storedSessionAfterAdoptKeepsTheOriginalStart() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1)])
        let first = makeSession(env)
        await signIn(first, env)
        await first.answerAdopt(.add(keepPhone: true))
        guard case .setup = first.phase else {
            Issue.record("Expected setup, got \(first.phase)")
            return
        }
        #expect(exists(env.keptLegacyURL))
        // The app is killed during setup, before Start. Today is 2027-03-10.
        let relaunched = makeSession(env)
        guard case .setup(let start) = relaunched.phase else {
            Issue.record("Expected setup, got \(relaunched.phase)")
            return
        }
        #expect(start.defaultStart == "2026-12-28")
        #expect(start.startChoices.first == "2026-12-28")
        // Let the launch sync finish before the test's folder goes.
        for _ in 0..<400 where relaunched.sync?.status != .saved { try await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: Sign-in

    @Test func newAccountGoesToSetup() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .setup(newSetupStart))
        #expect(env.vault.load() == Self.result("u1").session)
        #expect(env.auth.signInTokens == ["gid"])
        #expect(env.files("u1").readAccount() == Self.user("u1"))
        #expect(session.user == Self.user("u1"))
        #expect(session.store != nil)
    }

    @Test func existingAccountDownloadsAndIsReady() async throws {
        let env = Env()
        let remote = env.remote("u1")
        remote.profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        remote.served = try ["2027-01-04", "2027-01-05", "2027-01-06"].map { try record($0, water: 2) }
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .ready)
        #expect(session.store?.days.count == 3)
        #expect(env.planBox.current == .legacy(accountPlan))
        #expect(env.files("u1").readProfile()?.plan == accountPlan)
    }

    @Test func cancelledSignInIsQuiet() async {
        let env = Env()
        env.authenticator.error = GoogleSignInError.cancelled
        let session = makeSession(env)
        await session.signIn(authenticate: env.authenticate)
        #expect(session.phase == .signedOut(nil))
        #expect(env.vault.load() == nil)
        #expect(env.auth.signInCalls == 0)
    }

    @Test func offlineSignInSaysSo() async {
        let env = Env()
        env.auth.queueSignIn(.failure(AuthError.offline))
        let session = makeSession(env)
        await session.signIn(authenticate: env.authenticate)
        #expect(session.phase == .signedOut(.offline))
        #expect(env.vault.load() == nil)
        #expect(!exists(env.files("u1").folder))
    }

    @Test func offlineSignInDoesNotOpenTheSheet() async {
        let env = Env()
        env.online = false
        let session = makeSession(env)
        await session.signIn(authenticate: env.authenticate)
        #expect(session.phase == .signedOut(.offline))
        #expect(env.authenticator.calls == 0)
        #expect(env.auth.signInCalls == 0)
        #expect(env.vault.load() == nil)
    }

    @Test func failureAfterSavingUndoesTheSignIn() async {
        let env = Env()
        env.remote("u1").offline = true
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .signedOut(.offline))
        #expect(env.vault.load() == nil)
        #expect(!exists(env.files("u1").folder))
        #expect(session.store == nil)
        #expect(session.sync == nil)
        #expect(session.user == nil)
    }

    @Test func failedSignInKeepsAnEarlierCopy() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.store?.update("2027-01-04") { $0.water = 5 }
        session.handleSessionRejected()
        env.remote("u1").offline = true
        await signIn(session, env)
        #expect(session.phase == .signedOut(.offline))
        #expect(env.vault.load() == nil)
        #expect(try Store.readDays(at: env.files("u1").log).first?.water == 5)
    }

    @Test func otherErrorsMapWithoutCrashing() async {
        let cases: [(Error, SignInMessage?)] = [
            (URLError(.badServerResponse), .failed),
            (GoogleSignInError.stateMismatch, .failed),
            (NetError.offline, .offline),
            (ASWebAuthenticationSessionError(.canceledLogin), nil),
            (CancellationError(), nil),
        ]
        let env = Env()
        let session = makeSession(env)
        for (error, message) in cases {
            env.authenticator.error = error
            await session.signIn(authenticate: env.authenticate)
            #expect(session.phase == .signedOut(message), "\(error)")
        }
        #expect(env.vault.load() == nil)
    }

    @Test func signInWithoutConfigSaysNotSetUp() async {
        let env = Env()
        env.config = nil
        let session = makeSession(env)
        await session.signIn(authenticate: env.authenticate)
        #expect(session.phase == .signedOut(.notConfigured))
        #expect(env.authenticator.calls == 0)
        #expect(env.auth.signInCalls == 0)
    }

    // MARK: Adopting the legacy log

    @Test func legacyLogAsksToAdopt() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1), day("2027-01-05", water: 2)])
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .adopt(AdoptQuestion(dayCount: 2, email: "a@b.c", differing: 0)))
        #expect(exists(env.legacyURL))
    }

    @Test func adoptAddsDaysMarksPendingAndKeepsOldFile() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1), day("2027-01-05", water: 2)])
        let bytes = try Data(contentsOf: env.legacyURL)
        let session = makeSession(env)
        await signIn(session, env)
        await session.answerAdopt(.add(keepPhone: true))
        #expect(session.store?.days.keys.sorted() == ["2027-01-04", "2027-01-05"])
        #expect(session.sync?.hasPendingChanges == true)
        #expect(!exists(env.legacyURL))
        #expect(try Data(contentsOf: env.keptLegacyURL) == bytes)
        // Saved to the account's log right away, not only in memory.
        #expect(try Store.readDays(at: env.files("u1").log).count == 2)
    }

    @Test func newAccountAfterAdoptStartsOnOriginalDate() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1), day("2027-01-05", water: 2)])
        let session = makeSession(env)
        await signIn(session, env)
        await session.answerAdopt(.add(keepPhone: true))
        guard case .setup(let start) = session.phase else {
            Issue.record("Expected setup, got \(session.phase)")
            return
        }
        #expect(start.defaultStart == "2026-12-28")
        #expect(start.startChoices.first == "2026-12-28")
        #expect(start.draft == SetupDraft())
    }

    @Test func adoptKeepingTheAccountVersionSkipsDifferingDays() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1), day("2027-01-05", water: 2)])
        env.remote("u1").served = [try record("2027-01-05", water: 7)]
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .adopt(AdoptQuestion(dayCount: 2, email: "a@b.c", differing: 1)))
        await session.answerAdopt(.add(keepPhone: false))
        #expect(session.store?.days["2027-01-04"]?.water == 1)
        #expect(session.store?.days["2027-01-05"]?.water == 7)
    }

    @Test func hasPreSignInCopyFollowsTheKeptFile() async throws {
        let none = Env()
        #expect(!makeSession(none).hasPreSignInCopy)

        let adopt = Env()
        try adopt.writeLegacy([day("2027-01-04", water: 1)])
        let adopting = makeSession(adopt)
        await signIn(adopting, adopt)
        #expect(!adopting.hasPreSignInCopy)
        await adopting.answerAdopt(.add(keepPhone: true))
        #expect(adopting.hasPreSignInCopy)

        let decline = Env()
        try decline.writeLegacy([day("2027-01-04", water: 1)])
        let declining = makeSession(decline)
        await signIn(declining, decline)
        await declining.answerAdopt(.skip)
        #expect(declining.hasPreSignInCopy)
    }

    @Test func declineAdoptKeepsTheOldFileAndAddsNothing() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1), day("2027-01-05", water: 2)])
        let bytes = try Data(contentsOf: env.legacyURL)
        let session = makeSession(env)
        await signIn(session, env)
        await session.answerAdopt(.skip)
        #expect(session.store?.days.isEmpty == true)
        #expect(session.sync?.hasPendingChanges == false)
        #expect(!exists(env.legacyURL))
        #expect(try Data(contentsOf: env.keptLegacyURL) == bytes)
        #expect(session.phase == .setup(newSetupStart))
    }

    @Test func legacyLogWithoutValidDaysIsLeftAlone() async throws {
        let env = Env()
        try FileManager.default.createDirectory(at: env.documents, withIntermediateDirectories: true)
        try Data("not a log".utf8).write(to: env.legacyURL)
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .setup(newSetupStart))
        #expect(exists(env.legacyURL))
        #expect(!exists(env.keptLegacyURL))
    }

    @Test func answersOutsideTheirQuestionDoNothing() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        await session.answerAdopt(.add(keepPhone: true))
        await session.answerDiscard(false)
        #expect(session.phase == .setup(newSetupStart))
        #expect(env.vault.load() != nil)
    }

    // MARK: Plan and sign-out

    @Test func saveNumbersKeepsAPlanDownloadedWhileTheSheetWasOpen() async throws {
        let env = Env()
        try env.storeSession("u1")
        try JSONEncoder().encode(RemoteProfile(plan: accountPlan, updatedAt: t0.addingTimeInterval(-120)))
            .write(to: env.files("u1").profile)
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        // Adjust numbers opens on the plan in use, then a return to the app downloads a newer one with training.
        var numbers = session.currentPlan.numbers
        numbers.kcal = 1600
        let downloaded = People.planB()
        let training = try #require(downloaded.training)
        env.remote("u1").profile = RemoteProfile(plan: downloaded.numbers, setup: downloaded.setup,
                                                 training: training, updatedAt: t0.addingTimeInterval(-60))
        env.remote("u1").offline = false
        await session.appBecameActive()
        #expect(env.planBox.current.training == training)
        await session.saveNumbers(numbers)
        #expect(env.planBox.current.numbers == numbers)
        #expect(env.planBox.current.setup == downloaded.setup)
        #expect(env.planBox.current.training == training)
        #expect(env.files("u1").readProfile()?.training == training)
        #expect(env.remote("u1").profile?.plan == numbers)
        #expect(env.remote("u1").profile?.training == training)
    }

    @Test func saveNumbersKeepsThePlanInUsesStart() async throws {
        let env = Env()
        try env.storeSession("u1")
        try JSONEncoder().encode(RemoteProfile(plan: accountPlan, updatedAt: t0.addingTimeInterval(-120)))
            .write(to: env.files("u1").profile)
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        // The sheet opened on the old start, then a plan with a newer start arrives.
        var numbers = session.currentPlan.numbers
        numbers.kcal = 1600
        let oldStart = numbers.startKey
        let downloaded = People.planB(start: "2027-03-15")
        #expect(downloaded.numbers.startKey != oldStart)
        env.remote("u1").profile = RemoteProfile(plan: downloaded.numbers, setup: downloaded.setup,
                                                 training: downloaded.training, updatedAt: t0.addingTimeInterval(-60))
        env.remote("u1").offline = false
        await session.appBecameActive()
        #expect(env.planBox.current.numbers.startKey == "2027-03-15")
        await session.saveNumbers(numbers)
        var expected = numbers
        expected.startKey = "2027-03-15"
        #expect(env.planBox.current.numbers == expected)
        #expect(env.planBox.current.setup == downloaded.setup)
        #expect(env.remote("u1").profile?.plan == expected)
    }

    @Test func savePlanSetsTheBoxCachesAndUploads() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        var numbers = PlanNumbers.placeholders
        numbers.startKey = "2027-03-08"
        numbers.kcal = 1900
        let revision = session.store?.revision ?? -1
        await session.savePlan(.legacy(numbers))
        #expect(env.planBox.current == .legacy(numbers))
        #expect(env.files("u1").readProfile()?.plan == numbers)
        #expect(env.remote("u1").profile?.plan == numbers)
        #expect(session.phase == .ready)
        #expect(session.store?.revision == revision + 1)
    }

    // MARK: Each logged day keeps its workout

    /// A ready session on the legacy plan (`accountPlan`, starting Monday 2027-01-04; today is 2027-03-10), with a
    /// past Monday from the server that has a set and no record.
    private func legacySessionWithAnUnrecordedDay() async throws -> (Env, Session, Store) {
        let env = Env()
        env.remote("u1").profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        let session = makeSession(env)
        await signIn(session, env)
        let store = try #require(session.store)
        var past = DayLog(date: "2027-01-04")
        past.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)]
        store.applyRemote([past])
        #expect(store.day("2027-01-04").workout.exercises == nil)
        return (env, session, store)
    }

    @Test func savingNewTrainingFreezesPastDaysFirst() async throws {
        let (_, session, store) = try await legacySessionWithAnUnrecordedDay()
        await session.savePlan(People.planB())
        let record = try #require(store.day("2027-01-04").workout.exercises)
        #expect(store.day("2027-01-04").workout.session == "lowerA")
        #expect(record.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
    }

    @Test func savingTheSameTrainingLeavesDaysAlone() async throws {
        let (_, session, store) = try await legacySessionWithAnUnrecordedDay()
        var numbers = session.currentPlan.numbers
        numbers.kcal = 1600
        await session.savePlan(session.currentPlan.withNumbers(numbers))
        #expect(session.currentPlan.numbers.kcal == 1600)
        #expect(store.day("2027-01-04").workout.exercises == nil)
    }

    @Test func savingANewStartFreezesPastDays() async throws {
        let (_, session, store) = try await legacySessionWithAnUnrecordedDay()
        var numbers = session.currentPlan.numbers
        numbers.startKey = "2027-03-08"
        await session.savePlan(session.currentPlan.withNumbers(numbers))
        #expect(session.currentPlan.numbers.startKey == "2027-03-08")
        let record = try #require(store.day("2027-01-04").workout.exercises)
        #expect(record.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
    }

    @Test func editsStampWithThePlanInUseAndASwapRestampsToday() async throws {
        let (_, session, store) = try await legacySessionWithAnUnrecordedDay()
        // Today is a Wednesday, a walk day on the legacy plan; the person picks Lower A and logs a set.
        store.update("2027-03-10") { $0.workout.session = "lowerA" }
        store.setReps("2027-03-10", exercise: "gsq", index: 0, value: 8)
        #expect(store.day("2027-03-10").workout.exercises?.first?.id == "gsq")
        var swapped = session.currentPlan
        swapped.training = TrainingBuilder.swapped(swapped.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        await session.savePlan(swapped)
        // gsq has a logged set, so it stays (without its slot) before the swapped-in exercise.
        #expect(store.day("2027-03-10").workout.exercises?.map(\.id).prefix(2) == ["gsq", "legpress"])
        #expect(store.day("2027-03-10").workout.sets["gsq"] != nil)
        // The past day was frozen with the old plan first.
        #expect(store.day("2027-01-04").workout.exercises?.first?.id == "gsq")
    }

    /// The legacy session where today, Wednesday 2027-03-10, has a Lower A record with a logged set, then a new
    /// plan saved to start next Monday, with Lower A's first slot swapped. Returns today as it was before the save.
    private func laterPlanWaitingToStart() async throws -> (Env, Session, Store, DayLog) {
        let (env, session, store) = try await legacySessionWithAnUnrecordedDay()
        store.update("2027-03-10") { $0.workout.session = "lowerA" }
        store.setReps("2027-03-10", exercise: "gsq", index: 0, value: 8)
        let today = store.day("2027-03-10")
        #expect(today.workout.exercises?.first?.id == "gsq")
        var later = People.planA(start: "2027-03-15")
        later.training = TrainingBuilder.swapped(later.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        await session.savePlan(later)
        return (env, session, store, today)
    }

    @Test func aPlanStartingLaterLeavesTodaysRecord() async throws {
        let (_, session, store, today) = try await laterPlanWaitingToStart()
        #expect(session.currentPlan.numbers.startKey == "2027-03-15")
        #expect(store.day("2027-03-10") == today)
    }

    @Test func adjustNumbersAfterALaterStartLeavesTodaysRecord() async throws {
        let (_, session, store, today) = try await laterPlanWaitingToStart()
        var numbers = session.currentPlan.numbers
        numbers.kcal = 1600
        await session.saveNumbers(numbers)
        #expect(session.currentPlan.numbers.kcal == 1600)
        #expect(store.day("2027-03-10") == today)
    }

    @Test func aSwapInAWaitingPlanLeavesTodaysOldRecord() async throws {
        let (_, session, store, today) = try await laterPlanWaitingToStart()
        await session.swapExercise(sessionKey: "lowerA", slotId: "lowerA-3", to: "bwlunge")
        #expect(session.currentPlan.session("lowerA").exercises[2].id == "bwlunge")
        #expect(store.day("2027-03-10") == today)
    }

    @Test func savingSyncsBeforeFreezingSoANewerRemoteDayIsKept() async throws {
        let (env, session, store) = try await legacySessionWithAnUnrecordedDay()
        // The other phone edited the past day later; this phone hasn't downloaded it yet.
        var newer = store.day("2027-01-04")
        newer.notes = "Logged on the other phone"
        newer.workout.sets["drdl"] = [SetEntry(w: 30, r: 10)]
        env.remote("u1").served = [DayRecord(key: "2027-01-04", json: try DayCodec.json(newer),
                                             editedAt: t0.addingTimeInterval(60), savedAt: nil)]
        await session.savePlan(People.planB())
        let day = store.day("2027-01-04")
        #expect(day.notes == "Logged on the other phone")
        #expect(day.workout.sets["drdl"] == [SetEntry(w: 30, r: 10)])
        #expect(day.workout.exercises?.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        let uploaded = try #require(env.remote("u1").saved["2027-01-04"])
        #expect(try JSONDecoder().decode(DayLog.self, from: Data(uploaded.json.utf8)) == day)
    }

    @Test func savingOfflineStillSavesAndFreezes() async throws {
        let (env, session, store) = try await legacySessionWithAnUnrecordedDay()
        env.remote("u1").offline = true
        await session.savePlan(People.planB())
        #expect(session.currentPlan.training == People.planB().training)
        #expect(store.day("2027-01-04").workout.exercises?.first?.id == "gsq")
        #expect(session.sync?.hasPendingChanges == true)
    }

    @Test func saveNumbersKeepsAPlanAppliedDuringItsSync() async throws {
        let (env, session, _) = try await legacySessionWithAnUnrecordedDay()
        // A plan downloaded by a return to the app lands while the save's own sync runs.
        let downloaded = People.planB()
        let box = env.planBox
        env.remote("u1").onFetchDays = { box.set(downloaded) }
        var numbers = session.currentPlan.numbers
        numbers.kcal = 1600
        await session.saveNumbers(numbers)
        #expect(env.planBox.current.numbers == numbers)
        #expect(env.planBox.current.training == downloaded.training)
        #expect(env.planBox.current.setup == downloaded.setup)
    }

    // MARK: Swap and Change training

    @Test func swapSavesTheChoiceAndFreezesFirst() async throws {
        let (env, session, store) = try await legacySessionWithAnUnrecordedDay()
        await session.swapExercise(sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        #expect(session.currentPlan.session("lowerA").exercises[0].id == "legpress")
        #expect(session.currentPlan.isLegacy)
        // The past day was frozen with the plan from before the swap.
        let record = try #require(store.day("2027-01-04").workout.exercises)
        #expect(record.first?.id == "gsq")
        let training = try #require(session.currentPlan.training)
        #expect(env.remote("u1").profile?.training == training)
        #expect(env.files("u1").readProfile()?.training == training)
    }

    @Test func aSwapBeforeThePlansStartRestampsToday() async throws {
        // The plan starts on Monday 2027-03-29; today is Wednesday 2027-03-10, before it.
        let env = Env()
        var numbers = accountPlan
        numbers.startKey = "2027-03-29"
        env.remote("u1").profile = RemoteProfile(plan: numbers, updatedAt: t0)
        let session = makeSession(env)
        await signIn(session, env)
        let store = try #require(session.store)
        #expect(session.currentPlan.numbers.startKey == "2027-03-29")
        // Today the person picked Lower A and logged a set, so today has a record.
        store.update("2027-03-10") { $0.workout.session = "lowerA" }
        store.setReps("2027-03-10", exercise: "gsq", index: 0, value: 8)
        #expect(store.day("2027-03-10").workout.exercises?.first?.id == "gsq")
        await session.swapExercise(sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        #expect(session.currentPlan.numbers.startKey == "2027-03-29")
        // gsq has a logged set, so it stays (without its slot) before the swapped-in exercise.
        #expect(store.day("2027-03-10").workout.exercises?.map(\.id).prefix(2) == ["gsq", "legpress"])
        #expect(store.day("2027-03-10").workout.sets["gsq"] != nil)
    }

    @Test func useTheSuggestedExerciseClearsTheSwap() async throws {
        let (_, session, _) = try await legacySessionWithAnUnrecordedDay()
        await session.swapExercise(sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        await session.swapExercise(sessionKey: "lowerA", slotId: "lowerA-1", to: nil)
        #expect(session.currentPlan.trainingPlan == TrainingBuilder.build(.legacy))
    }

    @Test func swapForASlotThePlanNoLongerHasChangesNothing() async throws {
        let (_, session, _) = try await legacySessionWithAnUnrecordedDay()
        // Another phone moved the plan to three full-body days while the Swap sheet was open here.
        await session.changeTraining(People.training(days: 3))
        let before = session.currentPlan
        await session.swapExercise(sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        #expect(session.currentPlan == before)
        #expect(!(session.currentPlan.training?.sessions.contains { $0.key == "lowerA" } ?? true))
    }

    @Test func changeTrainingRebuildsTrainingOnly() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        await session.savePlan(People.planA(start: "2027-03-08"))
        let before = session.currentPlan
        await session.changeTraining(People.training(days: 3))
        let after = session.currentPlan
        #expect(after.numbers == before.numbers)
        #expect(after.numbers.startKey == "2027-03-08")
        #expect(after.setup?.timeline == before.setup?.timeline)
        #expect(after.setup?.answers.training == People.training(days: 3))
        #expect(after.trainingPlan.week.filter { TrainingTemplates.kind($0) == .lift }.count == 3)
        #expect(env.remote("u1").profile?.training == after.training)
    }

    @Test func newPlanStartPrefillsALegacyPlansTraining() async throws {
        let (_, session, _) = try await legacySessionWithAnUnrecordedDay()
        await session.changeTraining(People.training(days: 3))
        #expect(session.currentPlan.isLegacy)
        let training = try #require(session.currentPlan.training)
        let draft = session.newPlanStart().draft
        #expect(draft.training == training.answers)
        #expect(draft.about == nil && draft.goalWeight == nil && draft.food == nil)
    }

    /// A ready session on the cached legacy plan (`accountPlan`), its launch sync done offline, with a past Monday
    /// from the server that has a set and no record. Then the remote comes online serving `served`, saved later.
    private func legacySessionThenDownload(_ served: PersonalPlan) async throws -> (Env, Session, Store) {
        let env = Env()
        try env.storeSession("u1", profile: accountPlan)
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        let store = try #require(session.store)
        var past = DayLog(date: "2027-01-04")
        past.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)]
        store.applyRemote([past])
        #expect(store.day("2027-01-04").workout.exercises == nil)
        env.remote("u1").profile = RemoteProfile(plan: served.numbers, setup: served.setup, training: served.training,
                                                 updatedAt: t0.addingTimeInterval(60))
        env.remote("u1").offline = false
        return (env, session, store)
    }

    @Test func downloadedTrainingChangeFreezesPastDaysFirst() async throws {
        let downloaded = PersonalPlan.legacy(accountPlan).withTraining(People.training(days: 3))
        let (env, session, store) = try await legacySessionThenDownload(downloaded)
        await session.appBecameActive()
        #expect(env.planBox.current.training == downloaded.training)
        #expect(env.planBox.current.numbers == accountPlan)
        let record = try #require(store.day("2027-01-04").workout.exercises)
        #expect(store.day("2027-01-04").workout.session == "lowerA")
        #expect(record.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
    }

    @Test func downloadedNumbersOnlyLeaveUnrecordedDaysAlone() async throws {
        var numbers = accountPlan
        numbers.kcal = 1750
        let (env, session, store) = try await legacySessionThenDownload(.legacy(numbers))
        await session.appBecameActive()
        #expect(env.planBox.current.numbers.kcal == 1750)
        #expect(store.day("2027-01-04").workout.exercises == nil)
    }

    @Test func setupDraftResumesAfterRelaunch() async throws {
        let env = Env()
        let first = makeSession(env)
        await signIn(first, env)
        let draft = SetupDraft(step: .training, about: People.a, goalWeight: 80)
        first.saveSetupDraft(draft)
        let relaunched = makeSession(env)
        guard case .setup(let start) = relaunched.phase else { Issue.record("\(relaunched.phase)"); return }
        #expect(start.draft == draft)
        await waitForLaunchSync(relaunched)
    }

    @Test func unreadableDraftStartsFresh() async throws {
        let env = Env()
        let first = makeSession(env)
        await signIn(first, env)
        try Data("garbage".utf8).write(to: env.files("u1").setupDraft)
        let relaunched = makeSession(env)
        #expect(relaunched.phase == .setup(newSetupStart))
        await waitForLaunchSync(relaunched)
    }

    @Test func savePlanFromSetupGoesReadyAndKeepsTheAnswers() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.saveSetupDraft(SetupDraft(step: .review))
        let plan = People.planA(start: "2027-03-08")
        await session.savePlan(plan)
        #expect(session.phase == .ready)
        #expect(env.planBox.current == plan)
        #expect(env.remote("u1").profile?.setup == plan.setup)
        #expect(env.files("u1").readProfile()?.personalPlan == plan)
        #expect(!exists(env.files("u1").setupDraft))
    }

    @Test func newPlanStartPrefillsAnswersAndTheLatestWeight() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        await session.savePlan(People.planA(start: "2027-03-08"))
        session.store?.update("2027-03-09") { $0.weight = 91.0 }
        let start = session.newPlanStart()
        // The plan’s answers, but About you opens on the log’s latest weight rather than the old plan’s.
        var latest = People.a
        latest.weightKg = 91.0
        #expect(start.draft.about == latest && start.draft.goalWeight == 80 && start.draft.step == .about)
        #expect(SetupFlowRules.prefillWeight(hint: start.weightHint, draft: start.draft.about) == 91.0)
        #expect(start.draft.startKey == nil)
        #expect(start.weightHint == 91.0)
        #expect(start.startChoices == ["2027-03-08", "2027-03-15", "2027-03-22", "2027-03-29", "2027-04-05"])
        #expect(start.defaultStart == "2027-03-08")
    }

    @Test func setupDraftIsOnlySavedDuringSetup() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        await session.savePlan(People.planA(start: "2027-03-08"))
        #expect(session.phase == .ready)
        session.saveSetupDraft(SetupDraft(step: .goal))
        #expect(!exists(env.files("u1").setupDraft))
    }

    @Test func savePlanCutShortByARejectedSessionKeepsTheDraft() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.saveSetupDraft(SetupDraft(step: .review))
        env.remote("u1").failure = .sessionRejected
        await session.savePlan(People.planA(start: "2027-03-08"))
        #expect(session.phase == .signedOut(.sessionEnded))
        // Signing in again as the same account resumes setup from the kept folder.
        #expect(exists(env.files("u1").setupDraft))
    }

    @Test func signOutWithUnsentChangesAsksFirst() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        env.remote("u1").offline = true
        session.store?.update("2027-01-04") { $0.water = 3 }
        let phase = session.phase
        #expect(await session.signOut(force: false) == .unsentChanges)
        #expect(exists(env.files("u1").folder))
        #expect(env.vault.load() != nil)
        #expect(session.store != nil)
        #expect(session.phase == phase)
    }

    @Test func signOutDownloadsBeforeUploading() async {
        // An older edit on this phone must not overwrite a newer one from another device.
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.store?.update("2027-01-04") { $0.water = 3 }
        let before = env.remote("u1").callNames.count
        #expect(await session.signOut(force: false) == .done)
        #expect(Array(env.remote("u1").callNames.dropFirst(before)) == ["fetchDays", "saveDays"])
    }

    @Test func signOutWhenTheKeychainWontDeleteReportsFailure() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        env.vault.failDelete = true
        let phase = session.phase
        let store = session.store
        #expect(await session.signOut(force: false) == .failed)
        #expect(exists(env.files("u1").folder))
        #expect(session.store === store)
        #expect(session.phase == phase)
        #expect(env.vault.load() != nil)
    }

    @Test func forcedSignOutClearsEverything() async {
        let env = Env()
        env.remote("u1").profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        let session = makeSession(env)
        await signIn(session, env)
        #expect(env.planBox.current == .legacy(accountPlan))
        env.remote("u1").offline = true
        session.store?.update("2027-01-04") { $0.water = 3 }
        #expect(await session.signOut(force: true) == .done)
        #expect(!exists(env.files("u1").folder))
        #expect(env.vault.load() == nil)
        #expect(env.planBox.current == .signedOut)
        #expect(session.phase == .signedOut(nil))
        #expect(session.store == nil)
        #expect(session.sync == nil)
        #expect(session.user == nil)
    }

    @Test func backgroundSavesTheLogAndUploads() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.store?.update("2027-01-04") { $0.water = 4 }
        session.appWentToBackground()
        #expect(try Store.readDays(at: env.files("u1").log).first?.water == 4)
        var tries = 0
        while env.remote("u1").saved["2027-01-04"] == nil && tries < 400 {
            tries += 1
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(env.remote("u1").saved["2027-01-04"] != nil)
    }

    // MARK: Rejected sessions

    @Test func rejectedSessionKeepsLocalCopy() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.store?.update("2027-01-04") { $0.water = 5 }
        session.handleSessionRejected()
        #expect(session.phase == .signedOut(.sessionEnded))
        #expect(exists(env.files("u1").folder))
        #expect(env.vault.load() == nil)
        #expect(session.store == nil)
        #expect(env.planBox.current == .signedOut)

        await signIn(session, env)
        #expect(session.store?.days["2027-01-04"]?.water == 5)
    }

    @Test func syncRejectionSignsOut() async {
        let env = Env()
        env.remote("u1").profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .ready)
        env.remote("u1").failure = .sessionRejected
        await session.appBecameActive()
        #expect(session.phase == .signedOut(.sessionEnded))
        #expect(exists(env.files("u1").folder))
        #expect(env.vault.load() == nil)
    }

    @Test func differentAccountAsksBeforeRemovingKeptCopy() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env, uid: "u0", email: "zero@b.c")
        session.handleSessionRejected()
        await signIn(session, env, uid: "u1", email: "a@b.c")
        #expect(session.phase == .confirmDiscard(email: "zero@b.c"))
        await session.answerDiscard(false)
        #expect(session.phase == .signedOut(nil))
        #expect(exists(env.files("u0").folder))
        #expect(!exists(env.files("u1").folder))
        #expect(env.vault.load() == nil)
    }

    @Test func removingTheKeptCopyContinuesSignIn() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env, uid: "u0", email: "zero@b.c")
        session.handleSessionRejected()
        await signIn(session, env, uid: "u1", email: "a@b.c")
        await session.answerDiscard(true)
        #expect(!exists(env.files("u0").folder))
        #expect(session.phase == .setup(newSetupStart))
        #expect(env.vault.load()?.user.uid == "u1")
    }

    // MARK: Delete account

    @Test func deleteRemovesRemoteThenAccountThenLocal() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        let folder = env.files("u1").folder
        let log = EventLog()
        @Sendable func folderExists() -> Bool { FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) }
        env.remote("u1").onDeleteEverything = { log.add("deleteEverything, folder \(folderExists())") }
        env.auth.onDeleteAccount = { log.add("deleteAccount, folder \(folderExists())") }
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .done)
        log.add("after, folder \(folderExists())")
        #expect(log.events == ["deleteEverything, folder true", "deleteAccount, folder true", "after, folder false"])
        #expect(env.auth.deletedIDTokens == ["id-u1"])
        #expect(session.phase == .signedOut(nil))
        #expect(env.vault.load() == nil)
        #expect(session.store == nil)
    }

    @Test func deleteDownloadsBeforeUploading() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        session.store?.update("2027-01-04") { $0.water = 3 }
        let before = env.remote("u1").callNames.count
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .done)
        #expect(Array(env.remote("u1").callNames.dropFirst(before)) == ["fetchDays", "saveDays", "deleteEverything"])
    }

    @Test func deleteWithAnOldSignInReauthenticatesOnce() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        env.auth.queueDelete(.failure(AuthError.credentialTooOld))
        env.auth.queueSignIn(.success(Self.result("u1", idToken: "id-fresh")))
        let log = EventLog()
        env.remote("u1").onDeleteEverything = { log.add("deleteEverything") }
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .done)
        #expect(env.authenticator.calls == 2)
        #expect(env.auth.deletedIDTokens == ["id-u1", "id-fresh"])
        #expect(log.events == ["deleteEverything"])
        #expect(session.phase == .signedOut(nil))
    }

    @Test func deleteRemovesBackupExports() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        try FileManager.default.createDirectory(at: env.exports, withIntermediateDirectories: true)
        let backup = env.exports.appendingPathComponent("daily-log-backup-2027-03-10.json")
        let other = env.exports.appendingPathComponent("something-else.json")
        try Data("{}".utf8).write(to: backup)
        try Data("{}".utf8).write(to: other)
        // A failed delete leaves the exports alone.
        env.remote("u1").offline = true
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(exists(backup))
        env.remote("u1").offline = false
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .done)
        #expect(!exists(backup))
        #expect(exists(other))
    }

    @Test func failedDeleteStaysSignedIn() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        let phase = session.phase
        env.remote("u1").offline = true
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(env.auth.deleteCalls == 0)
        #expect(session.phase == phase)
        #expect(session.store != nil)
        #expect(env.vault.load() != nil)
        #expect(exists(env.files("u1").folder))
    }

    @Test func reauthenticatingAsAnotherAccountFailsTheDelete() async {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        env.auth.queueDelete(.failure(AuthError.credentialTooOld))
        env.auth.queueSignIn(.success(Self.result("u2")))
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(env.auth.deletedIDTokens == ["id-u1"])
        #expect(env.vault.load()?.user.uid == "u1")
        #expect(session.user?.uid == "u1")
        #expect(!exists(env.files("u2").folder))
        #expect(exists(env.files("u1").folder))
    }

    @Test func nothingUploadsWhileTheAccountIsBeingDeleted() async throws {
        let env = Env()
        let remote = env.remote("u1")
        remote.profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .ready)
        let log = EventLog()
        remote.onDeleteEverything = { log.add("deleteEverything") }
        remote.onSaveDays = { log.add("saveDays") }
        env.auth.queueDelete(.failure(AuthError.credentialTooOld))
        env.auth.queueSignIn(.success(Self.result("u1", idToken: "id-fresh")))
        // The re-authentication sheet: the app goes inactive and active again, and a stray edit lands.
        let result = await session.deleteAccount { url, scheme in
            session.store?.update("2027-01-04") { $0.water = 6 }
            await session.appBecameActive()
            session.appWentToBackground()
            return try await env.authenticate(url, scheme)
        }
        try await Task.sleep(for: .milliseconds(50))
        #expect(result == .done)
        #expect(log.events == ["deleteEverything"])
        #expect(remote.saveBatches.isEmpty)
    }

    @Test func failedDeleteAfterRemovingDataReuploadsEverything() async throws {
        let env = Env()
        let remote = env.remote("u1")
        remote.profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        let keys = ["2027-01-04", "2027-01-05", "2027-01-06"]
        remote.served = try keys.map { try record($0, water: 2) }
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .ready)
        env.auth.queueDelete(.failure(AuthError.credentialTooOld))
        env.authenticator.error = GoogleSignInError.cancelled
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(remote.saved.isEmpty)
        #expect(remote.profile == nil)
        #expect(session.phase == .ready)
        #expect(session.sync?.hasPendingChanges == true)
        #expect(await session.sync?.uploadPending() == true)
        #expect(remote.saved.keys.sorted() == keys)
        #expect(remote.profile?.plan == accountPlan)
    }

    @Test func deleteAsAnotherAccountReuploadsEverything() async throws {
        let env = Env()
        let remote = env.remote("u1")
        remote.served = [try record("2027-01-04", water: 2)]
        let session = makeSession(env)
        await signIn(session, env)
        env.auth.queueDelete(.failure(AuthError.credentialTooOld))
        env.auth.queueSignIn(.success(Self.result("u2")))
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(session.sync?.hasPendingChanges == true)
        #expect(await session.sync?.uploadPending() == true)
        #expect(remote.saved.keys.sorted() == ["2027-01-04"])
    }

    @Test func failedRemovalStillReuploadsEverything() async throws {
        // deleteEverything takes several requests, so its own failure can leave the account's copy partly gone.
        let env = Env()
        let remote = env.remote("u1")
        remote.served = [try record("2027-01-04", water: 2)]
        let session = makeSession(env)
        await signIn(session, env)
        remote.deleteFailsPartway = .offline
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(remote.served.isEmpty)
        #expect(session.sync?.hasPendingChanges == true)
        #expect(await session.sync?.uploadPending() == true)
        #expect(remote.saved.keys.sorted() == ["2027-01-04"])
    }

    @Test func deleteStopsBeforeRemovingAnythingWhenItCannotDownload() async throws {
        let env = Env()
        let remote = env.remote("u1")
        remote.profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        remote.served = [try record("2027-01-04", water: 2)]
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.sync?.hasPendingChanges == false)
        remote.offline = true
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(!remote.callNames.contains("deleteEverything"))
        #expect(env.auth.deleteCalls == 0)
        #expect(session.phase == .ready)
        #expect(session.sync?.hasPendingChanges == false)
        // The engine was never stopped: it syncs again once the connection is back.
        remote.offline = false
        session.store?.update("2027-01-05") { $0.water = 1 }
        #expect(await session.sync?.uploadPending() == true)
        #expect(remote.saved["2027-01-05"] != nil)
    }

    @Test func deleteBringsTheLocalCopyUpToDateFirst() async throws {
        let env = Env()
        let remote = env.remote("u1")
        remote.profile = RemoteProfile(plan: accountPlan, updatedAt: t0)
        remote.served = [try record("2027-01-04", water: 2)]
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.store?.days["2027-01-04"]?.water == 2)
        // Another device edits the day after this phone last downloaded.
        var newer = day("2027-01-04", water: 9)
        newer.steps = 8000
        remote.served = [DayRecord(key: "2027-01-04", json: try DayCodec.json(newer),
                                   editedAt: t0.addingTimeInterval(60), savedAt: nil)]
        let before = remote.callNames.count
        env.auth.queueDelete(.failure(AuthError.credentialTooOld))
        env.authenticator.error = GoogleSignInError.cancelled
        #expect(await session.deleteAccount(authenticate: env.authenticate) == .failed)
        #expect(Array(remote.callNames.dropFirst(before)) == ["fetchDays", "deleteEverything"])
        #expect(await session.sync?.uploadPending() == true)
        let uploaded = try #require(remote.saved["2027-01-04"])
        let restored = DayCodec.day(DayRecord(key: uploaded.key, json: uploaded.json,
                                              editedAt: uploaded.editedAt, savedAt: nil))
        #expect(restored == newer)
        #expect(remote.profile?.plan == accountPlan)
    }

    @Test func rotationSavesOnlyOverTheSameAccount() throws {
        let vault = FakeVault()
        let save = Session.rotationSaver(vault: vault, user: Self.user("u1"))
        save("r2")
        #expect(vault.load() == nil)
        try vault.save(StoredSession(user: Self.user("u1"), refreshToken: "r1"))
        save("r2")
        #expect(vault.load() == StoredSession(user: Self.user("u1"), refreshToken: "r2"))
        let other = StoredSession(user: Self.user("u2"), refreshToken: "x")
        try vault.save(other)
        save("r3")
        #expect(vault.load() == other)
    }

    // MARK: Meals

    /// Person A's plan at 2,000 kcal and 150 g protein, with `meals`.
    static func mealPlan(_ meals: MealPlan?) -> PersonalPlan {
        var plan = People.planA(start: "2027-03-08")
        plan.numbers.kcal = 2000
        plan.numbers.protein = 150
        return plan.withMeals(meals)
    }

    /// A ready session from a stored account on `mealPlan(meals)`, its launch sync done offline, then the remote
    /// online. With `writing` false the build can't write meals, so nothing is written behind the test's back.
    private func mealSession(_ meals: MealPlan?, writing: Bool = true) async throws -> (Env, Session) {
        let env = Env()
        env.mealWriter.isConfigured = writing
        try env.storeSession("u1", plan: Self.mealPlan(meals))
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        env.remote("u1").offline = false
        return (env, session)
    }

    /// Waits until no meal is being written: every result has landed and its save has finished.
    func waitForMeals(_ session: Session) async {
        for _ in 0..<400 where session.meals?.inFlight.isEmpty == false {
            try? await Task.sleep(for: .milliseconds(5))
        }
        if session.meals?.inFlight.isEmpty == false { Issue.record("Meals still being written") }
    }

    func waitUntil(_ what: String, _ condition: () -> Bool) async {
        for _ in 0..<400 where !condition() {
            try? await Task.sleep(for: .milliseconds(5))
        }
        if !condition() { Issue.record("Timed out waiting for \(what)") }
    }

    @Test func mealWritingIsOpenInSetupAndReady() async throws {
        let env = Env()
        try env.storeSession("u1", profile: accountPlan)
        env.remote("u1").offline = true
        let ready = makeSession(env)
        #expect(ready.phase == .ready)
        #expect(ready.meals != nil)
        await waitForLaunchSync(ready)

        let other = Env()
        let setup = makeSession(other)
        #expect(setup.meals == nil)
        await signIn(setup, other)
        guard case .setup = setup.phase else {
            Issue.record("Expected setup, got \(setup.phase)")
            return
        }
        #expect(setup.meals != nil)
        #expect(await setup.signOut(force: true) == .done)
        #expect(setup.meals == nil)
    }

    @Test func aStraySetupMealsFileIsDiscardedWhenTheAccountOpensReady() async throws {
        // Start a new plan was killed on its review screen: the flow keeps no draft, so its meals go nowhere.
        for meals in [MealSamples.full(generation: "p1"), nil] {
            let env = Env()
            env.mealWriter.isConfigured = false
            try env.storeSession("u1", plan: Self.mealPlan(meals))
            try env.files("u1").writeSetupMeals(MealSamples.full(generation: "s-old").emptied("lunch"))
            env.remote("u1").offline = true
            let session = makeSession(env)
            #expect(session.phase == .ready)
            #expect(session.meals?.setupMeals == nil)
            #expect(!exists(env.files("u1").setupMeals))
            #expect(session.currentPlan.meals == meals)
            await waitForLaunchSync(session)
        }
    }

    @Test func aStraySetupMealsFileIsDiscardedWhenSignInFinishesReady() async throws {
        let env = Env()
        env.mealWriter.isConfigured = false
        let plan = Self.mealPlan(MealSamples.full(generation: "p1"))
        env.remote("u1").profile = RemoteProfile(plan: plan.numbers, setup: plan.setup, training: plan.training,
                                                 meals: plan.meals, updatedAt: t0)
        // A folder left on the phone (a rejected session keeps it) still holds a new plan's setup meals.
        try FileManager.default.createDirectory(at: env.files("u1").folder, withIntermediateDirectories: true)
        try env.files("u1").writeSetupMeals(MealSamples.full(generation: "s-old").emptied("lunch"))
        let session = makeSession(env)
        await signIn(session, env)
        #expect(session.phase == .ready)
        #expect(session.meals?.setupMeals == nil)
        #expect(!exists(env.files("u1").setupMeals))
        #expect(session.currentPlan.meals == plan.meals)
    }

    @Test func setupMealsOfThePlansGenerationAreHandedOverAtLaunch() async throws {
        // Start saved the plan with setup's meals, then the app was killed before the hand-over.
        let env = Env()
        env.mealWriter.isConfigured = false
        let setup = MealSamples.full(generation: "p1").emptied("dinner")
        try env.storeSession("u1", plan: Self.mealPlan(setup.emptied("lunch")))
        try env.files("u1").writeSetupMeals(setup)
        env.remote("u1").offline = true
        let session = makeSession(env)
        #expect(session.phase == .ready)
        await waitUntil("the hand-over") { session.meals?.setupMeals == nil }
        #expect(session.currentPlan.meals == setup)
        #expect(!exists(env.files("u1").setupMeals))
        await waitForLaunchSync(session)
    }

    @Test func setupMealsAreKeptWhenTheAccountOpensIntoSetup() async throws {
        let env = Env()
        env.mealWriter.isConfigured = false
        try env.storeSession("u1")
        let setup = MealSamples.full(generation: "s1").emptied("lunch")
        try env.files("u1").writeSetupMeals(setup)
        let session = makeSession(env)
        guard case .setup = session.phase else {
            Issue.record("Expected setup, got \(session.phase)")
            return
        }
        #expect(session.meals?.setupMeals == setup)
        #expect(env.files("u1").readSetupMeals() == setup)
    }

    @Test func notForMeReplacesAnOptionAndSavesTheReason() async throws {
        let (env, session) = try await mealSession(MealSamples.full())
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        let second = try #require(session.currentPlan.meals?.slot("lunch")?.options[1])
        await session.notForMe(slotId: "lunch", mealId: second.id, reason: "Rajma bowl: Takes too long")
        let uploaded = try #require(env.remote("u1").profile?.meals)
        #expect(uploaded.slot("lunch")?.options.count == 2)
        #expect(uploaded.slot("lunch")?.options.contains { $0.id == second.id } == false)
        #expect(uploaded.reasons == ["Rajma bowl: Takes too long"])
        await waitForMeals(session)
        let prompt = try #require(env.mealWriter.calls.first?.prompt)
        #expect(prompt.contains("Write 1 meal options for lunch"))
        #expect(prompt.contains("Rajma bowl: Takes too long"))
        #expect(session.currentPlan.meals?.slot("lunch")?.options.count == 3)
        #expect(env.remote("u1").profile?.meals?.slot("lunch")?.options.count == 3)
    }

    @Test func changeFoodRewritesTheMeals() async throws {
        let old = MealSamples.full(reasons: ["Rajma bowl: Takes too long"])
        let (env, session) = try await mealSession(old, writing: false)
        var food = People.food
        food.cuisines = ["Thai"]
        food.dislikes = "  mushrooms "
        await session.changeFood(food, clearReasons: false)
        let uploaded = try #require(env.remote("u1").profile)
        let meals = try #require(uploaded.meals)
        #expect(meals.generation != old.generation)
        #expect(!meals.generation.isEmpty)
        #expect(meals.food == food.cleaned())
        #expect(meals.slots.allSatisfy { $0.options.isEmpty && $0.wanted == 3 })
        #expect(meals.reasons == old.reasons)
        #expect(uploaded.setup?.answers.food == food.cleaned())
        #expect(session.currentPlan.meals == meals)

        await session.changeFood(food, clearReasons: true)
        let again = try #require(env.remote("u1").profile?.meals)
        #expect(again.reasons.isEmpty)
        #expect(again.generation != meals.generation)
    }

    @Test func newMealIdeasKeepsOldOptionsUntilNewOnesArrive() async throws {
        let old = MealSamples.full()
        let (env, session) = try await mealSession(old)
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        await session.newMealIdeas()
        let now = try #require(session.currentPlan.meals)
        #expect(now.generation != old.generation)
        #expect(now.slots.allSatisfy { $0.replacing && $0.options == old.slot($0.id)?.options })
        await waitForMeals(session)
        let after = try #require(session.currentPlan.meals)
        #expect(after.generation == now.generation)
        #expect(after.slots.allSatisfy { slot in
            !slot.replacing && slot.options.count == 3 && slot.options.allSatisfy { $0.name.hasPrefix("New") }
        })
    }

    @Test func newMealIdeasWithoutMealsWritesFromTheSetupFood() async throws {
        let (_, session) = try await mealSession(nil, writing: false)
        await session.newMealIdeas()
        let meals = try #require(session.currentPlan.meals)
        #expect(meals.food == session.currentPlan.setup?.answers.food)
        #expect(meals.dailyKcal == 2000)
        #expect(meals.slots.allSatisfy { $0.options.isEmpty && $0.wanted == 3 && !$0.replacing })

        // A legacy plan without meals has no food answers to write from.
        let env = Env()
        try env.storeSession("u1", profile: accountPlan)
        env.remote("u1").offline = true
        let legacy = makeSession(env)
        await waitForLaunchSync(legacy)
        await legacy.newMealIdeas()
        #expect(legacy.currentPlan.meals == nil)
    }

    @Test func newMealIdeasWithMealsThatHaveNoDietDoesNothing() async throws {
        // A legacy plan whose meals' food lost its diet: there is no setup food to write for, so Change food is the
        // way out.
        var meals = MealSamples.full()
        meals.food = .defaults
        let env = Env()
        try env.storeSession("u1", plan: Self.legacyWithMeals(meals))
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        env.remote("u1").offline = false
        await session.newMealIdeas()
        await waitForMeals(session)
        #expect(session.currentPlan.meals == meals)
        #expect(env.mealWriter.calls.isEmpty)
    }

    static func legacyWithMeals(_ meals: MealPlan) -> PersonalPlan {
        People.legacy(start: "2027-03-08").withMeals(meals)
    }

    @Test func targetRewriteAndKeep() async throws {
        let old = MealSamples.full()
        let (env, session) = try await mealSession(old, writing: false)
        var numbers = session.currentPlan.numbers
        numbers.kcal = 2400
        await session.saveNumbers(numbers)
        #expect(MealDisplay.targetChanged(session.currentPlan))

        await session.keepMealsForTarget()
        #expect(!MealDisplay.targetChanged(session.currentPlan))
        #expect(session.currentPlan.meals?.slots == old.slots)
        #expect(env.remote("u1").profile?.meals?.keptKcal == 2400)

        await session.rewriteMealsForTarget()
        let meals = try #require(session.currentPlan.meals)
        #expect(meals.dailyKcal == 2400)
        #expect(meals.generation != old.generation)
        #expect(meals.slots.allSatisfy { $0.replacing && $0.wanted == 3 && $0.options == old.slot($0.id)?.options })
        #expect(!MealDisplay.targetChanged(session.currentPlan))
        #expect(env.remote("u1").profile?.meals == meals)
    }

    @Test func launchResumesPendingPlanSlots() async throws {
        let env = Env()
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        try env.storeSession("u1", plan: Self.mealPlan(MealSamples.full().emptied("lunch")))
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForMeals(session)
        await waitForLaunchSync(session)
        #expect(env.mealWriter.calls.count == 1)
        #expect(env.mealWriter.calls.first?.prompt.contains("for lunch") == true)
        #expect(session.currentPlan.meals?.slot("lunch")?.options.count == 3)
    }

    @Test func comingBackOnlineResumesPendingPlanSlots() async throws {
        let env = Env()
        env.online = false
        try env.storeSession("u1", plan: Self.mealPlan(MealSamples.full().emptied("lunch")))
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        #expect(env.mealWriter.calls.isEmpty)
        #expect(session.meals?.online == false)

        env.online = true
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        await session.appBecameActive()
        await waitForMeals(session)
        #expect(env.mealWriter.calls.count == 1)
        #expect(env.mealWriter.calls.first?.prompt.contains("for lunch") == true)
        #expect(session.currentPlan.meals?.slot("lunch")?.options.count == 3)
    }

    @Test func mealSavesDontResetTheTabsFields() async throws {
        var meals = MealSamples.full()
        let b = try #require(meals.slots.firstIndex { $0.id == "breakfast" })
        meals.slots[b].options.removeLast(2)
        meals.slots[b].failed = true
        let (env, session) = try await mealSession(meals)
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "More") }
        let store = try #require(session.store)
        let writing = try #require(session.meals)
        let storeRevision = store.revision
        let mealsRevision = writing.revision
        await session.writeMore(slotId: "breakfast")
        #expect(session.currentPlan.meals?.slot("breakfast")?.wanted == 2)
        #expect(store.revision == storeRevision)
        #expect(writing.revision > mealsRevision)
        await waitForMeals(session)
        #expect(session.currentPlan.meals?.slot("breakfast")?.options.count == 3)
        #expect(store.revision == storeRevision)
    }

    @Test func comingBackDuringSignInLeavesMealWritingRunning() async throws {
        let env = Env()
        try env.writeLegacy([day("2027-01-04", water: 1)])
        let session = makeSession(env)
        await signIn(session, env)
        guard case .adopt = session.phase else {
            Issue.record("Expected the adopt question, got \(session.phase)")
            return
        }
        // The app leaves the screen at the question and comes back before it's answered.
        session.appWentToBackground()
        await session.appBecameActive()
        await session.answerAdopt(.skip)
        guard case .setup = session.phase else {
            Issue.record("Expected setup, got \(session.phase)")
            return
        }
        let meals = try #require(session.meals)
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        meals.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        #expect(meals.inFlight.count == 3)
        await waitForMeals(session)
        #expect(env.mealWriter.calls.count == 3)
        #expect(meals.setupMeals?.slots.allSatisfy { $0.options.count == 3 } == true)
    }

    @Test func aReconnectInTheBackgroundWritesNothingUntilTheAppIsBack() async throws {
        let env = Env()
        env.online = false
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        try env.storeSession("u1", plan: Self.mealPlan(MealSamples.full().emptied("lunch")))
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        #expect(env.mealWriter.calls.isEmpty)

        // The connection comes back while the app is in the background: iOS is about to suspend it.
        session.appWentToBackground()
        env.online = true
        await session.connectionCameBack()
        #expect(session.meals?.inFlight.isEmpty == true)
        #expect(env.mealWriter.calls.isEmpty)

        await session.appBecameActive()
        #expect(session.meals?.inFlight.isEmpty == false)
        await waitForMeals(session)
        #expect(env.mealWriter.calls.count == 1)
        #expect(session.currentPlan.meals?.slot("lunch")?.options.count == 3)
    }

    @Test func aReconnectOnScreenWritesPendingSlots() async throws {
        let env = Env()
        env.online = false
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        try env.storeSession("u1", plan: Self.mealPlan(MealSamples.full().emptied("lunch")))
        env.remote("u1").offline = true
        let session = makeSession(env)
        await waitForLaunchSync(session)
        env.online = true
        await session.connectionCameBack()
        await waitForMeals(session)
        #expect(env.mealWriter.calls.count == 1)
        #expect(session.currentPlan.meals?.slot("lunch")?.options.count == 3)
    }

    @Test func aMealActionWaitsForSetupsMealsToReachThePlan() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        let meals = try #require(session.meals)
        env.mealWriter.answerWith = { MealSamples.matching($0, tag: "New") }
        env.mealWriter.holdNext()
        meals.prepareSetup(food: People.food, kcal: 2000, protein: 150)
        await waitUntil("two slots written and one held") { env.mealWriter.calls.count == 3 && meals.inFlight.count == 1 }
        let atStart = try #require(meals.setupMeals)
        env.mealWriter.releaseHeld()
        await waitForMeals(session)
        // Start saved the plan with the meals as they were when it was pressed. The last slot landed in setup's
        // meals since, and nothing has handed them over yet.
        await session.savePlan(Self.mealPlan(atStart))
        #expect(session.phase == .ready)
        let latest = try #require(meals.setupMeals)
        #expect(latest != atStart && latest.generation == session.currentPlan.meals?.generation)
        let slot = try #require(atStart.slots.first { $0.options.count == 3 })
        let rejected = slot.options[1]

        await session.notForMe(slotId: slot.id, mealId: rejected.id, reason: "\(rejected.name): Takes too long")
        await waitUntil("the hand-over") { meals.setupMeals == nil }
        await waitForMeals(session)
        func check(_ plan: MealPlan?) {
            #expect(plan?.reasons == ["\(rejected.name): Takes too long"])
            #expect(plan?.slot(slot.id)?.options.contains { $0.id == rejected.id } == false)
            let kept = latest.slot(slot.id)?.options.filter { $0.id != rejected.id }.map(\.id) ?? []
            #expect(kept.allSatisfy { id in plan?.slot(slot.id)?.options.contains { $0.id == id } == true })
            for other in latest.slots where other.id != slot.id {
                #expect(plan?.slot(other.id) == other)
            }
        }
        check(session.currentPlan.meals)
        check(env.remote("u1").profile?.meals)
        // The next kick changes nothing.
        meals.kick()
        await waitForMeals(session)
        check(session.currentPlan.meals)
    }

    @Test func aMealActionLeavesANewPlansSetupMealsAlone() async throws {
        let (env, session) = try await mealSession(MealSamples.full(), writing: false)
        let meals = try #require(session.meals)
        // Start a new plan is on its review screen: setup's meals have their own generation.
        meals.prepareSetup(food: People.food, kcal: 1800, protein: 150)
        let setup = try #require(meals.setupMeals)
        #expect(setup.generation != session.currentPlan.meals?.generation)
        await session.notForMe(slotId: "lunch", mealId: "lunch-b", reason: "Too long")
        #expect(meals.setupMeals == setup)
        #expect(env.files("u1").readSetupMeals() == setup)
        #expect(session.currentPlan.meals?.slot("lunch")?.options.map(\.id) == ["lunch-a", "lunch-c"])
    }

    @Test func mealActionsWaitForThePlan() async throws {
        let env = Env()
        let session = makeSession(env)
        await signIn(session, env)
        guard case .setup = session.phase else {
            Issue.record("Expected setup, got \(session.phase)")
            return
        }
        await session.writeMore(slotId: "lunch")
        await session.newMealIdeas()
        await session.changeFood(People.food, clearReasons: false)
        #expect(env.remote("u1").profileSaves == 0)
        #expect(env.planBox.current.meals == nil)
        guard case .setup = session.phase else {
            Issue.record("Expected setup, got \(session.phase)")
            return
        }
    }

    // MARK: Account files

    @Test func accountFilesListOtherAccountsAndRemove() throws {
        let env = Env()
        let fm = FileManager.default
        for uid in ["u1", "u2", "u3"] {
            try fm.createDirectory(at: env.files(uid).folder, withIntermediateDirectories: true)
        }
        try Data().write(to: env.accountsRoot.appendingPathComponent("stray.json"))
        #expect(AccountFiles.otherAccounts(root: env.accountsRoot, except: "u1") == ["u2", "u3"])
        try env.files("u2").remove()
        #expect(AccountFiles.otherAccounts(root: env.accountsRoot, except: "u1") == ["u3"])
        #expect(throws: Never.self) { try env.files("u2").remove() }
        #expect(AccountFiles.otherAccounts(root: env.folder.url.appendingPathComponent("none"), except: "u1").isEmpty)
        let files = env.files("u1")
        #expect(files.folder.lastPathComponent == "u1")
        #expect(files.log.lastPathComponent == "daily-log.json")
        #expect(files.profile.lastPathComponent == "profile.json")
        #expect(files.account.lastPathComponent == "account.json")
    }
}
