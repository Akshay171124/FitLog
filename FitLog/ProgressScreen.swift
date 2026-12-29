import SwiftUI
import Charts
import UniformTypeIdentifiers

struct ExportFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// The text and rules behind the adjustment card, kept pure so they are unit tested.
nonisolated enum AdjustmentCard {
    static func message(_ a: Adjustment) -> String {
        switch a {
        case .eatLess(let target):
            return "Your weight has moved slowly for 3 weeks. Try eating 100 kcal less a day, a daily target of \(fmt(target)) kcal."
        case .eatMore(let target):
            return "You’ve lost more than 1 kg a week for 2 weeks. Try eating 100 kcal more a day, a daily target of \(fmt(target)) kcal."
        case .moreSteps: return "Your weight has moved slowly for 3 weeks. Your calories are already at the floor, so try adding 2,000 steps a day."
        }
    }

    /// What Adjust your plan opens with: the daily target (with its macros) and the reduced target both moved
    /// by the suggestion’s 100 kcal, never cut below the calorie floor. nil when it isn’t a calorie change.
    static func proposedNumbers(_ a: Adjustment, plan: PersonalPlan) -> PlanNumbers? {
        guard let delta = a.delta else { return nil }
        let floor = plan.setup.map { PlanRules.floor($0.answers.about.sex) }
        return PlanRules.shiftedKcal(plan.numbers, by: delta, floor: floor)
    }

    static func dismissalKey(startKey: String, week: Int) -> String { "\(startKey)-\(week)" }

    static func isDismissed(stored: String, startKey: String, week: Int) -> Bool {
        stored == dismissalKey(startKey: startKey, week: week)
    }

    /// What a Save from the card stores: the plan start and the week it was saved in.
    static func acceptedKey(startKey: String, week: Int) -> String { "\(startKey)-\(week)" }

    /// The week a suggestion was accepted in, for this plan start only; nil for another start or nothing stored.
    static func acceptedWeek(stored: String, startKey: String) -> Int? {
        let prefix = "\(startKey)-"
        guard stored.hasPrefix(prefix), let week = Int(stored.dropFirst(prefix.count)), week >= 1 else { return nil }
        return week
    }
}

/// What the adjust sheet opens with, read when the button is tapped, and the plan week it was opened in.
/// A Save puts the numbers into the plan as it is then, so a plan downloaded while the sheet is open is kept.
struct AdjustSheet: Identifiable {
    let id = UUID()
    let numbers: PlanNumbers
    let fields: [PlanField]
    let week: Int
}

