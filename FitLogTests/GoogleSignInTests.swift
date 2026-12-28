import Foundation
import Testing
@testable import FitLog

struct GoogleSignInTests {
    @Test func pkceMatchesTheRFC7636Example() {
        #expect(PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
                == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func madePKCEIsWellFormed() {
        let p = PKCE.make()
        #expect(p.verifier.count == 64)
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        #expect(p.verifier.allSatisfy { allowed.contains($0) })
        #expect(p.challenge == PKCE.challenge(for: p.verifier))
    }

    @Test func configParsesAndRejectsBadValues() {
        let good: [String: Any] = [
            "FitLogFirebaseAPIKey": "k",
            "FitLogFirebaseProjectID": "p",
            "FitLogGoogleClientID": "123-abc.apps.googleusercontent.com",
        ]
        #expect(AppConfig.parse(good, bundleID: "b")?.googleRedirectURI
                == "com.googleusercontent.apps.123-abc:/oauth2redirect")

        var empty = good; empty["FitLogFirebaseAPIKey"] = ""
        #expect(AppConfig.parse(empty, bundleID: "b") == nil)
        var unexpanded = good; unexpanded["FitLogFirebaseAPIKey"] = "$(FITLOG_FIREBASE_API_KEY)"
        #expect(AppConfig.parse(unexpanded, bundleID: "b") == nil)
        var badClient = good; badClient["FitLogGoogleClientID"] = "abc"
        #expect(AppConfig.parse(badClient, bundleID: "b") == nil)
        #expect(AppConfig.parse(good, bundleID: nil) == nil)
    }

    @Test func signInURLCarriesEveryParameter() throws {
        let req = GoogleSignInRequest(config: testConfig, pkce: PKCE(verifier: "v", challenge: "c"), state: "s")
        let comps = try #require(URLComponents(url: req.url, resolvingAgainstBaseURL: false))
        #expect(comps.host == "accounts.google.com")
        #expect(comps.path == "/o/oauth2/v2/auth")
        var items: [String: String] = [:]
        for item in comps.queryItems ?? [] { items[item.name] = item.value }
        #expect(items == [
            "client_id": "123-abc.apps.googleusercontent.com",
            "redirect_uri": "com.googleusercontent.apps.123-abc:/oauth2redirect",
            "response_type": "code",
            "scope": "openid email profile",
            "code_challenge": "c",
            "code_challenge_method": "S256",
            "state": "s",
        ])
    }

    @Test func callbackGivesTheCode() throws {
        let url = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=s&code=abc")!
        #expect(try GoogleSignInRequest.code(from: url, expectedState: "s") == "abc")
    }

    @Test func callbackRejectsAWrongState() {
        let url = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=x&code=abc")!
        #expect(throws: GoogleSignInError.stateMismatch) {
            try GoogleSignInRequest.code(from: url, expectedState: "s")
        }
    }

    @Test func callbackReportsDenial() {
        let url = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?error=access_denied&state=s")!
        #expect(throws: GoogleSignInError.denied("access_denied")) {
            try GoogleSignInRequest.code(from: url, expectedState: "s")
        }
    }

    @Test func exchangeSendsTheVerifierAndReadsTheIDToken() async throws {
        let transport = FakeTransport()
        transport.queue(200, #"{"id_token":"gid","access_token":"a","expires_in":3599,"token_type":"Bearer"}"#)
        let req = GoogleSignInRequest(config: testConfig, pkce: PKCE(verifier: "v", challenge: "c"), state: "s")
        let token = try await GoogleTokenExchange(transport: transport).idToken(code: "the-code", request: req, config: testConfig)
        #expect(token == "gid")
        let sent = try #require(transport.requests.first)
        #expect(sent.url?.absoluteString == "https://oauth2.googleapis.com/token")
        #expect(formFields(sent) == [
            "code": "the-code",
            "client_id": "123-abc.apps.googleusercontent.com",
            "redirect_uri": "com.googleusercontent.apps.123-abc:/oauth2redirect",
            "code_verifier": "v",
            "grant_type": "authorization_code",
        ])
    }

    @Test func exchangeFailureThrows() async {
        let transport = FakeTransport()
        transport.queue(400, #"{"error":"invalid_grant"}"#)
        let req = GoogleSignInRequest(config: testConfig, pkce: PKCE(verifier: "v", challenge: "c"), state: "s")
        await #expect(throws: GoogleSignInError.exchangeFailed(400)) {
            try await GoogleTokenExchange(transport: transport).idToken(code: "x", request: req, config: testConfig)
        }
    }
}
