import Foundation
import os

/// One stored day: its JSON text and the two times that order edits.
nonisolated struct DayRecord: Equatable, Sendable {
    let key: String
    let json: String
    let editedAt: Date
    let savedAt: Date?
}

nonisolated struct DayBatch: Equatable, Sendable {
    let records: [DayRecord]
    let readTime: Date?
}

nonisolated struct DayUpload: Equatable, Sendable {
    let key: String
    let json: String
    let editedAt: Date
}

nonisolated struct RemoteProfile: Codable, Equatable, Sendable {
    var plan: PlanNumbers
    var setup: PlanSetup? = nil
    var training: TrainingPlan? = nil
    var meals: MealPlan? = nil
    var updatedAt: Date

    var personalPlan: PersonalPlan { PersonalPlan(numbers: plan, setup: setup, training: training, meals: meals) }
}

nonisolated extension RemoteProfile {
    private enum CodingKeys: String, CodingKey { case plan, setup, training, meals, updatedAt }

    /// `plan` and `updatedAt` are strict. A `setup` or `training` that isn't a readable object is dropped,
    /// never fatal, so a damaged copy can't hide the account's plan numbers.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plan = try c.decode(PlanNumbers.self, forKey: .plan)
        setup = c.lenient(.setup)
        training = c.lenient(.training)
        meals = c.lenient(.meals)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }
}

nonisolated enum RemoteError: Error, Equatable, Sendable {
    case offline
    case denied
    case sessionRejected
    case server(Int)
}

nonisolated protocol RemoteStore: Sendable {
    func fetchProfile() async throws -> RemoteProfile?
    func saveProfile(_ p: RemoteProfile) async throws
    func fetchDays(since: Date?) async throws -> DayBatch
    func saveDays(_ days: [DayUpload]) async throws
    func deleteEverything() async throws
}