struct ProgressScreen: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var session: Session
    @AppStorage("fitlog.adjustmentDismissed") private var dismissed = ""
    @AppStorage("fitlog.adjustmentAccepted") private var accepted = ""
    @State private var adjustSheet: AdjustSheet? = nil
    @State private var exportFile: ExportFile? = nil
    @State private var importing = false
    @State private var message: String? = nil
    @State private var showingAccount = false

    init() {}

    var body: some View {
        let today = DayKit.today
        let weeks = Plan.weeks
        let week = min(weeks, max(1, DayKit.week(today)))
        let beforeDayOne = DayKit.countdown(today, today: today, startKey: Plan.startKey) != nil
        let milestone = store.nextMilestone(asOf: today)
        let adjustment = store.adjustment(
            asOf: today, acceptedWeek: AdjustmentCard.acceptedWeek(stored: accepted, startKey: Plan.startKey))
        let logged = store.daysLogged(through: today)
        let workouts = store.workoutsDone(through: today)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TabHeader(
                        tab: .progress,
                        headline: Copy.trendHeadline(store.trend(asOf: today)),
                        progress: beforeDayOne ? 0 : Double(week) / Double(weeks)
                    ) {
                        Pill(logged == 1 ? "🔥 1 day logged" : "🔥 \(logged) days logged", tab: .progress)
                        Pill(workouts == 1 ? "🏋️ 1 workout" : "🏋️ \(workouts) workouts", tab: .progress)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        if let m = milestone {
                            NoticeView(text: "Next milestone: \(fmt1(m.weight)) kg by \(DayKit.shortDate(m.dateKey))", tab: .progress)
                        }
                        if let a = adjustment,
                           !AdjustmentCard.isDismissed(stored: dismissed, startKey: Plan.startKey, week: week) {
                            adjustmentCard(a, week: week)
                        }
                        StatTiles(
                            start: store.firstWeighIn()?.weight,
                            avg: store.latestAvg(asOf: today),
                            progress: store.weightProgress(asOf: today)
                        )

                        VStack(alignment: .leading, spacing: 10) {
                            CardTitle("📈 Weight trend")
                            WeightTrend(points: store.weighIns())
                        }
                        .card()

                        VStack(alignment: .leading, spacing: 10) {
                            CardTitle("🗓️ Week by week")
                            WeekTable(rows: store.weeklyRows())
                        }
                        .card()

                        VStack(alignment: .leading, spacing: 10) {
                            CardTitle("💾 Backup")
                            Text("Your log is saved on this iPhone and in your account. A backup is still handy before big changes, and you can share one with Claude for a progress review.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText.color)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 10) {
                                Button { export() } label: {
                                    Text("Export backup")
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .foregroundStyle(TabTheme.progress.onHeader.color)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(TabTheme.progress.headerGradient))
                                }
                                Button { importing = true } label: {
                                    Text("Restore from backup")
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .foregroundStyle(Theme.text.color)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.inset.color))
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.plain)
                        }
                        .card()
                    }
                    .padding(14)
                }
            }
            .tabChrome(.progress)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    BarTitle(text: Copy.progressTitle(today: today, startKey: Plan.startKey, week: week, weeks: weeks),
                             tab: .progress)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAccount = true } label: {
                        Image(systemName: "person.crop.circle")
                            .foregroundStyle(TabTheme.progress.onHeader.color)
                    }
                    .accessibilityLabel("Account")
                }
            }
        }
        .sheet(isPresented: $showingAccount) {
            AccountView()
        }
        .sheet(item: $adjustSheet) { sheet in
            PlanNumbersView(numbers: sheet.numbers, fields: sheet.fields,
                            onCancel: { adjustSheet = nil }) { n in
                // Stored first, so the card doesn't come back with a new suggestion while the plan saves.
                accepted = AdjustmentCard.acceptedKey(startKey: sheet.numbers.startKey, week: sheet.week)
                await session.saveNumbers(n)
                adjustSheet = nil
            }
        }
        .sheet(item: $exportFile) { file in
            ShareSheet(items: [file.url])
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            handleImport(result)
        }
        .alert("Backup", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func adjustmentCard(_ a: Adjustment, week: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(AdjustmentCard.message(a))
                .font(.subheadline)
                .foregroundStyle(Theme.text.color)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if a.delta != nil {
                    Button { openAdjust(a) } label: {
                        Text("Adjust your plan")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(TabTheme.progress.onHeader.color)
                            .background(RoundedRectangle(cornerRadius: 12).fill(TabTheme.progress.headerGradient))
                    }
                }
                Button {
                    dismissed = AdjustmentCard.dismissalKey(startKey: Plan.startKey, week: week)
                } label: {
                    Text("Not now")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Theme.text.color)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.inset.color))
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
        }
        .card()
    }

    private func openAdjust(_ a: Adjustment) {
        let plan = Plan.current
        guard let numbers = AdjustmentCard.proposedNumbers(a, plan: plan) else { return }
        adjustSheet = AdjustSheet(numbers: numbers,
                                  fields: SetupFlowRules.adjustFields(plan),
                                  week: plan.week(DayKit.today))
    }

    private func export() {
        do {
            exportFile = ExportFile(url: try store.writeExportFile())
        } catch {
            message = "The backup couldn’t be created. Try again."
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let n = try store.importBackup(data)
                message = n == 1 ? "Restored 1 day." : "Restored \(n) days."
            } catch {
                message = "That file isn’t a backup from this app."
            }
        case .failure:
            message = "That file couldn’t be opened."
        }
    }
}

struct CardTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Theme.text.color)
            .accessibilityAddTraits(.isHeader)
    }
}

// Start, 7-day average, lost and to go, from the first weigh-in and today’s 7-day average.
struct StatTiles: View {
    let start: Double?
    let avg: Double?
    let progress: WeightProgress?

    var body: some View {
        HStack(spacing: 8) {
            tile("Start", start.map { fmt1($0) }, Theme.text)
            tile("7-day avg", avg.map { fmt1($0) }, TabTheme.progress.accentText)
            tile(lostLabel, lostValue, progress?.gained == true ? Theme.over : Theme.success)
            tile("To go", toGoValue, Theme.text)
        }
    }

    private var lostLabel: String {
        progress?.gained == true ? "Gained" : "Lost"
    }

    private var lostValue: String? {
        progress.map { $0.gained ? fmt1(-$0.lost) : fmt1(max(0, $0.lost)) }
    }

