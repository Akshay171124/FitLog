import SwiftUI

/// A typed-food field with an "Estimate" button beside it. The button asks the
/// on-device model, then hands the totals to the parent, which writes them the
/// way typing would. The item list and note live only here and are never saved.
///
/// The button sits on the field's row on purpose: iOS scrolls a focused field
/// clear of the keyboard, but the keyboard's toolbar (with "Done") is a
/// full-width, see-through band just above it that swallows taps. A button
/// under the field ends up behind that band.
struct EstimateControl<Field: View>: View {
    let text: String
    let estimator: (any FoodEstimator)?
    let onEstimate: (Macros) -> Void
    let field: Field

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var run = EstimateRun()

    /// With no estimator (older phone, Apple Intelligence off) this shows only the field.
    init(text: String, estimator: (any FoodEstimator)?, onEstimate: @escaping (Macros) -> Void,
         @ViewBuilder field: () -> Field) {
        self.text = text
        self.estimator = estimator
        self.onEstimate = onEstimate
        self.field = field()
    }

    private var canEstimate: Bool {
        run.phase != .running && !FoodEstimateRules.cleanText(text).isEmpty
    }

    var body: some View {
        // One layout with or without an estimator, so the field keeps its
        // identity when the estimator turns up on first appear.
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                field
                if let estimator {
                    button(estimator)
                }
            }
            lines
        }
        .onChange(of: text) { _, newValue in
            run.textChanged(to: newValue)
        }
        .onDisappear {
            run.leave()
        }
    }

    private func button(_ estimator: any FoodEstimator) -> some View {
        Button {
            run.start(text, with: estimator, apply: onEstimate)
            hideKeyboard()
        } label: {
            HStack(spacing: 6) {
                if run.phase == .running {
                    ProgressView()
                        .controlSize(.small)
                        .tint(TabTheme.food.onHeader.color)
                } else {
                    Image(systemName: "sparkles")
                }
                // At accessibility text sizes the word would squeeze the field to nothing.
                if !dynamicTypeSize.isAccessibilitySize {
                    Text("Estimate")
                }
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(TabTheme.food.onHeader.color)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Capsule().fill(TabTheme.food.accent.color))
            .opacity(canEstimate || run.phase == .running ? 1 : 0.5)
            .fixedSize()
        }
        .buttonStyle(.plain)
        .disabled(!canEstimate)
        .accessibilityLabel("Estimate calories with AI")
        .accessibilityValue(run.phase == .running ? "Estimating" : "")
    }

    @ViewBuilder
    private var lines: some View {
        switch run.phase {
        case .done(let summary):
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            Text("AI estimate. Check it and change anything that looks off.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
        case .failed:
            Text("Couldn’t estimate this one. Try rewording it, or type the numbers in.")
                .font(.caption)
                .foregroundStyle(Theme.over.color)
                .fixedSize(horizontal: false, vertical: true)
        case .idle, .running:
            EmptyView()
        }
    }
}

/// The Estimate button's state: whether an estimate is running and what the
/// item list says. Outside the view so it can be tested.
@MainActor
final class EstimateRun: ObservableObject {
    enum Phase: Equatable {
        case idle
        case running
        /// The item list, "Roti, 2 medium · Dal, 1 cup".
        case done(String)
        case failed
    }

    @Published private(set) var phase: Phase = .idle
    private var task: Task<Void, Never>? = nil

    /// Does nothing while an estimate is running (a double tap lands before the button greys out).
    func start(_ text: String, with estimator: any FoodEstimator, apply: @escaping (Macros) -> Void) {
        guard phase != .running else { return }
        phase = .running
        task = Task {
            let outcome = await EstimateFlow.run(text, with: estimator, apply: apply)
            // Whoever cancelled this run already set the phase; a newer run may own it now.
            guard !Task.isCancelled else { return }
            switch outcome {
            case .done(let estimate):
                phase = .done(estimate.summary)
                AccessibilityNotification.Announcement("Estimated \(fmt(estimate.totals.kcal)) calories").post()
            case .failed:
                phase = .failed
            case .dropped:
                phase = .idle
            }
        }
    }

    /// Typing clears the item list; a running estimate carries on unless the
    /// text was cleared ("Add extra" empties the form), which stops it.
    func textChanged(to text: String) {
        if phase != .running {
            phase = .idle
        } else if FoodEstimateRules.cleanText(text).isEmpty {
            stop()
        }
    }

    private func stop() {
        task?.cancel()
        task = nil
        phase = .idle
    }

    /// The control went off screen (another tab, or the extra form folded away):
    /// stop any estimate and forget the item list.
    func leave() {
        stop()
    }
}

/// How one estimate run ends.
enum EstimateOutcome: Equatable {
    /// The totals were handed to the parent.
    case done(FoodEstimate)
    case failed
    /// The caller left (task cancelled); nothing was handed over.
    case dropped
}

/// Runs an estimate and hands the totals over. Outside the view so it can be tested.
@MainActor
enum EstimateFlow {
    static func run(_ text: String, with estimator: any FoodEstimator, apply: (Macros) -> Void) async -> EstimateOutcome {
        do {
            let estimate = try await estimator.estimate(text)
            // The model can finish just as the user leaves; never write numbers they didn't see.
            guard !Task.isCancelled else { return .dropped }
            // Any estimator's numbers pass this gate; the extras form turns them into Int.
            guard FoodEstimateRules.withinLimits(estimate.totals) else { return .failed }
            apply(estimate.totals)
            return .done(estimate)
        } catch is CancellationError {
            return .dropped
        } catch {
            return Task.isCancelled ? .dropped : .failed
        }
    }
}
