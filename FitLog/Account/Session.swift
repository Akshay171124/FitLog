import AuthenticationServices
import Foundation
import os

// MARK: Phases and answers

nonisolated enum SessionPhase: Equatable, Sendable {
    case starting
    case signedOut(SignInMessage?)
    case signingIn
    case confirmDiscard(email: String)
    case adopt(AdoptQuestion)
    /// Signed in to an account without a plan: the setup questions.
    case setup(SetupStart)
    case ready
}

nonisolated enum SignInMessage: Equatable, Sendable {
    case notConfigured, offline, sessionEnded, failed
}

/// Whether to add the log kept on this phone before sign-in to the account.
nonisolated struct AdoptQuestion: Equatable, Sendable {
    let dayCount: Int
    let email: String
    /// Days in both logs whose content differs.
    let differing: Int
}

nonisolated enum AdoptChoice: Equatable, Sendable {
    case skip
    case add(keepPhone: Bool)
}

nonisolated enum SignOutResult: Equatable, Sendable {
    case done, unsentChanges, failed
}

nonisolated enum DeleteResult: Equatable, Sendable {
    case done, failed
}

/// How a failed step ends: quietly, with the offline message, or as a failure. Unknown errors are failures.
nonisolated enum FailureKind: Equatable, Sendable {
    case cancelled, offline, failed

    init(_ error: Error) {
        switch error {
        case GoogleSignInError.cancelled, is CancellationError:
            self = .cancelled
        case let e as ASWebAuthenticationSessionError where e.code == .canceledLogin:
            self = .cancelled
        case AuthError.offline, RemoteError.offline, NetError.offline:
            self = .offline
        default:
            self = .failed
        }
    }
}

nonisolated enum AppEnvironment {
    /// True inside the unit test host, where the app must not open the Keychain or the network.
    static var isTestHost: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }
}

// MARK: Dependencies

struct SessionDeps {
    var config: AppConfig?
    var auth: FirebaseAuthAPI
    var google: GoogleTokenExchanging
    var makeRemote: (String, IDTokenSource) -> RemoteStore
    var vault: SessionVault
    var accountsRoot: URL
    var legacyFileURL: URL
    /// Where backup exports are written: the temporary directory.
    var exportsFolder: URL
    var planBox: PlanBox
    var today: () -> String
    var now: @Sendable () -> Date
    /// False when the phone has no connection, so sign-in says so instead of opening Google's sheet.
    var isOnline: () -> Bool
    var isTestHost: Bool
    var mealWriter: any MealWriter
    var mealModels: [String]
    var mealSleep: @Sendable (Duration) async throws -> Void

    /// The real services. Builds them only: nothing reaches the network or the Keychain until `start()`.
    @MainActor
    static func live() -> SessionDeps {
        let config = AppConfig.current()
        let transport = URLSessionTransport()
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return SessionDeps(
            config: config,
            auth: config.map { FirebaseAuthClient(config: $0, transport: transport) as FirebaseAuthAPI } ?? NotConfigured(),
            google: GoogleTokenExchange(transport: transport),
            makeRemote: { uid, tokens in
                guard let config else { return NotConfigured() }
                return FirestoreClient(config: config, uid: uid, transport: transport, tokens: tokens)
            },
            vault: KeychainVault(service: (Bundle.main.bundleIdentifier ?? "fitlog") + ".session"),
            accountsRoot: support.appendingPathComponent("Accounts", isDirectory: true),
            legacyFileURL: Store.legacyFileURL,
            exportsFolder: FileManager.default.temporaryDirectory,
            planBox: ActivePlan.shared,
            today: { DayKit.today },
            now: { Date() },
            isOnline: { Connectivity.shared.isSatisfied },
            isTestHost: AppEnvironment.isTestHost,
            mealWriter: FirebaseMealWriter(),
            mealModels: MealModels.chain,
            mealSleep: { try await Task.sleep(for: $0) })
    }
}

