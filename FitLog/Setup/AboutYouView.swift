import SwiftUI

/// Setup’s first screen: sex, age, height, weight and daily life, with the eligibility check.
struct AboutYouView: View {
    let notice: String?
    let onContinue: (AboutYou) -> Void
    @State private var sex: Sex?
    @State private var age: Double?
    @State private var height: Double?
    @State private var weight: Double?
    @State private var dailyLife: DailyLife?
    /// Only used for the check. Never saved.
    @State private var pregnant = false

    init(about: AboutYou?, weightHint: Double?, notice: String?, onContinue: @escaping (AboutYou) -> Void) {
        self.notice = notice
        self.onContinue = onContinue
        _sex = State(initialValue: about?.sex)
        _age = State(initialValue: about.map { Double($0.age) })
        _height = State(initialValue: about?.heightCm)
        _weight = State(initialValue: SetupFlowRules.prefillWeight(hint: weightHint, draft: about))
        _dailyLife = State(initialValue: about?.dailyLife)
    }

    var body: some View {
        let answers = SetupFlowRules.about(sex: sex, age: age, heightCm: height, weightKg: weight, dailyLife: dailyLife)
        let problem = answers.flatMap { SetupFlowRules.problem($0, pregnant: pregnant) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let notice {
                    NoticeView(text: notice, tab: .progress)
                }
                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Sex")
                    Picker("Sex", selection: $sex) {
                        Text("Male").tag(Sex?.some(.male))
                        Text("Female").tag(Sex?.some(.female))
                    }
                    .pickerStyle(.segmented)
                    QuestionCaption("The calorie formula uses this.")
                }
                .card()

                VStack(spacing: 12) {
                    numberRow("Age", initial: age, decimal: false) { age = $0 }
                    numberRow("Height (cm)", initial: height, decimal: true) { height = $0 }
                    numberRow("Weight (kg)", initial: weight, decimal: true) { weight = $0 }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Daily life")
                    ChipRows(DailyLife.allCases, columns: 2) { life in
                        OptionChip(title: label(life), subtitle: nil, selected: dailyLife == life, tab: .progress) {
                            dailyLife = life
                        }
                    }
                }
                .card()

                if sex == .female {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Pregnant or breastfeeding", isOn: $pregnant)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text.color)
                            .tint(TabTheme.progress.accent.color)
                        QuestionCaption("Only used to check FitLog is right for you. Not saved.")
                    }
                    .card()
                }

                if let problem {
                    NoticeView(text: problem.message, tab: .progress)
                }
                SetupButton("Continue", enabled: answers != nil && problem == nil) {
                    if let answers { onContinue(answers) }
                }
            }
            .padding(14)
        }
    }

    private func numberRow(_ label: String, initial: Double?, decimal: Bool,
                           commit: @escaping (Double?) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.text.color)
            Spacer(minLength: 8)
            NumberField(label, initial: initial, decimal: decimal, commit: commit)
                .frame(width: 112)
        }
    }

    private func label(_ life: DailyLife) -> String {
        switch life {
        case .sitting: return "Mostly sitting"
        case .someOnFeet: return "On your feet some of the day"
        case .mostlyOnFeet: return "On your feet most of the day"
        case .physicalWork: return "Physical work"
        }
    }
}
