import Foundation

/// Converts between a `DayLog` and the JSON text stored in a Firestore day document.
/// Stays in default isolation because `DayLog` does.
enum DayCodec {
    /// Compact JSON with sorted keys, so the same day always gives the same text.
    static func json(_ day: DayLog) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(day), as: UTF8.self)
    }

    /// Nil when the text doesn't decode, the day's date isn't the record's key, or the key isn't a valid day.
    static func day(_ record: DayRecord) -> DayLog? {
        guard DayKit.isValidKey(record.key),
              let day = try? Backup.decoder().decode(DayLog.self, from: Data(record.json.utf8)),
              day.date == record.key else { return nil }
        return day
    }
}
