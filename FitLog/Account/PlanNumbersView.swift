import SwiftUI

/// The plan start and the eight plan numbers. A new account sees it full screen and picks a start date;
/// the account sheet opens it again to change the numbers.
struct PlanNumbersView: View {
    let isNew: Bool
    let startChoices: [String]
    /// The rows shown. A field left out keeps the value it opened with.
    let fields: [PlanField]
    let onSave: (PlanNumbers) async -> Void
    let onCancel: (() -> Void)?
    @State private var numbers: PlanNumbers
    @State private var entered: [PlanField: Double?] = [:]
    @State private var saving = false

    init(draft: PlanDraft, fields: [PlanField] = PlanField.allCases, onCancel: (() -> Void)? = nil,
         onSave: @escaping (PlanNumbers) async -> Void) {
        self.isNew = draft.isNew
        self.startChoices = draft.startChoices
        self.fields = fields
        self.onSave = onSave
        self.onCancel = onCancel
        _numbers = State(initialValue: draft.numbers)
    }

    var body: some View {
        NavigationStack {
            form
                .navigationTitle(isNew ? "Your plan" : "Adjust your plan")
                .navigationBarTitleDisplayMode(.large)
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                startCard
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

    @ViewBuilder
    private var startCard: some View {
        HStack {
            if isNew && !startChoices.isEmpty {
                Text("Start date")
                    .foregroundStyle(Theme.text.color)
                Spacer()
                Picker("Start date", selection: $numbers.startKey) {
                    ForEach(choices, id: \.self) { key in
                        Text(DayKit.longDate(key)).tag(key)
                    }
                }
                .labelsHidden()
                .tint(TabTheme.progress.accentText.color)
            } else {
                Text("Started \(DayKit.longDate(numbers.startKey))")
                    .foregroundStyle(Theme.text.color)
                Spacer()
            }
        }
        .font(.subheadline)
        .card()
    }

    /// The choices, plus the draft’s own start if it isn’t among them, so the picker always has a match.
    private var choices: [String] {
        startChoices.contains(numbers.startKey) ? startChoices : [numbers.startKey] + startChoices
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
