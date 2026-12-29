import Foundation
import Testing
@testable import FitLog

struct FirestoreTests {
    private let docs = "https://firestore.googleapis.com/v1/projects/test-project/databases/(default)/documents"
    private let names = "projects/test-project/databases/(default)/documents"

    private func client(_ transport: FakeTransport, _ tokens: FakeTokens = FakeTokens(token: "fid")) -> FirestoreClient {
        FirestoreClient(config: testConfig, uid: "u1", transport: transport, tokens: tokens)
    }

    private func dayDoc(_ key: String, log: String?, edited: String, saved: String) -> String {
        let logField = log.map { #""log":{"stringValue":\#(quoted($0))},"# } ?? ""
        return #"{"document":{"name":"\#(names)/users/u1/days/\#(key)","fields":{\#(logField)"editedAt":{"timestampValue":"\#(edited)"},"savedAt":{"timestampValue":"\#(saved)"}}},"readTime":"2026-12-29T00:00:00Z"}"#
    }

    private func quoted(_ s: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data()
        let text = String(data: data, encoding: .utf8) ?? "[\"\"]"
        return String(text.dropFirst().dropLast())
    }

    private func writes(_ r: URLRequest) -> [[String: Any]] { jsonBody(r)["writes"] as? [[String: Any]] ?? [] }

    @Test func partOneProfileJSONDecodesAsALegacyPlan() throws {
        let json = #"{"plan":{"startKey":"2027-01-04","kcal":1800,"protein":120,"carbs":200,"fat":60,"goalWeight":70,"dietBreakKcal":2400,"reducedKcal":1700,"reducedKcalWeight":75},"updatedAt":0}"#
        let p = try JSONDecoder().decode(RemoteProfile.self, from: Data(json.utf8))
        #expect(p.setup == nil)
        #expect(p.personalPlan.isLegacy && p.personalPlan.numbers.kcal == 1800)
    }

    // MARK: Timestamps

    @Test func rfc3339ParsesAnyFraction() throws {
        let base = try #require(RFC3339.date("2026-12-28T10:00:00Z"))
        let ms = try #require(RFC3339.date("2026-12-28T10:00:00.123Z"))
        let us = try #require(RFC3339.date("2026-12-28T10:00:00.123456Z"))
        #expect(abs(ms.timeIntervalSince(base) - 0.123) < 0.001)
        #expect(abs(us.timeIntervalSince(base) - 0.123) < 0.001)
        #expect(RFC3339.date("not a date") == nil)
    }

    @Test func rfc3339RoundTripsToTheMillisecond() throws {
        let d = Date(timeIntervalSince1970: 1_798_452_000.456)
        let s = RFC3339.string(d)
        #expect(s.hasSuffix("Z"))
        #expect(s.contains(".456"))
        let back = try #require(RFC3339.date(s))
        #expect(abs(back.timeIntervalSince(d)) < 0.001)
    }

    // MARK: Fetching days

    @Test func fetchAllDaysQueriesTheDaysCollection() async throws {
        let t = FakeTransport()
        let a = dayDoc("2026-12-28", log: #"{"date":"2026-12-28"}"#, edited: "2026-12-28T10:00:00.5Z", saved: "2026-12-28T10:00:01Z")
        let b = dayDoc("2026-12-29", log: #"{"date":"2026-12-29"}"#, edited: "2026-12-29T10:00:00Z", saved: "2026-12-29T10:00:01Z")
        t.queue(200, "[\(a),\(b),{\"readTime\":\"2026-12-30T00:00:00Z\"}]")
        let batch = try await client(t).fetchDays(since: nil)

        let r = try #require(t.requests.first)
        #expect(r.url?.absoluteString == "\(docs)/users/u1:runQuery")
        #expect(r.value(forHTTPHeaderField: "Authorization") == "Bearer fid")
        #expect(r.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier") == "com.example.fitlog")
        let query = try #require(jsonBody(r)["structuredQuery"] as? [String: Any])
        let from = try #require(query["from"] as? [[String: Any]])
        #expect(from[0]["collectionId"] as? String == "days")
        #expect(query["where"] == nil)

        #expect(batch.records.count == 2)
        #expect(batch.records[0].key == "2026-12-28")
        #expect(batch.records[0].json == #"{"date":"2026-12-28"}"#)
        #expect(batch.records[0].savedAt == RFC3339.date("2026-12-28T10:00:01Z"))
        #expect(batch.records[0].editedAt == RFC3339.date("2026-12-28T10:00:00.5Z"))
        #expect(batch.records[1].key == "2026-12-29")
        #expect(batch.readTime == RFC3339.date("2026-12-30T00:00:00Z"))
    }

    @Test func fetchSinceFiltersOnSavedAt() async throws {
        let t = FakeTransport()
        t.queue(200, #"[{"readTime":"2026-12-30T00:00:00Z"}]"#)
        let since = Date(timeIntervalSince1970: 1_798_452_000)
        let batch = try await client(t).fetchDays(since: since)
        #expect(batch.records.isEmpty)
        let sent = try #require(t.requests.first)
        let query = try #require(jsonBody(sent)["structuredQuery"] as? [String: Any])
        let filter = try #require((query["where"] as? [String: Any])?["fieldFilter"] as? [String: Any])
        #expect((filter["field"] as? [String: Any])?["fieldPath"] as? String == "savedAt")
        #expect(filter["op"] as? String == "GREATER_THAN_OR_EQUAL")
        #expect((filter["value"] as? [String: Any])?["timestampValue"] as? String == RFC3339.string(since))
    }

    @Test func documentsWithoutALogAreSkipped() async throws {
        let t = FakeTransport()
        t.queue(200, "[\(dayDoc("2026-12-28", log: nil, edited: "2026-12-28T10:00:00Z", saved: "2026-12-28T10:00:01Z"))]")
        let batch = try await client(t).fetchDays(since: nil)
        #expect(batch.records.isEmpty)
    }

    // MARK: Saving days

    @Test func saveDaysWritesTheDayDocumentAndServerTime() async throws {
        let t = FakeTransport()
        t.queue(200, "{}")
        let edited = Date(timeIntervalSince1970: 1_798_452_000)
        try await client(t).saveDays([DayUpload(key: "2026-12-28", json: #"{"date":"2026-12-28"}"#, editedAt: edited)])
        let r = try #require(t.requests.first)
        #expect(r.url?.absoluteString == "\(docs):commit")
        let write = try #require(writes(r).first)
        let update = try #require(write["update"] as? [String: Any])
        #expect(update["name"] as? String == "\(names)/users/u1/days/2026-12-28")
        let fields = try #require(update["fields"] as? [String: Any])
        #expect((fields["log"] as? [String: Any])?["stringValue"] as? String == #"{"date":"2026-12-28"}"#)
        #expect((fields["editedAt"] as? [String: Any])?["timestampValue"] as? String == RFC3339.string(edited))
        #expect((fields["schema"] as? [String: Any])?["integerValue"] as? String == "1")
        let transform = try #require((write["updateTransforms"] as? [[String: Any]])?.first)
        #expect(transform["fieldPath"] as? String == "savedAt")
        #expect(transform["setToServerValue"] as? String == "REQUEST_TIME")
    }

    @Test func manyDaysGoInBatchesOf500() async throws {
        let t = FakeTransport()
        t.queue(200, "{}")
        t.queue(200, "{}")
        let uploads = (0..<600).map {
            DayUpload(key: DayKit.add("2026-12-28", days: $0), json: "{}", editedAt: Date(timeIntervalSince1970: 0))
        }
        try await client(t).saveDays(uploads)
        #expect(t.requests.count == 2)
        #expect(writes(t.requests[0]).count == 500)
        #expect(writes(t.requests[1]).count == 100)
    }

    // MARK: Profile

    @Test func missingProfileIsNil() async throws {
        let t = FakeTransport()
        t.queue(404, #"{"error":{"code":404,"status":"NOT_FOUND"}}"#)
        #expect(try await client(t).fetchProfile() == nil)
        #expect(t.requests.first?.url?.absoluteString == "\(docs)/users/u1")
        #expect(t.requests.first?.httpMethod == "GET")
    }

    @Test func profileDecodesIntegerOrDoubleNumbers() async throws {
        let t = FakeTransport()
        t.queue(200, """
        {"name":"\(names)/users/u1","fields":{
          "plan":{"mapValue":{"fields":{
            "startKey":{"stringValue":"2027-01-04"},
            "kcal":{"integerValue":"1850"},"protein":{"doubleValue":140.5},
            "carbs":{"integerValue":"200"},"fat":{"doubleValue":60},
            "goalWeight":{"doubleValue":72.5},"dietBreakKcal":{"integerValue":"2400"},
            "reducedKcal":{"integerValue":"1700"}}}},
          "updatedAt":{"timestampValue":"2026-12-28T10:00:00.250Z"},
          "schema":{"integerValue":"1"}}}
        """)
        let fetched = try await client(t).fetchProfile()
        let p = try #require(fetched)
        #expect(p.plan.startKey == "2027-01-04")
        #expect(p.plan.kcal == 1850)
        #expect(p.plan.protein == 140.5)
        #expect(p.plan.goalWeight == 72.5)
        #expect(p.plan.reducedKcal == 1700)
        // Missing from the reply, so it becomes the placeholder.
        #expect(p.plan.reducedKcalWeight == PlanNumbers.placeholders.reducedKcalWeight)
        #expect(p.updatedAt == RFC3339.date("2026-12-28T10:00:00.250Z"))
    }

    @Test func saveProfileWritesThePlanMap() async throws {
        let t = FakeTransport()
        t.queue(200, "{}")
        var plan = PlanNumbers.placeholders
        plan.kcal = 1850
        let when = Date(timeIntervalSince1970: 1_798_452_000)
        try await client(t).saveProfile(RemoteProfile(plan: plan, updatedAt: when))
        let r = try #require(t.requests.first)
        #expect(r.url?.absoluteString == "\(docs):commit")
        let update = try #require(writes(r).first?["update"] as? [String: Any])
        #expect(update["name"] as? String == "\(names)/users/u1")
        let fields = try #require(update["fields"] as? [String: Any])
        let planFields = try #require(((fields["plan"] as? [String: Any])?["mapValue"] as? [String: Any])?["fields"] as? [String: Any])
        #expect((planFields["startKey"] as? [String: Any])?["stringValue"] as? String == plan.startKey)
        #expect((planFields["kcal"] as? [String: Any])?["doubleValue"] as? Double == 1850)
        #expect(planFields.count == 9)
        #expect((fields["updatedAt"] as? [String: Any])?["timestampValue"] as? String == RFC3339.string(when))
        #expect((fields["schema"] as? [String: Any])?["integerValue"] as? String == "1")
    }

    @Test func saveProfileWritesSetupJson() async throws {
        let t = FakeTransport()
        t.queue(200, "{}")
        let plan = People.planA()
        let when = Date(timeIntervalSince1970: 1_798_452_000)
        try await client(t).saveProfile(RemoteProfile(plan: plan.numbers, setup: plan.setup, updatedAt: when))
        let r = try #require(t.requests.first)
        let update = try #require(writes(r).first?["update"] as? [String: Any])
        let fields = try #require(update["fields"] as? [String: Any])
        let text = try #require((fields["setupJson"] as? [String: Any])?["stringValue"] as? String)
        let decoded = try JSONDecoder().decode(PlanSetup.self, from: Data(text.utf8))
        #expect(decoded == plan.setup)
    }

    @Test func legacySaveHasNoSetupJson() async throws {
        let t = FakeTransport()
        t.queue(200, "{}")
        try await client(t).saveProfile(RemoteProfile(plan: .placeholders, setup: nil, updatedAt: Date()))
        let r = try #require(t.requests.first)
        let update = try #require(writes(r).first?["update"] as? [String: Any])
        let fields = try #require(update["fields"] as? [String: Any])
        #expect(fields["setupJson"] == nil)
    }

    @Test func savesTrainingAsAJsonString() async throws {
        let t = FakeTransport()
        t.queue(200, "{}")
        t.queue(200, "{}")
        let training = TrainingBuilder.build(.legacy)
        try await client(t).saveProfile(RemoteProfile(plan: .placeholders, training: training, updatedAt: Date()))
        try await client(t).saveProfile(RemoteProfile(plan: .placeholders, updatedAt: Date()))
        let requests = t.requests
        try #require(requests.count == 2)
        let withTraining = try #require((writes(requests[0]).first?["update"] as? [String: Any])?["fields"] as? [String: Any])
        let without = try #require((writes(requests[1]).first?["update"] as? [String: Any])?["fields"] as? [String: Any])
        let text = try #require((withTraining["trainingJson"] as? [String: Any])?["stringValue"] as? String)
        #expect(try JSONDecoder().decode(TrainingPlan.self, from: Data(text.utf8)) == training)
        #expect(without["trainingJson"] == nil)
    }

    private func profileDoc(setupJson: String?, trainingJson: String? = nil) -> String {
        let setupField = setupJson.map { #","setupJson":{"stringValue":\#(quoted($0))}"# } ?? ""
        let trainingField = trainingJson.map { #","trainingJson":{"stringValue":\#(quoted($0))}"# } ?? ""
        return #"""
        {"name":"\#(names)/users/u1","fields":{
          "plan":{"mapValue":{"fields":{"startKey":{"stringValue":"2027-01-04"},"kcal":{"doubleValue":1850}}}},
          "updatedAt":{"timestampValue":"2026-12-28T10:00:00Z"}\#(setupField)\#(trainingField)}}
        """#
    }

    @Test func readsTrainingJson() async throws {
        let training = People.planB().trainingPlan
        let text = String(decoding: try JSONEncoder().encode(training), as: UTF8.self)
        let t = FakeTransport()
        t.queue(200, profileDoc(setupJson: nil, trainingJson: text))
        let p = try #require(try await client(t).fetchProfile())
        #expect(p.training == training)
        #expect(p.personalPlan.training == training)
        #expect(p.plan.kcal == 1850)
    }

    @Test func damagedTrainingJsonKeepsThePlan() async throws {
        let setup = try #require(People.planA().setup)
        let setupText = String(decoding: try JSONEncoder().encode(setup), as: UTF8.self)
        let t = FakeTransport()
        t.queue(200, profileDoc(setupJson: setupText, trainingJson: "not json"))
        let p = try #require(try await client(t).fetchProfile())
        #expect(p.training == nil)
        #expect(p.setup == setup)
        #expect(p.plan.kcal == 1850)
        #expect(p.plan.startKey == "2027-01-04")
    }

    @Test func saveProfileWritesMealsJson() async throws {
        let t = FakeTransport()
        t.queue(200, "{}")
        t.queue(200, "{}")
        let meals = MealPlan.fresh(food: People.food, kcal: 1850, protein: 140, reasons: ["X: too long"], generation: "g1")
        try await client(t).saveProfile(RemoteProfile(plan: .placeholders, meals: meals, updatedAt: Date()))
        try await client(t).saveProfile(RemoteProfile(plan: .placeholders, updatedAt: Date()))
        let requests = t.requests
        try #require(requests.count == 2)
        let with = try #require((writes(requests[0]).first?["update"] as? [String: Any])?["fields"] as? [String: Any])
        let without = try #require((writes(requests[1]).first?["update"] as? [String: Any])?["fields"] as? [String: Any])
        let text = try #require((with["mealsJson"] as? [String: Any])?["stringValue"] as? String)
        #expect(try JSONDecoder().decode(MealPlan.self, from: Data(text.utf8)) == meals)
        #expect(without["mealsJson"] == nil)
    }

    @Test func damagedMealsJsonKeepsThePlan() async throws {
        let setup = try #require(People.planA().setup)
        let setupText = String(decoding: try JSONEncoder().encode(setup), as: UTF8.self)
        let training = People.planA().trainingPlan
        let trainingText = String(decoding: try JSONEncoder().encode(training), as: UTF8.self)
        let doc = profileDoc(setupJson: setupText, trainingJson: trainingText)
            .replacingOccurrences(of: #""updatedAt":"#, with: #""mealsJson":{"stringValue":"not json"},"updatedAt":"#)
        let t = FakeTransport()
        t.queue(200, doc)
        let p = try #require(try await client(t).fetchProfile())
        #expect(p.meals == nil)
        #expect(p.setup == setup)
        #expect(p.training == training)
        #expect(p.plan.kcal == 1850)
    }

    @Test func fetchProfileReadsSetupJson() async throws {
        let setup = try #require(People.planA().setup)
        let text = String(decoding: try JSONEncoder().encode(setup), as: UTF8.self)
        let t = FakeTransport()
        t.queue(200, profileDoc(setupJson: text))
        let p = try #require(try await client(t).fetchProfile())
        #expect(p.setup == setup)
        #expect(p.plan.kcal == 1850)
    }

    @Test func unreadableSetupJsonKeepsThePlanNumbers() async throws {
        let t = FakeTransport()
        t.queue(200, profileDoc(setupJson: "not json"))
        let p = try #require(try await client(t).fetchProfile())
        #expect(p.setup == nil)
        #expect(p.plan.kcal == 1850)
        #expect(p.plan.startKey == "2027-01-04")
    }

    @Test func profileWithANonObjectSetupKeepsThePlan() throws {
        for bad in [#""garbage""#, "[1]"] {
            let json = #"{"plan":{"startKey":"2027-01-04","kcal":1800,"protein":120,"carbs":200,"fat":60,"goalWeight":70,"dietBreakKcal":2400,"reducedKcal":1700,"reducedKcalWeight":75},"setup":\#(bad),"updatedAt":0}"#
            let p = try JSONDecoder().decode(RemoteProfile.self, from: Data(json.utf8))
            #expect(p.setup == nil)
            #expect(p.plan.kcal == 1800 && p.plan.startKey == "2027-01-04")
        }
    }

    // MARK: Errors and delete

    @Test func unauthorizedRetriesOnceWithAFreshToken() async throws {
        let t = FakeTransport()
        let tokens = FakeTokens(token: "fid")
        t.queue(401, "{}")
        t.queue(200, "{}")
        try await client(t, tokens).saveDays([DayUpload(key: "2026-12-28", json: "{}", editedAt: Date())])
        #expect(t.requests.count == 2)
        #expect(tokens.invalidations == 1)
    }

    @Test func aSecondUnauthorizedIsAServerError() async {
        let t = FakeTransport()
        t.queue(401, "{}")
        t.queue(401, "{}")
        await #expect(throws: RemoteError.server(401)) { try await client(t).fetchDays(since: nil) }
        #expect(t.requests.count == 2)
    }

    @Test func forbiddenIsDenied() async {
        let t = FakeTransport()
        t.queue(403, "{}")
        await #expect(throws: RemoteError.denied) { try await client(t).fetchProfile() }
    }

    @Test func otherFailuresCarryTheStatus() async {
        let t = FakeTransport()
        t.queue(503, "{}")
        await #expect(throws: RemoteError.server(503)) { try await client(t).fetchProfile() }
    }

    @Test func offlineIsOffline() async {
        let t = FakeTransport()
        t.queue(error: NetError.offline)
        await #expect(throws: RemoteError.offline) { try await client(t).fetchDays(since: nil) }
    }

    @Test func tokenSourceErrorsMap() async {
        let t = FakeTransport()
        await #expect(throws: RemoteError.sessionRejected) {
            try await FirestoreClient(config: testConfig, uid: "u1", transport: t, tokens: ThrowingTokens(AuthError.sessionRejected))
                .fetchProfile()
        }
        await #expect(throws: RemoteError.offline) {
            try await FirestoreClient(config: testConfig, uid: "u1", transport: t, tokens: ThrowingTokens(AuthError.offline))
                .fetchProfile()
        }
        await #expect(throws: RemoteError.server(0)) {
            try await FirestoreClient(config: testConfig, uid: "u1", transport: t, tokens: ThrowingTokens(AuthError.credentialTooOld))
                .fetchProfile()
        }
        #expect(t.requests.isEmpty)
    }

    @Test func deleteEverythingDeletesEachDayThenTheProfile() async throws {
        let t = FakeTransport()
        t.queue(200, """
        [{"document":{"name":"\(names)/users/u1/days/2026-12-28"},"readTime":"2026-12-30T00:00:00Z"},
         {"document":{"name":"\(names)/users/u1/days/2026-12-29"},"readTime":"2026-12-30T00:00:00Z"}]
        """)
        t.queue(200, "{}")
        t.queue(200, "{}")
        try await client(t).deleteEverything()
        #expect(t.requests.count == 3)
        let query = try #require(jsonBody(t.requests[0])["structuredQuery"] as? [String: Any])
        let select = try #require(query["select"] as? [String: Any])
        #expect(((select["fields"] as? [[String: Any]])?.first)?["fieldPath"] as? String == "__name__")
        let deletes = writes(t.requests[1]).compactMap { $0["delete"] as? String }
        #expect(deletes == ["\(names)/users/u1/days/2026-12-28", "\(names)/users/u1/days/2026-12-29"])
        #expect(writes(t.requests[2]).compactMap { $0["delete"] as? String } == ["\(names)/users/u1"])
    }

    // MARK: Day codec

    @Test func dayCodecRoundTripsEveryField() throws {
        var day = DayLog(date: "2026-12-28")
        day.weight = 81.4
        day.waist = 90.5
        day.steps = 8123
        day.water = 6
        day.sleep = 7.5
        day.meals["breakfast"] = MealEntry(opt: "A", portion: 1.5)
        day.meals["lunch"] = MealEntry(opt: "other", custom: CustomMeal(name: "Wrap", kcal: 450, p: 30, c: 40, f: 15))
        day.meals["dinner"] = MealEntry(opt: "skip")
        day.extras = [Extra(name: "Biscuit", kcal: 90, p: 1, c: 12, f: 4)]
        day.workout = Workout(session: "lowerA", sets: ["gsq": [SetEntry(w: 135, r: 8), SetEntry(w: 145, r: 6)]],
                              cardioMin: 20, cardioType: "walk", mobility: true, done: true)
        day.notes = "Felt \"good\"\nsecond line"
        let json = try DayCodec.json(day)
        #expect(!json.contains("\n"))
        let back = DayCodec.day(DayRecord(key: "2026-12-28", json: json, editedAt: Date(), savedAt: nil))
        #expect(back == day)
    }

    @Test func dayCodecRejectsAMismatchedKey() throws {
        let json = try DayCodec.json(DayLog(date: "2026-12-28"))
        #expect(DayCodec.day(DayRecord(key: "2026-12-29", json: json, editedAt: Date(), savedAt: nil)) == nil)
        #expect(DayCodec.day(DayRecord(key: "2026-12-28", json: "nope", editedAt: Date(), savedAt: nil)) == nil)
        let bad = try DayCodec.json(DayLog(date: "1999-01-01"))
        #expect(DayCodec.day(DayRecord(key: "1999-01-01", json: bad, editedAt: Date(), savedAt: nil)) == nil)
    }
}

private struct ThrowingTokens: IDTokenSource {
    let error: Error
    init(_ error: Error) { self.error = error }
    func idToken() async throws -> String { throw error }
    func invalidate() async {}
}
