import SwiftUI

/// One opening of Start a new plan and the setup it starts from. Each tap makes a new one, so the
/// cover always opens on a fresh flow with its start in hand.
nonisolated struct NewPlanRun: Identifiable, Sendable {
    let id = UUID()
    let start: SetupStart
}

/// Account, then Your plan: the plan at a glance, Adjust numbers, Change training, Change food, New meal ideas and Start a new plan.
struct PlanSheet: View {
    @EnvironmentObject private var session: Session
    /// Watched so the sheet redraws after a plan change: `Session.savePlan` ends with `Store.refreshAll`.
    @EnvironmentObject private var store: Store
    /// Watched so the sheet redraws as meals are written and saved.
    @EnvironmentObject private var meals: MealWriting
    @Environment(\.dismiss) private var dismiss
    @State private var adjusting = false
    @State private var changingTraining = false
    @State private var changingFood = false
    @State private var confirmIdeas = false
    /// Start a new plan while its questions are open. The cover shows exactly while this is set.
    @State private var newPlan: NewPlanRun?
    /// True while a new plan saves, so Cancel can’t close the questions under it.
    @State private var savingNew = false

    init() {}

    private var plan: PersonalPlan { session.currentPlan }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if MealDisplay.targetChanged(plan) {
                        MealTargetCard(theme: .progress,
                                       onRewrite: { await session.rewriteMealsForTarget() },
                                       onKeep: { await session.keepMealsForTarget() })
                    }
                    PlanSummaryCards(plan: plan,
                                     onWriteMore: { slot in Task { await session.writeMore(slotId: slot) } },
                                     onWriteMeals: { Task { await session.newMealIdeas() } })
                    actionButton("Adjust numbers") { adjusting = true }
                    actionButton("Change training") { changingTraining = true }
                    actionButton("Change food") { changingFood = true }
                    if plan.meals != nil {
                        actionButton("New meal ideas") { confirmIdeas = true }
                    }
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
        .alert("Write new meal ideas? Your meals stay until the new ones are ready.", isPresented: $confirmIdeas) {
            Button("Write new ideas") { Task { await session.newMealIdeas() } }
            Button("Cancel", role: .cancel) {}
        }
        .fullScreenCover(isPresented: $changingFood) {
            let plan = session.currentPlan
            ChangeFoodView(food: plan.meals?.food ?? plan.setup?.answers.food ?? SetupFlowRules.newFood,
                           hasReasons: !(plan.meals?.reasons.isEmpty ?? true),
                           onCancel: { changingFood = false }) { food, forget in
                await session.changeFood(food, clearReasons: forget)
                changingFood = false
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
                              meals.discardSetup()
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
