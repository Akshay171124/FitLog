import SwiftUI

/// Adjust numbers: the plan numbers, typed in. The review screen and the Account plan sheet open it.
/// The start date passes through unchanged.
struct PlanNumbersView: View {
    /// The rows shown. A field left out keeps the value it opened with.
    let fields: [PlanField]
    let onSave: (PlanNumbers) async -> Void
    let onCancel: (() -> Void)?
    @State private var numbers: PlanNumbers
    @State private var entered: [PlanField: Double?] = [:]
    @State private var saving = false

    init(numbers: PlanNumbers, fields: [PlanField] = PlanField.allCases, onCancel: (() -> Void)? = nil,
         onSave: @escaping (PlanNumbers) async -> Void) {
        self.fields = fields
        self.onSave = onSave
        self.onCancel = onCancel
        _numbers = State(initialValue: numbers)
    }

    var body: some View {
        NavigationStack {
            form
                .navigationTitle("Adjust your plan")
                .navigationBarTitleDisplayMode(.large)
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 12) {
                    ForEach(fields, id: \.self) { field in
                        row(field)
                    }
                }
                .card()
                Button { save() } label: {
                    Text(saving ? "Saving…" : "Save")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(TabTheme.progress.onHeader.color)
                        .background(RoundedRectangle(cornerRadius: 14).fill(TabTheme.progress.headerGradient))
                }
                .buttonStyle(.plain)
                .disabled(saving)
                if let onCancel {
                    Button("Cancel", action: onCancel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TabTheme.progress.accentText.color)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(saving)
                }
            }
            .padding(14)
            .disabled(saving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.color.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }
            }
        }
    }

    private func row(_ field: PlanField) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(field.label)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text.color)
                Text(field.unit)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText.color)
            }
            Spacer(minLength: 8)
            NumberField(field.label, initial: numbers[field], commit: { entered[field] = .some($0) })
                .frame(width: 96)
        }
    }

    private func save() {
        var result = numbers
        for field in PlanField.allCases {
            // A box left empty or unreadable keeps the value it opened with.
            let typed = entered[field] ?? nil
            let value = typed ?? numbers[field]
            result[field] = min(max(value, field.range.lowerBound), field.range.upperBound)
        }
        let final = result.sanitized()
        saving = true
        Task {
            await onSave(final)
            saving = false
        }
    }
}
