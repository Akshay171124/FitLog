import Testing
@testable import FitLog

struct AddMealTests {
    @Test func filledNeedsANameOrCalories() {
        #expect(!CustomMeal().isFilled)
        #expect(!CustomMeal(name: "   ").isFilled)
        #expect(CustomMeal(name: "Iced caffe latte").isFilled)
        #expect(CustomMeal(name: "", kcal: 130).isFilled)
        #expect(!CustomMeal(name: "", kcal: 0).isFilled)
    }

    @Test func summaryShowsOnlyForAFilledSomethingElseNotBeingEdited() {
        let latte = CustomMeal(name: "Iced caffe latte", kcal: 130, p: 8, c: 15, f: 4)
        #expect(MealRowDisplay.showsSummary(MealEntry(opt: "other", custom: latte), editing: false))
        #expect(!MealRowDisplay.showsSummary(MealEntry(opt: "other", custom: latte), editing: true))
        #expect(!MealRowDisplay.showsSummary(MealEntry(opt: "other", custom: CustomMeal()), editing: false))
        #expect(!MealRowDisplay.showsSummary(MealEntry(opt: "A", custom: latte), editing: false))
    }
}
