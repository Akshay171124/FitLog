import SwiftUI

/// Setup’s goal screen: the goal weight, with the pace, plan length and end date it gives.
struct GoalView: View {
    let about: AboutYou
    let trainingDays: Int
    let startKey: String
    let onContinue: (Double) -> Void
    @State private var goal: Double?
    /// Bumped when "Use … kg" sets the goal, so the box shows the new value.
    @State private var fieldRevision = 0

    init(about: AboutYou, goal: Double?, trainingDays: Int, startKey: String,
         onContinue: @escaping (Double) -> Void) {
        self.about = about
        self.trainingDays = trainingDays
        self.startKey = startKey
        self.onContinue = onContinue
        _goal = State(initialValue: SetupFlowRules.initialGoal(goal, about: about))
    }

    var body: some View {
        let preview = GoalPreview(about: about, goal: goal, trainingDays: trainingDays, startKey: startKey)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        QuestionTitle("Goal weight")
                        Spacer(minLength: 8)
                        NumberField("Goal weight", initial: goal) { goal = $0 }
                            .frame(width: 112)
                            .id(fieldRevision)
                    }
                    QuestionCaption("A healthy target for your height. You can change it.")
                    if preview.inRange {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("About \(fmt2(preview.pace)) kg a week")
                            Text("\(preview.weeks) weeks, done by \(DayKit.longDate(preview.endKey))")
                        }
                        .font(.subheadline)
                        .foregroundStyle(Theme.text.color)
                        .padding(.top, 4)
                    } else {
                        Text("Pick a goal from \(fmt1(preview.range.lowerBound)) to \(fmt1(preview.range.upperBound)) kg.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.over.color)
                            .padding(.top, 4)
                    }
                }
                .card()

                if preview.inRange && preview.tooFar {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("That’s more than a year away. In 52 weeks you can reach \(fmt1(preview.reachable)) kg.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text.color)
                            .fixedSize(horizontal: false, vertical: true)
                        if preview.range.contains(preview.reachable) {
                            Button("Use \(fmt1(preview.reachable)) kg") {
                                goal = preview.reachable
                                fieldRevision += 1
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TabTheme.progress.accentText.color)
                        }
                    }
                    .card()
                }

                SetupButton("Continue", enabled: preview.inRange) {
                    if let goal, preview.inRange { onContinue(goal) }
                }
            }
            .padding(14)
        }
    }
}
