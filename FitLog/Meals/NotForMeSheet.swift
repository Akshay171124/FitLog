import SwiftUI

/// Why a meal isn't wanted. The reason goes to the next meals Gemini writes.
struct NotForMeSheet: View {
    let meal: PlannedMeal
    let slotId: String
    let onDone: () -> Void
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var choice: String?
    @State private var detail = ""
    @State private var saving = false

    static let choices = ["Takes too long", "I don’t like an ingredient", "Too expensive", "Too hard to make", "Other"]

    init(meal: PlannedMeal, slotId: String, onDone: @escaping () -> Void) {
        self.meal = meal
        self.slotId = slotId
        self.onDone = onDone
    }

    private var askPrompt: String? {
        switch choice {
        case "I don’t like an ingredient": return "Which one?"
        case "Other": return "Tell us why"
        default: return nil
        }
    }

    private var trimmed: String { detail.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canReplace: Bool {
        guard let choice, !saving else { return false }
        return choice != "Other" || !trimmed.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("We’ll write a new option for this meal and remember why.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText.color)
                    VStack(spacing: 8) {
                        ForEach(Self.choices, id: \.self) { c in
                            OptionChip(title: c, subtitle: nil, selected: choice == c, tab: .food) { choice = c }
                        }
                    }
                    if let prompt = askPrompt {
                        HStack(spacing: 8) {
                            TextInput(prompt, initial: detail, limit: 200) { detail = $0 }
                            replaceButton
                        }
                    } else {
                        replaceButton
                    }
                }
                .padding(14)
            }
            .background(Theme.background.color.ignoresSafeArea())
            .navigationTitle("Not for me")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
            }
        }
    }

    private var replaceButton: some View {
        Button {
            guard let choice else { return }
            saving = true
            var reason = "\(meal.name): \(choice)"
            if askPrompt != nil, !trimmed.isEmpty { reason += ", \(trimmed)" }
            Task {
                await session.notForMe(slotId: slotId, mealId: meal.id, reason: reason)
                onDone()
            }
        } label: {
            Text(saving ? "Replacing…" : "Replace this meal")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(TabTheme.food.onHeader.color)
                .padding(.horizontal, 12)
                .frame(maxWidth: askPrompt == nil ? .infinity : nil, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10).fill(TabTheme.food.accent.color))
                .opacity(canReplace ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!canReplace)
    }
}
