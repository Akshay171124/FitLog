import Foundation
@testable import FitLog

/// A transport that replays queued replies in order and records every request.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
    private enum Reply {
        case reply(HTTPReply)
        case failure(Error)
    }

    private let lock = NSLock()
    private var replies: [Reply] = []
    private var sent: [URLRequest] = []

    var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return sent
    }

    func queue(_ status: Int, _ body: String) {
        lock.lock(); defer { lock.unlock() }
        replies.append(.reply(HTTPReply(status: status, data: Data(body.utf8))))
    }

    func queue(error: Error) {
        lock.lock(); defer { lock.unlock() }
        replies.append(.failure(error))
    }

    private func take(_ request: URLRequest) -> Reply? {
        lock.withLock {
            sent.append(request)
            return replies.isEmpty ? nil : replies.removeFirst()
        }
    }

    func send(_ request: URLRequest) async throws -> HTTPReply {
        switch take(request) {
        case .reply(let r): return r
        case .failure(let e): throw e
        case nil: throw NetError.offline
        }
    }
}

func formFields(_ r: URLRequest) -> [String: String] {
    guard let body = r.httpBody, let text = String(data: body, encoding: .utf8) else { return [:] }
    var out: [String: String] = [:]
    for pair in text.split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { continue }
        let key = String(parts[0]).removingPercentEncoding ?? String(parts[0])
        let value = String(parts[1]).removingPercentEncoding ?? String(parts[1])
        out[key] = value
    }
    return out
}

func jsonBody(_ r: URLRequest) -> [String: Any] {
    guard let body = r.httpBody,
          let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return [:] }
    return object
}

let testConfig = AppConfig(apiKey: "test-key", projectID: "test-project",
                           googleClientID: "123-abc.apps.googleusercontent.com",
                           bundleID: "com.example.fitlog")

/// An in-memory session vault.
final class FakeVault: SessionVault, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: StoredSession?
    private var _failDelete = false
    private var _loadCalls = 0

    init(_ session: StoredSession? = nil) { stored = session }

    /// When true, `delete()` throws and keeps the session.
    var failDelete: Bool {
        get { lock.withLock { _failDelete } }
        set { lock.withLock { _failDelete = newValue } }
    }

    var loadCalls: Int { lock.withLock { _loadCalls } }

    func load() -> StoredSession? { lock.withLock { _loadCalls += 1; return stored } }
    func save(_ s: StoredSession) throws { lock.withLock { stored = s } }
    func delete() throws {
        try lock.withLock {
            if _failDelete { throw KeychainError(status: errSecInteractionNotAllowed) }
            stored = nil
        }
    }
}

/// A Firebase auth fake with queued results per method and recorded calls.
final class FakeAuth: FirebaseAuthAPI, @unchecked Sendable {
    private let lock = NSLock()
    private var signInResults: [Result<SignInResult, Error>] = []
    private var refreshResults: [Result<Refreshed, Error>] = []
    private var deleteResults: [Result<Void, Error>] = []
    private var _signInTokens: [String] = []
    private var _refreshTokens: [String] = []
    private var _deletedIDTokens: [String] = []
    private var _onDeleteAccount: (@Sendable () -> Void)?

    /// An unqueued sign-in or refresh fails with this, so a test can't pass for the wrong reason.
    static let nothingQueued = AuthError.server("FakeAuth: nothing queued")

    /// Runs inside `deleteAccount`, before its result.
    var onDeleteAccount: (@Sendable () -> Void)? {
        get { lock.withLock { _onDeleteAccount } }
        set { lock.withLock { _onDeleteAccount = newValue } }
    }

    var signInCalls: Int { lock.withLock { _signInTokens.count } }
    var refreshCalls: Int { lock.withLock { _refreshTokens.count } }
    var deleteCalls: Int { lock.withLock { _deletedIDTokens.count } }
    var signInTokens: [String] { lock.withLock { _signInTokens } }
    var refreshTokens: [String] { lock.withLock { _refreshTokens } }
    var deletedIDTokens: [String] { lock.withLock { _deletedIDTokens } }

