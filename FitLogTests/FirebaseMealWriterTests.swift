import Testing
import Foundation
@testable import FitLog

struct FirebaseMealWriterTests {
    @Test func aiConfigNeedsEveryValue() {
        let info: [String: Any] = ["FitLogFirebaseAPIKey": "AIzaTEST", "FitLogFirebaseProjectID": "demo-project",
                                   "FitLogFirebaseAppID": "1:1234567890:ios:abcdef0123456789",
                                   "FitLogFirebaseSenderID": "1234567890"]
        #expect(AIConfig.parse(info, bundleID: "com.example.fitlog")?.appID == "1:1234567890:ios:abcdef0123456789")
        var placeholder = info
        placeholder["FitLogFirebaseAppID"] = "$(FITLOG_FIREBASE_APP_ID)"
        #expect(AIConfig.parse(placeholder, bundleID: "com.example.fitlog") == nil)
        var badSender = info
        badSender["FitLogFirebaseSenderID"] = "12ab"
        #expect(AIConfig.parse(badSender, bundleID: "com.example.fitlog") == nil)
        #expect(AIConfig.parse(info, bundleID: nil) == nil)
    }

    @Test func errorsMapToWhatTheJobNeeds() {
        #expect(MealWriteError.from(URLError(.notConnectedToInternet)) == .offline)
        #expect(MealWriteError.from(URLError(.timedOut)) == .timedOut)
        // The SDK wraps these in GenerateContentError.internalError; `from` unwraps it and maps the same way.
        #expect(MealWriteError.from(NSError(domain: "com.google.firebase.firebaseai.BackendError", code: 503)) == .busy)
        #expect(MealWriteError.from(NSError(domain: "com.google.firebase.firebaseai.BackendError", code: 429)) == .busy)
        #expect(MealWriteError.from(NSError(domain: "com.google.firebase.firebaseai.BackendError", code: 404)) == .failed)
        #expect(MealWriteError.from(CancellationError()) == .cancelled)
        #expect(MealWriteError.from(MealWriteError.busy) == .busy)
    }

    @Test func aCancelledRequestIsCancelledAndAFlakyLinkIsOffline() {
        // URLSession ends a cancelled task with URLError.cancelled (the SDK wraps it, and `from` unwraps it).
        #expect(MealWriteError.from(URLError(.cancelled)) == .cancelled)
        // No retry loop: a flaky link or a captive portal waits for the next reconnect or return to the app.
        for code: URLError.Code in [.cannotConnectToHost, .internationalRoamingOff, .secureConnectionFailed] {
            #expect(MealWriteError.from(URLError(code)) == .offline, "\(code.rawValue)")
        }
    }

    @Test func theSchemaNamesTheDecodersFields() throws {
        let json = try MealSchema.json()
        for key in MealResponse.Key.allCases { #expect(json.contains("\"\(key.rawValue)\"")) }
    }

    @Test func aWriterWithoutFirebaseIsNotConfigured() async {
        let writer = FirebaseMealWriter()
        #expect(!writer.isConfigured)
        await #expect(throws: MealWriteError.notSetUp) {
            _ = try await writer.write(prompt: "p", system: "s", model: "m", timeout: 5)
        }
    }
}
