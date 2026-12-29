import SwiftUI

nonisolated enum SetupMode: Equatable, Sendable {
    /// Right after sign-in: About you can sign out.
    case firstPlan
    /// From the Account screen: every screen can cancel.
    case newPlan
}

/// The setup questions and the review screen in one navigation stack, About you at the root.
/// It holds the draft, reports every change through `onDraft`, and hands the plan to `onStart`.
struct SetupFlowView: View {
    let start: SetupStart
    let mode: SetupMode
    let onDraft: (SetupDraft) -> Void
    let onStart: (PersonalPlan) async -> Void
    let onSignOut: ((Bool) async -> SignOutResult)?
    let onCancel: (() -> Void)?
    @State private var draft: SetupDraft
    @State private var path: [SetupStep]
    @State private var signingOut = false
    @State private var confirmUnsent = false
    @State private var signOutFailed = false

    init(start: SetupStart, mode: SetupMode,
         onDraft: @escaping (SetupDraft) -> Void,
         onStart: @escaping (PersonalPlan) async -> Void,
         onSignOut: ((Bool) async -> SignOutResult)? = nil,
         onCancel: (() -> Void)? = nil) {
        self.start = start
        self.mode = mode
        self.onDraft = onDraft
        self.onStart = onStart
        self.onSignOut = onSignOut
        self.onCancel = onCancel
        var draft = start.draft
        if draft.startKey == nil { draft.startKey = start.defaultStart }
        _draft = State(initialValue: draft)
        // The stack opens on the saved screen, with the earlier screens behind it.
        _path = State(initialValue: draft.resumeStep.path)
    }

    var body: some View {
        NavigationStack(path: $path) {
            aboutScreen
                .navigationDestination(for: SetupStep.self) { step in
                    screen(step)
                }
        }
        .tint(TabTheme.progress.tabBarTint.color)
    }

    private var startKey: String { draft.startKey ?? start.defaultStart }

    private var aboutScreen: some View {
        AboutYouView(about: draft.about, weightHint: start.weightHint,
                     notice: signOutFailed ? SignOutText.failed : nil) { about in
            advance(to: .goal) { $0.about = about }
        }
        .modifier(SetupChrome(title: "About you", onCancel: cancel))
        .toolbar {
            if mode == .firstPlan, onSignOut != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    if signingOut {
                        ProgressView()
                    } else {
                        Button("Sign out") { signOut(force: false) }
                    }
                }
            }
        }
        .unsentChangesAlert(isPresented: $confirmUnsent) { signOut(force: true) }
    }

    @ViewBuilder
    private func screen(_ step: SetupStep) -> some View {
        switch step {
        case .about:
            aboutScreen
        case .goal:
            if let about = draft.about {
                GoalView(about: about, goal: draft.goalWeight, trainingDays: draft.training?.days ?? 2,
                         startKey: startKey) { goal in
                    advance(to: .training) { $0.goalWeight = goal }
                }
                .modifier(SetupChrome(title: "Your goal", onCancel: cancel))
            } else {
                missing
            }
        case .training:
            TrainingQuestionsView(training: draft.training) { training in
                advance(to: .food) { $0.training = training }
            }
            .modifier(SetupChrome(title: "Training", onCancel: cancel))
        case .food:
            FoodQuestionsView(food: draft.food) { food in
                advance(to: .review) { $0.food = food }
            }
            .modifier(SetupChrome(title: "Food", onCancel: cancel))
        case .review:
            if let answers = draft.answers {
                PlanReviewView(answers: answers, startKey: startKey, startChoices: start.startChoices, mode: mode,
                               onStartKey: { key in
                                   var d = draft
                                   d.startKey = key
                                   draft = d
                                   onDraft(d)
                               },
                               onStart: onStart)
                .modifier(SetupChrome(title: "Your plan", onCancel: cancel))
            } else {
                missing
            }
        }
    }

    /// Never reached: the path only holds screens whose earlier answers are in the draft.
    private var missing: some View {
        Theme.background.color.ignoresSafeArea()
    }

    private var cancel: (() -> Void)? { mode == .newPlan ? onCancel : nil }

    /// Merges a screen’s answers, moves the draft on, reports it, and shows the next screen.
    private func advance(to next: SetupStep, _ change: (inout SetupDraft) -> Void) {
        var d = draft
        change(&d)
        d.step = next
        draft = d
        onDraft(d)
        path = next.path
    }

    private func signOut(force: Bool) {
        guard let onSignOut else { return }
        signingOut = true
        signOutFailed = false
        Task {
            let result = await onSignOut(force)
            signingOut = false
            switch result {
            case .done: break
            case .unsentChanges: confirmUnsent = true
            case .failed: signOutFailed = true
            }
        }
    }
}

// MARK: Shared pieces of the setup screens

/// A setup screen’s title, background, keyboard Done button and, when set, Cancel.
struct SetupChrome: ViewModifier {
    let title: String
    let onCancel: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.color.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if let onCancel {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Cancel", action: onCancel)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                }
            }
    }
}

/// A question’s title inside a card.
struct QuestionTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Theme.text.color)
    }
}

/// Small grey text under a question.
struct QuestionCaption: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Theme.secondaryText.color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Chips in rows of `columns`, each row as tall as its tallest chip.
struct ChipRows<Item: Hashable, Chip: View>: View {
    let items: [Item]
    let columns: Int
    let chip: (Item) -> Chip

    init(_ items: [Item], columns: Int, @ViewBuilder chip: @escaping (Item) -> Chip) {
        self.items = items
        self.columns = max(1, columns)
        self.chip = chip
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(alignment: .top, spacing: 8) {
                    ForEach(row, id: \.self) { item in
                        chip(item)
                    }
                    ForEach(row.count..<columns, id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var rows: [[Item]] {
        stride(from: 0, to: items.count, by: columns).map { Array(items[$0 ..< min($0 + columns, items.count)]) }
    }
}

/// The full-width button at the bottom of a setup screen.
struct SetupButton: View {
    let title: String
    let enabled: Bool
    let action: () -> Void

    init(_ title: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(TabTheme.progress.onHeader.color)
                .background(RoundedRectangle(cornerRadius: 14).fill(TabTheme.progress.headerGradient))
                .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