/// Stands in for the network in a build without the Firebase settings. `Session` never calls it there.
private nonisolated struct NotConfigured: FirebaseAuthAPI, RemoteStore {
    func signIn(googleIDToken: String) async throws -> SignInResult { throw AuthError.server("Not configured") }
    func refresh(_ refreshToken: String) async throws -> Refreshed { throw AuthError.server("Not configured") }
    func deleteAccount(idToken: String) async throws { throw AuthError.server("Not configured") }
    func fetchProfile() async throws -> RemoteProfile? { throw RemoteError.server(0) }
    func saveProfile(_ p: RemoteProfile) async throws { throw RemoteError.server(0) }
    func fetchDays(since: Date?) async throws -> DayBatch { throw RemoteError.server(0) }
    func saveDays(_ days: [DayUpload]) async throws { throw RemoteError.server(0) }
    func deleteEverything() async throws { throw RemoteError.server(0) }
}

// MARK: Session

/// The signed-in account and everything opened for it. Decides which screen shows, and runs sign-in,
/// the first sign-in questions, the plan and the account actions.
@MainActor
final class Session: ObservableObject {
    @Published private(set) var phase: SessionPhase = .starting
    @Published private(set) var user: FirebaseUser?
    private(set) var store: Store?
    private(set) var sync: SyncEngine?
    /// Writes meals in the background while an account is open. Exists whenever the phase is setup or ready.
    private(set) var meals: MealWriting?

    private let deps: SessionDeps
    private var files: AccountFiles?
    private var remote: RemoteStore?
    private var tokens: AuthTokens?
    /// A sign-in that is loading or waiting on a question. Questions return from the call that asked them;
    /// the answer picks up the remaining steps.
    private var flow: SignInFlow?
    /// True while `deleteAccount` runs. App lifecycle calls then save locally only.
    private var deleting = false

    private struct SignInFlow {
        let result: SignInResult
        var others: [String] = []
        var vaultSaved = false
        var createdFolder = false
        var profile: RemoteProfile?
        var phoneDays: [String: DayLog] = [:]
        var adopted = false
    }

    init(deps: SessionDeps) {
        self.deps = deps
    }

    /// The plan in use, for the Account plan sheet.
    var currentPlan: PersonalPlan { deps.planBox.current }

    /// True when a log kept from before sign-in (`daily-log-before-sign-in*.json`) is on this phone.
    /// The app never deletes it.
    var hasPreSignInCopy: Bool {
        let folder = deps.legacyFileURL.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.contains { $0.hasPrefix("daily-log-before-sign-in") && $0.hasSuffix(".json") }
    }

    // MARK: Launch

    /// Opens a stored session from the phone's copy straight away, then syncs in the background.
    func start() {
        guard phase == .starting else { return }
        guard !deps.isTestHost else {
            phase = .signedOut(nil)
            return
        }
        guard deps.config != nil else {
            phase = .signedOut(.notConfigured)
            return
        }
        guard let stored = deps.vault.load() else {
            phase = .signedOut(nil)
            return
        }
        let uid = stored.user.uid
        let files = AccountFiles(root: deps.accountsRoot, uid: uid)
        // The Keychain outlives a deleted app, and a sign-in killed before it finished leaves no `account.json`.
        // Either way it is signed out. The folder stays, so signing in again as the same account reuses it.
        guard AccountFiles.isUsable(uid: uid),
              FileManager.default.fileExists(atPath: files.account.path(percentEncoded: false)) else {
            try? deps.vault.delete()
            phase = .signedOut(nil)
            return
        }
        let (_, sync, _) = open(files, session: stored, idToken: nil)
        if let profile = files.readProfile() {
            deps.planBox.set(profile.personalPlan)
            phase = .ready
            discardStraySetupMeals()
        } else {
            // An adopted log keeps its original start date, as it did when the sign-in finished.
            phase = .setup(newSetupStart(adopted: hasPreSignInCopy, files: files))
        }
        meals?.kick()
        Task { await syncAndRefreshPlan(sync) }
    }

    // MARK: Sign-in

