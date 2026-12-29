import SwiftUI

// Shared frame for the Food, Training and Body tabs: one selected day, the
// gradient header with day navigation, notices, and the field reset when the
// day or data changes.
struct DayScreen<Pills: View, Content: View>: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var sync: SyncEngine
    @Binding var key: String
    let tab: TabTheme
    let headline: String
    let progress: Double?
    let pills: () -> Pills
    let content: () -> Content

    init(
        key: Binding<String>,
        tab: TabTheme,
        headline: String,
        progress: Double? = nil,
        @ViewBuilder pills: @escaping () -> Pills,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._key = key
        self.tab = tab
        self.headline = headline
        self.progress = progress
        self.pills = pills
        self.content = content
    }

    var body: some View {
        let today = DayKit.today
        let opening = store.openingDay(today: today)
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    TabHeader(tab: tab, headline: headline, progress: progress, pills: pills)
                    VStack(alignment: .leading, spacing: 10) {
                        if let notice = store.notice {
                            NoticeView(text: notice, tab: tab)
                        }
                        if sync.longFailure {
                            NoticeView(text: "Your recent changes haven’t reached your account for over a day. They’re safe on this iPhone.", tab: tab)
                        }
                        if today < Plan.startKey {
                            NoticeView(text: startText, tab: tab)
                        }
                        if key != opening {
                            Button("Jump to today") { key = opening }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(tab.accentText.color)
                        }
                        content()
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                    .id("\(key)-\(store.revision(for: key))")
                }
            }
            .tabChrome(tab)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    DayNavButton(icon: "chevron.left", label: "Previous day", enabled: store.canGoBack(from: key), tab: tab) {
                        key = DayKit.add(key, days: -1)
                    }
                }
                ToolbarItem(placement: .principal) {
                    BarTitle(text: DayKit.longDate(key), tab: tab)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    DayNavButton(icon: "chevron.right", label: "Next day",
                                 enabled: DayKit.canGoForward(from: key, today: today, startKey: Plan.startKey), tab: tab) {
                        key = DayKit.add(key, days: 1)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                }
            }
        }
    }

    private var startText: String {
        let first = DayKit.today == DayKit.add(Plan.startKey, days: -1)
            ? "Your plan starts tomorrow."
            : "Your plan starts on \(DayKit.longDate(Plan.startKey))."
        return first + " You can fill in Day 1 ahead of time if you like."
    }
}

struct FoodTab: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var session: Session
    /// Watched so a merged result redraws the tab (`revision` and `inFlight` change as meals arrive).
    @EnvironmentObject private var meals: MealWriting
    @Binding var key: String

    init(key: Binding<String>) {
        self._key = key
    }

    var body: some View {
        let week = DayKit.week(key)
        let logged = store.daysLogged(through: key)
        let today = DayKit.today
        let beforeDayOne = DayKit.countdown(key, today: today, startKey: Plan.startKey) != nil
        DayScreen(key: $key, tab: .food, headline: Copy.foodHeadline(key, today: today, startKey: Plan.startKey)) {
            Pill("🔥 \(logged) \(logged == 1 ? "day" : "days") logged", tab: .food)
            if !beforeDayOne {
                Pill("Week \(week) · \(Copy.phaseName(DayKit.phase(week)))", tab: .food)
            }
        } content: {
            if MealDisplay.targetChanged(Plan.current) {
                MealTargetCard(theme: .food,
                               onRewrite: { await session.rewriteMealsForTarget() },
                               onKeep: { await session.keepMealsForTarget() })
            }
            SummaryCard(key: key)
            ForEach(MealDisplay.slots(Plan.current, day: store.day(key))) { slot in
                MealRow(key: key, slot: slot)
            }
            ExtrasSection(key: key)
        }
    }
}

// MARK: Summary

struct SummaryCard: View {
    @EnvironmentObject private var store: Store
    let key: String

