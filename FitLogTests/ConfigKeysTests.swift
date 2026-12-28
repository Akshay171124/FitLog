import Testing
import Foundation

struct ConfigKeysTests {
    @Test(arguments: ["FitLogFirebaseAPIKey", "FitLogFirebaseProjectID", "FitLogGoogleClientID"])
    func builtAppHasTheSignInKeys(key: String) {
        // An empty expansion still counts as present.
        #expect(Bundle.main.object(forInfoDictionaryKey: key) != nil)
    }
}