    /// Runs Google and Firebase sign-in, then opens and loads the account. Returns early at a question.
    func signIn(authenticate: (URL, String) async throws -> URL) async {
        guard case .signedOut = phase else { return }
        guard let config = deps.config else {
            phase = .signedOut(.notConfigured)
            return
        }
        // Offline, Google's sheet would open on Safari's offline page, and closing it would say nothing.
        guard deps.isOnline() else {
            phase = .signedOut(.offline)
            return
        }
        phase = .signingIn
        do {
            let result = try await googleAndFirebaseSignIn(config: config, authenticate: authenticate)
            let uid = result.session.user.uid
            guard AccountFiles.isUsable(uid: uid) else { throw AuthError.server("Unusable user ID") }
            let others = AccountFiles.otherAccounts(root: deps.accountsRoot, except: uid)
            flow = SignInFlow(result: result, others: others)
            if !others.isEmpty {
                phase = .confirmDiscard(email: keptAccountEmail(others))
                return
            }
            try await openAndLoad()
        } catch {
            abandonSignIn(error)
        }
    }

    /// Removes the other accounts' folders and carries on, or cancels the sign-in with nothing saved.
    func answerDiscard(_ remove: Bool) async {
        guard case .confirmDiscard = phase, let flow else { return }
        guard remove else {
            self.flow = nil
            phase = .signedOut(nil)
            return
        }
        phase = .signingIn
        do {
            for uid in flow.others {
                try AccountFiles(root: deps.accountsRoot, uid: uid).remove()
            }
            try await openAndLoad()
        } catch {
            abandonSignIn(error)
        }
    }

    /// Adds the phone's days or not. Either way the old file is renamed and kept, never deleted.
    func answerAdopt(_ choice: AdoptChoice) async {
        guard case .adopt = phase, let flow, let store else { return }
        do {
            try keepLegacyFile()
            if case .add(let keepPhone) = choice {
                // The store reports each day as an edit, so the engine marks them pending and uploads them.
                store.adopt(Migration.daysToAdopt(phone: flow.phoneDays, account: store.days, keepPhone: keepPhone))
                store.saveNow()
                self.flow?.adopted = true
            }
            try finishSignIn()
        } catch {
            abandonSignIn(error)
        }
    }

    /// Saves the session, opens the account, fetches its profile and log, then asks about the old log or finishes.
    /// `account.json` waits for `finishSignIn`, so a sign-in killed before then starts again at the next launch.
    private func openAndLoad() async throws {
        guard let result = flow?.result else { throw AuthError.server("No sign-in in progress") }
        let session = result.session
        let files = AccountFiles(root: deps.accountsRoot, uid: session.user.uid)
        flow?.createdFolder = !files.exists
        try files.create()
        try deps.vault.save(session)
        flow?.vaultSaved = true
        let (store, sync, remote) = open(files, session: session, idToken: result.idToken)

        let profile = try await remote.fetchProfile()
        if let profile { try files.writeProfile(profile) }
        flow?.profile = profile
        try await sync.download()

        let phoneDays = legacyDays()
        if !phoneDays.isEmpty {
            flow?.phoneDays = phoneDays
            let differing = Migration.differingDays(phone: phoneDays, account: store.days).count
            phase = .adopt(AdoptQuestion(dayCount: phoneDays.count, email: session.user.email, differing: differing))
            return
        }
        try finishSignIn()
    }

    /// Writes `account.json`, which tells the next launch the sign-in finished, then shows the account's plan,
    /// or setup for an account without one.
    private func finishSignIn() throws {
        guard let flow else { return }
        let user = flow.result.session.user
        let files = AccountFiles(root: deps.accountsRoot, uid: user.uid)
        try files.writeAccount(user)
        self.flow = nil
        if let profile = flow.profile {
            deps.planBox.set(profile.personalPlan)
            phase = .ready
            discardStraySetupMeals()
        } else {
            phase = .setup(newSetupStart(adopted: flow.adopted, files: files))
        }
        meals?.kick()
    }

    /// Opening ready, setup's meals are either the plan's (Start saved them, and the next kick hands them over) or
    /// left by a Start a new plan flow that was killed. That flow keeps no draft, so its meals go nowhere and their
    /// requests would only spend the free tier's limit. During setup (a first plan) they're always kept.
    private func discardStraySetupMeals() {
        guard let meals, let setup = meals.setupMeals, setup.generation != currentPlan.meals?.generation else { return }
        meals.discardSetup()
    }

