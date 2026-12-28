import Testing
import Foundation
@testable import FitLog

private let t0 = Date(timeIntervalSince1970: 1000)

private func client(_ transport: FakeTransport) -> FirebaseAuthClient {
    FirebaseAuthClient(config: testConfig, transport: transport, now: { t0 })
}

struct FirebaseAuthTests {
    @Test func signInPostsTheGoogleTokenAndReadsTheSession() async throws {
        let transport = FakeTransport()
        transport.queue(200, #"{"localId":"u1","email":"a@b.c","displayName":"A","idToken":"fid","refreshToken":"r1","expiresIn":"3600"}"#)
        let result = try await client(transport).signIn(googleIDToken: "gid")
        #expect(result.session == StoredSession(user: FirebaseUser(uid: "u1", email: "a@b.c", displayName: "A"), refreshToken: "r1"))
        #expect(result.idToken == IDToken(value: "fid", expiresAt: Date(timeIntervalSince1970: 4600)))
        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString.hasSuffix("accounts:signInWithIdp?key=test-key") == true)
        let body = jsonBody(request)
        #expect(body["postBody"] as? String == "id_token=gid&providerId=google.com")
        #expect(body["requestUri"] as? String == "http://localhost")
        #expect(body["returnSecureToken"] as? Bool == true)
        #expect(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier") == "com.example.fitlog")
    }

    @Test func missingDisplayNameIsEmpty() async throws {
        let transport = FakeTransport()
        transport.queue(200, #"{"localId":"u1","email":"a@b.c","idToken":"fid","refreshToken":"r1","expiresIn":"3600"}"#)
        let result = try await client(transport).signIn(googleIDToken: "gid")
        #expect(result.session.user.displayName == "")
    }

    @Test func refreshSendsAFormAndReadsSnakeCase() async throws {
        let transport = FakeTransport()
        transport.queue(200, #"{"id_token":"f2","refresh_token":"r2","expires_in":"3600","token_type":"Bearer","user_id":"u1","project_id":"x"}"#)
        let result = try await client(transport).refresh("r1")
        #expect(result == Refreshed(refreshToken: "r2", idToken: IDToken(value: "f2", expiresAt: Date(timeIntervalSince1970: 4600))))
        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "https://securetoken.googleapis.com/v1/token?key=test-key")
        let fields = formFields(request)
        #expect(fields["grant_type"] == "refresh_token")
        #expect(fields["refresh_token"] == "r1")
        #expect(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier") == "com.example.fitlog")
    }

    @Test func deleteSendsTheIDToken() async throws {
        let transport = FakeTransport()
        transport.queue(200, "{}")
        try await client(transport).deleteAccount(idToken: "fid")
        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "https://identitytoolkit.googleapis.com/v1/accounts:delete?key=test-key")
        #expect(jsonBody(request)["idToken"] as? String == "fid")
    }

