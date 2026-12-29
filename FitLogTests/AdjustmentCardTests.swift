import Testing
@testable import FitLog

struct AdjustmentCardTests {
    @Test func copyMatchesEachSuggestion() {
        #expect(AdjustmentCard.message(.eatLess(kcal: 2000)) == "Your weight has moved slowly for 3 weeks. Try eating 100 kcal less a day.")
        #expect(AdjustmentCard.message(.eatMore(kcal: 2200)) == "You’ve lost more than 1 kg a week for 2 weeks. Try eating 100 kcal more a day.")
        #expect(AdjustmentCard.message(.moreSteps) == "Your weight has moved slowly for 3 weeks. Your calories are already at the floor, so try adding 2,000 steps a day.")
    }

    @Test func onlyCalorieSuggestionsCanAdjustThePlan() {
        #expect(AdjustmentCard.suggestedKcal(.eatLess(kcal: 2000)) == 2000)
        #expect(AdjustmentCard.suggestedKcal(.eatMore(kcal: 2200)) == 2200)
        #expect(AdjustmentCard.suggestedKcal(.moreSteps) == nil)
    }

    @Test func dismissalIsPerPlanAndWeek() {
        #expect(AdjustmentCard.dismissalKey(startKey: "2027-01-04", week: 6) == "2027-01-04-6")
        #expect(AdjustmentCard.isDismissed(stored: "2027-01-04-6", startKey: "2027-01-04", week: 6))
        #expect(!AdjustmentCard.isDismissed(stored: "2027-01-04-6", startKey: "2027-01-04", week: 7))
        #expect(!AdjustmentCard.isDismissed(stored: "2027-01-11-6", startKey: "2027-01-04", week: 6))
        #expect(!AdjustmentCard.isDismissed(stored: "", startKey: "2027-01-04", week: 6))
    }

    @Test func acceptedWeekIsKeptPerPlanStart() {
        #expect(AdjustmentCard.acceptedKey(startKey: "2027-01-04", week: 6) == "2027-01-04-6")
        #expect(AdjustmentCard.acceptedWeek(stored: "2027-01-04-6", startKey: "2027-01-04") == 6)
        #expect(AdjustmentCard.acceptedWeek(stored: "2027-01-04-12", startKey: "2027-01-04") == 12)
        // A different plan start ignores the stored week.
        #expect(AdjustmentCard.acceptedWeek(stored: "2027-01-04-6", startKey: "2027-03-08") == nil)
        #expect(AdjustmentCard.acceptedWeek(stored: "", startKey: "2027-01-04") == nil)
        #expect(AdjustmentCard.acceptedWeek(stored: "2027-01-04-", startKey: "2027-01-04") == nil)
        #expect(AdjustmentCard.acceptedWeek(stored: "2027-01-04-x", startKey: "2027-01-04") == nil)
    }
}
