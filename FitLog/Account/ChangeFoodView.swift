import SwiftUI

/// Account, then Your plan, then Change food: setup’s food questions, prefilled with the plan’s answers.
/// Save writes new meals for the answers; the numbers stay. Cancel writes nothing.
struct ChangeFoodView: View {
    let food: FoodAnswers
    let hasReasons: Bool
    let onCancel: () -> Void
    let onSave: (FoodAnswers, Bool) async -> Void
    /// True while the new food saves, so Cancel can’t close the questions under it.
    @State private var saving = false
    @State private var forget = false

    init(food: FoodAnswers, hasReasons: Bool, onCancel: @escaping () -> Void,
         onSave: @escaping (FoodAnswers, Bool) async -> Void) {
        self.food = food
        self.hasReasons = hasReasons
        self.onCancel = onCancel
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            FoodQuestionsView(food: food,
                              buttonTitle: saving ? "Saving…" : "Save food",
                              caption: "New meals are written for your answers. Days you’ve logged keep their meals.",
                              forgetReasons: hasReasons ? $forget : nil) { answers in
                save(answers)
            }
            .disabled(saving)
            .background(Theme.background.color.ignoresSafeArea())
            .navigationTitle("Change food")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel", action: onCancel)
                        .disabled(saving)
                }
            }
        }
        .tint(TabTheme.progress.tabBarTint.color)
        .interactiveDismissDisabled(saving)
    }

    private func save(_ answers: FoodAnswers) {
        guard !saving else { return }
        saving = true
        let forget = hasReasons && self.forget
        Task {
            await onSave(answers, forget)
            saving = false
        }
    }
}
