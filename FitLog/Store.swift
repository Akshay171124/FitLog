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
    @Published private(set) var dayRevisions: [String: Int] = [:]
    @Published var notice: String? = nil

    // Called with the day key after a day is edited or imported. Not called for remote days.
    var onEdit: ((String) -> Void)? = nil

    // The plan an edit stamps a day with (see `update`). Session points it at the account's plan box.
    var planProvider: () -> PersonalPlan = { Plan.current }

    private let fileURL: URL
    private var saveTask: Task<Void, Never>? = nil

    init(fileURL: URL) {
        self.fileURL = fileURL
        load()
    }

    // The log file used before accounts existed.
    static var legacyFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("daily-log.json")
    }

    // The valid days of a log or backup file, without creating a Store.
    static func readDays(at url: URL) throws -> [DayLog] {
        try Backup.days(from: Data(contentsOf: url))
    }

    // Changes when the day's content is replaced from outside (a remote change or a restore).
    func revision(for key: String) -> Int {
        revision + (dayRevisions[key] ?? 0)
    }

    // MARK: Reading and editing

    func day(_ key: String) -> DayLog {
        days[key] ?? DayLog(date: key)
    }

    // The only way edits reach a day. The first set, the done toggle, cardio minutes or mobility records the
    // workout the day shows (`DayTraining.stamped`), so a later plan change leaves it alone.
    func update(_ key: String, _ change: (inout DayLog) -> Void) {
        var d = day(key)
        change(&d)
        days[key] = DayTraining.stamped(d, plan: planProvider())
        scheduleSave()
        onEdit?(key)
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

    // Days that arrived from the server. Only days that differ are stored; each bumps its own
    // revision so its screen refreshes. Not edits, so onEdit is not called.
    @discardableResult
    func applyRemote(_ incoming: [DayLog]) -> Set<String> {
        var latest: [String: DayLog] = [:]
        for d in incoming where DayKit.isValidKey(d.date) { latest[d.date] = d }
        var changed = Set<String>()
        for (key, d) in latest where days[key] != d {
            days[key] = d
            dayRevisions[key, default: 0] += 1
            changed.insert(key)
        }
        if !changed.isEmpty { scheduleSave() }
        return changed
    }

    // Takes these days as this account's data: replaces or adds each by key, leaves other days alone.
    func adopt(_ incoming: [DayLog]) {
        let valid = incoming.filter { DayKit.isValidKey($0.date) }
        for d in valid { days[d.date] = d }
        revision += 1
        scheduleSave()
        for d in valid { onEdit?(d.date) }
    }

    // Before a plan change: records the workout every day with training data and no record shows under `plan`,
    // the plan still in use. Only days that change are written, so untouched days aren't uploaded again.
    func freezeTraining(with plan: PersonalPlan) {
        let training = plan.trainingPlan
        for key in days.keys.sorted() {
            guard let d = days[key] else { continue }
            let frozen = DayTraining.stamped(d, plan: plan, training: training)
            if frozen != d { update(key) { $0 = frozen } }
        }
    }

    // After a plan change: recorded days from `key` on that still show `old`, the plan in use before the change,
    // take `new`'s exercises when their session is in it (`DayTraining.restamped`). A day stamped under an earlier
    // plan keeps its record. Only days that change are written.
    func restamp(from key: String, old: PersonalPlan, new: PersonalPlan) {
        let oldTraining = old.trainingPlan
        let newTraining = new.trainingPlan
        for k in days.keys.sorted() where k >= key {
            guard let d = days[k], DayTraining.recordShowsPlan(d, plan: old, training: oldTraining) else { continue }
            let fresh = DayTraining.restamped(d, plan: new, training: newTraining)
            if fresh != d { update(k) { $0 = fresh } }
        }
    }

    // Rebuilds every screen, for example after a plan change.
    func refreshAll() {
        revision += 1
    }

    // MARK: Derived numbers

    /// The earliest day in the log, for day navigation.
    var earliestKey: String? { days.keys.min() }

    /// The day the tabs open on and "Jump to today" goes to (see `DayKit.openingDay`).
    func openingDay(today: String) -> String {
        DayKit.openingDay(today: today, startKey: Plan.startKey, earliestLogged: earliestKey)
    }

    func canGoBack(from key: String) -> Bool {
        DayKit.canGoBack(from: key, startKey: Plan.startKey, earliestLogged: earliestKey)
    }

    func rollingAvg(_ key: String) -> Double? {
        Stats.rollingAvg(days, key)
    }

    func daysLogged(through key: String) -> Int { Stats.daysLogged(days, through: key) }
    func workoutsDone(through key: String) -> Int { Stats.workoutsDone(days, through: key, plan: Plan.current) }
    /// `shown` is what the day shows, worked out once by the Training tab.
    func exercisesDone(_ key: String, shown: ShownWorkout) -> (done: Int, total: Int) {
        Stats.exercisesDone(day(key), shown: shown)
    }
    func trend(asOf key: String) -> Trend { Stats.trend(days, asOf: key, plan: Plan.current) }
    func weightProgress(asOf key: String) -> WeightProgress? { Stats.weightProgress(days, asOf: key, plan: Plan.current) }
    func latestAvg(asOf key: String) -> Double? { Stats.latestAvg(days, asOf: key) }
    func firstWeighIn() -> (date: String, weight: Double)? { Stats.firstWeighIn(days, from: Plan.startKey) }
    func adjustment(asOf key: String, acceptedWeek: Int?) -> Adjustment? {
        Stats.adjustment(days, asOf: key, plan: Plan.current, acceptedWeek: acceptedWeek)
    }
    func nextMilestone(asOf key: String) -> Milestone? { PlanRules.nextMilestone(Plan.current, asOf: key) }

    func kcalTarget(_ key: String) -> (value: Double, note: String?) {
        Stats.kcalTarget(days, key, plan: Plan.current)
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
        // Built once: a plan without stored training rebuilds it on every read.
        let plan = Plan.current
        let training = plan.trainingPlan
        for w in 1...n {
            let s = DayKit.add(Plan.startKey, days: (w - 1) * 7)
            let e = DayKit.add(s, days: 6)
            let wd = all.filter { $0.date >= s && $0.date <= e }
            if wd.isEmpty { continue }
            let wts = wd.compactMap { $0.weight }.filter { $0 > 0 }
            let aw: Double? = wts.isEmpty ? nil : average(wts)
            let food = wd.filter { $0.hasFood }.map { $0.totals }
            let lifts = wd.filter { d in
                d.workout.done && Stats.isLiftDay(d, plan: plan, training: training)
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
        for d in incoming { onEdit?(d.date) }
        return incoming.count
    }
}
