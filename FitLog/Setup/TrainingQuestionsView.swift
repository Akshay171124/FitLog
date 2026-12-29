import SwiftUI

/// Setup’s training questions: days and weekdays, minutes, equipment, experience and sore spots.
/// Change training on the Account plan sheet shows it too, with its own button title and caption.
struct TrainingQuestionsView: View {
    let buttonTitle: String
    /// Small text above the button; nil in setup.
    let caption: String?
    let onContinue: (TrainingAnswers) -> Void
    @State private var training: TrainingAnswers

    /// A new draft starts at 3 days, 60 minutes, a basic gym and new to lifting.
    init(training: TrainingAnswers?, buttonTitle: String = "Continue", caption: String? = nil,
         onContinue: @escaping (TrainingAnswers) -> Void) {
        self.buttonTitle = buttonTitle
        self.caption = caption
        self.onContinue = onContinue
        _training = State(initialValue: training ?? .defaults)
    }

    var body: some View {
        let daysRight = training.weekdays.count == training.days
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Days a week")
                    ChipRows([2, 3, 4, 5], columns: 4) { n in
                        OptionChip(title: "\(n)", subtitle: nil, selected: training.days == n, tab: .progress) {
                            setDays(n)
                        }
                    }
                    QuestionTitle("Which days")
                        .padding(.top, 6)
                    ChipRows(Array(1...7), columns: 4) { day in
                        OptionChip(title: weekdayName(day), subtitle: nil,
                                   selected: training.weekdays.contains(day), tab: .progress) {
                            training.weekdays = SetupFlowRules.toggled(training.weekdays, day, in: Array(1...7))
                        }
                    }
                    if !daysRight {
                        Text("Pick \(training.days) days.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.over.color)
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Minutes a workout")
                    ChipRows([45, 60, 75], columns: 3) { m in
                        OptionChip(title: "\(m)", subtitle: nil, selected: training.minutes == m, tab: .progress) {
                            training.minutes = m
                        }
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Equipment")
                    ChipRows(Equipment.allCases, columns: 2) { e in
                        OptionChip(title: label(e).title, subtitle: label(e).subtitle,
                                   selected: training.equipment == e, tab: .progress) {
                            training.equipment = e
                        }
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Experience")
                    ChipRows(Experience.allCases, columns: 2) { x in
                        OptionChip(title: label(x), subtitle: nil, selected: training.experience == x, tab: .progress) {
                            training.experience = x
                        }
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Sore spots")
                    ChipRows(SoreSpot.allCases, columns: 2) { s in
                        OptionChip(title: label(s), subtitle: nil,
                                   selected: training.soreSpots.contains(s), tab: .progress) {
                            training.soreSpots = SetupFlowRules.toggled(training.soreSpots, s, in: SoreSpot.allCases)
                        }
                    }
                }
                .card()

                if let caption {
                    QuestionCaption(caption)
                        .padding(.horizontal, 2)
                }

                SetupButton(buttonTitle, enabled: daysRight) {
                    if daysRight { onContinue(training) }
                }
            }
            .padding(14)
        }
    }

    /// A new number of days starts again from that number’s default weekdays.
    private func setDays(_ n: Int) {
        guard n != training.days else { return }
        training.days = n
        training.weekdays = TrainingAnswers.defaultWeekdays(n)
    }

    /// Weekdays run 1 (Monday) to 7 (Sunday).
    private func weekdayName(_ day: Int) -> String {
        switch day {
        case 1: return "Mon"
        case 2: return "Tue"
        case 3: return "Wed"
        case 4: return "Thu"
        case 5: return "Fri"
        case 6: return "Sat"
        default: return "Sun"
        }
    }

    private func label(_ e: Equipment) -> (title: String, subtitle: String?) {
        switch e {
        case .fullGym: return ("Full gym", "Barbells, machines and more")
        case .basicGym: return ("Basic gym", "Dumbbells, cables, common machines")
        case .home: return ("Home", "Dumbbells and a bench or sturdy chair")
        case .bodyweight: return ("Bodyweight only", nil)
        }
    }

    private func label(_ x: Experience) -> String {
        switch x {
        case .new: return "New to lifting"
        case .experienced: return "Lifted regularly for 6 months or more"
        }
    }

    private func label(_ s: SoreSpot) -> String {
        switch s {
        case .knees: return "Knees"
        case .lowerBack: return "Lower back"
        case .shoulders: return "Shoulders"
        case .wrists: return "Wrists"
        }
    }
}
