import Foundation

/// RFC 3339 timestamps as Firestore reads and writes them: UTC, `Z`, any number of fraction digits.
nonisolated enum RFC3339 {
    /// UTC with milliseconds, for example `2026-12-28T10:00:00.123Z`.
    static func string(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }

    /// Accepts 0 to 9 fractional digits. Returns nil for anything else.
    static func date(_ s: String) -> Date? {
        var whole = s
        var fraction = 0.0
        if let dot = s.firstIndex(of: ".") {
            let digits = s[s.index(after: dot)...].prefix { $0.isASCII && $0.isNumber }
            guard !digits.isEmpty, digits.count <= 9, let value = Double("0." + digits) else { return nil }
            fraction = value
            whole = String(s[..<dot]) + String(s[s.index(dot, offsetBy: 1 + digits.count)...])
        }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: whole).map { $0.addingTimeInterval(fraction) }
    }
}