    /// Undoes what a failed sign-in saved: the vault entry, the open account and a folder it created.
    private func abandonSignIn(_ error: Error) {
        if let flow {
            if flow.vaultSaved { try? deps.vault.delete() }
            closeAccount()
            if flow.createdFolder {
                try? AccountFiles(root: deps.accountsRoot, uid: flow.result.session.user.uid).remove()
            }
        }
        flow = nil
        switch FailureKind(error) {
        case .cancelled: phase = .signedOut(nil)
        case .offline: phase = .signedOut(.offline)
        case .failed: phase = .signedOut(.failed)
        }
    }

    /// Google's sign-in page, the code exchange, then Firebase. Stores nothing.
    private func googleAndFirebaseSignIn(config: AppConfig,
                                         authenticate: (URL, String) async throws -> URL) async throws -> SignInResult {
        let request = GoogleSignInRequest(config: config)
        let callback = try await authenticate(request.url, config.googleRedirectScheme)
        let code = try GoogleSignInRequest.code(from: callback, expectedState: request.state)
        let googleIDToken = try await deps.google.idToken(code: code, request: request, config: config)
        return try await deps.auth.signIn(googleIDToken: googleIDToken)
    }

    private func keptAccountEmail(_ uids: [String]) -> String {
        for uid in uids {
            if let email = AccountFiles(root: deps.accountsRoot, uid: uid).readAccount()?.email, !email.isEmpty {
                return email
            }
        }
        return "another account"
    }

    /// The valid days of the log kept before sign-in, by date. Empty when it's missing or unreadable.
    private func legacyDays() -> [String: DayLog] {
        guard let days = try? Store.readDays(at: deps.legacyFileURL) else { return [:] }
        return Dictionary(days.map { ($0.date, $0) }, uniquingKeysWith: { _, last in last })
    }

    /// Renames the log kept before sign-in to `daily-log-before-sign-in.json` in the same folder.
    private func keepLegacyFile() throws {
        let fm = FileManager.default
        let legacy = deps.legacyFileURL
        let folder = legacy.deletingLastPathComponent()
        var kept = folder.appendingPathComponent("daily-log-before-sign-in.json")
        if fm.fileExists(atPath: kept.path(percentEncoded: false)) {
            kept = folder.appendingPathComponent("daily-log-before-sign-in-\(Int(deps.now().timeIntervalSince1970)).json")
        }
        try fm.moveItem(at: legacy, to: kept)
    }

    /// Setup for an account without a plan: the saved draft (a fresh one if it's missing or unreadable),
    /// part 1's start choices, and the log's latest weight. An adopted log can keep its original start.
    private func newSetupStart(adopted: Bool, files: AccountFiles) -> SetupStart {
        let today = deps.today()
        return SetupStart(draft: files.readSetupDraft() ?? SetupDraft(),
                          startChoices: PlanNumbers.startChoices(today: today, adoptedLog: adopted),
                          defaultStart: PlanNumbers.defaultStart(today: today, adoptedLog: adopted),
                          weightHint: store?.latestAvg(asOf: today))
    }

    // MARK: The open account

    @discardableResult
    private func open(_ files: AccountFiles, session: StoredSession,
                      idToken: IDToken?) -> (Store, SyncEngine, RemoteStore) {
        let user = session.user
        let tokens = AuthTokens(refreshToken: session.refreshToken, idToken: idToken, api: deps.auth, now: deps.now,
                                onRotate: Self.rotationSaver(vault: deps.vault, user: user))
        let remote = deps.makeRemote(user.uid, tokens)
        let store = Store(fileURL: files.log)
        // Edits stamp a day with the plan in use. The box is never replaced, so capturing it is safe.
        store.planProvider = { [box = deps.planBox] in box.current }
        let sync = SyncEngine(store: store, remote: remote, stateURL: files.syncState, now: deps.now,
                              profileURL: files.profile)
        sync.onSessionRejected = { [weak self] in self?.handleSessionRejected() }
        // Created with the account, before the phase can become setup or ready, whose screens read it.
        let meals = MealWriting(
            writer: deps.mealWriter, models: deps.mealModels, setupURL: files.setupMeals, isOnline: deps.isOnline,
            sleep: deps.mealSleep, newID: { UUID().uuidString },
            planMeals: { [box = deps.planBox] in box.current.meals },
            mergeIntoPlan: { [weak self] in await self?.mergeMeals(generation: $0, slotId: $1, result: $2) },
            replacePlanMeals: { [weak self] in await self?.replaceMeals($0) })
        self.meals?.pause()
        self.meals = meals
        self.files = files
        self.tokens = tokens
        self.remote = remote
        self.store = store
        self.sync = sync
        self.user = user
        return (store, sync, remote)
    }

