import SwiftUI

/// Account, then Your plan, then Change training: setup’s training questions, prefilled with the plan’s answers.
/// Save builds the week again from the answers; the numbers and the timeline stay. Cancel writes nothing.
struct ChangeTrainingView: View {
    let training: TrainingAnswers
    let onCancel: () -> Void
    let onSave: (TrainingAnswers) async -> Void
    /// True while the new training saves, so Cancel can’t close the questions under it.
    @State private var saving = false

    init(training: TrainingAnswers, onCancel: @escaping () -> Void,
         onSave: @escaping (TrainingAnswers) async -> Void) {
        self.training = training
        self.onCancel = onCancel
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            TrainingQuestionsView(training: training,
                                  buttonTitle: saving ? "Saving…" : "Save training",
                                  caption: "Your new week starts now. Days you’ve already logged keep their workouts.") { answers in
                save(answers)
            }
            .disabled(saving)
            .background(Theme.background.color.ignoresSafeArea())
            .navigationTitle("Change training")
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

    private func save(_ answers: TrainingAnswers) {
        guard !saving else { return }
        saving = true
        Task {
            await onSave(answers)
            saving = false
        }
    }
}
