import Foundation
import Testing
@testable import FitLog

struct PlanNumbersTests {
    @Test func decodingFillsMissingAndOutOfRangeWithPlaceholders() throws {
        let json = #"{"startKey":"2027-01-04","kcal":99999,"protein":"x","fat":50}"#
        let p = try JSONDecoder().decode(PlanNumbers.self, from: Data(json.utf8))
        #expect(p.startKey == "2027-01-04")
        #expect(p.kcal == 2000)
        #expect(p.protein == 120)
        #expect(p.fat == 50)
        #expect(p.goalWeight == 70)
    }

    @Test func badStartKeyFallsBackToTheOriginalStart() {
        var p = PlanNumbers.placeholders
        p.startKey = "2027-01-05"   // a Tuesday
        #expect(p.sanitized().startKey == "2026-12-28")
        p.startKey = "garbage"
        #expect(p.sanitized().startKey == "2026-12-28")
    }

    @Test func roundTripsThroughJSON() throws {
        var p = PlanNumbers.placeholders
        p.kcal = 1850
        let back = try JSONDecoder().decode(PlanNumbers.self, from: JSONEncoder().encode(p))
        #expect(back == p)
    }

    @Test func boxReturnsWhatWasSetAndSanitizes() {
        let box = PlanBox(.placeholders)
        var p = PlanNumbers.placeholders
        p.kcal = 1800
        p.fat = -5
        box.set(p)
        #expect(box.current.kcal == 1800)
        #expect(box.current.fat == 65)
    }

    @Test func startChoicesAreMondaysWithinFourWeeks() {
        #expect(PlanNumbers.startChoices(today: "2027-03-10", adoptedLog: false) ==
            ["2027-02-15", "2027-02-22", "2027-03-01", "2027-03-08", "2027-03-15", "2027-03-22", "2027-03-29", "2027-04-05"])
        #expect(PlanNumbers.startChoices(today: "2027-03-10", adoptedLog: true).first == "2026-12-28")
    }

    @Test func defaultStartIsTheMostRecentMondayOrTheOriginal() {
        #expect(PlanNumbers.defaultStart(today: "2027-03-10", adoptedLog: false) == "2027-03-08")
        #expect(PlanNumbers.defaultStart(today: "2027-03-08", adoptedLog: false) == "2027-03-08")
        #expect(PlanNumbers.defaultStart(today: "2027-03-10", adoptedLog: true) == "2026-12-28")
    }

    @Test func validDatesNoLongerDependOnThePlanStart() {
        #expect(DayKit.isValidKey("2025-12-28"))
        #expect(!DayKit.isValidKey("2025-12-27"))
        #expect(DayKit.isValidKey("2036-12-31"))
        #expect(!DayKit.isValidKey("2037-01-01"))
    }

    @Test func buildValuesAreTheActivePlanAtLaunch() {
        #expect(ActivePlan.shared.current == PlanNumbers.fromBuild(startKey: "2026-12-28"))
        #expect(Plan.kcal == ActivePlan.shared.current.kcal)
    }
}