/// Firestore through its documented REST API. No SDK.
nonisolated struct FirestoreClient: RemoteStore {
    let config: AppConfig
    let uid: String
    let transport: HTTPTransport
    let tokens: IDTokenSource

    private static let batchSize = 500

    // MARK: Names and URLs

    private var documentsName: String { "projects/\(config.projectID)/databases/(default)/documents" }
    private var userName: String { "\(documentsName)/users/\(uid)" }

    private func url(_ suffix: String) throws -> URL {
        guard let url = URL(string: "https://firestore.googleapis.com/v1/\(documentsName)\(suffix)") else {
            throw RemoteError.server(0)
        }
        return url
    }

    // MARK: Sending

    private func token() async throws -> String {
        do {
            return try await tokens.idToken()
        } catch AuthError.sessionRejected {
            throw RemoteError.sessionRejected
        } catch AuthError.offline {
            throw RemoteError.offline
        } catch is AuthError {
            throw RemoteError.server(0)
        }
    }

    private func attempt(_ make: (String) -> URLRequest) async throws -> HTTPReply {
        var request = make(try await token())
        request.setValue(config.bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        do {
            return try await transport.send(request)
        } catch NetError.offline {
            throw RemoteError.offline
        }
    }

    /// Sends the request with a bearer token, retrying once with a fresh token after a 401.
    /// Returns the reply for any 2xx, and for 404 when `notFoundIsOK`.
    private func perform(notFoundIsOK: Bool = false, _ make: (String) -> URLRequest) async throws -> HTTPReply {
        var reply = try await attempt(make)
        if reply.status == 401 {
            await tokens.invalidate()
            reply = try await attempt(make)
        }
        switch reply.status {
        case 200..<300: return reply
        case 404 where notFoundIsOK: return reply
        case 403: throw RemoteError.denied
        default: throw RemoteError.server(reply.status)
        }
    }

    private func post(_ suffix: String, _ body: [String: Any]) async throws -> HTTPReply {
        let url = try url(suffix)
        let data = try JSONSerialization.data(withJSONObject: body)
        return try await perform { .json(url, data, headers: ["Authorization": "Bearer \($0)"]) }
    }

    private func object(_ data: Data) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RemoteError.server(0)
        }
        return object
    }

    // MARK: Profile

    func fetchProfile() async throws -> RemoteProfile? {
        let url = try url("/users/\(uid)")
        let reply = try await perform(notFoundIsOK: true) {
            var request = URLRequest(url: url)
            request.setValue("Bearer \($0)", forHTTPHeaderField: "Authorization")
            return request
        }
        if reply.status == 404 { return nil }
        let fields = try object(reply.data)["fields"] as? [String: Any] ?? [:]
        let planFields = ((fields["plan"] as? [String: Any])?["mapValue"] as? [String: Any])?["fields"] as? [String: Any] ?? [:]
        func number(_ field: PlanField) -> Double {
            let value = planFields[field.rawValue] as? [String: Any]
            if let d = value?["doubleValue"] as? Double { return d }
            if let s = value?["integerValue"] as? String, let d = Double(s) { return d }
            return .nan
        }
        let plan = PlanNumbers(
            startKey: (planFields["startKey"] as? [String: Any])?["stringValue"] as? String ?? "",
            kcal: number(.kcal), protein: number(.protein), carbs: number(.carbs), fat: number(.fat),
            goalWeight: number(.goalWeight), dietBreakKcal: number(.dietBreakKcal),
            reducedKcal: number(.reducedKcal), reducedKcalWeight: number(.reducedKcalWeight)).sanitized()
        guard let stamp = (fields["updatedAt"] as? [String: Any])?["timestampValue"] as? String,
              let updatedAt = RFC3339.date(stamp) else { throw RemoteError.server(0) }
        var setup: PlanSetup?
        if let text = (fields["setupJson"] as? [String: Any])?["stringValue"] as? String {
            setup = try? JSONDecoder().decode(PlanSetup.self, from: Data(text.utf8))
            if setup == nil {
                // Never the content: it holds the person's answers.
                Logger(subsystem: "FitLog", category: "Sync").error("The account's setup answers could not be read")
            }
        }
        var training: TrainingPlan?
        if let text = (fields["trainingJson"] as? [String: Any])?["stringValue"] as? String {
            training = try? JSONDecoder().decode(TrainingPlan.self, from: Data(text.utf8))
            if training == nil {
                // Never the content: it holds the person's answers.
                Logger(subsystem: "FitLog", category: "Sync").error("The account's training could not be read")
            }
        }
        var meals: MealPlan?
        if let text = (fields["mealsJson"] as? [String: Any])?["stringValue"] as? String {
            meals = try? JSONDecoder().decode(MealPlan.self, from: Data(text.utf8))
            if meals == nil {
                // Never the content: it holds the person's food answers.
                Logger(subsystem: "FitLog", category: "Sync").error("The account’s meals could not be read")
            }
        }
        return RemoteProfile(plan: plan, setup: setup, training: training, meals: meals, updatedAt: updatedAt)
    }

    func saveProfile(_ p: RemoteProfile) async throws {
        var plan: [String: Any] = ["startKey": ["stringValue": p.plan.startKey]]
        for field in PlanField.allCases { plan[field.rawValue] = ["doubleValue": p.plan[field]] }
        var fields: [String: Any] = [
            "plan": ["mapValue": ["fields": plan]],
            "updatedAt": ["timestampValue": RFC3339.string(p.updatedAt)],
            "schema": ["integerValue": "1"],
        ]
        if let setup = p.setup, let data = try? JSONEncoder().encode(setup) {
            fields["setupJson"] = ["stringValue": String(decoding: data, as: UTF8.self)]
        }
        if let training = p.training, let data = try? JSONEncoder().encode(training) {
            fields["trainingJson"] = ["stringValue": String(decoding: data, as: UTF8.self)]
        }
        if let meals = p.meals, let data = try? JSONEncoder().encode(meals) {
            fields["mealsJson"] = ["stringValue": String(decoding: data, as: UTF8.self)]
        }
        let write: [String: Any] = ["update": ["name": userName, "fields": fields] as [String: Any]]
        _ = try await post(":commit", ["writes": [write]])
    }

    // MARK: Days

    private func query(_ extra: [String: Any]) -> [String: Any] {
        var q: [String: Any] = ["from": [["collectionId": "days"]]]
        for (k, v) in extra { q[k] = v }
        return ["structuredQuery": q]
    }

    /// The elements of a `runQuery` reply.
    private func queryElements(_ body: [String: Any]) async throws -> [[String: Any]] {
        let reply = try await post("/users/\(uid):runQuery", body)
        guard let list = try? JSONSerialization.jsonObject(with: reply.data) as? [[String: Any]] else {
            throw RemoteError.server(0)
        }
        return list
    }

    func fetchDays(since: Date?) async throws -> DayBatch {
        var extra: [String: Any] = [:]
        if let since {
            extra["where"] = ["fieldFilter": [
                "field": ["fieldPath": "savedAt"],
                "op": "GREATER_THAN_OR_EQUAL",
                "value": ["timestampValue": RFC3339.string(since)],
            ] as [String: Any]]
        }
        var records: [DayRecord] = []
        var readTime: Date?
        for element in try await queryElements(query(extra)) {
            if let stamp = element["readTime"] as? String, let t = RFC3339.date(stamp), t > (readTime ?? .distantPast) {
                readTime = t
            }
            guard let doc = element["document"] as? [String: Any],
                  let name = doc["name"] as? String,
                  let key = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any],
                  let json = (fields["log"] as? [String: Any])?["stringValue"] as? String else { continue }
            let edited = ((fields["editedAt"] as? [String: Any])?["timestampValue"] as? String).flatMap(RFC3339.date)
            let saved = ((fields["savedAt"] as? [String: Any])?["timestampValue"] as? String).flatMap(RFC3339.date)
            records.append(DayRecord(key: key, json: json, editedAt: edited ?? .distantPast, savedAt: saved))
        }
        return DayBatch(records: records, readTime: readTime)
    }

    func saveDays(_ days: [DayUpload]) async throws {
        for start in stride(from: 0, to: days.count, by: Self.batchSize) {
            let writes: [[String: Any]] = days[start..<min(start + Self.batchSize, days.count)].map { day in
                [
                    "update": [
                        "name": "\(userName)/days/\(day.key)",
                        "fields": [
                            "log": ["stringValue": day.json],
                            "editedAt": ["timestampValue": RFC3339.string(day.editedAt)],
                            "schema": ["integerValue": "1"],
                        ] as [String: Any],
                    ] as [String: Any],
                    "updateTransforms": [["fieldPath": "savedAt", "setToServerValue": "REQUEST_TIME"]],
                ]
            }
            _ = try await post(":commit", ["writes": writes])
        }
    }

    func deleteEverything() async throws {
        let select: [String: Any] = ["fields": [["fieldPath": "__name__"]]]
        let names = try await queryElements(query(["select": select])).compactMap {
            ($0["document"] as? [String: Any])?["name"] as? String
        }
        for start in stride(from: 0, to: names.count, by: Self.batchSize) {
            let writes = names[start..<min(start + Self.batchSize, names.count)].map { ["delete": $0] }
            _ = try await post(":commit", ["writes": writes])
        }
        _ = try await post(":commit", ["writes": [["delete": userName]]])
    }
}