    func queueSignIn(_ result: Result<SignInResult, Error>) { lock.withLock { signInResults.append(result) } }
    func queueRefresh(_ result: Result<Refreshed, Error>) { lock.withLock { refreshResults.append(result) } }
    func queueDelete(_ result: Result<Void, Error>) { lock.withLock { deleteResults.append(result) } }

    func signIn(googleIDToken: String) async throws -> SignInResult {
        let next = lock.withLock { () -> Result<SignInResult, Error>? in
            _signInTokens.append(googleIDToken)
            return signInResults.isEmpty ? nil : signInResults.removeFirst()
        }
        return try (next ?? .failure(Self.nothingQueued)).get()
    }

    /// Suspends briefly so concurrent callers overlap.
    func refresh(_ refreshToken: String) async throws -> Refreshed {
        let next = lock.withLock { () -> Result<Refreshed, Error>? in
            _refreshTokens.append(refreshToken)
            return refreshResults.isEmpty ? nil : refreshResults.removeFirst()
        }
        try await Task.sleep(for: .milliseconds(50))
        return try (next ?? .failure(Self.nothingQueued)).get()
    }

    func deleteAccount(idToken: String) async throws {
        let (next, hook) = lock.withLock { () -> (Result<Void, Error>?, (@Sendable () -> Void)?) in
            _deletedIDTokens.append(idToken)
            return (deleteResults.isEmpty ? nil : deleteResults.removeFirst(), _onDeleteAccount)
        }
        hook?()
        try (next ?? .success(())).get()
    }
}

/// A fixed ID token that counts how often it was invalidated.
final class FakeTokens: IDTokenSource, @unchecked Sendable {
    private let lock = NSLock()
    private let token: String
    private var _invalidations = 0

    init(token: String) { self.token = token }

    var invalidations: Int { lock.withLock { _invalidations } }

    func idToken() async throws -> String { token }

    func invalidate() async { bump() }

    private func bump() { lock.withLock { _invalidations += 1 } }
}

/// An in-memory remote store with an offline switch, recorded calls and hooks inside `saveDays` and `fetchDays`.
final class FakeRemote: RemoteStore, @unchecked Sendable {
    private let lock = NSLock()
    private var _offline = false
    private var _failure: RemoteError?
    private var _served: [DayRecord] = []
    private var _readTime: Date?
    private var _saved: [String: DayUpload] = [:]
    private var _profile: RemoteProfile?
    private var _fetchSinces: [Date?] = []
    private var _saveBatches: [[DayUpload]] = []
    private var _profileSaves = 0
    private var _calls = 0
    private var _inFlight = 0
    private var _maxInFlight = 0
    private var _onSaveDays: (@Sendable () async -> Void)?
    private var _onFetchDays: (@Sendable () async -> Void)?
    private var _fetchesInFlight = 0
    private var _maxFetchesInFlight = 0
    private var _onDeleteEverything: (@Sendable () -> Void)?
    private var _deleteFailsPartway: RemoteError?
    private var _callNames: [String] = []

