#if DEBUG
import Foundation

/// Demo mode’s services: the made-up account in its own folder under the temporary directory, a pretend server
/// that never goes online, no Keychain and no Firebase. Nothing here can reach the real account. Debug builds only.
enum DemoServices {
    /// Where demo mode keeps its files. Deleted and written again at every demo launch.
    static var root: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("FitLogDemo", isDirectory: true)
    }

    /// Deletes `root` and writes the demo account into it: the plan and the log for `today`, then the user. The
    /// user goes last because `Session` opens an account only when its `account.json` is there: a prepare cut short
    /// leaves sign-in, never setup or half a log.
    static func prepare(root: URL, today: String) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: root.path(percentEncoded: false)) { try fm.removeItem(at: root) }
        let files = AccountFiles(root: accounts(root), uid: DemoData.uid)
        try files.create()
        let plan = DemoData.plan(today: today)
        try files.writeProfile(RemoteProfile(plan: plan.numbers, setup: plan.setup, training: plan.training,
                                             meals: plan.meals, updatedAt: Date()))
        let log = Backup(version: 1, exportedAt: Date(), days: DemoData.days(today: today, plan: plan))
        try Backup.encoder().encode(log).write(to: files.log, options: .atomic)
        try files.writeAccount(DemoData.user)
    }

    /// The services for a session on the demo account in `root`.
    @MainActor
    static func deps(root: URL, planBox: PlanBox) -> SessionDeps {
        let profile = AccountFiles(root: accounts(root), uid: DemoData.uid).readProfile()
        return SessionDeps(
            config: AppConfig(apiKey: "demo", projectID: "demo", googleClientID: "demo", bundleID: "demo"),
            auth: DemoAuth(),
            google: DemoGoogle(),
            makeRemote: { _, _ in DemoRemote(profile: profile) },
            vault: DemoVault(),
            accountsRoot: accounts(root),
            legacyFileURL: root.appendingPathComponent("daily-log.json"),
            exportsFolder: root.appendingPathComponent("Exports", isDirectory: true),
            planBox: planBox,
            today: { DayKit.today },
            now: { Date() },
            isOnline: { true },
            isTestHost: false,
            mealWriter: DemoMealWriter(),
            mealModels: MealModels.chain,
            mealSleep: { try await Task.sleep(for: $0) })
    }

    private static func accounts(_ root: URL) -> URL {
        root.appendingPathComponent("Accounts", isDirectory: true)
    }
}

/// Refuses every sign-in call: the demo session never needs one.
private nonisolated struct DemoAuth: FirebaseAuthAPI {
    func signIn(googleIDToken: String) async throws -> SignInResult { throw AuthError.server("Demo") }
    func refresh(_ refreshToken: String) async throws -> Refreshed { throw AuthError.server("Demo") }
    func deleteAccount(idToken: String) async throws { throw AuthError.server("Demo") }
}

private nonisolated struct DemoGoogle: GoogleTokenExchanging {
    func idToken(code: String, request: GoogleSignInRequest, config: AppConfig) async throws -> String {
        throw AuthError.server("Demo")
    }
}

/// Holds the demo session in memory. Never the Keychain; saving and deleting change nothing.
private nonisolated struct DemoVault: SessionVault {
    func load() -> StoredSession? { StoredSession(user: DemoData.user, refreshToken: "demo") }
    func save(_ s: StoredSession) throws {}
    func delete() throws {}
}

/// A server that never goes online: it hands back the demo profile and drops everything sent to it.
private nonisolated struct DemoRemote: RemoteStore {
    let profile: RemoteProfile?
    func fetchProfile() async throws -> RemoteProfile? { profile }
    func saveProfile(_ p: RemoteProfile) async throws {}
    func fetchDays(since: Date?) async throws -> DayBatch { DayBatch(records: [], readTime: nil) }
    func saveDays(_ days: [DayUpload]) async throws {}
    func deleteEverything() async throws {}
}

/// The demo’s meals are complete, so nothing asks; if anything did, it would be refused.
private nonisolated struct DemoMealWriter: MealWriter {
    var isConfigured: Bool { false }
    func write(prompt: String, system: String, model: String, timeout: TimeInterval) async throws -> String {
        throw MealWriteError.notSetUp
    }
}
#endif
