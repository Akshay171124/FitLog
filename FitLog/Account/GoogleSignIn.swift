import CryptoKit
import Foundation

/// PKCE (RFC 7636): a random verifier and its S256 challenge.
nonisolated struct PKCE: Sendable {
    let verifier: String
    let challenge: String

    static func make() -> PKCE {
        let verifier = randomString(length: 64, alphabet: unreserved)
        return PKCE(verifier: verifier, challenge: challenge(for: verifier))
    }

    static func challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static var unreserved: [Character] {
        Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    }

    static func randomString(length: Int, alphabet: [Character]) -> String {
        var rng = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &rng)] })
    }
}

nonisolated enum GoogleSignInError: Error, Equatable {
    case stateMismatch
    case denied(String)
    case missingCode
    case exchangeFailed(Int)
    case cancelled
}

/// The sign-in page URL plus the values needed to finish the flow.
nonisolated struct GoogleSignInRequest: Sendable {
    let url: URL
    let state: String
    let pkce: PKCE

    init(config: AppConfig, pkce: PKCE = .make(), state: String = PKCE.randomString(
        length: 32, alphabet: Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"))) {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "accounts.google.com"
        comps.path = "/o/oauth2/v2/auth"
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: config.googleClientID),
            URLQueryItem(name: "redirect_uri", value: config.googleRedirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        self.url = comps.url ?? URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        self.state = state
        self.pkce = pkce
    }

    /// Reads the authorization code from the redirect, after checking the state matches.
    static func code(from callback: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == expectedState else { throw GoogleSignInError.stateMismatch }
        if let error = value("error") { throw GoogleSignInError.denied(error) }
        guard let code = value("code"), !code.isEmpty else { throw GoogleSignInError.missingCode }
        return code
    }
}

nonisolated protocol GoogleTokenExchanging: Sendable {
    func idToken(code: String, request: GoogleSignInRequest, config: AppConfig) async throws -> String
}

nonisolated struct GoogleTokenExchange: GoogleTokenExchanging {
    let transport: HTTPTransport

    private struct TokenReply: Decodable { let id_token: String }

    func idToken(code: String, request: GoogleSignInRequest, config: AppConfig) async throws -> String {
        let url = URL(string: "https://oauth2.googleapis.com/token")!
        let reply = try await transport.send(.form(url, [
            "code": code,
            "client_id": config.googleClientID,
            "redirect_uri": config.googleRedirectURI,
            "code_verifier": request.pkce.verifier,
            "grant_type": "authorization_code",
        ]))
        guard reply.status == 200 else { throw GoogleSignInError.exchangeFailed(reply.status) }
        guard let token = try? JSONDecoder().decode(TokenReply.self, from: reply.data) else {
            throw GoogleSignInError.exchangeFailed(reply.status)
        }
        return token.id_token
    }
}
