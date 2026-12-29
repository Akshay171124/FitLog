import Testing
import Foundation
@testable import FitLog

struct ExerciseGuideTests {
    @Test func everyExerciseHasAGuide() {
        let ids = ExerciseLibrary.all.map(\.id)
        #expect(ids.count == 59)
        for id in ids { #expect(exerciseGuides[id] != nil, "missing guide: \(id)") }
    }

    @Test func everyStretchHasAGuide() {
        #expect(mobilityStretches.map(\.id) == ["hipflexor", "hamstring", "tspine", "childpose"])
        for s in mobilityStretches { #expect(exerciseGuides[s.id] != nil, "missing guide: \(s.id)") }
    }

    @Test func stretchIdsDoNotCollideWithExerciseIds() {
        let exerciseIds = Set(ExerciseLibrary.all.map(\.id))
        #expect(exerciseIds.isDisjoint(with: mobilityStretches.map(\.id)))
    }

    @Test func guidesHaveThreeToFiveStepsAndMuscles() {
        for (id, g) in exerciseGuides {
            #expect((3...5).contains(g.steps.count), "\(id) has \(g.steps.count) steps")
            #expect(!g.muscles.isEmpty, "\(id) has no muscles")
        }
    }

    @Test func guideTextFollowsStyleRules() {
        for (id, g) in exerciseGuides {
            for text in g.steps + [g.muscles] + [g.tip].compactMap({ $0 }) {
                #expect(!text.contains("—"), "\(id): em dash in \(text)")
                #expect(!text.contains("'"), "\(id): straight apostrophe in \(text)")
            }
        }
    }

    // Safety cues a beginner must not miss.
    private func text(_ id: String) -> String {
        exerciseGuides[id].map { ($0.steps + [$0.tip ?? ""]).joined(separator: " ") } ?? ""
    }

    @Test func stepUpLowersTheOtherFootFirst() {
        #expect(text("stepup").contains("keeping the working foot on the box"))
        #expect(!text("stepup").contains("same leg you started on"))
    }

    @Test func legPressRelocksSafetyHandles() {
        #expect(text("legpress").contains("lock the safety handles before you take your feet off"))
    }

    @Test func deadBugReachesOverheadNotBehindTheHead() {
        #expect(!text("deadbug").contains("behind your head"))
        #expect(text("deadbug").contains("over your head"))
    }

    @Test func dumbbellPressesSayHowToFinish() {
        for id in ["dbbench", "incdb"] {
            #expect(text(id).contains("rock up to sitting"), "\(id) has no safe finish")
        }
    }

    @Test func barbellLiftsNameTheSafetyBars() {
        for id in ["bbsquat", "bbbench"] { #expect(text(id).contains("safety"), "\(id) has no safety cue") }
    }

    @Test func demoURLSearchesForProperForm() throws {
        let url = try #require(demoSearchURL(for: "Goblet squat"))
        let comps = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(comps.host == "www.youtube.com")
        #expect(comps.path == "/results")
        #expect(comps.queryItems?.first { $0.name == "search_query" }?.value == "Goblet squat proper form")
    }

    @Test func demoURLHandlesSymbols() throws {
        for name in ["45° back extension", "Child’s pose", "Dumbbell step-up"] {
            let url = try #require(demoSearchURL(for: name))
            #expect(url.absoluteString.hasPrefix("https://www.youtube.com/results?search_query="))
            let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
            #expect(value == "\(name) proper form")
        }
    }
}
