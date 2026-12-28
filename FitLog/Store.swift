import Foundation
import SwiftUI

struct WeighIn: Identifiable {
    let id: String
    let date: Date
    let weight: Double
    let avg: Double
}

struct WeekRow: Identifiable {
    let week: Int
    let avgWeight: Double?
    let change: Double?
    let avgKcal: Double?
    let avgProtein: Double?
    let lifts: Int
    let avgSteps: Double?
    let waist: Double?
    var id: Int { week }
}

struct Backup: Codable {
    var version: Int?
    var exportedAt: Date?
    var days: [DayLog]
}

struct BadBackupDate: Error {
    let key: String
}

extension Backup {
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    // Reads this app’s backup file or a plain list of days. The whole file is
    // rejected if any day has a key that isn’t a real date near the plan.
    static func days(from data: Data) throws -> [DayLog] {
        let incoming: [DayLog]
        if let backup = try? decoder().decode(Backup.self, from: data) {
            incoming = backup.days
        } else {
            incoming = try decoder().decode([DayLog].self, from: data)
        }
        if let bad = incoming.first(where: { !DayKit.isValidKey($0.date) }) {
            throw BadBackupDate(key: bad.date)
        }
        return incoming
    }
}

// Keeps every day in memory and saves them to one JSON file in the app's Documents folder.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var days: [String: DayLog] = [:]
    @Published private(set) var revision = 0
    @Published var notice: String? = nil

    private let fileURL: URL
    private var saveTask: Task<Void, Never>? = nil

    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = dir.appendingPathComponent("daily-log.json")
        load()
    }

    // MARK: Reading and editing

    func day(_ key: String) -> DayLog {
        days[key] ?? DayLog(date: key)
    }

    func update(_ key: String, _ change: (inout DayLog) -> Void) {
        var d = day(key)
        change(&d)
        days[key] = d
        scheduleSave()
    }

    func setWeight(_ key: String, exercise: String, index: Int, value: Double?) {
        update(key) { d in
            var arr = d.workout.sets[exercise] ?? []
            while arr.count <= index { arr.append(SetEntry()) }
            arr[index].w = value
            d.workout.sets[exercise] = arr
        }
    }

    func setReps(_ key: String, exercise: String, index: Int, value: Double?) {
        update(key) { d in
            var arr = d.workout.sets[exercise] ?? []
            while arr.count <= index { arr.append(SetEntry()) }
            arr[index].r = value
            d.workout.sets[exercise] = arr
        }
    }

    // MARK: Derived numbers

    func rollingAvg(_ key: String) -> Double? {
        Stats.rollingAvg(days, key)
    }

    func daysLogged(through key: String) -> Int { Stats.daysLogged(days, through: key) }
    func workoutsDone(through key: String) -> Int { Stats.workoutsDone(days, through: key) }
    func exercisesDone(_ key: String) -> (done: Int, total: Int) { Stats.exercisesDone(day(key)) }
    func trend(asOf key: String) -> Trend { Stats.trend(days, asOf: key) }
    func weightProgress(asOf key: String) -> WeightProgress? { Stats.weightProgress(days, asOf: key) }
    func latestAvg(asOf key: String) -> Double? { Stats.latestAvg(days, asOf: key) }

    func kcalTarget(_ key: String) -> (value: Double, note: String?) {
        if DayKit.week(key) == 13 {
            return (Plan.dietBreakKcal, "Diet-break week: eat at maintenance, about \(fmt(Plan.dietBreakKcal)) kcal.")
        }
        if let a = rollingAvg(key), a <= Plan.reducedKcalWeight {
            return (Plan.reducedKcal, "Target is now \(fmt(Plan.reducedKcal)) kcal because your 7-day average is \(fmt1(Plan.reducedKcalWeight)) kg or less.")
        }
        return (Plan.kcal, nil)
    }

    func lastSets(for exercise: String, before key: String) -> (date: String, sets: [SetEntry])? {
        for k in days.keys.filter({ $0 < key }).sorted(by: >) {
            if let s = days[k]?.workout.sets[exercise] {
                let done = s.filter { $0.w != nil || $0.r != nil }
                if !done.isEmpty { return (k, done) }
            }
        }
        return nil
    }

    func lastHint(for ex: Exercise, before key: String, planned: Int) -> (text: String, up: Bool) {
        guard let last = lastSets(for: ex.id, before: key) else {
            return (ex.load ? "First time: start light and focus on form." : "First time: slow and controlled.", false)
        }
        let sets = last.sets
        let unit = ex.timed ? " sec" : ""
        let reps = sets.map { s -> String in s.r.map { fmt($0) } ?? "?" }
        let weights = sets.compactMap { $0.w }
        let summary: String
        if ex.load, weights.count == sets.count, let w0 = weights.first, weights.allSatisfy({ $0 == w0 }) {
            summary = "\(fmt1(w0)) lb × " + reps.joined(separator: ", ")
        } else {
            var parts: [String] = []
            for i in sets.indices {
                let w = sets[i].w.map { "\(fmt1($0)) lb × " } ?? ""
                parts.append(w + reps[i] + unit)
            }
            summary = parts.joined(separator: ", ")
        }
        var up = false
        if !ex.timed, let top = DayKit.topOf(ex.reps), sets.count >= planned {
            up = sets.prefix(planned).allSatisfy { ($0.r ?? 0) >= Double(top) }
        }
        let tail = up ? " You hit the top of the range, so try the next weight up." : ""
        return ("Last time (\(DayKit.shortDate(last.date))): \(summary).\(tail)", up)
    }

    func weighIns() -> [WeighIn] {
        days.values
            .filter { ($0.weight ?? 0) > 0 }
            .sorted { $0.date < $1.date }
            .map { d in
                let w = d.weight ?? 0
                return WeighIn(id: d.date, date: DayKit.dateFor(d.date), weight: w, avg: rollingAvg(d.date) ?? w)
            }
    }

    func weeklyRows() -> [WeekRow] {
        let all = days.values.sorted { $0.date < $1.date }
        guard let lastKey = all.last(where: { DayKit.isValidKey($0.date) })?.date else { return [] }
        let n = min(DayKit.week(lastKey), DayKit.maxWeek)
        guard n >= 1 else { return [] }
        var rows: [WeekRow] = []
        var prev: Double? = nil
        for w in 1...n {
            let s = DayKit.add(Plan.startKey, days: (w - 1) * 7)
            let e = DayKit.add(s, days: 6)
            let wd = all.filter { $0.date >= s && $0.date <= e }
            if wd.isEmpty { continue }
            let wts = wd.compactMap { $0.weight }.filter { $0 > 0 }
            let aw: Double? = wts.isEmpty ? nil : average(wts)
            let food = wd.filter { $0.hasFood }.map { $0.totals }
            let lifts = wd.filter { d in
                d.workout.done && sessionFor(d.workout.session ?? DayKit.plannedSession(d.date)).kind == .lift
            }.count
            let steps = wd.compactMap { $0.steps }
            let waist = wd.compactMap { $0.waist }.filter { $0 > 0 }.last
            var change: Double? = nil
            if let aw, let prev { change = aw - prev }
            rows.append(WeekRow(
                week: w,
                avgWeight: aw,
                change: change,
                avgKcal: food.isEmpty ? nil : average(food.map { $0.kcal }),
                avgProtein: food.isEmpty ? nil : average(food.map { $0.p }),
                lifts: lifts,
                avgSteps: steps.isEmpty ? nil : average(steps),
                waist: waist
            ))
            if let aw { prev = aw }
        }
        return rows.reversed()
    }

    // MARK: Saving

    private func load() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let backup = try Backup.decoder().decode(Backup.self, from: data)
            var map: [String: DayLog] = [:]
            for d in backup.days where DayKit.isValidKey(d.date) { map[d.date] = d }
            days = map
        } catch {
            // Keep the unreadable file instead of overwriting it.
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = fileURL.deletingLastPathComponent().appendingPathComponent("daily-log-unreadable-\(stamp).json")
            try? fm.moveItem(at: fileURL, to: aside)
            notice = "Your saved log couldn’t be read, so it was set aside and a fresh log started. You can restore a backup from the Progress tab."
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            if Task.isCancelled { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        do {
            let data = try exportData()
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            notice = "Your latest changes couldn’t be saved. Try again, and export a backup from the Progress tab."
        }
    }

    // MARK: Backups

    func exportData() throws -> Data {
        let sorted = days.values.sorted { $0.date < $1.date }
        return try Backup.encoder().encode(Backup(version: 1, exportedAt: Date(), days: sorted))
    }

    func writeExportFile() throws -> URL {
        saveNow()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("daily-log-backup-\(DayKit.today).json")
        try exportData().write(to: url, options: [.atomic])
        return url
    }

    // Accepts this app's backup file or a plain list of days. Days in the file replace the same days here.
    @discardableResult
    func importBackup(_ data: Data) throws -> Int {
        // Checked in full before anything changes, so a bad file leaves the log as it was.
        let incoming = try Backup.days(from: data)
        for d in incoming { days[d.date] = d }
        revision += 1
        notice = nil
        saveNow()
        return incoming.count
    }
}
