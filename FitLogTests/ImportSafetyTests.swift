import Foundation
import Testing
@testable import FitLog

// A damaged or hand-edited backup must never crash or freeze the app.
struct ImportSafetyTests {
    func decodeDay(_ json: String) throws -> DayLog {
        try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
    }

    func backup(_ days: String) -> Data {
        Data("{\"version\":1,\"days\":[\(days)]}".utf8)
    }

    @Test func formattingNeverCrashesOnHugeNumbers() {
        #expect(!fmt(1e30).isEmpty)
        #expect(!fmt(-1e30).isEmpty)
        #expect(fmt(.infinity) == "0")
        #expect(fmt(1234.4) == 1234.formatted())
    }

    @Test func hugeWaterDecodesAsZero() throws {
        #expect(try decodeDay(#"{"date":"2026-12-27","water":1e300}"#).water == 0)
        #expect(try decodeDay(#"{"date":"2026-12-27","water":-3}"#).water == 0)
        #expect(try decodeDay(#"{"date":"2026-12-27","water":12}"#).water == 12)
    }

    @Test func impossibleBodyNumbersAreDropped() throws {
        let d = try decodeDay(#"{"date":"2026-12-27","weight":1e30,"waist":-5,"steps":1e12,"sleep":30}"#)
        #expect(d.weight == nil)
        #expect(d.waist == nil)
        #expect(d.steps == nil)
        #expect(d.sleep == nil)
        let ok = try decodeDay(#"{"date":"2026-12-27","weight":70.5,"waist":90,"steps":12345,"sleep":7.5}"#)
        #expect(ok.weight == 70.5)
        #expect(ok.waist == 90)
        #expect(ok.steps == 12345)
        #expect(ok.sleep == 7.5)
    }

    @Test func impossibleFoodAndTrainingNumbersAreDropped() throws {
        let d = try decodeDay(#"""
        {"date":"2026-12-27",
         "meals":{"lunch":{"opt":"other","portion":1e30,"custom":{"name":"x","kcal":1e30,"p":-1,"c":50,"f":20}}},
         "extras":[{"name":"y","kcal":1e30,"p":5,"c":5,"f":5}],
         "workout":{"sets":{"gsq":[{"w":1e9,"r":-3},{"w":25,"r":10}]},"cardioMin":1e9}}
        """#)
        let lunch = d.meal("lunch")
        #expect(lunch.portion == 1)
        #expect(lunch.custom?.kcal == nil)
        #expect(lunch.custom?.p == nil)
        #expect(lunch.custom?.c == 50)
        #expect(d.extras.first?.kcal == 0)
        #expect(d.extras.first?.p == 5)
        #expect(d.workout.sets["gsq"]?[0] == SetEntry(w: nil, r: nil))
        #expect(d.workout.sets["gsq"]?[1] == SetEntry(w: 25, r: 10))
        #expect(d.workout.cardioMin == nil)
        #expect(!fmt(d.totals.kcal).isEmpty)
    }

    @Test func dayKeysMustBeRealDatesNearThePlan() {
        #expect(DayKit.isValidKey("2026-12-28"))
        #expect(DayKit.isValidKey("2025-12-28"))   // a year before Day 1
        #expect(!DayKit.isValidKey("2025-12-27"))
        #expect(DayKit.isValidKey("2031-06-01"))
        #expect(!DayKit.isValidKey("9999-12-31"))
        #expect(!DayKit.isValidKey("1900-01-01"))
        #expect(!DayKit.isValidKey("2026-02-30"))
        #expect(!DayKit.isValidKey("2026-1-5"))
        #expect(!DayKit.isValidKey("2026-12-27x"))
        #expect(!DayKit.isValidKey("garbage"))
        #expect(!DayKit.isValidKey(""))
    }

    @Test func restoreRejectsAFileWithABadDate() {
        let data = backup(#"{"date":"2026-12-27","water":3},{"date":"9999-12-31","water":3}"#)
        #expect(throws: (any Error).self) { try Backup.days(from: data) }
    }

    @Test func restoreAcceptsBothBackupShapes() throws {
        let wrapped = try Backup.days(from: backup(#"{"date":"2026-12-27","water":3}"#))
        #expect(wrapped.map(\.date) == ["2026-12-27"])
        let plain = try Backup.days(from: Data(#"[{"date":"2026-12-28","weight":70.5}]"#.utf8))
        #expect(plain.first?.weight == 70.5)
    }

    @Test func weekCountIsCapped() {
        #expect(DayKit.maxWeek >= 26)
        #expect(DayKit.maxWeek <= 300)
    }

    // What export writes, restore reads back unchanged.
    @Test func exportedBackupRestoresUnchanged() throws {
        var a = DayLog(date: "2026-12-27")
        a.weight = 70.5; a.waist = 91; a.steps = 12345; a.water = 12; a.sleep = 7.5; a.notes = "Felt good"
        a.meals["breakfast"] = MealEntry(opt: "A", portion: 0.75)
        a.meals["lunch"] = MealEntry(opt: "other", custom: CustomMeal(name: "Dal rice", kcal: 650, p: 25, c: 90, f: 15))
        a.extras = [Extra(name: "Chai", kcal: 50, p: 3, c: 6, f: 2)]
        a.workout.session = "lowerA"
        a.workout.sets["gsq"] = [SetEntry(w: 25, r: 10), SetEntry(w: 30, r: 8)]
        a.workout.cardioMin = 15; a.workout.done = true
        let b = DayLog(date: "2026-12-28")
        let data = try Backup.encoder().encode(Backup(version: 1, exportedAt: Date(), days: [a, b]))
        #expect(try Backup.days(from: data) == [a, b])
    }
}
