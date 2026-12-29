import Foundation
@testable import FitLog

/// Made-up people for plan tests. Never real data.
enum People {
    static func about(_ sex: Sex, _ age: Int, _ cm: Double, _ kg: Double, _ life: DailyLife = .sitting) -> AboutYou {
        AboutYou(sex: sex, age: age, heightCm: cm, weightKg: kg, dailyLife: life)
    }
    static func training(days: Int, experience: Experience = .new) -> TrainingAnswers {
        TrainingAnswers(days: days, weekdays: TrainingAnswers.defaultWeekdays(days), minutes: 60,
                        equipment: .basicGym, experience: experience, soreSpots: [])
    }
    static var food: FoodAnswers {
        FoodAnswers(diet: .vegetarianEggs, rules: "", allergies: [.peanuts], otherAllergies: "", dislikes: "okra",
                    cuisines: ["Indian"], otherCuisines: "", place: "Pune, India", kitchen: [.pressureCooker],
                    skill: .comfortable, cookMinutes: 30, budget: .moderate, snack: false, loves: "")
    }
    static func answers(_ a: AboutYou, days: Int, goal: Double, experience: Experience = .new) -> SetupAnswers {
        SetupAnswers(about: a, goalWeight: goal, training: training(days: days, experience: experience), food: food)
    }
    static var a: AboutYou { about(.male, 33, 180, 93) }             // the main example
    static var b: AboutYou { about(.female, 60, 158, 62) }           // target at the 1,200 floor
    static var c: AboutYou { about(.female, 70, 150, 58) }           // too little room above the floor
    static var d: AboutYou { about(.male, 25, 180, 64) }             // BMI under 20
    static var e: AboutYou { about(.male, 25, 180, 72) }             // BMI 23 or less
    static var f: AboutYou { about(.female, 60, 160, 80) }           // protein ceiling
    static var g: AboutYou { about(.female, 45, 160, 75) }           // 75% of maintenance
    static var h: AboutYou { about(.male, 18, 220, 250, .physicalWork) } // extreme but valid
    static func planA(start: String = "2027-01-04") -> PersonalPlan {
        PlanRules.makePlan(answers(a, days: 4, goal: 80), startKey: start)
    }
    static func planB(start: String = "2027-01-04") -> PersonalPlan {
        PlanRules.makePlan(answers(b, days: 2, goal: 57), startKey: start)
    }
    static func legacy(start: String = "2027-01-04") -> PersonalPlan {
        var n = PlanNumbers.placeholders
        n.startKey = start
        return .legacy(n)
    }
}