    /// Saves a rotated refresh token, but only over this account's own entry. A refresh that finishes after
    /// sign-out, delete or a failed sign-in emptied the vault, or after another account signed in, saves nothing.
    nonisolated static func rotationSaver(vault: SessionVault, user: FirebaseUser) -> @Sendable (String) -> Void {
        { refreshToken in
            guard vault.load()?.user.uid == user.uid else { return }
            try? vault.save(StoredSession(user: user, refreshToken: refreshToken))
        }
    }

    /// Saves the log and lets go of the open account. Leaves its folder and the vault alone.
    private func closeAccount() {
        // The store's debounced save holds it weakly, so the last edit is saved here.
        store?.saveNow()
        meals?.pause()
        meals = nil
        store = nil
        sync = nil
        remote = nil
        tokens = nil
        files = nil
        user = nil
    }

    /// Closes the account, removes its folder if asked, and returns to sign-in with the signed-out plan.
    private func endAccount(_ files: AccountFiles?, removingFolder: Bool, message: SignInMessage?) {
        closeAccount()
        if removingFolder, let files {
            do {
                try files.remove()
            } catch {
                Logger(subsystem: "FitLog", category: "Session").error("Account folder not removed")
            }
        }
        deps.planBox.set(.signedOut)
        phase = .signedOut(message)
    }

    // MARK: Plan

    /// Saves setup's answers so far, so a kill resumes where it stopped. Only during setup; a failed write is ignored.
    func saveSetupDraft(_ draft: SetupDraft) {
        guard case .setup = phase, let files else { return }
        try? files.writeSetupDraft(draft)
    }

    /// Makes `plan` the account's plan: in use now, cached and uploaded. Ends setup.
    /// Anything that changes the training goes through here (see `usePlan`).
    func savePlan(_ plan: PersonalPlan) async {
        await savePlan { _ in plan }
    }

    /// `make` builds the plan from the one in use once the sync is done, so a plan downloaded during the sync is
    /// built on rather than reverted.
    /// A meal-only save (`mealsOnly`) changes nothing a logged day shows. It needs a plan in use (ready), and it
    /// redraws the meals through `MealWriting.revision` instead of resetting the tabs' fields with `refreshAll`.
    private func savePlan(mealsOnly: Bool = false, _ make: (PersonalPlan) -> PersonalPlan) async {
        guard canSavePlan(mealsOnly: mealsOnly), let sync, let files else { return }
        // A freeze writes days as edits made now, and the later edit wins a conflict, so the copies here are
        // brought up to date first: a stale one would overwrite a newer edit from another device. Offline, the
        // save carries on with the copies here, the best there is.
        await sync.syncNow()
        guard canSavePlan(mealsOnly: mealsOnly), self.sync === sync else { return }
        usePlan(make(currentPlan))
        if mealsOnly { meals?.planChanged() }
        await sync.savePlan(deps.planBox.current, cacheURL: files.profile)
        // A sign-out or rejected session during the upload closed this account: leave the new state alone.
        guard self.sync === sync, !mealsOnly else { return }
        // Only now: a kill before the plan was saved still resumes setup with its answers.
        files.removeSetupDraft()
        store?.refreshAll()
        if case .setup = phase { phase = .ready }
    }

    private func canSavePlan(mealsOnly: Bool) -> Bool {
        switch phase {
        case .ready: return true
        case .setup: return !mealsOnly
        default: return false
        }
    }

