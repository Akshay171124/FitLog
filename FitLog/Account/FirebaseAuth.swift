import Foundation

nonisolated struct FirebaseUser: Codable, Equatable, Sendable {
    let uid: String
    let email: String
    let displayName: String
}

nonisolated struct StoredSession: Codable, Equatable, Sendable {
    let user: FirebaseUser
    var refreshToken: String
}

nonisolated struct IDToken: Equatable, Sendable {
    let value: String
    let expiresAt: Date

    /// True while more than five minutes are left.
    func isFresh(now: Date) -> Bool { expiresAt.timeIntervalSince(now) > 300 }
}

nonisolated struct SignInResult: Equatable, Sendable {
    let session: StoredSession
    let idToken: IDToken
}

nonisolated struct Refreshed: Equatable, Sendable {
    let refreshToken: String
    let idToken: IDToken
}

nonisolated enum AuthError: Error, Equatable, Sendable {
    case offline
    case sessionRejected
    case credentialTooOld
    case server(String)

    /// Reads Firebase's `error.message`, keeping the part before `" : "`.
    static func from(status: Int, data: Data) -> AuthError {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = object["error"] as? [String: Any],
              let message = error["message"] as? String, !message.isEmpty else {
            return .server("HTTP \(status)")
        }
        let code = message.components(separatedBy: " : ").first ?? message
        switch code {
        case "INVALID_REFRESH_TOKEN", "USER_NOT_FOUND", "USER_DISABLED", "TOKEN_EXPIRED", "INVALID_ID_TOKEN":
            return .sessionRejected
        case "CREDENTIAL_TOO_OLD_LOGIN_AGAIN":
            return .credentialTooOld
        default:
            return .server(code)
        }
    }
}

nonisolated protocol FirebaseAuthAPI: Sendable {
    func signIn(googleIDToken: String) async throws -> SignInResult
    func refresh(_ refreshToken: String) async throws -> Refreshed
    func deleteAccount(idToken: String) async throws
}

/// Firebase Auth through its documented REST API. No SDK.
nonisolated struct FirebaseAuthClient: FirebaseAuthAPI {
    let config: AppConfig
    let transport: HTTPTransport
    var now: @Sendable () -> Date = { Date() }

    private var headers: [String: String] { ["X-Ios-Bundle-Identifier": config.bundleID] }

    private func url(_ host: String, _ path: String) -> URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = host
        parts.path = path
        parts.queryItems = [URLQueryItem(name: "key", value: config.apiKey)]
        return parts.url!
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let reply: HTTPReply
        do {
            reply = try await transport.send(request)
        } catch NetError.offline {
            throw AuthError.offline
        }
        guard (200..<300).contains(reply.status) else {
            throw AuthError.from(status: reply.status, data: reply.data)
        }
        return reply.data
    }

    private func object(_ data: Data) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AuthError.server("Unreadable reply")
        }
        return object
    }

    private func token(_ value: String?, _ expiresIn: String?) throws -> IDToken {
        guard let value, !value.isEmpty, let seconds = expiresIn.flatMap(Double.init), seconds.isFinite else {
            throw AuthError.server("Unreadable reply")
        }
        return IDToken(value: value, expiresAt: now().addingTimeInterval(min(max(seconds, 0), 86_400)))
    }

    func signIn(googleIDToken: String) async throws -> SignInResult {
        let body: [String: Any] = [
            "postBody": "id_token=\(googleIDToken)&providerId=google.com",
            "requestUri": "http://localhost",
            "returnSecureToken": true,
            "returnIdpCredential": true,
        ]
        let data = try JSONSerialization.data(withJSONObject: body)
        let reply = try object(try await send(.json(url("identitytoolkit.googleapis.com", "/v1/accounts:signInWithIdp"),
                                                    data, headers: headers)))
        guard let uid = reply["localId"] as? String, !uid.isEmpty,
              let refreshToken = reply["refreshToken"] as? String, !refreshToken.isEmpty else {
            throw AuthError.server("Unreadable reply")
        }
        let user = FirebaseUser(uid: uid, email: reply["email"] as? String ?? "",
                                displayName: reply["displayName"] as? String ?? "")
        return SignInResult(session: StoredSession(user: user, refreshToken: refreshToken),
                            idToken: try token(reply["idToken"] as? String, reply["expiresIn"] as? String))
    }

    func refresh(_ refreshToken: String) async throws -> Refreshed {
        let request = URLRequest.form(url("securetoken.googleapis.com", "/v1/token"),
                                      ["grant_type": "refresh_token", "refresh_token": refreshToken],
                                      headers: headers)
        let reply = try object(try await send(request))
        guard let newRefresh = reply["refresh_token"] as? String, !newRefresh.isEmpty else {
            throw AuthError.server("Unreadable reply")
        }
        return Refreshed(refreshToken: newRefresh,
                         idToken: try token(reply["id_token"] as? String, reply["expires_in"] as? String))
    }

    func deleteAccount(idToken: String) async throws {
        let data = try JSONSerialization.data(withJSONObject: ["idToken": idToken])
        _ = try await send(.json(url("identitytoolkit.googleapis.com", "/v1/accounts:delete"), data, headers: headers))
    }
}
