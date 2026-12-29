import Testing
import Foundation

struct ConfigKeysTests {
    @Test(arguments: ["FitLogFirebaseAPIKey", "FitLogFirebaseProjectID", "FitLogGoogleClientID"])
    func builtAppHasTheSignInKeys(key: String) {
        // An empty expansion still counts as present.
        #expect(Bundle.main.object(forInfoDictionaryKey: key) != nil)
    }

    @Test(arguments: ["FitLogFirebaseAppID", "FitLogFirebaseSenderID"])
    func builtAppHasTheMealKeys(key: String) {
        #expect(Bundle.main.object(forInfoDictionaryKey: key) != nil)
    }

    @Test(arguments: ["FitLogKcal", "FitLogProtein", "FitLogCarbs", "FitLogFat", "FitLogGoalWeight",
                      "FitLogDietBreakKcal", "FitLogReducedKcal", "FitLogReducedKcalWeight"])
    func builtAppHasNoPlanKeys(key: String) {
        #expect(Bundle.main.object(forInfoDictionaryKey: key) == nil)
    }
}
