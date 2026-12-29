import SwiftUI

/// The slot a Swap button changes: one slot of one of the plan's sessions, and the training it opened on.
nonisolated struct SwapTarget: Equatable, Sendable {
    let training: TrainingPlan
    let sessionKey: String
    let slotId: String
}

/// Swap on an exercise card: the other exercises that fit the slot, and the suggested one when the slot has a
/// swap. A row saves the choice into the plan (`Session.swapExercise`) and closes.
struct SwapSheet: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let target: SwapTarget
    /// The exercise id of the row that is saving; nil while nothing saves.
    @State private var saving: String?

    init(target: SwapTarget) {
        self.target = target
    }

    var body: some View {
        let slot = DayTraining.plannedSlot(target.training, sessionKey: target.sessionKey, slotId: target.slotId)
        let options = TrainingBuilder.swapOptions(target.training, sessionKey: target.sessionKey, slotId: target.slotId)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let slot, slot.swap != nil {
                        let name = ExerciseLibrary.exercise(slot.suggested)?.name ?? slot.suggested
                        row(id: slot.suggested, choice: nil, title: "Use the suggested exercise",
                            detail: [name, reps(nil)].joined(separator: ", "), guideName: name)
                    }
                    if options.isEmpty {
                        Text("No other exercises fit your equipment and sore spots.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                    } else {
                        ForEach(options, id: \.self) { id in
                            let name = ExerciseLibrary.exercise(id)?.name ?? id
                            row(id: id, choice: id, title: name, detail: reps(id), guideName: name)
                        }
                    }
                }
                .padding(14)
                .disabled(saving != nil)
            }
            .background(Theme.background.color.ignoresSafeArea())
            .navigationTitle("Swap exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .disabled(saving != nil)
                }
            }
        }
        .tint(TabTheme.training.tabBarTint.color)
        .interactiveDismissDisabled(saving != nil)
    }

    /// One choice: the name and what the card would show, then the how-to guide. `choice` is what
    /// `swapExercise` gets: the exercise id, or nil for the suggested exercise.
    private func row(id: String, choice: String?, title: String, detail: String, guideName: String) -> some View {
        HStack(spacing: 2) {
            Button { pick(id: id, choice: choice) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Theme.text.color)
                    Text(saving == id ? "Saving…" : detail)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText.color)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            GuideButton(id: id, name: guideName)
        }
        .card()
    }

    /// The reps the card would show after this choice: the slot's reps, a timed hold time, the per-side text.
    private func reps(_ choice: String?) -> String {
        TrainingBuilder.preview(target.training, sessionKey: target.sessionKey, slotId: target.slotId, to: choice)?.reps
            ?? ""
    }

    private func pick(id: String, choice: String?) {
        guard saving == nil else { return }
        saving = id
        Task {
            await session.swapExercise(sessionKey: target.sessionKey, slotId: target.slotId, to: choice)
            saving = nil
            dismiss()
        }
    }
}
