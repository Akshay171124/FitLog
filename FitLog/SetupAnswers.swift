import Foundation

// MARK: - Choices

nonisolated enum Sex: String, Codable, CaseIterable, Equatable, Sendable { case male, female }

nonisolated enum DailyLife: String, Codable, CaseIterable, Equatable, Sendable {
    case sitting, someOnFeet, mostlyOnFeet, physicalWork

    var level: Int {
        switch self {
        case .sitting: return 0
        case .someOnFeet: return 1
        case .mostlyOnFeet: return 2
        case .physicalWork: return 3
        }
    }
}

nonisolated enum Experience: String, Codable, CaseIterable, Equatable, Sendable { case new, experienced }
nonisolated enum Equipment: String, Codable, CaseIterable, Equatable, Sendable { case fullGym, basicGym, home, bodyweight }
nonisolated enum SoreSpot: String, Codable, CaseIterable, Equatable, Sendable { case knees, lowerBack, shoulders, wrists }
nonisolated enum Diet: String, Codable, CaseIterable, Equatable, Sendable {
    case vegetarianNoEggs, vegetarianEggs, vegan, pescatarian, meat
}
nonisolated enum Allergy: String, Codable, CaseIterable, Equatable, Sendable {
    case peanuts, treeNuts, milk, eggs, gluten, soy, fish, shellfish, sesame
}
nonisolated enum Appliance: String, Codable, CaseIterable, Equatable, Sendable {
    case pressureCooker, oven, microwave, blender, airFryer
}
nonisolated enum CookingSkill: String, Codable, CaseIterable, Equatable, Sendable { case beginner, comfortable, confident }
nonisolated enum Budget: String, Codable, CaseIterable, Equatable, Sendable { case tight, moderate, noLimit }

// MARK: - Lenient decoding

/// One value that decodes to nil instead of throwing, so one bad array element doesn't lose the rest.
nonisolated struct LenientValue<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        value = try? decoder.singleValueContainer().decode(T.self)
    }
}

nonisolated extension KeyedDecodingContainer {
    /// The value, or nil when it's missing, null or the wrong type (an unknown enum raw value counts as wrong).
    func lenient<T: Decodable>(_ key: Key) -> T? {
        try? decodeIfPresent(T.self, forKey: key)
    }

    /// An array that drops elements it can't decode. Missing or wrong type gives an empty array.
    func lenientList<T: Decodable>(_ key: Key) -> [T] {
        let items: [LenientValue<T>]? = lenient(key)
        return (items ?? []).compactMap { $0.value }
    }

    func lenientNumber(_ key: Key, _ range: ClosedRange<Double>, default d: Double) -> Double {
        sane(lenient(key), range) ?? d
    }

    func lenientInt(_ key: Key, _ range: ClosedRange<Int>, default d: Int) -> Int {
        let v: Double? = lenient(key)
        guard let x = sane(v, Double(range.lowerBound)...Double(range.upperBound)) else { return d }
        return Int(x)
    }

    func lenientText(_ key: Key, limit: Int = 200) -> String {
        let s: String? = lenient(key)
        return clampText(s ?? "", limit)
    }
}

nonisolated func clampText(_ s: String, _ limit: Int = 200) -> String {
    String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
}

// MARK: - Answers

nonisolated struct AboutYou: Codable, Equatable, Sendable {
    var sex: Sex
    var age: Int
    var heightCm: Double
    var weightKg: Double
    var dailyLife: DailyLife

    static let defaults = AboutYou(sex: .female, age: 30, heightCm: 170, weightKg: 70, dailyLife: .sitting)
}

nonisolated extension AboutYou {
    enum CodingKeys: String, CodingKey { case sex, age, heightCm, weightKg, dailyLife }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AboutYou.defaults
        self.init(
            sex: c.lenient(.sex) ?? d.sex,
            age: c.lenientInt(.age, 18...80, default: d.age),
            heightCm: c.lenientNumber(.heightCm, 130...220, default: d.heightCm),
            weightKg: c.lenientNumber(.weightKg, 35...250, default: d.weightKg),
            dailyLife: c.lenient(.dailyLife) ?? d.dailyLife)
    }
}

nonisolated struct TrainingAnswers: Codable, Equatable, Sendable {
    var days: Int
    var weekdays: [Int]
    var minutes: Int
    var equipment: Equipment
    var experience: Experience
    var soreSpots: [SoreSpot]

    /// Weekdays run 1 (Monday) to 7 (Sunday).
    static func defaultWeekdays(_ days: Int) -> [Int] {
        switch days {
        case 2: return [1, 4]
        case 4: return [1, 2, 4, 5]
        case 5: return [1, 2, 3, 5, 6]
        default: return [1, 3, 5]
        }
    }

    static let defaults = TrainingAnswers(days: 3, weekdays: defaultWeekdays(3), minutes: 60,
                                          equipment: .basicGym, experience: .new, soreSpots: [])
}

nonisolated extension TrainingAnswers {
    enum CodingKeys: String, CodingKey { case days, weekdays, minutes, equipment, experience, soreSpots }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TrainingAnswers.defaults
        let days = c.lenientInt(.days, 2...5, default: d.days)
        let raw: [Int] = c.lenientList(.weekdays)
        let weekdays = Array(Set(raw.filter { (1...7).contains($0) })).sorted()
        let minutes = c.lenientInt(.minutes, 45...75, default: d.minutes)
        self.init(
            days: days,
            weekdays: weekdays.count == days ? weekdays : TrainingAnswers.defaultWeekdays(days),
            minutes: [45, 60, 75].contains(minutes) ? minutes : d.minutes,
            equipment: c.lenient(.equipment) ?? d.equipment,
            experience: c.lenient(.experience) ?? d.experience,
            soreSpots: c.lenientList(.soreSpots))
    }
}