    /// Puts a changed plan in use, saved here or downloaded from another device, without moving history. Only when
    /// what logged days show could change (`changesWhatDaysShow`; never for Adjust numbers):
    /// - days without a record are first stamped with the plan they were shown under;
    /// - then recorded days that still show the old plan take the new plan's exercises, from today on when the
    ///   start date stays (a Swap or Change training, even before the plan starts), else from the later of today and
    ///   the new start. Today belongs to the old plan while a different, later plan waits to start, and a day
    ///   stamped under an earlier plan keeps its record.
    /// Not for the first plan of a sign-in or a launch, which replace the signed-out placeholder rather than an
    /// earlier plan of this account.
    private func usePlan(_ plan: PersonalPlan) {
        let old = currentPlan
        let changes = Self.changesWhatDaysShow(from: old, to: plan.sanitized())
        if changes {
            store?.freezeTraining(with: old)
        }
        deps.planBox.set(plan)
        guard changes else { return }
        let new = deps.planBox.current
        let today = deps.today()
        let from = new.numbers.startKey == old.numbers.startKey ? today : max(today, new.numbers.startKey)
        store?.restamp(from: from, old: old, new: new)
    }

    /// True when a day without a record would show something else under `new`: other training, a new start
    /// (week numbers) or other phases (set counts). Adjust numbers changes none of these.
    nonisolated static func changesWhatDaysShow(from old: PersonalPlan, to new: PersonalPlan) -> Bool {
        old.numbers.startKey != new.numbers.startKey || old.phases != new.phases
            || old.trainingPlan != new.trainingPlan
    }

    /// Adjust numbers: the numbers go into the plan in use at the time of the Save, keeping its setup and
    /// training and its own start date (Adjust numbers never edits the start), so a plan downloaded while the
    /// sheet was open, or during the save's sync, is never reverted.
    func saveNumbers(_ numbers: PlanNumbers) async {
        await savePlan { plan in
            var adjusted = numbers
            adjusted.startKey = plan.numbers.startKey
            return plan.withNumbers(adjusted)
        }
    }

    /// Swap on an exercise: the slot's choice goes into the training of the plan in use at the time of the save
    /// (nil or the suggested exercise clears it). A plan that no longer has the slot, downloaded while the sheet
    /// was open, stays as it is. A legacy plan stays legacy and keeps its training from now on.
    func swapExercise(sessionKey: String, slotId: String, to exerciseId: String?) async {
        await savePlan { plan in
            let training = plan.trainingPlan
            guard DayTraining.plannedSlot(training, sessionKey: sessionKey, slotId: slotId) != nil else { return plan }
            var swapped = plan
            swapped.training = TrainingBuilder.swapped(training, sessionKey: sessionKey, slotId: slotId, to: exerciseId)
            return swapped
        }
    }

    /// Change training: the week built again from the new answers, keeping the plan's numbers and timeline.
    /// Swaps don't carry over (see `PersonalPlan.withTraining`).
    func changeTraining(_ answers: TrainingAnswers) async {
        await savePlan { $0.withTraining(answers) }
    }

    /// Start a new plan from the Account screen: the questions prefilled with this plan's answers (for a legacy
    /// plan, only the training answers of a training it has stored) from About you, a Monday from this week to
    /// 4 weeks ahead, and the log's latest weight.
    func newPlanStart() -> SetupStart {
        let today = deps.today()
        let hint = store?.latestAvg(asOf: today)
        var draft = SetupDraft()
        let plan = currentPlan
        if let answers = plan.setup?.answers {
            draft.about = answers.about
            // About you prefers the draft's weight, so the old plan's weight gives way to the latest one here.
            if let latest = SetupFlowRules.roundedWeight(hint) { draft.about?.weightKg = latest }
            draft.goalWeight = answers.goalWeight
            draft.training = answers.training
            draft.food = answers.food
        } else {
            draft.training = plan.training?.answers
        }
        return SetupStart(draft: draft,
                          startChoices: PlanNumbers.newPlanStartChoices(today: today),
                          defaultStart: PlanNumbers.defaultStart(today: today, adoptedLog: false),
                          weightHint: hint)
    }

    // MARK: Account actions

