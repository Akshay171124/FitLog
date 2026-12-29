import SwiftUI

/// Account, then Your plan: the plan at a glance, Adjust numbers and Start a new plan.
struct PlanSheet: View {
    @EnvironmentObject private var session: Session
    /// Watched so the sheet redraws after a plan change: `Session.savePlan` ends with `Store.refreshAll`.
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var adjusting = false
    /// The setup a new plan starts from, made when Start a new plan is tapped.
    @State private var newStart: SetupStart?
    @State private var startingNew = false
    /// True while a new plan saves, so Cancel can’t close the questions under it.
    @State private var savingNew = false

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PlanSummaryCards(plan: session.currentPlan)
                    actionButton("Adjust numbers") { adjusting = true }
                    actionButton("Start a new plan") {
                        newStart = session.newPlanStart()
                        startingNew = true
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
                await session.savePlan(PersonalPlan(numbers: numbers, setup: session.currentPlan.setup))
                adjusting = false
            }
        }
        .fullScreenCover(isPresented: $startingNew) {
            if let newStart {
                SetupFlowView(start: newStart, mode: .newPlan,
                              onDraft: { _ in },
                              onStart: { plan in
                                  savingNew = true
                                  await session.savePlan(plan)
                                  savingNew = false
                                  startingNew = false
                              },
                              onCancel: {
                                  guard !savingNew else { return }
                                  startingNew = false
                              })
            }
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
