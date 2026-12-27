import Testing
import Foundation
@testable import FitLog

struct ExerciseVisualTests {
    @Test func everyExerciseAndStretchHasAVisual() {
        let ids = sessionList.flatMap(\.exercises).map(\.id) + mobilityStretches.map(\.id)
        #expect(ids.count == 30)
        for id in ids { #expect(exerciseVisuals[id] != nil, "missing visual: \(id)") }
    }

    @Test func twoFrameVisualsBuildStartAndPeakURLs() {
        let urls = RepDB.imageURLs(for: RepDBVisual(id: "db-goblet-squat", twoFrames: true))
        #expect(urls.map(\.absoluteString) == [
            "https://exercise-dataset.com/images/flat/db-goblet-squat-start.webp",
            "https://exercise-dataset.com/images/flat/db-goblet-squat-peak.webp"
        ])
    }

    @Test func oneFrameVisualsBuildTheMainURL() {
        let urls = RepDB.imageURLs(for: RepDBVisual(id: "side-plank", twoFrames: false))
        #expect(urls.map(\.absoluteString) == ["https://exercise-dataset.com/images/flat/side-plank-main.webp"])
    }

    @Test func idsAreLowercaseSlugs() {
        for (key, v) in exerciseVisuals {
            #expect(v.id.range(of: #"^[a-z0-9]+(-[a-z0-9]+)*$"#, options: .regularExpression) != nil, "\(key): \(v.id)")
        }
    }

    @Test func tableMatchesTheSpec() {
        #expect(exerciseVisuals.count == 30)
        #expect(exerciseVisuals.values.filter(\.twoFrames).count == 25)
        #expect(exerciseVisuals["gsq"] == RepDBVisual(id: "db-goblet-squat", twoFrames: true))
        #expect(exerciseVisuals["hamstring"] == RepDBVisual(id: "banded-hamstring-stretch", twoFrames: false))
        #expect(exerciseVisuals["tspine"] == RepDBVisual(id: "thread-the-needle", twoFrames: false))
        #expect(exerciseVisuals["ohext"] == RepDBVisual(id: "seated-dumbbell-tricep-extension", twoFrames: true))
        let single = Set(exerciseVisuals.filter { !$0.value.twoFrames }.keys)
        #expect(single == ["sideplank", "hipflexor", "hamstring", "tspine", "childpose"])
    }
}