    func signOut(force: Bool) async -> SignOutResult {
        guard flow == nil, !deleting, let store, let sync else { return .failed }
        store.saveNow()
        // Downloads first, so an older edit here never overwrites a newer one from another device.
        await sync.syncNow()
        // A rejected session ends the account during the sync, keeping its folder.
        guard self.sync === sync else { return .done }
        if sync.hasPendingChanges && !force { return .unsentChanges }
        do {
            try deps.vault.delete()
        } catch {
            return .failed
        }
        endAccount(files, removingFolder: true, message: nil)
        return .done
    }

    func deleteAccount(authenticate: (URL, String) async throws -> URL) async -> DeleteResult {
        guard flow == nil, !deleting, let sync, let remote, let tokens, let user,
              let config = deps.config else { return .failed }
        let files = self.files
        deleting = true
        defer { deleting = false }
        // Bring this phone's copy up to date first, so a re-upload after a failed delete carries the newest days.
        // Download before upload, so an older edit here never overwrites a newer one. Nothing has been removed
        // yet, so a failed download just stops.
        do {
            try await sync.download()
        } catch {
            return .failed
        }
        _ = await sync.uploadPending()
        guard self.sync === sync else { return .failed }
        // No upload may land once the account's data is gone: the engine finishes a running one and then waits.
        await sync.stop()
        guard self.sync === sync else { return .failed }
        do {
            try await remote.deleteEverything()
            do {
                try await deps.auth.deleteAccount(idToken: try await tokens.idToken())
            } catch AuthError.credentialTooOld {
                let again = try await googleAndFirebaseSignIn(config: config, authenticate: authenticate)
                guard again.session.user.uid == user.uid else { throw AuthError.server("Signed in as another account") }
                try await deps.auth.deleteAccount(idToken: again.idToken.value)
            }
        } catch {
            // Still signed in, but the account's copy may be gone, even in part: deleteEverything takes several
            // requests. Every local day and the plan go back up with the next upload.
            sync.markAllPending()
            sync.resume()
            return .failed
        }
        // The account is gone, so its refresh token is dead: a failed vault delete doesn't matter.
        try? deps.vault.delete()
        removeBackupExports()
        endAccount(files, removingFolder: true, message: nil)
        return .done
    }