    private var toGoValue: String? {
        guard let p = progress else { return nil }
        return p.toGo <= 0 ? "0 🎉" : fmt1(p.toGo)
    }

    private func tile(_ label: String, _ value: String?, _ color: ThemeColor) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText.color)
            Text(value ?? "·")
                .font(.system(size: 20, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(value == nil ? Theme.secondaryText.color : color.color)
            Text(value == nil ? " " : "kg")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryText.color)
                .accessibilityHidden(value == nil)
        }
        .card(padding: 10)
        .accessibilityElement(children: .combine)
    }
}

struct WeightTrend: View {
    let points: [WeighIn]

    var body: some View {
        if points.isEmpty {
            Text("Log your weight each morning and your trend will show up here. Daily numbers bounce around, so watch the 7-day average.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                chart
                HStack(spacing: 16) {
                    legendItem(Circle().fill(Theme.secondaryText.color).frame(width: 8, height: 8), "Daily weigh-in")
                    legendItem(Capsule().fill(TabTheme.progress.accent.color).frame(width: 18, height: 3), "7-day average")
                    legendItem(
                        Rectangle().stroke(Theme.success.color, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(width: 18, height: 1),
                        "Goal"
                    )
                }
                .font(.caption)
                .foregroundStyle(Theme.secondaryText.color)
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(points) { p in
                PointMark(
                    x: .value("Date", p.date, unit: .day),
                    y: .value("Weight", p.weight)
                )
                .foregroundStyle(Theme.secondaryText.color)
                .symbolSize(28)
            }
            ForEach(points) { p in
                LineMark(
                    x: .value("Date", p.date, unit: .day),
                    y: .value("7-day average", p.avg)
                )
                .foregroundStyle(TabTheme.progress.accent.color)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
            }
            RuleMark(y: .value("Goal", Plan.goalWeight))
                .foregroundStyle(Theme.success.color)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .annotation(position: .top, alignment: .trailing) {
                    Text("Goal \(fmt1(Plan.goalWeight)) kg")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.success.color)
                }
        }
        .chartYScale(domain: yDomain)
        .chartXScale(domain: xDomain)
        .frame(height: 220)
    }

    private var yDomain: ClosedRange<Double> {
        let ws = points.map { $0.weight }
        let low = (min(ws.min() ?? Plan.goalWeight, Plan.goalWeight) - 0.5).rounded(.down)
        let high = max(((ws.max() ?? Plan.goalWeight) + 0.5).rounded(.up), low + 4)
        return low...high
    }

    private var xDomain: ClosedRange<Date> {
        let start = DayKit.dateFor(Plan.startKey)
        let minEnd = DayKit.dateFor(DayKit.add(Plan.startKey, days: 27))
        let end = max(points.last?.date ?? minEnd, minEnd)
        return start...end
    }

    private func legendItem<S: View>(_ swatch: S, _ text: String) -> some View {
        HStack(spacing: 6) {
            swatch
            Text(text)
        }
    }
}

struct WeekTable: View {
    let rows: [WeekRow]

    var body: some View {
        if rows.isEmpty {
            Text("Your weekly summary fills in after your first day of logging.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 10) {
                    GridRow {
                        Text("Week").gridColumnAlignment(.leading)
                        Text("Avg weight")
                        Text("Change")
                        Text("Avg kcal")
                        Text("Avg protein")
                        Text("Workouts")
                        Text("Avg steps")
                        Text("Waist")
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText.color)
                    Rectangle().fill(Theme.divider.color).frame(height: 1)
                    ForEach(rows) { r in
                        GridRow {
                            Text("Week \(r.week)")
                            cell(r.avgWeight.map { "\(fmt1($0)) kg" })
                            cell(r.change.map { signedKg($0) })
                                .foregroundStyle((r.change ?? 0) < -0.04 ? Theme.success.color : Theme.text.color)
                            cell(r.avgKcal.map { fmt($0) })
                            cell(r.avgProtein.map { "\(fmt($0)) g" })
                            Text("\(r.lifts) of 4")
                            cell(r.avgSteps.map { fmt($0) })
                            cell(r.waist.map { "\(fmt1($0)) cm" })
                        }
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.text.color)
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }

    @ViewBuilder
    private func cell(_ value: String?) -> some View {
        if let value {
            Text(value)
        } else {
            Text("Not logged").foregroundStyle(Theme.secondaryText.color.opacity(0.7))
        }
    }
}
