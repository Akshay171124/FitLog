import Foundation
import Testing
@testable import FitLog

struct MealDeviceCardTests {
    @Test func eachStateHasItsLine() {
        #expect(MealDeviceState.checking.line == "Checking…")
        #expect(MealDeviceState.registered.line == "This phone can write meals.")
        #expect(MealDeviceState.notRegistered.line == "This phone isn’t registered for meal writing yet. Copy its token and add it in the Firebase console: App Check, Apps, your iOS app, Manage debug tokens.")
        #expect(MealDeviceState.offline.line == "Connect to the internet to check meal writing.")
    }

    @Test func onlyAnUnregisteredPhoneShowsItsToken() {
        #expect(MealDeviceState.notRegistered.showsCopy)
        for s in [MealDeviceState.checking, .registered, .offline] { #expect(!s.showsCopy) }
        #expect(MealDeviceState.notRegistered.showsCheckAgain && MealDeviceState.offline.showsCheckAgain)
        #expect(!MealDeviceState.checking.showsCheckAgain && !MealDeviceState.registered.showsCheckAgain)
    }

    @Test func aFailedCheckIsOfflineOnlyForALinkProblem() {
        // "com.firebase.appCheck" code 1 is App Check's serverUnreachable; code 0 is unknown (a refused token).
        #expect(MealDeviceState.after(NSError(domain: "com.firebase.appCheck", code: 1)) == .offline)
        #expect(MealDeviceState.after(URLError(.notConnectedToInternet)) == .offline)
        #expect(MealDeviceState.after(URLError(.cannotFindHost)) == .offline)
        #expect(MealDeviceState.after(NSError(domain: "com.firebase.appCheck", code: 0)) == .notRegistered)
        #expect(MealDeviceState.after(NSError(domain: "com.firebase.appCheck", code: 2)) == .notRegistered)
    }

    @MainActor @Test func deviceTokenIsNilWithoutFirebase() {
        // The test host never starts Firebase (AppEnvironment.isTestHost), so no token is read.
        #expect(FirebaseSetup.deviceToken() == nil)
    }
}
