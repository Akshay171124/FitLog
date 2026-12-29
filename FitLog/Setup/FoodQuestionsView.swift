import SwiftUI

/// Setup’s food questions. They’re saved for the meal writer that comes later; the targets don’t use them.
struct FoodQuestionsView: View {
    let onContinue: (FoodAnswers) -> Void
    let buttonTitle: String
    let caption: String?
    /// Change food only: shows "Forget the meals I turned down" above the button.
    let forgetReasons: Binding<Bool>?
    @State private var food: FoodAnswers

    static let cuisines = ["Indian", "Chinese", "Italian", "Mexican", "Middle Eastern", "Thai", "Japanese", "Korean",
                           "Mediterranean", "American"]

    /// A new draft starts at comfortable, 30 minutes, a moderate budget and 3 meals, with no diet picked.
    init(food: FoodAnswers?, buttonTitle: String = "Continue", caption: String? = nil,
         forgetReasons: Binding<Bool>? = nil, onContinue: @escaping (FoodAnswers) -> Void) {
        self.onContinue = onContinue
        self.buttonTitle = buttonTitle
        self.caption = caption
        self.forgetReasons = forgetReasons
        _food = State(initialValue: food ?? SetupFlowRules.newFood)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Diet")
                    ChipRows(Diet.allCases, columns: 2) { d in
                        OptionChip(title: label(d), subtitle: nil, selected: food.diet == d, tab: .progress) {
                            food.diet = d
                        }
                    }
                    QuestionTitle("Other food rules")
                        .padding(.top, 6)
                    textField("For example halal, kosher, Jain, no beef", food.rules) { food.rules = $0 }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Allergies and intolerances")
                    ChipRows(Allergy.allCases, columns: 2) { a in
                        OptionChip(title: label(a), subtitle: nil, selected: food.allergies.contains(a), tab: .progress) {
                            food.allergies = SetupFlowRules.toggled(food.allergies, a, in: Allergy.allCases)
                        }
                    }
                    textField("Anything else", food.otherAllergies) { food.otherAllergies = $0 }
                    QuestionTitle("Dislikes")
                        .padding(.top, 6)
                    textField("", food.dislikes) { food.dislikes = $0 }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Cuisines you like")
                    ChipRows(Self.cuisines, columns: 2) { c in
                        OptionChip(title: c, subtitle: nil, selected: food.cuisines.contains(c), tab: .progress) {
                            food.cuisines = SetupFlowRules.toggled(food.cuisines, c, in: Self.cuisines)
                        }
                    }
                    textField("Others", food.otherCuisines) { food.otherCuisines = $0 }
                    QuestionTitle("Where you live")
                        .padding(.top, 6)
                    textField("City, country", food.place) { food.place = $0 }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Kitchen")
                    ChipRows(Appliance.allCases, columns: 2) { a in
                        OptionChip(title: label(a), subtitle: nil, selected: food.kitchen.contains(a), tab: .progress) {
                            food.kitchen = SetupFlowRules.toggled(food.kitchen, a, in: Appliance.allCases)
                        }
                    }
                    QuestionTitle("Cooking skill")
                        .padding(.top, 6)
                    ChipRows(CookingSkill.allCases, columns: 2) { s in
                        OptionChip(title: label(s), subtitle: nil, selected: food.skill == s, tab: .progress) {
                            food.skill = s
                        }
                    }
                    QuestionTitle("Cooking time per meal")
                        .padding(.top, 6)
                    ChipRows([15, 30, 45, nil] as [Int?], columns: 2) { m in
                        OptionChip(title: m.map { "\($0) min" } ?? "No limit", subtitle: nil,
                                   selected: food.cookMinutes == m, tab: .progress) {
                            food.cookMinutes = m
                        }
                    }
                    QuestionTitle("Budget")
                        .padding(.top, 6)
                    ChipRows(Budget.allCases, columns: 3) { b in
                        OptionChip(title: label(b), subtitle: nil, selected: food.budget == b, tab: .progress) {
                            food.budget = b
                        }
                    }
                    QuestionTitle("Meals a day")
                        .padding(.top, 6)
                    ChipRows([false, true], columns: 2) { snack in
                        OptionChip(title: snack ? "3 meals and a snack" : "3 meals", subtitle: nil,
                                   selected: food.snack == snack, tab: .progress) {
                            food.snack = snack
                        }
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    QuestionTitle("Foods you love (optional)")
                    textField("", food.loves) { food.loves = $0 }
                }
                .card()

                NoticeView(text: "Your food answers go to Google’s Gemini to write your meals. On its free tier, Google may use them to improve its products.",
                           tab: .progress)

                if food.diet == nil {
                    Text("Pick a diet to continue.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText.color)
                }
                if let caption {
                    QuestionCaption(caption)
                        .padding(.horizontal, 2)
                }
                if let forgetReasons {
                    Toggle("Forget the meals I turned down", isOn: forgetReasons)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text.color)
                        .tint(TabTheme.progress.accent.color)
                }
                SetupButton(buttonTitle, enabled: food.diet != nil) {
                    if food.diet != nil { onContinue(food.cleaned()) }
                }
            }
            .padding(14)
        }
    }

    /// A free-text answer, committed trimmed and at most 200 characters.
    private func textField(_ placeholder: String, _ initial: String, commit: @escaping (String) -> Void) -> some View {
        TextInput(placeholder, initial: initial, limit: 200) { commit(clampText($0)) }
    }

    private func label(_ d: Diet) -> String {
        switch d {
        case .vegetarianNoEggs: return "Vegetarian, no eggs"
        case .vegetarianEggs: return "Vegetarian, eggs are fine"
        case .vegan: return "Vegan"
        case .pescatarian: return "Pescatarian"
        case .meat: return "Eats meat"
        }
    }

    private func label(_ a: Allergy) -> String {
        switch a {
        case .peanuts: return "Peanuts"
        case .treeNuts: return "Tree nuts"
        case .milk: return "Milk or lactose"
        case .eggs: return "Eggs"
        case .gluten: return "Gluten (celiac)"
        case .soy: return "Soy"
        case .fish: return "Fish"
        case .shellfish: return "Shellfish"
        case .sesame: return "Sesame"
        }
    }

    private func label(_ a: Appliance) -> String {
        switch a {
        case .pressureCooker: return "Pressure cooker"
        case .oven: return "Oven"
        case .microwave: return "Microwave"
        case .blender: return "Blender"
        case .airFryer: return "Air fryer"
        }
    }

    private func label(_ s: CookingSkill) -> String {
        switch s {
        case .beginner: return "Beginner"
        case .comfortable: return "Comfortable"
        case .confident: return "Confident"
        }
    }

    private func label(_ b: Budget) -> String {
        switch b {
        case .tight: return "Tight"
        case .moderate: return "Moderate"
        case .noLimit: return "No limit"
        }
    }
}
