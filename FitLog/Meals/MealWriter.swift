import Foundation

/// Why a writing call failed. The one error a `MealWriter` should throw.
nonisolated enum MealWriteError: Error, Equatable, Sendable {
    case notSetUp, offline, busy, timedOut, blocked, cancelled, failed
}

/// The one seam to the model. Anything it throws other than `MealWriteError` counts as `.failed`,
/// and `CancellationError` counts as `.cancelled`.
nonisolated protocol MealWriter: Sendable {
    var isConfigured: Bool { get }
    func write(prompt: String, system: String, model: String, timeout: TimeInterval) async throws -> String
}

nonisolated enum MealModels {
    /// Tried in order: the next one is used when a model keeps failing.
    static let chain = ["gemini-3.6-flash", "gemini-3-flash-preview"]
}
