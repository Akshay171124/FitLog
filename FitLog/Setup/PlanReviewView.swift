import SwiftUI

/// Setup’s last screen: the plan built from the answers, the start date, Adjust numbers and Start.
struct PlanReviewView: View {
    let answers: SetupAnswers
    let startChoices: [String]
    let mode: SetupMode
    let onStartKey: (String) -> Void
    let onStart: (PersonalPlan) async -> Void
    /// The key the screen opened with, kept in the picker even when it isn’t one of the choices.
    private let openingKey: String
    @State private var startKey: String
    /// Numbers changed in Adjust numbers, and the answers they were changed for.
    @State private var adjusted: PlanNumbers?
    @State private var adjustedFor: SetupAnswers?
    @State private var adjusting = false
    @State private var confirmNew = false
    @State private var starting = false

    init(answers: SetupAnswers, startKey: String, startChoices: [String], mode: SetupMode,
         onStartKey: @escaping (String) -> Void, onStart: @escaping (PersonalPlan) async -> Void) {
        self.answers = answers
        self.startChoices = startChoices
        self.mode = mode
        self.onStartKey = onStartKey
        self.onStart = onStart
        self.openingKey = startKey
        _startKey = State(initialValue: startKey)
    }

    /// Adjusted numbers only count for the answers they were made for.
    private var plan: PersonalPlan {
        SetupFlowRules.reviewPlan(answers, startKey: startKey, adjusted: adjustedFor == answers ? adjusted : nil)
    }

    var body: some View {
        let plan = self.plan
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PlanSummaryCards(plan: plan)

                HStack {
                    Text("Start date")
                        .foregroundStyle(Theme.text.color)
                    Spacer()
                    Picker("Start date", selection: $startKey) {
                        ForEach(SetupFlowRules.startChoices(startChoices, keeping: openingKey), id: \.self) { key in
                            Text(DayKit.longDate(key)).tag(key)
                        }
                    }
                    .labelsHidden()
                    .tint(TabTheme.progress.accentText.color)
                }
                .font(.subheadline)
                .card()

                Button { adjusting = true } label: {
                    Text("Adjust numbers")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(TabTheme.progress.accentText.color)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card.color))
                }
                .buttonStyle(.plain)

                SetupButton(starting ? "Starting…" : (mode == .newPlan ? "Start new plan" : "Start")) {
                    if mode == .newPlan {
                        confirmNew = true
                    } else {
                        start()
                    }
                }
            }
            .padding(14)
            .disabled(starting)
        }
        .navigationBarBackButtonHidden(starting)
        .onChange(of: startKey) { _, key in
            onStartKey(key)
        }
        .sheet(isPresented: $adjusting) {
            PlanNumbersView(
                numbers: plan.numbers,
                fields: SetupFlowRules.adjustFields(plan),
                onCancel: { adjusting = false }
            ) { numbers in
                adjusted = numbers
                adjustedFor = answers
                adjusting = false
            }
        }
        .alert("Start a new plan? Your targets and timeline start over from the weight you entered. Your log stays.",
               isPresented: $confirmNew) {
            Button("Start new plan") { start() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func start() {
        guard !starting else { return }
        let plan = self.plan
        starting = true
        Task {
            await onStart(plan)
            starting = false
        }
    }
}

/// The plan at a glance: goal and timeline, daily targets, the training week and the meals.
/// The review screen shows it, and so does the Account plan sheet. A legacy plan keeps today’s
/// meal presets, so it shows no Meals card.
struct PlanSummaryCards: View {
    let plan: PersonalPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            goalCard
            targetsCard
            weekCard
            if !plan.isLegacy {
                mealsCard
            }
        }
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let timeline = plan.setup?.timeline {
                let end = DayKit.add(plan.numbers.startKey, days: 7 * timeline.weeks - 1)
                Text("Goal: \(fmt1(plan.numbers.goalWeight)) kg")
                    .font(.headline)
                    .foregroundStyle(Theme.text.color)
                Group {
                    Text("\(timeline.weeks) weeks, done by \(DayKit.longDate(end))")
                    Text("About \(fmt2(timeline.pace)) kg a week")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText.color)
            } else {
                Text("Started \(DayKit.longDate(plan.numbers.startKey))")
                    .font(.headline)
                    .foregroundStyle(Theme.text.color)
                Text("26-week plan")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText.color)
            }
        }
        .card()
    }

    private var targetsCard: some View {
        let n = plan.numbers
        return VStack(alignment: .leading, spacing: 8) {
            QuestionTitle("Daily targets")
            targetRow("Calories", "\(fmt(n.kcal)) kcal")
            targetRow("Protein", "\(fmt(n.protein)) g")
            targetRow("Carbs", "\(fmt(n.carbs)) g")
            targetRow("Fat", "\(fmt(n.fat)) g")
        }
        .card()
    }

    private func targetRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(Theme.text.color)
            Spacer()
            Text(value)
                .monospacedDigit()
                .foregroundStyle(Theme.text.color)
        }
        .font(.subheadline)
    }

    /// Monday to Sunday from the plan’s own week. Each lift day lists its exercises underneath.
    private var weekCard: some View {
        // Read once: a plan without stored training rebuilds it on every read.
        let training = plan.trainingPlan
        let dayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        return VStack(alignment: .leading, spacing: 8) {
            QuestionTitle("Your week")
            ForEach(dayNames.indices, id: \.self) { i in
                let key = training.week.indices.contains(i) ? training.week[i] : "rest"
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(dayNames[i])
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text.color)
                        .frame(minWidth: 96, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TrainingTemplates.name(key))
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText.color)
                            .fixedSize(horizontal: false, vertical: true)
                        if TrainingTemplates.kind(key) == .lift {
                            QuestionCaption(TrainingBuilder.session(key, in: training).exercises
                                .map(\.name).joined(separator: ", "))
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .card()
    }

    private var mealsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            QuestionTitle("Meals")
            QuestionCaption("Coming soon: meal ideas with recipes, written for your answers.")
        }
        .card()
    }
}
