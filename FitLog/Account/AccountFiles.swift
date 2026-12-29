import Foundation

/// One account's folder, `Accounts/<uid>/`, and the files in it.
nonisolated struct AccountFiles: Sendable {
    let folder: URL

    init(root: URL, uid: String) {
        folder = root.appendingPathComponent(uid, isDirectory: true)
    }

    /// The account's days, in the same format as the log before sign-in.
    var log: URL { folder.appendingPathComponent("daily-log.json") }
    var syncState: URL { folder.appendingPathComponent("sync-state.json") }
    /// The cached plan, a `RemoteProfile`.
    var profile: URL { folder.appendingPathComponent("profile.json") }
    /// The signed-in user, a `FirebaseUser`, so a kept folder can name its account.
    var account: URL { folder.appendingPathComponent("account.json") }
    /// Setup's answers so far, a `SetupDraft`, until the plan is saved. Stays on this phone.
    var setupDraft: URL { folder.appendingPathComponent("setup-draft.json") }
    /// Setup's meals, a `MealPlan`, written before Start and handed to the plan after it. Stays on this phone.
    var setupMeals: URL { folder.appendingPathComponent("setup-meals.json") }

    var exists: Bool { FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) }

    /// True for a user ID that is safe as a folder name: letters, digits, `-` and `_` only.
    static func isUsable(uid: String) -> Bool {
        !uid.isEmpty && uid.count <= 128
            && uid.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    /// The user IDs of the other account folders under `root`, sorted.
    static func otherAccounts(root: URL, except uid: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return names
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .map(\.lastPathComponent)
            .filter { $0 != uid && isUsable(uid: $0) }
            .sorted()
    }

    func create() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Removes the folder and everything in it. A folder that is already gone is not an error.
    func remove() throws {
        guard exists else { return }
        try FileManager.default.removeItem(at: folder)
    }

    func readAccount() -> FirebaseUser? {
        (try? Data(contentsOf: account)).flatMap { try? JSONDecoder().decode(FirebaseUser.self, from: $0) }
    }

    func writeAccount(_ user: FirebaseUser) throws {
        try JSONEncoder().encode(user).write(to: account, options: .atomic)
    }

    /// Read and written with plain `JSONEncoder`/`JSONDecoder`, like `SyncEngine.savePlan`.
    func readProfile() -> RemoteProfile? {
        (try? Data(contentsOf: profile)).flatMap { try? JSONDecoder().decode(RemoteProfile.self, from: $0) }
    }

    func writeProfile(_ p: RemoteProfile) throws {
        try JSONEncoder().encode(p).write(to: profile, options: .atomic)
    }

    /// nil when the file is missing or unreadable, so setup starts a fresh draft.
    func readSetupDraft() -> SetupDraft? {
        (try? Data(contentsOf: setupDraft)).flatMap { try? JSONDecoder().decode(SetupDraft.self, from: $0) }
    }

    func writeSetupDraft(_ draft: SetupDraft) throws {
        try JSONEncoder().encode(draft).write(to: setupDraft, options: .atomic)
    }

    /// A draft that is already gone is not an error. One left behind only matters if setup runs again.
    func removeSetupDraft() {
        try? FileManager.default.removeItem(at: setupDraft)
    }

    /// nil when the file is missing or unreadable, so setup writes its meals afresh.
    func readSetupMeals() -> MealPlan? {
        (try? Data(contentsOf: setupMeals)).flatMap { try? JSONDecoder().decode(MealPlan.self, from: $0) }
    }

    func writeSetupMeals(_ meals: MealPlan) throws {
        try JSONEncoder().encode(meals).write(to: setupMeals, options: .atomic)
    }

    /// Meals that are already gone are not an error.
    func removeSetupMeals() {
        try? FileManager.default.removeItem(at: setupMeals)
    }
}
