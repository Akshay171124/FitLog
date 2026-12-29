import Testing
import Foundation
@testable import FitLog

@MainActor
struct StoreTests {
    // A fresh temp folder per test, removed when the test's folder object goes away.
    final class Folder {
        let url: URL
        init() {
            url = FileManager.default.temporaryDirectory.appendingPathComponent("fitlog-store-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        var file: URL { url.appendingPathComponent("log.json") }
        deinit { try? FileManager.default.removeItem(at: url) }
    }

    func day(_ key: String, water: Int) -> DayLog {
        var d = DayLog(date: key)
        d.water = water
        return d
    }

    final class Calls {
        var keys: [String] = []
    }

    func makeStore(_ folder: Folder) -> (Store, Calls) {
        let store = Store(fileURL: folder.file)
        let calls = Calls()
        store.onEdit = { calls.keys.append($0) }
        return (store, calls)
    }

    @Test func updateReportsTheEditedDay() {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        store.update("2026-12-28") { $0.water = 3 }
        #expect(calls.keys == ["2026-12-28"])
        #expect(store.day("2026-12-28").water == 3)
    }

    @Test func setWeightReportsTheEditedDay() {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        store.setWeight("2026-12-28", exercise: "gsq", index: 0, value: 50)
        store.setReps("2026-12-29", exercise: "gsq", index: 1, value: 8)
        #expect(calls.keys == ["2026-12-28", "2026-12-29"])
    }

    @Test func importReportsEveryDayAndBumpsRevision() throws {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        let data = try Backup.encoder().encode(Backup(version: 1, exportedAt: nil, days: [
            day("2026-12-28", water: 1), day("2026-12-29", water: 2),
        ]))
        let before = store.revision
        #expect(try store.importBackup(data) == 2)
        #expect(Set(calls.keys) == ["2026-12-28", "2026-12-29"])
        #expect(store.revision == before + 1)
    }

    @Test func applyRemoteBumpsOnlyChangedDays() {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        store.update("2026-12-28") { $0.water = 3 }
        store.update("2026-12-29") { $0.water = 1 }
        calls.keys = []
        let rev = store.revision
        let a = store.revision(for: "2026-12-28")
        let b = store.revision(for: "2026-12-29")

        let changed = store.applyRemote([day("2026-12-28", water: 3), day("2026-12-29", water: 5)])

        #expect(changed == ["2026-12-29"])
        #expect(store.revision(for: "2026-12-28") == a)
        #expect(store.revision(for: "2026-12-29") > b)
        #expect(store.revision == rev)
        #expect(calls.keys.isEmpty)
        #expect(store.day("2026-12-29").water == 5)
    }

    @Test func applyRemoteStoresUnknownDaysAndLastDuplicateWins() {
        let folder = Folder()
        let (store, _) = makeStore(folder)
        let changed = store.applyRemote([day("2026-12-30", water: 2), day("2026-12-30", water: 4)])
        #expect(changed == ["2026-12-30"])
        #expect(store.day("2026-12-30").water == 4)
    }

    @Test func applyRemoteSkipsInvalidKeys() {
        let folder = Folder()
        let (store, _) = makeStore(folder)
        var mismatched = day("2026-12-28", water: 9)
        mismatched.date = "nonsense"
        let changed = store.applyRemote([day("not-a-date", water: 2), mismatched, day("1999-01-01", water: 2)])
        #expect(changed.isEmpty)
        #expect(store.days.isEmpty)
    }

    @Test func adoptReportsEachDay() {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        store.update("2026-12-30") { $0.water = 1 }
        calls.keys = []
        let rev = store.revision
        store.adopt([day("2026-12-28", water: 2), day("2026-12-29", water: 3), day("bad", water: 1)])
        #expect(Set(calls.keys) == ["2026-12-28", "2026-12-29"])
        #expect(calls.keys.count == 2)
        #expect(store.revision == rev + 1)
        #expect(store.day("2026-12-28").water == 2)
        #expect(store.day("2026-12-30").water == 1)
    }

    @Test func earliestKeyIsTheFirstDayInTheLog() {
        let folder = Folder()
        let (store, _) = makeStore(folder)
        #expect(store.earliestKey == nil)
        store.update("2027-01-06") { $0.water = 1 }
        store.applyRemote([day("2027-01-04", water: 2)])
        store.update("2027-03-10") { $0.water = 3 }
        #expect(store.earliestKey == "2027-01-04")
    }

    @Test func refreshAllBumpsRevision() {
        let folder = Folder()
        let (store, _) = makeStore(folder)
        let rev = store.revision
        store.refreshAll()
        #expect(store.revision == rev + 1)
    }

    @Test func savedFileLoadsInANewStore() {
        let folder = Folder()
        let store = Store(fileURL: folder.file)
        store.update("2026-12-28") { $0.water = 6 }
        store.saveNow()
        let again = Store(fileURL: folder.file)
        #expect(again.day("2026-12-28").water == 6)
    }

    // MARK: Each logged day keeps its workout

    func liftDay(_ key: String) -> DayLog {
        var d = DayLog(date: key)
        d.workout.sets["gsq"] = [SetEntry(w: 20, r: 10)]
        return d
    }

    @Test func updateStampsWithTheProvidedPlan() throws {
        let folder = Folder()
        let (store, _) = makeStore(folder)
        store.planProvider = { People.legacy() }
        store.setReps("2027-01-04", exercise: "gsq", index: 0, value: 8)
        let record = try #require(store.day("2027-01-04").workout.exercises)
        #expect(record.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        #expect(store.day("2027-01-04").workout.session == "lowerA")
    }

    @Test func freezeStampsOnlyUnrecordedTrainingDays() throws {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        var recorded = liftDay("2027-01-05")
        recorded.workout.session = "upperA"
        recorded.workout.exercises = [LoggedExercise(id: "dbbench", sets: 2, reps: "8-10", rest: "Rest 2 min", slot: nil)]
        var food = DayLog(date: "2027-01-06")
        food.meals["breakfast"] = MealEntry(opt: "A")
        store.applyRemote([liftDay("2027-01-04"), recorded, food])
        store.freezeTraining(with: People.legacy())
        let record = try #require(store.day("2027-01-04").workout.exercises)
        #expect(record.map(\.id) == LegacyTraining.sessions[0].exercises.map(\.id))
        #expect(store.day("2027-01-05") == recorded)
        #expect(store.day("2027-01-06") == food)
        #expect(calls.keys == ["2027-01-04"])
    }

    @Test func restampRewritesOnlyRecordedDaysFromTheKeyThatChange() throws {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        let legacy = People.legacy()
        store.planProvider = { legacy }
        store.setReps("2027-01-04", exercise: "gsq", index: 0, value: 8)    // Monday, lowerA
        store.setReps("2027-01-11", exercise: "gsq", index: 0, value: 8)    // the next Monday
        store.update("2027-01-12") { $0.workout.done = true }               // Tuesday, upperA
        let before = store.days
        calls.keys = []
        var swapped = legacy
        swapped.training = TrainingBuilder.swapped(legacy.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        store.restamp(from: "2027-01-11", old: legacy, new: swapped)
        #expect(store.day("2027-01-04") == before["2027-01-04"])
        // gsq has a logged set, so it stays (without its slot) before the swapped-in exercise.
        #expect(store.day("2027-01-11").workout.exercises?.map(\.id).prefix(2) == ["gsq", "legpress"])
        #expect(store.day("2027-01-11").workout.sets["gsq"] != nil)
        #expect(store.day("2027-01-12") == before["2027-01-12"])
        #expect(calls.keys == ["2027-01-11"])
    }

    @Test func restampLeavesDaysStampedUnderAnEarlierPlan() throws {
        let folder = Folder()
        let (store, calls) = makeStore(folder)
        let legacy = People.legacy()
        store.planProvider = { legacy }
        store.setReps("2027-01-11", exercise: "gsq", index: 0, value: 8)    // Monday, lowerA, stamped under legacy
        let before = store.days
        calls.keys = []
        // The plan in use is a later one with Lower A's first slot swapped; the day doesn't show it.
        var waiting = People.planA(start: "2027-01-18")
        waiting.training = TrainingBuilder.swapped(waiting.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-1", to: "legpress")
        var swapped = waiting
        swapped.training = TrainingBuilder.swapped(waiting.trainingPlan, sessionKey: "lowerA", slotId: "lowerA-3", to: "bwlunge")
        store.restamp(from: "2027-01-04", old: waiting, new: swapped)
        #expect(store.days == before)
        #expect(calls.keys.isEmpty)
    }

    @Test func applyRemoteAndAdoptDoNotStamp() {
        let folder = Folder()
        let (store, _) = makeStore(folder)
        store.planProvider = { People.legacy() }
        store.applyRemote([liftDay("2027-01-04")])
        store.adopt([liftDay("2027-01-11")])
        #expect(store.day("2027-01-04").workout.exercises == nil)
        #expect(store.day("2027-01-11").workout.exercises == nil)
    }

    @Test func readDaysReadsALogFileWithoutAStore() throws {
        let folder = Folder()
        let store = Store(fileURL: folder.file)
        store.update("2026-12-28") { $0.water = 2 }
        store.update("2026-12-29") { $0.water = 4 }
        store.saveNow()
        let days = try Store.readDays(at: folder.file)
        #expect(Set(days.map { $0.date }) == ["2026-12-28", "2026-12-29"])
    }
}