    var body: some View {
        let day = store.day(key)
        let t = day.totals
        let target = store.kcalTarget(key)
        let proteinLeft = Plan.protein - t.p
        HStack(alignment: .center, spacing: 14) {
            CalorieRing(eaten: t.kcal, target: target.value)
                .frame(width: 112, height: 112)
            VStack(alignment: .leading, spacing: 8) {
                Text(proteinLeft > 0 ? "💪 \(fmt(proteinLeft)) g protein to go" : "💪 Protein goal hit ✓")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(TabTheme.food.accentText.color)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(TabTheme.food.accent.color.opacity(0.08)))
                    .accessibilityLabel(proteinLeft > 0 ? "\(fmt(proteinLeft)) grams of protein to go, \(fmt(t.p)) of \(fmt(Plan.protein)) eaten" : "Protein goal reached")
                MacroBar(label: "Carbs", value: t.c, target: Plan.carbs, color: Theme.carbs.color)
                MacroBar(label: "Fat", value: t.f, target: Plan.fat, color: t.f > Plan.fat * 1.15 ? Theme.over.color : Theme.fat.color)
                if let note = target.note {
                    Text(note).font(.caption).foregroundStyle(TabTheme.food.accentText.color)
                }
            }
        }
        .card()
    }
}

// MARK: Meals

enum MealRowDisplay {
    /// A filled "Something else" meal shows as a one-line summary until the user taps Edit.
    static func showsSummary(_ entry: MealEntry, editing: Bool) -> Bool {
        entry.opt == "other" && entry.custom?.isFilled == true && !editing
    }
}

