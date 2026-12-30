import SwiftUI
import Charts

// MARK: Tabs

struct TrainingTab: View {
    @EnvironmentObject private var store: Store
    @Binding var key: String

    init(key: Binding<String>) {
        self._key = key
    }

    var body: some View {
        // Worked out once: the headline, the pills and the section below all show this workout.
        let day = store.day(key)
        let plan = Plan.current
        let training = plan.trainingPlan
        let shown = DayTraining.shown(day, plan: plan, training: training)
        let count = store.exercisesDone(key, shown: shown)
        let lift = shown.kind == .lift && count.total > 0
        let steps = day.steps.map { "👟 \(fmt($0)) steps" } ?? "👟 Add steps"
        let week = plan.week(key)
        // Before Day 1 the line counts down instead of showing week 0 or below.
        let weekText = Copy.trainingWeekLabel(key, today: DayKit.today, startKey: plan.numbers.startKey, week: week)
        DayScreen(
            key: $key,
            tab: .training,
            headline: Copy.trainingHeadline(shown.sessionKey),
            progress: lift ? Double(count.done) / Double(count.total) : nil
        ) {
            if lift {
                Pill("\(count.done) of \(count.total) done", tab: .training)
            }
            Pill(steps, tab: .training)
        } content: {
            Text("\(weekText). \(DayKit.phaseText(plan.phases.phase(week)))")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText.color)
                .padding(.horizontal, 2)
            StepsField(key: key)
            TrainingSection(key: key, plan: plan, training: training, shown: shown)
        }
    }
}

struct BodyTab: View {
    @EnvironmentObject private var store: Store
    @Binding var key: String

    init(key: Binding<String>) {
        self._key = key
    }

    var body: some View {
        let progress = store.weightProgress(asOf: key)
        DayScreen(key: $key, tab: .body, headline: headline, progress: bar(progress)) {
            if let p = progress {
                if p.gained {
                    Pill("+\(fmt1(-p.lost)) kg since start", tab: .body)
                } else if p.toGo <= 0 {
                    Pill("Goal reached 🎉", tab: .body)
                } else {
                    Pill("\(fmt1(max(0, p.lost))) of \(fmt1(p.total)) kg lost", tab: .body)
                    Pill("\(fmt1(p.toGo)) kg to go", tab: .body)
                }
            }
        } content: {
            BodySection(key: key)
            NotesField(key: key)
        }
    }

    private var headline: String {
        guard let w = store.day(key).weight, w > 0 else { return "Morning weigh-in" }
        var text = "\(fmt1(w)) kg"
        if let now = store.rollingAvg(key), let before = store.rollingAvg(DayKit.add(key, days: -7)) {
            text += " · \(signed1(now - before)) this week"
        }
        return text
    }

    private func bar(_ p: WeightProgress?) -> Double? {
        guard let p, p.total > 0 else { return nil }
        if p.lost <= 0 { return 0 }
        return min(1, p.lost / p.total)
    }
}

struct StepsField: View {
    @EnvironmentObject private var store: Store
    let key: String

    init(key: String) {
        self.key = key
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("👟 Steps").font(.headline)
                Text("Goal 8,000 to 10,000").font(.caption).foregroundStyle(Theme.secondaryText.color)
            }
            Spacer()
            NumberField("steps", initial: store.day(key).steps, decimal: false) { v in
                store.update(key) { $0.steps = v }
            }
            .frame(maxWidth: 140)
            .accessibilityLabel("Steps")
        }
        .card()
    }
}

// MARK: Training

private struct ExerciseItem: Identifiable {
    let id: String
    let shown: ShownExercise

    /// Keyed by exercise id, so a session change gives fresh set fields. A damaged record that lists an
    /// exercise twice gets a distinct id for the repeat.
    static func items(_ exercises: [ShownExercise]) -> [ExerciseItem] {
        var seen: [String: Int] = [:]
        return exercises.map { item in
            let id = item.exercise.id
            let n = seen[id, default: 0]
            seen[id] = n + 1
            return ExerciseItem(id: n == 0 ? id : "\(id)#\(n)", shown: item)
        }
    }
}

/// The day's session: the picker, then the exercises, walk, cardio or rest from `shown`, which is the day's
/// record on a recorded day and the plan's session otherwise.
struct TrainingSection: View {
    @EnvironmentObject private var store: Store
    let key: String
    let plan: PersonalPlan
    /// `plan.trainingPlan`, read once by the tab.
    let training: TrainingPlan
    let shown: ShownWorkout

