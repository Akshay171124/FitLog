import Foundation

/// The pure rules that decide what to upload, what to apply and when to warn.
nonisolated enum SyncRules {
    /// True when there is no pending edit for the day, or the remote edit is strictly later.
    static func shouldApply(remoteEditedAt: Date, pendingEditedAt: Date?) -> Bool {
        guard let pending = pendingEditedAt else { return true }
        return remoteEditedAt > pending
    }

    /// Where the next download starts: the last server read time, minus a margin for clock skew.
    static func pullSince(_ lastPull: Date?) -> Date? {
        lastPull.map { $0.addingTimeInterval(-300) }
    }

    /// The pending days that are still pending after an upload: any day edited again since it was sent stays.
    static func remainingAfterUpload(pending: [String: Date], sent: [String: Date]) -> [String: Date] {
        pending.filter { key, date in sent[key] != date }
    }

    static func batches<T>(_ items: [T], size: Int = 500) -> [[T]] {
        guard size > 0 else { return [items] }
        return stride(from: 0, to: items.count, by: size).map { Array(items[$0..<min($0 + size, items.count)]) }
    }

    /// True when the account's plan is strictly newer than the local one, or there is no local one.
    static func newerProfile(remote: Date, local: Date?) -> Bool {
        guard let local else { return true }
        return remote > local
    }

    /// True when sync has been failing for more than 24 hours.
    static func longFailure(oldestPending: Date?, now: Date) -> Bool {
        guard let since = oldestPending else { return false }
        return now.timeIntervalSince(since) > 24 * 60 * 60
    }
}

/// What the engine remembers between launches.
nonisolated struct SyncState: Codable, Equatable, Sendable {
    var pending: [String: Date] = [:]
    var lastPull: Date? = nil
    var profilePending = false
    var oldestFailureSince: Date? = nil

    init(pending: [String: Date] = [:], lastPull: Date? = nil, profilePending: Bool = false,
         oldestFailureSince: Date? = nil) {
        self.pending = pending
        self.lastPull = lastPull
        self.profilePending = profilePending
        self.oldestFailureSince = oldestFailureSince
    }

    private enum CodingKeys: String, CodingKey {
        case pending, lastPull, profilePending, oldestFailureSince
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pending = try c.decodeIfPresent([String: Date].self, forKey: .pending) ?? [:]
        lastPull = try c.decodeIfPresent(Date.self, forKey: .lastPull)
        profilePending = try c.decodeIfPresent(Bool.self, forKey: .profilePending) ?? false
        oldestFailureSince = try c.decodeIfPresent(Date.self, forKey: .oldestFailureSince)
    }
}

/// Compares the phone's log with an account's log when a signed-in phone already holds days.
enum Migration {
    /// Keys in both logs whose content differs, sorted.
    static func differingDays(phone: [String: DayLog], account: [String: DayLog]) -> [String] {
        phone.keys.filter { key in
            guard let other = account[key] else { return false }
            return phone[key] != other
        }.sorted()
    }

    /// Every phone day the account lacks, plus the differing days when the phone's version is kept. Sorted by date.
    static func daysToAdopt(phone: [String: DayLog], account: [String: DayLog], keepPhone: Bool) -> [DayLog] {
        let differing = Set(differingDays(phone: phone, account: account))
        return phone.keys.sorted().compactMap { key in
            if account[key] == nil || (keepPhone && differing.contains(key)) { return phone[key] }
            return nil
        }
    }
}
