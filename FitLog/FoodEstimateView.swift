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

    private enum Phase: Equatable {
        case idle
        case running
        case done(String)
        case failed
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var phase: Phase = .idle
    @State private var task: Task<Void, Never>? = nil

    /// With no estimator (older phone, Apple Intelligence off) this shows only the field.
    init(text: String, estimator: (any FoodEstimator)?, onEstimate: @escaping (Macros) -> Void,
         @ViewBuilder field: () -> Field) {
        self.text = text
        self.estimator = estimator
        self.onEstimate = onEstimate
        self.field = field()
    }

    private var canEstimate: Bool {
        phase != .running && !FoodEstimateRules.cleanText(text).isEmpty
    }

    var body: some View {
        if let estimator {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    field
                    button(estimator)
                }
                lines
            }
            .onChange(of: text) { _, _ in
                if phase != .running { phase = .idle }
            }
            .onDisappear {
                task?.cancel()
            }
        } else {
            field
        }
    }

    private func button(_ estimator: any FoodEstimator) -> some View {
        Button {
            start(estimator)
        } label: {
            HStack(spacing: 6) {
                if phase == .running {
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
            .opacity(canEstimate || phase == .running ? 1 : 0.5)
            .fixedSize()
        }
        .buttonStyle(.plain)
        .disabled(!canEstimate)
        .accessibilityLabel("Estimate calories with AI")
        .accessibilityValue(phase == .running ? "Estimating" : "")
    }

    @ViewBuilder
    private var lines: some View {
        switch phase {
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

    private func start(_ estimator: any FoodEstimator) {
        let current = text
        phase = .running
        hideKeyboard()
        task = Task {
            switch await EstimateFlow.run(current, with: estimator, apply: onEstimate) {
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
            apply(estimate.totals)
            return .done(estimate)
        } catch is CancellationError {
            return .dropped
        } catch {
            return Task.isCancelled ? .dropped : .failed
        }
    }
}