    /// Backup files shared from this phone hold the log in the clear, so a deleted account takes them too.
    private func removeBackupExports() {
        let fm = FileManager.default
        let folder = deps.exportsFolder
        let names = (try? fm.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix("daily-log-backup-") && name.hasSuffix(".json") {
            try? fm.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// The server refused the session. Keeps this phone's copy, so signing in again as the same account carries on.
    func handleSessionRejected() {
        guard flow == nil, store != nil else { return }
        try? deps.vault.delete()
        endAccount(files, removingFolder: false, message: .sessionEnded)
    }

    // MARK: App lifecycle

    /// The app is on screen again. Meal writing resumes in any phase with an open account, so a trip to the
    /// background during sign-in doesn't leave it paused into setup. Only the plan in use is ever saved, and until
    /// sign-in finishes that's the signed-out plan, which has no meals.
    func appBecameActive() async {
        guard !deleting else { return }
        meals?.resume()
        guard phase == .ready, let sync else { return }
        await syncAndRefreshPlan(sync)
    }

    /// The connection came back (the connectivity monitor, see `FitLogApp`). Meal writing only kicks, which does
    /// nothing while paused: a reconnect in the background must not start requests that iOS is about to suspend.
    func connectionCameBack() async {
        guard !deleting else { return }
        meals?.kick()
        guard phase == .ready, let sync else { return }
        await syncAndRefreshPlan(sync)
    }

    /// Syncs the days, then takes a newer plan from the account. A sign-out or account switch during the
    /// fetch leaves the new state alone: the plan is applied only if this engine is still the open one.
    /// The plan can reach the server before the other device's frozen days do, so this device freezes its own
    /// unrecorded days first, with the plan in use (at launch, this account's cached plan).
    private func syncAndRefreshPlan(_ sync: SyncEngine) async {
        await sync.syncNow()
        guard self.sync === sync, phase == .ready else { return }
        guard let profile = await sync.refreshProfile() else { return }
        guard self.sync === sync, phase == .ready else { return }
        usePlan(profile.personalPlan)
        store?.refreshAll()
        // A plan from the other phone can bring meals with slots still to write.
        meals?.kick()
    }

    func appWentToBackground() {
        // iOS suspends the network in the background: a request failing then would mark its slot failed.
        meals?.pause()
        guard flow == nil, let store, let sync else { return }
        store.saveNow()
        guard !deleting else { return }
        Task { _ = await sync.uploadPending() }
    }
}

// MARK: Meals

/// Each action first lets a pending hand-over of setup's meals finish (`finishSetup` returns at once unless setup's
/// meals and the plan's share a generation), so the hand-over can't later overwrite what the action saved.
extension Session {
    /// Write more, or Try again, on a slot of the plan's meals.
    func writeMore(slotId: String) async {
        await meals?.finishSetup()
        await saveMeals { meals, _ in meals.requestingMore(slotId) }
        meals?.kick()
    }

    /// Not for me: the option goes, one more is written, and the reason is kept for the next ones.
    func notForMe(slotId: String, mealId: String, reason: String) async {
        await meals?.finishSetup()
        await saveMeals { meals, _ in meals.removing(mealId, from: slotId, reason: reason) }
        meals?.kick()
    }

    /// New ideas for every slot. The old options stay on screen until the new ones arrive. A plan without meals
    /// writes them from its setup's food answers. Either way it does nothing without a diet to write for.
    func newMealIdeas() async {
        await meals?.finishSetup()
        await savePlan(mealsOnly: true) { plan in
            let base: MealPlan
            if let existing = plan.meals {
                guard existing.food.diet != nil else { return plan }
                base = existing
            } else if let food = plan.setup?.answers.food, food.diet != nil {
                base = MealPlan.fresh(food: food.cleaned(), kcal: plan.numbers.kcal, protein: plan.numbers.protein,
                                      reasons: [], generation: "")
            } else {
                return plan
            }
            return plan.withMeals(Self.rewritten(base, for: plan))
        }
        meals?.kick()
    }

    /// Change food: fresh meals written for the new answers. The reasons stay unless `clearReasons`.
    func changeFood(_ food: FoodAnswers, clearReasons: Bool) async {
        await meals?.finishSetup()
        await savePlan(mealsOnly: true) { $0.withFood(food, clearReasons: clearReasons, generation: UUID().uuidString) }
        meals?.kick()
    }

    /// The target changed: the meals are written again for it, the old ones shown until the new ones arrive.
    func rewriteMealsForTarget() async {
        await meals?.finishSetup()
        await saveMeals { meals, plan in Self.rewritten(meals, for: plan) }
        meals?.kick()
    }

    /// The target changed, and the meals stay as they are for it.
    func keepMealsForTarget() async {
        await meals?.finishSetup()
        await saveMeals { meals, plan in meals.keeping(kcal: plan.numbers.kcal) }
        meals?.kick()
    }

    /// A finished job's result, into the plan's meals while they still have its generation. A plan downloaded
    /// during the save's sync may have replaced them, so the save checks again.
    private func mergeMeals(generation: String, slotId: String, result: MealJobResult) async {
        guard currentPlan.meals?.generation == generation else { return }
        await saveMeals { meals, _ in meals.generation == generation ? meals.merging(result, into: slotId) : meals }
    }

    /// Setup's meals, with the results that landed after Start, as the plan's while it still has their generation.
    private func replaceMeals(_ latest: MealPlan) async {
        guard currentPlan.meals?.generation == latest.generation else { return }
        await saveMeals { meals, _ in meals.generation == latest.generation ? latest : meals }
    }

    /// A meal-only save of `change`, applied to the meals of the plan in use once the save's sync is done.
    /// A plan without meals stays as it is.
    private func saveMeals(_ change: (MealPlan, PersonalPlan) -> MealPlan) async {
        await savePlan(mealsOnly: true) { plan in
            guard let existing = plan.meals else { return plan }
            return plan.withMeals(change(existing, plan))
        }
    }

    private static func rewritten(_ meals: MealPlan, for plan: PersonalPlan) -> MealPlan {
        meals.rewritten(kcal: plan.numbers.kcal, protein: plan.numbers.protein, keepingOld: true,
                        generation: UUID().uuidString)
    }
}
