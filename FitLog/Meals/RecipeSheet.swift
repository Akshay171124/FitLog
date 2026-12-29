import SwiftUI

/// A written meal's recipe at the day's portion, with Not for me when the meal is still in the plan.
struct RecipeSheet: View {
    let meal: PlannedMeal
    let slotId: String
    let portion: Double
    let canReplace: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var replacing = false

    init(meal: PlannedMeal, slotId: String, portion: Double, canReplace: Bool) {
        self.meal = meal
        self.slotId = slotId
        self.portion = portion
        self.canReplace = canReplace
    }

    private var portionLabel: String? {
        portion == 1 ? nil : portionChoices.first { $0.value == portion }?.label
    }

    var body: some View {
        let m = meal.macros
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if portion != 1 {
                        Text("For \(portionLabel ?? fmt1(portion) + " ×") portions")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TabTheme.food.accentText.color)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ingredients").font(.headline)
                        ForEach(Array(meal.ingredients.enumerated()), id: \.offset) { _, item in
                            Text("\(fmt(item.grams * portion)) g \(item.name)").font(.body)
                        }
                        Text("If you have a food allergy, check every ingredient yourself.")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText.color)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                    if let ahead = meal.planAhead, !ahead.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Plan ahead").font(.headline)
                            Text(ahead).font(.body)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Steps").font(.headline)
                        ForEach(Array(meal.steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(i + 1).").font(.body.weight(.bold)).monospacedDigit()
                                Text(step).font(.body)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                    Text("\(fmt(m.kcal * portion)) kcal · \(fmt(m.p * portion)) g protein · \(fmt(m.c * portion)) g carbs · \(fmt(m.f * portion)) g fat")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text.color)
                    if canReplace {
                        Button { replacing = true } label: {
                            Text("Not for me")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(TabTheme.food.accentText.color)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(RoundedRectangle(cornerRadius: 10).fill(TabTheme.food.accent.color.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
            }
            .background(Theme.background.color.ignoresSafeArea())
            .navigationTitle(meal.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $replacing) {
            NotForMeSheet(meal: meal, slotId: slotId) { dismiss() }
        }
    }
}
