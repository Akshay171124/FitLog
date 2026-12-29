import Foundation
import OSLog
import FirebaseAILogic
import FirebaseAppCheck
import FirebaseCore

/// The Firebase values meal writing needs, from the build (`Config/Personal.xcconfig` through Info.plist).
nonisolated struct AIConfig: Equatable, Sendable {
    let apiKey: String
    let projectID: String
    let appID: String
    let senderID: String
    let bundleID: String

    /// Returns nil when any value is missing, empty or still a `$(NAME)` placeholder, when the app ID
    /// isn’t shaped `1:<digits>:ios:<hex>`, when the sender ID isn’t digits, or when there is no bundle ID.
    static func parse(_ info: [String: Any], bundleID: String?) -> AIConfig? {
        func value(_ key: String) -> String? {
            guard let text = (info[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, !text.contains("$(") else { return nil }
            return text
        }
        guard let apiKey = value("FitLogFirebaseAPIKey"),
              let projectID = value("FitLogFirebaseProjectID"),
              let appID = value("FitLogFirebaseAppID"), isAppID(appID),
              let senderID = value("FitLogFirebaseSenderID"), isDigits(senderID),
              let bundleID, !bundleID.isEmpty else { return nil }
        return AIConfig(apiKey: apiKey, projectID: projectID, appID: appID, senderID: senderID, bundleID: bundleID)
    }

    static func current() -> AIConfig? {
        parse(Bundle.main.infoDictionary ?? [:], bundleID: Bundle.main.bundleIdentifier)
    }

    private static func isDigits(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func isAppID(_ text: String) -> Bool {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        return parts.count == 4 && parts[0] == "1" && isDigits(String(parts[1])) && parts[2] == "ios"
            && !parts[3].isEmpty && parts[3].allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}

enum FirebaseSetup {
    /// Starts the default Firebase app once. Does nothing without a config or when it is already started.
    @MainActor
    static func configure(_ config: AIConfig?) {
        guard let config, FirebaseApp.app() == nil else { return }
        let options = FirebaseOptions(googleAppID: config.appID, gcmSenderID: config.senderID)
        options.apiKey = config.apiKey
        options.projectID = config.projectID
        options.bundleID = config.bundleID
        // The App Check debug provider prints the device's token in a warning each time one is made. Errors only,
        // set before any provider exists, keeps the token out of the device log.
        FirebaseConfiguration.shared.setLoggerLevel(.error)
        // App Check is enforced for AI Logic. The debug provider is the one a free Personal Team can use: each
        // device makes its own token, which the owner adds in the Firebase console (see the Account screen).
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        FirebaseApp.configure(options: options)
    }

    /// This device’s App Check debug token, or nil when meal writing isn’t set up in this build. Our code never logs
    /// it, and `configure`'s log level stops the SDK printing it.
    @MainActor
    static func deviceToken() -> String? {
        guard let app = FirebaseApp.app() else { return nil }
        return AppCheckDebugProvider(app: app)?.localDebugToken()
    }

    /// Whether App Check accepts this device’s token, so meal requests will be let through.
    nonisolated static func checkDevice() async -> MealDeviceState {
        guard FirebaseApp.app() != nil else { return .notRegistered }
        return await MealDeviceState.check { refresh in
            _ = try await AppCheck.appCheck().token(forcingRefresh: refresh)
        }
    }
}

extension MealDeviceState {
    /// One check: `fetch` asks App Check for a token, and its outcome is the state. Always a fresh token: a cached one
    /// would still pass after the debug token was removed in the console or a reinstall made a new one.
    nonisolated static func check(fetch: @Sendable (_ forcingRefresh: Bool) async throws -> Void) async -> MealDeviceState {
        do {
            try await fetch(true)
            return .registered
        } catch {
            return after(error)
        }
    }

    /// A failed check means offline only for a link problem; anything else (a refused token) means not registered.
    nonisolated static func after(_ error: Error) -> MealDeviceState {
        let ns = error as NSError
        if ns.domain == AppCheckErrorDomain && ns.code == AppCheckErrorCode.serverUnreachable.rawValue { return .offline }
        return MealWriteError.from(error) == .offline ? .offline : .notRegistered
    }
}

/// The response schema: every property name comes from `MealResponse.Key`, so it matches the decoder.
nonisolated enum MealSchema {
    private typealias Key = MealResponse.Key

    static var schema: Schema {
        let ingredient = Schema.object(properties: [
            Key.name.rawValue: .string(),
            Key.grams.rawValue: .double(),
            Key.kcal.rawValue: .double(),
            Key.protein.rawValue: .double(),
            Key.carbs.rawValue: .double(),
            Key.fat.rawValue: .double(),
        ])
        let meal = Schema.object(properties: [
            Key.name.rawValue: .string(),
            Key.prepMinutes.rawValue: .integer(),
            Key.planAhead.rawValue: .string(),
            Key.ingredients.rawValue: .array(items: ingredient),
            Key.steps.rawValue: .array(items: .string()),
        ], optionalProperties: [Key.planAhead.rawValue])
        return .object(properties: [Key.options.rawValue: .array(items: meal)])
    }

    static func json() throws -> String {
        String(decoding: try JSONEncoder().encode(schema), as: UTF8.self)
    }
}

nonisolated struct FirebaseMealWriter: MealWriter {
    private static let log = Logger(subsystem: "FitLog", category: "Meals")

    var isConfigured: Bool { FirebaseApp.app() != nil }

    func write(prompt: String, system: String, model: String, timeout: TimeInterval) async throws -> String {
        guard isConfigured else { throw MealWriteError.notSetUp }
        do {
            let generative = FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(
                modelName: model,
                generationConfig: GenerationConfig(responseMIMEType: "application/json",
                                                   responseSchema: MealSchema.schema),
                systemInstruction: ModelContent(role: "system", parts: system),
                requestOptions: RequestOptions(timeout: timeout))
            guard let text = try await generative.generateContent(prompt).text else { throw MealWriteError.failed }
            return text
        } catch {
            let mapped = MealWriteError.from(error)
            // Never the prompt or the answer: they hold the person’s answers.
            Self.log.error("Meal writing failed. model=\(model, privacy: .public) result=\(String(describing: mapped), privacy: .public)")
            throw mapped
        }
    }
}

extension MealWriteError {
    nonisolated static func from(_ error: Error) -> MealWriteError {
        if let known = error as? MealWriteError { return known }
        if error is CancellationError { return .cancelled }
        if let url = error as? URLError {
            switch url.code {
            // A cancelled task (the app left the screen) keeps its slot pending.
            case .cancelled: return .cancelled
            // A flaky link or a captive portal waits for the next reconnect or return to the app, like no connection.
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .cannotFindHost,
                 .cannotConnectToHost, .internationalRoamingOff, .secureConnectionFailed: return .offline
            case .timedOut: return .timedOut
            default: return .failed
            }
        }
        if let generate = error as? GenerateContentError {
            switch generate {
            case .internalError(let underlying): return from(underlying)
            case .promptBlocked, .responseStoppedEarly: return .blocked
            default: return .failed
            }
        }
        let ns = error as NSError
        if ns.domain.hasSuffix("BackendError") { return ns.code == 429 || ns.code == 503 ? .busy : .failed }
        return .failed
    }
}
