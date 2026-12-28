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

    init(_ session: StoredSession? = nil) { stored = session }

    /// When true, `delete()` throws and keeps the session.
    var failDelete: Bool {
        get { lock.withLock { _failDelete } }
        set { lock.withLock { _failDelete = newValue } }
    }

    func load() -> StoredSession? { lock.withLock { stored } }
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
        return try (next ?? .failure(AuthError.offline)).get()
    }

    /// Suspends briefly so concurrent callers overlap.
    func refresh(_ refreshToken: String) async throws -> Refreshed {
        let next = lock.withLock { () -> Result<Refreshed, Error>? in
            _refreshTokens.append(refreshToken)
            return refreshResults.isEmpty ? nil : refreshResults.removeFirst()
        }
        try await Task.sleep(for: .milliseconds(50))
        return try (next ?? .failure(AuthError.offline)).get()
    }

    func deleteAccount(idToken: String) async throws {
        let next = lock.withLock { () -> Result<Void, Error>? in
            _deletedIDTokens.append(idToken)
            return deleteResults.isEmpty ? nil : deleteResults.removeFirst()
        }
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