    /// When true every call throws `.offline`.
    var offline: Bool {
        get { lock.withLock { _offline } }
        set { lock.withLock { _offline = newValue } }
    }
    /// When set, every call throws this (after the offline check).
    var failure: RemoteError? {
        get { lock.withLock { _failure } }
        set { lock.withLock { _failure = newValue } }
    }
    /// The records `fetchDays` returns.
    var served: [DayRecord] {
        get { lock.withLock { _served } }
        set { lock.withLock { _served = newValue } }
    }
    var readTime: Date? {
        get { lock.withLock { _readTime } }
        set { lock.withLock { _readTime = newValue } }
    }
    var onSaveDays: (@Sendable () async -> Void)? {
        get { lock.withLock { _onSaveDays } }
        set { lock.withLock { _onSaveDays = newValue } }
    }
    /// Runs inside `fetchDays`, after the offline and failure checks and before the records are returned.
    var onFetchDays: (@Sendable () async -> Void)? {
        get { lock.withLock { _onFetchDays } }
        set { lock.withLock { _onFetchDays = newValue } }
    }
    /// Runs inside `deleteEverything`, after the offline and failure checks.
    var onDeleteEverything: (@Sendable () -> Void)? {
        get { lock.withLock { _onDeleteEverything } }
        set { lock.withLock { _onDeleteEverything = newValue } }
    }
    /// When set, `deleteEverything` removes the days and then throws this, like a failure part-way through.
    var deleteFailsPartway: RemoteError? {
        get { lock.withLock { _deleteFailsPartway } }
        set { lock.withLock { _deleteFailsPartway = newValue } }
    }
    /// The name of every remote call in order, including ones that threw.
    var callNames: [String] { lock.withLock { _callNames } }
    var saved: [String: DayUpload] { lock.withLock { _saved } }
    /// The stored profile `fetchProfile` returns.
    var profile: RemoteProfile? {
        get { lock.withLock { _profile } }
        set { lock.withLock { _profile = newValue } }
    }
    var fetchSinces: [Date?] { lock.withLock { _fetchSinces } }
    var saveBatches: [[DayUpload]] { lock.withLock { _saveBatches } }
    var profileSaves: Int { lock.withLock { _profileSaves } }
    /// Every remote call of any kind, including ones that threw.
    var calls: Int { lock.withLock { _calls } }
    var maxInFlightSaves: Int { lock.withLock { _maxInFlight } }
    var maxInFlightFetches: Int { lock.withLock { _maxFetchesInFlight } }

    private func enter(_ name: String) throws {
        try lock.withLock {
            _calls += 1
            _callNames.append(name)
            if _offline { throw RemoteError.offline }
            if let f = _failure { throw f }
        }
    }

    private func begin(_ days: [DayUpload]) -> (@Sendable () async -> Void)? {
        lock.withLock {
            _saveBatches.append(days)
            _inFlight += 1
            _maxInFlight = max(_maxInFlight, _inFlight)
            return _onSaveDays
        }
    }

    private func finish(_ days: [DayUpload]) {
        lock.withLock {
            _inFlight -= 1
            for d in days { _saved[d.key] = d }
        }
    }

    func fetchProfile() async throws -> RemoteProfile? {
        try enter("fetchProfile")
        return profile
    }

    func saveProfile(_ p: RemoteProfile) async throws {
        try enter("saveProfile")
        lock.withLock { _profile = p; _profileSaves += 1 }
    }

    func fetchDays(since: Date?) async throws -> DayBatch {
        try enter("fetchDays")
        let hook = lock.withLock {
            _fetchSinces.append(since)
            _fetchesInFlight += 1
            _maxFetchesInFlight = max(_maxFetchesInFlight, _fetchesInFlight)
            return _onFetchDays
        }
        await hook?()
        return lock.withLock {
            _fetchesInFlight -= 1
            return DayBatch(records: _served, readTime: _readTime)
        }
    }

    func saveDays(_ days: [DayUpload]) async throws {
        try enter("saveDays")
        let hook = begin(days)
        await hook?()
        finish(days)
    }

    func deleteEverything() async throws {
        try enter("deleteEverything")
        let hook = lock.withLock { _onDeleteEverything }
        hook?()
        try lock.withLock {
            _saved = [:]
            _served = []
            if let partway = _deleteFailsPartway { throw partway }
            _profile = nil
        }
    }
}

/// Google's token exchange, always answering with the ID token "gid".
struct FakeGoogle: GoogleTokenExchanging {
    func idToken(code: String, request: GoogleSignInRequest, config: AppConfig) async throws -> String { "gid" }
}

/// A lock-protected list of events, for checking the order of calls across fakes.
final class EventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var _events: [String] = []

    var events: [String] { lock.withLock { _events } }

    func add(_ event: String) { lock.withLock { _events.append(event) } }
}