    @Test(arguments: [
        ("INVALID_REFRESH_TOKEN", AuthError.sessionRejected),
        ("USER_DISABLED", AuthError.sessionRejected),
        ("USER_NOT_FOUND", AuthError.sessionRejected),
        ("TOKEN_EXPIRED", AuthError.sessionRejected),
        ("INVALID_ID_TOKEN", AuthError.sessionRejected),
        ("CREDENTIAL_TOO_OLD_LOGIN_AGAIN", AuthError.credentialTooOld),
        ("TOO_MANY_ATTEMPTS_TRY_LATER : Too many attempts", AuthError.server("TOO_MANY_ATTEMPTS_TRY_LATER")),
    ])
    func errorsMapToAuthError(code: String, expected: AuthError) async {
        let transport = FakeTransport()
        transport.queue(400, #"{"error":{"code":400,"message":"\#(code)"}}"#)
        await #expect(throws: expected) { try await client(transport).refresh("r1") }
    }

    @Test func unreadableErrorBodyIsAnHTTPError() async {
        let transport = FakeTransport()
        transport.queue(400, "<html>")
        await #expect(throws: AuthError.server("HTTP 400")) { try await client(transport).refresh("r1") }
    }

    @Test func offlineBecomesAuthOffline() async {
        let transport = FakeTransport()
        transport.queue(error: NetError.offline)
        await #expect(throws: AuthError.offline) { try await client(transport).signIn(googleIDToken: "gid") }
    }

    @Test func freshTokenIsNotRefreshed() async throws {
        let api = FakeAuth()
        let tokens = AuthTokens(refreshToken: "r1",
                                idToken: IDToken(value: "f1", expiresAt: t0.addingTimeInterval(3600)),
                                api: api, now: { t0 }, onRotate: { _ in })
        #expect(try await tokens.idToken() == "f1")
        #expect(api.refreshCalls == 0)
    }

    @Test func staleTokenRefreshesOnceForConcurrentCallers() async throws {
        let api = FakeAuth()
        api.queueRefresh(.success(Refreshed(refreshToken: "r2", idToken: IDToken(value: "f2", expiresAt: t0.addingTimeInterval(3600)))))
        let tokens = AuthTokens(refreshToken: "r1",
                                idToken: IDToken(value: "old", expiresAt: t0.addingTimeInterval(-10)),
                                api: api, now: { t0 }, onRotate: { _ in })
        async let a = tokens.idToken()
        async let b = tokens.idToken()
        let (first, second) = try await (a, b)
        #expect(first == "f2")
        #expect(second == "f2")
        #expect(api.refreshCalls == 1)
        #expect(try await tokens.idToken() == "f2")
        #expect(api.refreshCalls == 1)
    }

    @Test func rotatedRefreshTokenIsReported() async throws {
        let api = FakeAuth()
        api.queueRefresh(.success(Refreshed(refreshToken: "r2", idToken: IDToken(value: "f2", expiresAt: t0.addingTimeInterval(3600)))))
        let rotated = Box()
        let tokens = AuthTokens(refreshToken: "r1", idToken: nil, api: api, now: { t0 },
                                onRotate: { rotated.add($0) })
        _ = try await tokens.idToken()
        #expect(rotated.values == ["r2"])
        #expect(api.refreshTokens == ["r1"])
    }

    @Test func rejectedRefreshPropagates() async {
        let api = FakeAuth()
        api.queueRefresh(.failure(AuthError.sessionRejected))
        let tokens = AuthTokens(refreshToken: "r1", idToken: nil, api: api, now: { t0 }, onRotate: { _ in })
        await #expect(throws: AuthError.sessionRejected) { try await tokens.idToken() }
    }

    @Test func invalidateForcesARefresh() async throws {
        let api = FakeAuth()
        api.queueRefresh(.success(Refreshed(refreshToken: "r1", idToken: IDToken(value: "f2", expiresAt: t0.addingTimeInterval(3600)))))
        let tokens = AuthTokens(refreshToken: "r1",
                                idToken: IDToken(value: "f1", expiresAt: t0.addingTimeInterval(3600)),
                                api: api, now: { t0 }, onRotate: { _ in })
        await tokens.invalidate()
        #expect(try await tokens.idToken() == "f2")
        #expect(api.refreshCalls == 1)
    }

    @Test func keychainVaultRoundTrips() {
        let vault = KeychainVault(service: "fitlog.tests.\(UUID())")
        let session = StoredSession(user: FirebaseUser(uid: "u1", email: "a@b.c", displayName: "A"), refreshToken: "r1")
        defer { try? vault.delete() }
        #expect(vault.load() == nil)
        #expect(throws: Never.self) { try vault.save(session) }
        #expect(vault.load() == session)
        let newer = StoredSession(user: session.user, refreshToken: "r2")
        #expect(throws: Never.self) { try vault.save(newer) }
        #expect(vault.load() == newer)
        #expect(throws: Never.self) { try vault.delete() }
        #expect(vault.load() == nil)
        #expect(throws: Never.self) { try vault.delete() }
    }

    @Test func fakeVaultDeleteThrowsWhenTold() throws {
        let session = StoredSession(user: FirebaseUser(uid: "u1", email: "a@b.c", displayName: "A"), refreshToken: "r1")
        let vault = FakeVault(session)
        vault.failDelete = true
        #expect(throws: KeychainError.self) { try vault.delete() }
        #expect(vault.load() == session)
        vault.failDelete = false
        try vault.delete()
        #expect(vault.load() == nil)
    }
}

private final class Box: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String] = []
    var values: [String] { lock.withLock { items } }
    func add(_ s: String) { lock.withLock { items.append(s) } }
}