    var body: some View {
        let day = store.day(key)
        let planned = DayTraining.plannedSession(key, training: training)
        let choices = DayTraining.sessionChoices(training, current: shown.sessionKey)
        let finisher = DayTraining.finisher(plan, sessionKey: shown.sessionKey, dayKey: key, training: training)
        let items = ExerciseItem.items(shown.exercises)
        let today = DayKit.today
        let firstOpen = items.first { item in
            !Stats.isExerciseDone(day, exercise: item.shown.exercise, planned: item.shown.setCount)
        }?.id
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                // Picker beside the title while it fits on one line; below it at large text sizes.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Session").font(.headline)
                        Spacer()
                        sessionPicker(shown.sessionKey, choices: choices)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Session").font(.headline)
                        sessionPicker(shown.sessionKey, choices: choices)
                    }
                }
                if shown.sessionKey != planned {
                    Text("Planned for today: \(TrainingTemplates.name(planned)).")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText.color)
                }
            }
            .card()

            switch shown.kind {
            case .lift:
                ForEach(items) { item in
                    ExerciseCard(
                        key: key,
                        exercise: item.shown.exercise,
                        setCount: item.shown.setCount,
                        highlight: item.id == firstOpen,
                        swap: swapTarget(item.shown.exercise, today: today)
                    )
                }
                if let finisher {
                    CardioBlock(
                        key: key,
                        title: "Cardio finisher",
                        target: finisher == .intervals
                            ? "Bike intervals: 30 sec hard, 90 sec easy, 5 rounds."
                            : "10 min zone 2 on the incline treadmill, bike or elliptical.",
                        types: ["Zone 2", "Intervals"],
                        defaultType: finisher == .intervals ? "Intervals" : "Zone 2"
                    )
                }
            case .walk:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Easy walk plus 10 minutes of mobility:")
                        .font(.subheadline)
                    ForEach(mobilityStretches) { stretch in
                        HStack(spacing: 2) {
                            Text(stretch.name).font(.subheadline.weight(.semibold))
                            GuideButton(id: stretch.id, name: stretch.name)
                            Spacer(minLength: 0)
                        }
                    }
                    Toggle("Mobility done", isOn: Binding(
                        get: { day.workout.mobility },
                        set: { v in store.update(key) { $0.workout.mobility = v } }
                    ))
                    .tint(TabTheme.training.accent.color)
                }
                .card()
                CardioBlock(key: key, title: "Walk", target: "Any easy pace counts.", types: ["Walk"], defaultType: "Walk")
            case .cardio:
                CardioBlock(
                    key: key,
                    title: "Zone 2 cardio",
                    target: "30 to 40 min at a pace where you can talk but not sing.",
                    types: ["Brisk walk", "Incline walk", "Bike", "Elliptical"],
                    defaultType: "Brisk walk"
                )
            case .rest:
                Text("Full rest. Keep your steps up and get to bed on time.")
                    .font(.subheadline)
                    .card()
            }

            if shown.kind != .rest {
                let done = day.workout.done
                Button {
                    store.update(key) { $0.workout.done.toggle() }
                } label: {
                    Text(done ? "Session done ✓" : "Mark session done")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(done ? TabTheme.training.onHeader.color : Theme.card.color)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(done ? AnyShapeStyle(TabTheme.training.headerGradient) : AnyShapeStyle(Theme.text.color))
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .accessibilityAddTraits(done ? .isSelected : [])
            }
        }
    }

    /// What the card's Swap button changes, or nil to hide it (see `DayTraining.canSwap`).
    private func swapTarget(_ exercise: Exercise, today: String) -> SwapTarget? {
        guard let slot = exercise.slot,
              DayTraining.canSwap(exercise, sessionKey: shown.sessionKey, dayKey: key, today: today, training: training)
        else { return nil }
        return SwapTarget(training: training, sessionKey: shown.sessionKey, slotId: slot)
    }

    /// The only place the view writes `workout.session`. A new session clears the day's record, so the
    /// next stamp (right away when the day has training data) records the new session.
    private func sessionPicker(_ selected: String, choices: [String]) -> some View {
        Picker("Session", selection: Binding(
            get: { selected },
            set: { v in
                guard v != selected else { return }
                store.update(key) { $0.workout.session = v; $0.workout.exercises = nil }
            }
        )) {
            ForEach(choices, id: \.self) { k in
                Text(TrainingTemplates.name(k)).tag(k)
            }
        }
        .pickerStyle(.menu)
        .tint(TabTheme.training.accentText.color)
        .fixedSize()
    }
}

struct ExerciseCard: View {
    @EnvironmentObject private var store: Store
    let key: String
    let exercise: Exercise
    let setCount: Int
    let highlight: Bool
    /// The slot the Swap button changes; nil hides the button.
    let swap: SwapTarget?
    @State private var swapping = false

