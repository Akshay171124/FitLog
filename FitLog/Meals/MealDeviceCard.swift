import SwiftUI

/// Whether this device’s App Check debug token is registered, as the Account screen’s Meal writing card shows it.
nonisolated enum MealDeviceState: Equatable, Sendable {
    case checking, registered, notRegistered, offline

    var line: String {
        switch self {
        case .checking: return "Checking…"
        case .registered: return "This phone can write meals."
        case .notRegistered:
            return "This phone isn’t registered for meal writing yet. Copy its token and add it in the Firebase console: App Check, Apps, your iOS app, Manage debug tokens."
        case .offline: return "Connect to the internet to check meal writing."
        }
    }

    /// The token is offered only while the device still needs registering.
    var showsCopy: Bool { self == .notRegistered }

    var showsCheckAgain: Bool { self == .notRegistered || self == .offline }
}