nonisolated struct FoodAnswers: Codable, Equatable, Sendable {
    var diet: Diet?
    var rules: String
    var allergies: [Allergy]
    var otherAllergies: String
    var dislikes: String
    var cuisines: [String]
    var otherCuisines: String
    var place: String
    var kitchen: [Appliance]
    var skill: CookingSkill
    /// nil means no limit.
    var cookMinutes: Int?
    var budget: Budget
    var snack: Bool
    var loves: String

    static let defaults = FoodAnswers(
        diet: nil, rules: "", allergies: [], otherAllergies: "", dislikes: "", cuisines: [], otherCuisines: "",
        place: "", kitchen: [], skill: .comfortable, cookMinutes: nil, budget: .moderate, snack: false, loves: "")

    /// Every string trimmed and capped at 200 characters.
    func cleaned() -> FoodAnswers {
        var f = self
        f.rules = clampText(rules)
        f.otherAllergies = clampText(otherAllergies)
        f.dislikes = clampText(dislikes)
        f.otherCuisines = clampText(otherCuisines)
        f.place = clampText(place)
        f.loves = clampText(loves)
        f.cuisines = cuisines.prefix(20).map { clampText($0, 40) }
        return f
    }
}

nonisolated extension FoodAnswers {
    enum CodingKeys: String, CodingKey {
        case diet, rules, allergies, otherAllergies, dislikes, cuisines, otherCuisines, place
        case kitchen, skill, cookMinutes, budget, snack, loves
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FoodAnswers.defaults
        var cook: Int?
        if c.contains(.cookMinutes), !((try? c.decodeNil(forKey: .cookMinutes)) ?? false) {
            let v = c.lenientInt(.cookMinutes, 15...45, default: 30)
            cook = [15, 30, 45].contains(v) ? v : 30
        }
        let cuisines: [String] = c.lenientList(.cuisines)
        self.init(
            diet: c.lenient(.diet),
            rules: c.lenientText(.rules),
            allergies: c.lenientList(.allergies),
            otherAllergies: c.lenientText(.otherAllergies),
            dislikes: c.lenientText(.dislikes),
            cuisines: cuisines.prefix(20).map { clampText($0, 40) },
            otherCuisines: c.lenientText(.otherCuisines),
            place: c.lenientText(.place),
            kitchen: c.lenientList(.kitchen),
            skill: c.lenient(.skill) ?? d.skill,
            cookMinutes: cook,
            budget: c.lenient(.budget) ?? d.budget,
            snack: c.lenient(.snack) ?? d.snack,
            loves: c.lenientText(.loves))
    }
}

nonisolated struct SetupAnswers: Codable, Equatable, Sendable {
    var about: AboutYou
    var goalWeight: Double
    var training: TrainingAnswers
    var food: FoodAnswers
}

nonisolated extension SetupAnswers {
    enum CodingKeys: String, CodingKey { case about, goalWeight, training, food }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            about: c.lenient(.about) ?? .defaults,
            goalWeight: c.lenientNumber(.goalWeight, 30...250, default: 69),
            training: c.lenient(.training) ?? .defaults,
            food: c.lenient(.food) ?? .defaults)
    }
}

// MARK: - Timeline and setup

nonisolated struct PlanTimeline: Codable, Equatable, Sendable {
    var startWeight: Double
    /// Kg a week.
    var pace: Double
    var weeks: Int
}

nonisolated extension PlanTimeline {
    enum CodingKeys: String, CodingKey { case startWeight, pace, weeks }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            startWeight: c.lenientNumber(.startWeight, 35...250, default: 70),
            pace: c.lenientNumber(.pace, 0.05...1.5, default: 0.45),
            weeks: c.lenientInt(.weeks, 8...52, default: 26))
    }
}

nonisolated struct PlanSetup: Codable, Equatable, Sendable {
    var version: Int
    var answers: SetupAnswers
    var timeline: PlanTimeline
}

nonisolated extension PlanSetup {
    enum CodingKeys: String, CodingKey { case version, answers, timeline }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let emptyAnswers = SetupAnswers(about: .defaults, goalWeight: 69, training: .defaults, food: .defaults)
        self.init(
            version: c.lenientInt(.version, 1...1_000_000, default: 1),
            answers: c.lenient(.answers) ?? emptyAnswers,
            timeline: c.lenient(.timeline) ?? PlanTimeline(startWeight: 70, pace: 0.45, weeks: 26))
    }
}

// MARK: - Draft

nonisolated enum SetupStep: String, Codable, CaseIterable, Equatable, Sendable { case about, goal, training, food, review }

nonisolated struct SetupDraft: Codable, Equatable, Sendable {
    var step: SetupStep = .about
    var about: AboutYou?
    var goalWeight: Double?
    var training: TrainingAnswers?
    var food: FoodAnswers?
    var startKey: String?

    /// nil unless every part is present and a diet is chosen.
    var answers: SetupAnswers? {
        guard let about, let goalWeight, let training, let food, food.diet != nil else { return nil }
        return SetupAnswers(about: about, goalWeight: goalWeight, training: training, food: food)
    }
}

nonisolated struct SetupStart: Equatable, Sendable {
    var draft: SetupDraft
    let startChoices: [String]
    let defaultStart: String
    let weightHint: Double?
}