/// A meal writer that replays queued answers in order and records every call. An empty queue answers `.failed`.
final class FakeMealWriter: MealWriter, @unchecked Sendable {
    private enum Hold { case wait, pass, cancel }

    private let lock = NSLock()
    private var answers: [Result<String, MealWriteError>] = []
    private var answerer: (@Sendable (String) -> Result<String, MealWriteError>)?
    private var recorded: [(model: String, prompt: String)] = []
    private var configured = true
    private var holdArmed = false
    private var holdSkips = 0
    private var releasedEarly = false
    private var outlastsCancel = false
    private var cancelledHolds = 0
    private var waiting: CheckedContinuation<Void, Error>?

    var isConfigured: Bool {
        get { lock.withLock { configured } }
        set { lock.withLock { configured = newValue } }
    }

    var calls: [(model: String, prompt: String)] {
        lock.withLock { recorded }
    }

    /// When set, answers every call from its prompt, ahead of the queue.
    var answerWith: (@Sendable (String) -> Result<String, MealWriteError>)? {
        get { lock.withLock { answerer } }
        set { lock.withLock { answerer = newValue } }
    }

    /// When true, a held write outlasts its task's cancellation, as a request already sent can: it waits for
    /// `releaseHeld()`, then answers from the queue. Otherwise cancelling the task ends the hold with
    /// `CancellationError`.
    var keepWaitingWhenCancelled: Bool {
        get { lock.withLock { outlastsCancel } }
        set { lock.withLock { outlastsCancel = newValue } }
    }

    /// How many held writes ended because their task was cancelled.
    var cancellations: Int {
        lock.withLock { cancelledHolds }
    }

    func queue(_ answer: Result<String, MealWriteError>) {
        lock.withLock { answers.append(answer) }
    }

    /// A write after the next `skipping` ones waits until `releaseHeld()` or until its task is cancelled.
    func holdNext(skipping: Int = 0) {
        lock.withLock {
            holdArmed = true
            holdSkips = skipping
            releasedEarly = false
        }
    }

    /// Lets the held write go, whether it comes before the write starts, while it is starting to wait, or after.
    /// With no waiter stored yet, the release is kept, and the held write passes straight through when it gets there.
    func releaseHeld() {
        let cont: CheckedContinuation<Void, Error>? = lock.withLock {
            if let c = waiting {
                waiting = nil
                return c
            }
            releasedEarly = true
            return nil
        }
        cont?.resume()
    }

    func write(prompt: String, system: String, model: String, timeout: TimeInterval) async throws -> String {
        let mustWait: Bool = lock.withLock {
            recorded.append((model: model, prompt: prompt))
            guard holdArmed else { return false }
            if holdSkips > 0 {
                holdSkips -= 1
                return false
            }
            holdArmed = false
            if releasedEarly {
                releasedEarly = false
                return false
            }
            return true
        }
        if mustWait {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                    // The release check and storing the waiter share one lock, so a release can't fall between them.
                    let hold: Hold = lock.withLock {
                        if Task.isCancelled && !outlastsCancel {
                            cancelledHolds += 1
                            return .cancel
                        }
                        if releasedEarly {
                            releasedEarly = false
                            return .pass
                        }
                        waiting = c
                        return .wait
                    }
                    switch hold {
                    case .cancel: c.resume(throwing: CancellationError())
                    case .pass: c.resume()
                    case .wait: break
                    }
                }
            } onCancel: {
                let c: CheckedContinuation<Void, Error>? = lock.withLock {
                    guard !outlastsCancel, let c = waiting else { return nil }
                    waiting = nil
                    cancelledHolds += 1
                    return c
                }
                c?.resume(throwing: CancellationError())
            }
        }
        let (answerer, next): ((@Sendable (String) -> Result<String, MealWriteError>)?, Result<String, MealWriteError>?) =
            lock.withLock {
                if let answerer { return (answerer, nil) }
                return (nil, answers.isEmpty ? .failure(.failed) : answers.removeFirst())
            }
        if let answerer { return try answerer(prompt).get() }
        return try (next ?? .failure(.failed)).get()
    }
}
