import Testing
@testable import FitLog

struct AdjustmentCardTests {
    @Test func copyShowsTheNewTarget() {
        #expect(AdjustmentCard.message(.eatLess(target: 1920))
            == "Your weight has moved slowly for 3 weeks. Try eating 100 kcal less a day, a daily target of \(fmt(1920)) kcal.")
        #expect(AdjustmentCard.message(.eatMore(target: 2210))
            == "You’ve lost more than 1 kg a week for 2 weeks. Try eating 100 kcal more a day, a daily target of \(fmt(2210)) kcal.")
        #expect(AdjustmentCard.message(.moreSteps) == "Your weight has moved slowly for 3 weeks. Your calories are already at the floor, so try adding 2,000 steps a day.")
    }

    @Test func saveMovesTheDailyAndReducedTargetsBy100() {
        let plan = People.planA()   // kcal 2110, reduced 2020
        let macros = PlanRules.withKcal(plan.numbers, kcal: 2010)
        // Reduced target in use (eat less proposes 1,920): both move down 100.
        let reduced = AdjustmentCard.proposedNumbers(.eatLess(target: 1920), plan: plan)
        #expect(reduced?.kcal == 2010)
        #expect(reduced?.reducedKcal == 1920)
        #expect(reduced?.protein == macros.protein && reduced?.carbs == macros.carbs && reduced?.fat == macros.fat)
        // Above halfway (eat less proposes 2,010): the same Save, 2110 to 2010.
        let above = AdjustmentCard.proposedNumbers(.eatLess(target: 2010), plan: plan)
        #expect(above?.kcal == 2010)
        #expect(above?.reducedKcal == 1920)
        let more = AdjustmentCard.proposedNumbers(.eatMore(target: 2210), plan: plan)
        #expect(more?.kcal == 2210)
        #expect(more?.reducedKcal == 2120)
        #expect(AdjustmentCard.proposedNumbers(.moreSteps, plan: plan) == nil)
    }

    @Test func saveKeepsEachTargetInItsRange() {
        var high = People.planA()
        high.numbers.kcal = 4950
        high.numbers.reducedKcal = 4980
        let up = AdjustmentCard.proposedNumbers(.eatMore(target: 5080), plan: high)
        #expect(up?.kcal == 5000 && up?.reducedKcal == 5000)
        var low = PlanNumbers.placeholders
        low.kcal = 1050
        low.reducedKcal = 1020
        let down = AdjustmentCard.proposedNumbers(.eatLess(target: 920), plan: .legacy(low))
        #expect(down?.kcal == 1000 && down?.reducedKcal == 1000)
    }

    @Test func saveNeverCutsATargetBelowTheFloor() {
        var plan = People.planA()   // a man: the floor is 1,500
        plan.numbers.kcal = 1700
        plan.numbers.reducedKcal = 1550
        let cut = AdjustmentCard.proposedNumbers(.eatLess(target: 1600), plan: plan)
        #expect(cut?.kcal == 1600)
        #expect(cut?.reducedKcal == 1500)
        // A target already typed in below the floor isn't raised.
        plan.numbers.reducedKcal = 1450
        #expect(AdjustmentCard.proposedNumbers(.eatLess(target: 1600), plan: plan)?.reducedKcal == 1450)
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
