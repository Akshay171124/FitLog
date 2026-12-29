import SwiftUI

/// "Your target changed": rewrite the meals for the new target, or keep them. The Food tab and the plan sheet use it.
struct MealTargetCard: View {
    let theme: TabTheme
    let onRewrite: () async -> Void
    let onKeep: () async -> Void
    @State private var busy = false

    init(theme: TabTheme, onRewrite: @escaping () async -> Void, onKeep: @escaping () async -> Void) {
        self.theme = theme
        self.onRewrite = onRewrite
        self.onKeep = onKeep
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(theme.accent.color).frame(width: 4)
                Text("Your target changed. Rewrite your meals for the new target?")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                button("Rewrite", onRewrite)
                button("Keep", onKeep)
            }
        }
        .card()
    }

    private func button(_ title: String, _ action: @escaping () async -> Void) -> some View {
        Button {
            busy = true
            Task {
                await action()
                busy = false
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(theme.accentText.color)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10).fill(theme.accent.color.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}
