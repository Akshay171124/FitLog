import Foundation

nonisolated protocol IDTokenSource: Sendable {
    func idToken() async throws -> String
    func invalidate() async
}

/// Keeps the short-lived Firebase ID token in memory and refreshes it on demand.
/// Concurrent callers share one in-flight refresh.
actor AuthTokens: IDTokenSource {
    private var refreshToken: String
    private var cached: IDToken?
    private var inFlight: Task<Refreshed, Error>?
    private let api: FirebaseAuthAPI
    private let now: @Sendable () -> Date
    private let onRotate: @Sendable (String) -> Void

    init(refreshToken: String, idToken: IDToken?, api: FirebaseAuthAPI,
         now: @escaping @Sendable () -> Date, onRotate: @escaping @Sendable (String) -> Void) {
        self.refreshToken = refreshToken
        self.cached = idToken
        self.api = api
        self.now = now
        self.onRotate = onRotate
    }

    func idToken() async throws -> String {
        if let cached, cached.isFresh(now: now()) { return cached.value }
        if let inFlight { return try await inFlight.value.idToken.value }

        let token = refreshToken
        let api = api
        let task = Task { try await api.refresh(token) }
        inFlight = task
        defer { inFlight = nil }
        let refreshed = try await task.value
        cached = refreshed.idToken
        if refreshed.refreshToken != refreshToken {
            refreshToken = refreshed.refreshToken
            onRotate(refreshed.refreshToken)
        }
        return refreshed.idToken.value
    }

    func invalidate() async {
        cached = nil
    }
}
