import Foundation

/// The three build-time values the account features need, plus the bundle ID.
/// They come from `Config/Personal.xcconfig` through Info.plist; nothing here is committed.
nonisolated struct AppConfig: Equatable, Sendable {
    let apiKey: String
    let projectID: String
    let googleClientID: String
    let bundleID: String

    private static let clientIDSuffix = ".apps.googleusercontent.com"

    /// Returns nil when any value is missing, empty or still a `$(NAME)` placeholder,
    /// when there is no bundle ID, or when the client ID is not a Google one.
    static func parse(_ info: [String: Any], bundleID: String?) -> AppConfig? {
        func value(_ key: String) -> String? {
            guard let text = (info[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, !text.contains("$(") else { return nil }
            return text
        }
        guard let apiKey = value("FitLogFirebaseAPIKey"),
              let projectID = value("FitLogFirebaseProjectID"),
              let clientID = value("FitLogGoogleClientID"),
              clientID.hasSuffix(clientIDSuffix),
              clientID.count > clientIDSuffix.count,
              let bundleID, !bundleID.isEmpty else { return nil }
        return AppConfig(apiKey: apiKey, projectID: projectID, googleClientID: clientID, bundleID: bundleID)
    }

    static func current() -> AppConfig? {
        parse(Bundle.main.infoDictionary ?? [:], bundleID: Bundle.main.bundleIdentifier)
    }

    var googleRedirectScheme: String {
        "com.googleusercontent.apps." + String(googleClientID.dropLast(Self.clientIDSuffix.count))
    }

    var googleRedirectURI: String { googleRedirectScheme + ":/oauth2redirect" }
}