struct MealRow: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var meals: MealWriting
    let key: String
    let slot: ShownMealSlot
    @State private var editingOther = false
    @State private var recipe: RecipeRequest?

    init(key: String, slot: ShownMealSlot) {
        self.key = key
        self.slot = slot
    }

    var body: some View {
        let day = store.day(key)
        let entry = day.meal(slot.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(slot.label).font(.headline)
                Spacer()
                status(day: day, entry: entry)
            }
            if slot.isPersonal {
                personalOptions(entry: entry)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(slot.options) { o in
                        OptionChip(
                            title: o.short,
                            subtitle: "\(fmt(o.macros.kcal)) · \(fmt(o.macros.p)) g P",
                            selected: entry.opt == o.letter,
                            tab: .food
                        ) { choose(o.letter) }
                        .accessibilityLabel("\(o.name), \(fmt(o.macros.kcal)) calories, \(fmt(o.macros.p)) grams protein")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                OptionChip(title: "Something else", subtitle: nil, selected: entry.opt == "other", tab: .food) {
                    choose("other")
                }
                OptionChip(title: "Skipped", subtitle: nil, selected: entry.opt == "skip", tab: .food) {
                    choose("skip")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if showsPortion(entry) {
                HStack {
                    Text("Portion").font(.subheadline).foregroundStyle(Theme.secondaryText.color)
                    Spacer()
                    Picker("Portion", selection: Binding(
                        get: { entry.portion },
                        set: { v in
                            store.update(key) { d in
                                var e = d.meal(slot.id)
                                e.portion = v
                                d.meals[slot.id] = e
                            }
                        }
                    )) {
                        ForEach(portionChoices) { p in
                            Text(p.label).tag(p.value)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(TabTheme.food.accentText.color)
                }
            }
            if MealRowDisplay.showsSummary(entry, editing: editingOther), let custom = entry.custom {
                CustomMealSummary(custom: custom) { editingOther = true }
            } else if entry.opt == "other" {
                CustomMealFields(key: key, slotID: slot.id, initial: entry.custom ?? CustomMeal()) {
                    editingOther = false
                }
            }
        }
        .card()
        .sheet(item: $recipe) { r in
            RecipeSheet(meal: r.meal, slotId: slot.id, portion: r.portion, canReplace: true)
        }
    }

    private func showsPortion(_ entry: MealEntry) -> Bool {
        guard let opt = entry.opt, ["A", "B", "C"].contains(opt) else { return false }
        if !slot.isPersonal { return true }
        return MealDisplay.chosenIndex(entry, in: slot) != nil || MealDisplay.loggedRow(entry, in: slot) != nil
    }

    // MARK: Personal slots

    @ViewBuilder
    private func personalOptions(entry: MealEntry) -> some View {
        let chosen = MealDisplay.chosenIndex(entry, in: slot)
        if let logged = MealDisplay.loggedRow(entry, in: slot) {
            let m = logged.macros
            PersonalOptionRow(letter: "✓", name: logged.name, caption: "Logged", selected: true,
                              label: "Logged: \(logged.name), \(fmt(m.kcal * entry.portion)) calories, \(fmt(m.p * entry.portion)) grams protein",
                              onChoose: nil, onRecipe: nil)
        }
        ForEach(Array(slot.options.enumerated()), id: \.element.id) { i, o in
            let scale = chosen == i ? entry.portion : 1
            let kcal = fmt(o.macros.kcal * scale)
            let protein = fmt(o.macros.p * scale)
            PersonalOptionRow(letter: o.letter, name: o.name, caption: "\(kcal) kcal · \(protein) g protein",
                              selected: chosen == i,
                              label: "\(o.name), \(kcal) calories, \(protein) grams protein",
                              onChoose: { chooseOption(o) },
                              onRecipe: o.meal.map { meal in { recipe = RecipeRequest(meal: meal, portion: scale) } })
        }
        if let plan = Plan.current.meals, let planSlot = plan.slot(slot.id),
           let line = MealDisplay.slotLine(planSlot, writing: meals.isWriting(slot.id, generation: plan.generation),
                                           online: meals.online, configured: meals.configured) {
            HStack(alignment: .center, spacing: 8) {
                if let text = line.text {
                    Text(text).font(.subheadline).foregroundStyle(Theme.secondaryText.color)
                }
                if let title = line.button {
                    Button(title) { Task { await session.writeMore(slotId: slot.id) } }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(TabTheme.food.accentText.color)
                        .frame(minHeight: 44)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func chooseOption(_ o: ShownMealOption) {
        store.update(key) { d in
            d.meals[slot.id] = MealDisplay.choosing(o, d.meal(slot.id))
        }
    }

    @ViewBuilder
    private func status(day: DayLog, entry: MealEntry) -> some View {
        if entry.opt == "skip" {
            Text("Skipped").font(.subheadline).foregroundStyle(Theme.secondaryText.color)
        } else if let m = day.macros(for: slot.id) {
            Text("✓ \(fmt(m.kcal)) kcal")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.success.color)
                .accessibilityLabel("Logged, \(fmt(m.kcal)) calories, \(fmt(m.p)) grams protein")
        } else {
            Text("tap one to log").font(.subheadline).foregroundStyle(Theme.secondaryText.color)
        }
    }

    private func choose(_ id: String) {
        if id == "other", store.day(key).meal(slot.id).opt != "other" { editingOther = true }
        store.update(key) { d in
            let e = d.meal(slot.id)
            d.meals[slot.id] = slot.isPersonal ? MealDisplay.choosingOther(id, e) : MealDisplay.choosingPreset(id, e)
        }
    }
}

struct RecipeRequest: Identifiable {
    let id = UUID()
    let meal: PlannedMeal
    let portion: Double
}

/// One written option: a full-width row with a letter badge, the name, its numbers and a Recipe button.
struct PersonalOptionRow: View {
    let letter: String
    let name: String
    let caption: String
    let selected: Bool
    let label: String
    /// Nil for the Logged row, which is only shown and can’t be tapped.
    let onChoose: (() -> Void)?
    let onRecipe: (() -> Void)?

    private var rowContent: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(letter)
                .font(.subheadline.weight(.heavy))
                .frame(width: 28, height: 28)
                .background(Circle().fill(selected ? Theme.background.color.opacity(0.35) : TabTheme.food.accent.color.opacity(0.18)))
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(selected ? TabTheme.food.onHeader.color : Theme.secondaryText.color)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .padding(.leading, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    var body: some View {
        HStack(spacing: 0) {
            if let onChoose {
                Button(action: onChoose) { rowContent }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            } else {
                rowContent
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(.isSelected)
            }
            if let onRecipe {
                Button(action: onRecipe) {
                    HStack(spacing: 4) {
                        Text("Recipe").font(.caption.weight(.semibold))
                        Image(systemName: "chevron.right").font(.caption.weight(.bold))
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Recipe for \(name)")
            }
        }
        .foregroundStyle(selected ? TabTheme.food.onHeader.color : Theme.text.color)
        .background(RoundedRectangle(cornerRadius: 12).fill(selected ? TabTheme.food.accent.color : Theme.inset.color))
    }
}

struct CustomMealFields: View {
    @EnvironmentObject private var store: Store
    let key: String
    let slotID: String
    let initial: CustomMeal
    let onAdd: () -> Void
    @State private var estimator: (any FoodEstimator)? = nil
    @State private var fieldsID = 0
    /// The description as typed. The saved name stops at 80 characters; the estimate reads all of it.
    @State private var draft: String
    /// The width of the boxes' row, which picks the button's label.
    @State private var rowWidth: CGFloat = .infinity

    init(key: String, slotID: String, initial: CustomMeal, onAdd: @escaping () -> Void) {
        self.key = key
        self.slotID = slotID
        self.initial = initial
        self.onAdd = onAdd
        _draft = State(initialValue: initial.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Labeled("What you ate") {
                EstimateControl(text: draft, estimator: estimator) { m in
                    edit {
                        $0.kcal = m.kcal
                        $0.p = m.p
                        $0.c = m.c
                        $0.f = m.f
                    }
                    // NumberField keeps its own text; a new id makes it start again from the saved values.
                    fieldsID += 1
                } field: {
                    TextInput("Dosa and sambar", initial: initial.name, onType: { draft = $0 }) { v in edit { $0.name = v } }
                }
            }
            // Add meal sits on the boxes' row, like Estimate beside its field: a button under a focused box
            // ends up behind the keyboard toolbar's see-through band, which swallows taps.
            HStack(alignment: .bottom, spacing: 8) {
                Labeled("Calories") {
                    NumberField("kcal", initial: initial.kcal, decimal: false) { v in edit { $0.kcal = v } }
                }
                Labeled("Protein") {
                    NumberField("g", initial: initial.p) { v in edit { $0.p = v } }
                }
                Labeled("Carbs") {
                    NumberField("g", initial: initial.c) { v in edit { $0.c = v } }
                }
                Labeled("Fat") {
                    NumberField("g", initial: initial.f) { v in edit { $0.f = v } }
                }
                addButton
            }
            .id(fieldsID)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        }
        .onAppear { estimator = availableFoodEstimator() }
    }

    private var addButton: some View {
        let canAdd = store.day(key).meal(slotID).custom?.isFilled == true
        return Button {
            hideKeyboard()
            onAdd()
        } label: {
            // On a 375-point-wide iPhone the full label leaves the boxes too narrow for a three-digit number.
            Text(rowWidth < 335 ? "Add" : "Add meal")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(TabTheme.food.onHeader.color)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Capsule().fill(TabTheme.food.accent.color))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Add meal")
        .disabled(!canAdd)
        .opacity(canAdd ? 1 : 0.4)
    }

    private func edit(_ change: (inout CustomMeal) -> Void) {
        store.update(key) { d in
            var e = d.meal(slotID)
            var c = e.custom ?? CustomMeal()
            change(&c)
            e.custom = c
            d.meals[slotID] = e
        }
    }
}

struct CustomMealSummary: View {
    let custom: CustomMeal
    let onEdit: () -> Void

    var body: some View {
        let title = custom.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = title.isEmpty ? "Something else" : title
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.success.color)
            Text(name).font(.subheadline.weight(.semibold)).lineLimit(2)
            Spacer(minLength: 8)
            Text("\(fmt(custom.kcal ?? 0)) kcal · \(fmt(custom.p ?? 0)) g P")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText.color)
            Button("Edit", action: onEdit)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(TabTheme.food.accentText.color)
                .accessibilityLabel("Edit \(name)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(name), \(fmt(custom.kcal ?? 0)) calories, \(fmt(custom.p ?? 0)) grams protein")
    }
}

struct ExtrasSection: View {
    @EnvironmentObject private var store: Store
    let key: String
    @State private var name = ""
    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var message: String? = nil
    @State private var estimator: (any FoodEstimator)? = nil

    init(key: String) {
        self.key = key
    }

    var body: some View {
        let extras = store.day(key).extras
        VStack(alignment: .leading, spacing: 8) {
            Text("Quick add").font(.headline).padding(.top, 4).padding(.leading, 2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickExtras) { q in
                        Button {
                            add(name: q.name, macros: q.macros)
                        } label: {
                            HStack(spacing: 4) {
                                Text("+ \(q.name)").font(.footnote.weight(.bold))
                                Text("\(fmt(q.macros.kcal))").font(.footnote).foregroundStyle(TabTheme.food.accentText.color)
                            }
                            .foregroundStyle(Theme.text.color)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Theme.card.color).softShadow())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(q.name), \(fmt(q.macros.kcal)) calories")
                    }
                }
                .padding(.vertical, 2)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Extras").font(.headline)
                if extras.isEmpty {
                    Text("Nothing extra yet. Tap a quick add above or enter your own.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText.color)
                } else {
                    ForEach(extras) { x in
                        HStack(spacing: 10) {
                            Text(x.name)
                            Spacer()
                            Text("\(fmt(x.kcal)) kcal, \(fmt1(x.p)) g P")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText.color)
                            Button {
                                remove(x.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.secondaryText.color)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(x.name)")
                        }
                        .padding(.vertical, 4)
                    }
                }
                DisclosureGroup("Add your own extra") {
                    VStack(alignment: .leading, spacing: 8) {
                        EstimateControl(text: name, estimator: estimator) { m in
                            kcal = String(Int(m.kcal))
                            protein = String(Int(m.p))
                            carbs = String(Int(m.c))
                            fat = String(Int(m.f))
                        } field: {
                            TextField("What you had", text: $name).insetField()
                        }
                        HStack(spacing: 8) {
                            TextField("kcal", text: $kcal).keyboardType(.numberPad).insetField()
                            TextField("Protein g", text: $protein).keyboardType(.decimalPad).insetField()
                            TextField("Carbs g", text: $carbs).keyboardType(.decimalPad).insetField()
                            TextField("Fat g", text: $fat).keyboardType(.decimalPad).insetField()
                        }
                        Button {
                            addOwn()
                        } label: {
                            Text("Add extra")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(TabTheme.food.onHeader.color)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(TabTheme.food.accent.color))
                        }
                        .buttonStyle(.plain)
                        if let message {
                            Text(message).font(.caption).foregroundStyle(Theme.over.color)
                        }
                    }
                    .padding(.top, 6)
                }
                .tint(TabTheme.food.accentText.color)
            }
            .card()
        }
        .onAppear { estimator = availableFoodEstimator() }
    }

    private func add(name: String, macros m: Macros) {
        store.update(key) { d in
            d.extras.append(Extra(name: name, kcal: m.kcal, p: m.p, c: m.c, f: m.f))
        }
    }

    private func remove(_ id: UUID) {
        store.update(key) { d in
            d.extras.removeAll { $0.id == id }
        }
    }

    private func addOwn() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, let k = NumberField.parse(kcal) else {
            message = "Add a name and calories first."
            return
        }
        add(name: String(n.prefix(80)), macros: Macros(
            kcal: k,
            p: NumberField.parse(protein) ?? 0,
            c: NumberField.parse(carbs) ?? 0,
            f: NumberField.parse(fat) ?? 0
        ))
        name = ""; kcal = ""; protein = ""; carbs = ""; fat = ""
        message = nil
        hideKeyboard()
    }
}
