import SwiftUI

/// One opening of Start a new plan and the setup it starts from. Each tap makes a new one, so the
/// cover always opens on a fresh flow with its start in hand.
nonisolated struct NewPlanRun: Identifiable, Sendable {
    let id = UUID()
    let start: SetupStart
}

/// Account, then Your plan: the plan at a glance, Adjust numbers, Change training and Start a new plan.
struct PlanSheet: View {
    @EnvironmentObject private var session: Session
    /// Watched so the sheet redraws after a plan change: `Session.savePlan` ends with `Store.refreshAll`.
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var adjusting = false
    @State private var changingTraining = false
    /// Start a new plan while its questions are open. The cover shows exactly while this is set.
    @State private var newPlan: NewPlanRun?
    /// True while a new plan saves, so Cancel can’t close the questions under it.
    @State private var savingNew = false

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PlanSummaryCards(plan: session.currentPlan)
                    actionButton("Adjust numbers") { adjusting = true }
                    actionButton("Change training") { changingTraining = true }
                    actionButton("Start a new plan") {
                        newPlan = NewPlanRun(start: session.newPlanStart())
                    }
                }
                .padding(14)
            }
            .background(Theme.background.color.ignoresSafeArea())
            .navigationTitle("Your plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $adjusting) {
            let plan = session.currentPlan
            PlanNumbersView(numbers: plan.numbers, fields: SetupFlowRules.adjustFields(plan),
                            onCancel: { adjusting = false }) { numbers in
                await session.saveNumbers(numbers)
                adjusting = false
            }
        }
        .fullScreenCover(isPresented: $changingTraining) {
            ChangeTrainingView(training: session.currentPlan.trainingAnswers,
                               onCancel: { changingTraining = false }) { answers in
                await session.changeTraining(answers)
                changingTraining = false
            }
        }
        // The item form hands the content its run, so the flow never opens without a start.
        .fullScreenCover(item: $newPlan) { run in
            SetupFlowView(start: run.start, mode: .newPlan,
                          onDraft: { _ in },
                          onStart: { plan in
                              savingNew = true
                              await session.savePlan(plan)
                              savingNew = false
                              newPlan = nil
                          },
                          onCancel: {
                              guard !savingNew else { return }
                              newPlan = nil
                          })
        }
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(TabTheme.progress.accentText.color)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card.color))
        }
        .buttonStyle(.plain)
    }
}