    init(key: String, exercise: Exercise, setCount: Int, highlight: Bool = false, swap: SwapTarget? = nil) {
        self.key = key
        self.exercise = exercise
        self.setCount = setCount
        self.highlight = highlight
        self.swap = swap
    }

    var body: some View {
        let logged = store.day(key).workout.sets[exercise.id] ?? []
        let hint = store.lastHint(for: exercise, before: key, planned: setCount)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 2) {
                Text(exercise.name).font(.headline)
                GuideButton(id: exercise.id, name: exercise.name)
                Spacer()
                if swap != nil {
                    Button { swapping = true } label: {
                        Label("Swap", systemImage: "arrow.triangle.2.circlepath")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(TabTheme.training.accentText.color)
                            .frame(minHeight: 32)
                            .padding(.horizontal, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityLabel("Swap \(exercise.name)")
                }
                Text("\(setCount) × \(exercise.reps)")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(TabTheme.training.accentText.color)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.inset.color))
            }
            Text(hint.text)
                .font(.footnote.weight(hint.up ? .bold : .regular))
                .foregroundStyle(hint.up ? Theme.success.color : Theme.secondaryText.color)
            ForEach(0..<setCount, id: \.self) { i in
                SetRow(
                    key: key,
                    exercise: exercise,
                    index: i,
                    entry: i < logged.count ? logged[i] : SetEntry()
                )
            }
            Text(exercise.rest).font(.caption).foregroundStyle(Theme.secondaryText.color)
        }
        .card()
        .overlay {
            if highlight {
                // Clipped to the card so the stripe follows its rounded corners.
                HStack(spacing: 0) {
                    Rectangle().fill(TabTheme.training.accent.color).frame(width: 4)
                    Spacer(minLength: 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .sheet(isPresented: $swapping) {
            if let swap {
                SwapSheet(target: swap)
            }
        }
    }
}

struct SetRow: View {
    @EnvironmentObject private var store: Store
    let key: String
    let exercise: Exercise
    let index: Int
    let entry: SetEntry

    var body: some View {
        HStack(spacing: 8) {
            Text("\(index + 1)")
                .font(.caption.bold())
                .foregroundStyle(Theme.secondaryText.color)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.inset.color))
                .accessibilityHidden(true)
            if exercise.load {
                NumberField("lb", initial: entry.w) { v in
                    store.setWeight(key, exercise: exercise.id, index: index, value: v)
                }
                .accessibilityLabel("\(exercise.name), set \(index + 1), weight in pounds")
                Text("×").foregroundStyle(Theme.secondaryText.color).accessibilityHidden(true)
            }
            NumberField(exercise.timed ? "sec" : "reps", initial: entry.r, decimal: false) { v in
                store.setReps(key, exercise: exercise.id, index: index, value: v)
            }
            .accessibilityLabel("\(exercise.name), set \(index + 1), \(exercise.timed ? "seconds" : "reps")")
            Image(systemName: "checkmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.success.color)
                .frame(width: 16)
                .opacity(entry.r != nil ? 1 : 0)
                .accessibilityHidden(entry.r == nil)
                .accessibilityLabel("Set \(index + 1) done")
        }
    }
}

struct CardioBlock: View {
    @EnvironmentObject private var store: Store
    let key: String
    let title: String
    let target: String
    let types: [String]
    let defaultType: String

    var body: some View {
        let w = store.day(key).workout
        let current = w.cardioType.flatMap { types.contains($0) ? $0 : nil } ?? defaultType
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(target).font(.subheadline).foregroundStyle(Theme.secondaryText.color)
            HStack(alignment: .bottom, spacing: 12) {
                Labeled("Minutes") {
                    NumberField("min", initial: w.cardioMin, decimal: false) { v in
                        store.update(key) { $0.workout.cardioMin = v }
                    }
                }
                .frame(maxWidth: 110)
                if types.count > 1 {
                    Labeled("Type") {
                        Picker("Type", selection: Binding(
                            get: { current },
                            set: { v in store.update(key) { $0.workout.cardioType = v } }
                        )) {
                            ForEach(types, id: \.self) { t in
                                Text(t).tag(t)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(TabTheme.training.accentText.color)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .card()
    }
}

// MARK: Body and habits

private struct WeighPoint: Identifiable {
    let date: Date
    let weight: Double
    var id: Date { date }
}

struct BodySection: View {
    @EnvironmentObject private var store: Store
    let key: String

    var body: some View {
        let d = store.day(key)
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    bodyField("Morning weight (kg)", hint: "After the bathroom, before eating", initial: d.weight, decimal: true) { v in
                        store.update(key) { $0.weight = v }
                    }
                    bodyField("Waist (cm)", hint: "Once a week, at the belly button", initial: d.waist, decimal: true) { v in
                        store.update(key) { $0.waist = v }
                    }
                }
                weekChart
            }
            .card()

            water(d.water)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("😴 Sleep").font(.headline)
                    Spacer()
                    Text("Aim for 7 to 8").font(.caption).foregroundStyle(Theme.secondaryText.color)
                }
                HStack(spacing: 12) {
                    NumberField("hours", initial: d.sleep, decimal: true) { v in
                        store.update(key) { $0.sleep = v }
                    }
                    .font(.system(size: 26, weight: .heavy))
                    .frame(maxWidth: 140)
                    .accessibilityLabel("Sleep in hours")
                    if let h = d.sleep, h >= 7, h <= 8 {
                        Text("✓ on target")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.success.color)
                    }
                    Spacer(minLength: 0)
                }
            }
            .card()
        }
    }

    @ViewBuilder
    private var weekChart: some View {
        let from = DayKit.add(key, days: -6)
        let points = store.days.values
            .filter { $0.date >= from && $0.date <= key && ($0.weight ?? 0) > 0 }
            .sorted { $0.date < $1.date }
            .map { WeighPoint(date: DayKit.dateFor($0.date), weight: $0.weight ?? 0) }
        if points.count >= 2 {
            let ws = points.map(\.weight)
            let lo = (ws.min() ?? 0) - 0.5
            let hi = (ws.max() ?? 0) + 0.5
            let showGoal = Plan.goalWeight >= lo && Plan.goalWeight <= hi
            VStack(alignment: .leading, spacing: 4) {
                Chart {
                    if showGoal {
                        RuleMark(y: .value("Goal", Plan.goalWeight))
                            .foregroundStyle(Theme.secondaryText.color)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                    ForEach(points) { p in
                        LineMark(x: .value("Day", p.date), y: .value("Weight", p.weight))
                            .foregroundStyle(TabTheme.body.accent.color)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                    if let last = points.last {
                        PointMark(x: .value("Day", last.date), y: .value("Weight", last.weight))
                            .foregroundStyle(TabTheme.body.accent.color)
                    }
                }
                .chartYScale(domain: lo...hi)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 56)
                .accessibilityLabel("Weight over the last 7 days")
                Text("Last 7 days").font(.caption2).foregroundStyle(Theme.secondaryText.color)
            }
        }
    }

    private func water(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("💧 Water").font(.headline)
                Spacer()
                Text("\(count) of \(Plan.waterGoal)")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(TabTheme.body.accentText.color)
            }
            HStack(spacing: 5) {
                ForEach(1...10, id: \.self) { k in
                    Button {
                        store.update(key) { $0.water = Stats.waterAfterTap(glass: k, current: $0.water) }
                    } label: {
                        UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 3)
                            .fill(k <= count ? TabTheme.body.accent.color : Color.clear)
                            .overlay(
                                UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 3)
                                    .stroke(k <= count ? TabTheme.body.accent.color : Theme.secondaryText.color, lineWidth: 2)
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Glass \(k)")
                    .accessibilityValue(k <= count ? "full" : "empty")
                }
            }
            HStack(spacing: 12) {
                Text("Tap a glass to fill it").font(.caption).foregroundStyle(Theme.secondaryText.color)
                Spacer()
                if count > 10 {
                    RoundIconButton(systemName: "minus", label: "One glass less") {
                        store.update(key) { $0.water = max(0, $0.water - 1) }
                    }
                }
                RoundIconButton(systemName: "plus", label: "One glass more") {
                    store.update(key) { $0.water += 1 }
                }
            }
        }
        .card()
    }

    private func bodyField(_ label: String, hint: String, initial: Double?, decimal: Bool, commit: @escaping (Double?) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.secondaryText.color)
            NumberField("", initial: initial, decimal: decimal, commit: commit)
                .accessibilityLabel(label)
            Text(hint).font(.caption2).foregroundStyle(Theme.secondaryText.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Notes

struct NotesField: View {
    @EnvironmentObject private var store: Store
    let key: String
    @State private var text = ""
    @State private var loaded = false

    init(key: String) {
        self.key = key
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("📝 Notes").font(.headline)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .frame(minHeight: 110)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .accessibilityLabel("Notes")
                if text.isEmpty {
                    Text("How did today feel? Anything to remember next time?")
                        .font(.body)
                        .foregroundStyle(Theme.secondaryText.color)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.inset.color))
        }
        .card()
        .onAppear {
            if !loaded {
                text = store.day(key).notes
                loaded = true
            }
        }
        .onChange(of: text) { _, newValue in
            if loaded && newValue != store.day(key).notes {
                store.update(key) { $0.notes = newValue }
            }
        }
    }
}
