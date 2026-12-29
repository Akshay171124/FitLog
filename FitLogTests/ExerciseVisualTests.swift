import Testing
import Foundation
import UIKit
@testable import FitLog

struct ExerciseVisualTests {
    @Test func everyExerciseAndStretchHasAVisual() {
        let ids = ExerciseLibrary.all.map(\.id) + mobilityStretches.map(\.id)
        #expect(ids.count == 63)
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
        #expect(exerciseVisuals.count == 63)
        #expect(exerciseVisuals.values.filter(\.twoFrames).count == 56)
        #expect(exerciseVisuals["gsq"] == RepDBVisual(id: "db-goblet-squat", twoFrames: true))
        #expect(exerciseVisuals["hamstring"] == RepDBVisual(id: "banded-hamstring-stretch", twoFrames: false))
        #expect(exerciseVisuals["tspine"] == RepDBVisual(id: "thread-the-needle", twoFrames: false))
        #expect(exerciseVisuals["ohext"] == RepDBVisual(id: "seated-dumbbell-tricep-extension", twoFrames: true))
        #expect(exerciseVisuals["invrow"] == RepDBVisual(id: "inverted-row", twoFrames: true))
        let single = Set(exerciseVisuals.filter { !$0.value.twoFrames }.keys)
        #expect(single == ["sideplank", "hipflexor", "hamstring", "tspine", "childpose", "wallsit", "plank"])
    }

    // A stalled or slow site must not hold the spinner for long (review finding).
    private func image(width: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: width, height: 1)).image { _ in }
    }

    private let urls = [URL(string: "https://example.invalid/a")!, URL(string: "https://example.invalid/b")!]

    @Test func framesLoadAtTheSameTime() async {
        let start = ContinuousClock.now
        let images = await FrameLoader.load(urls, deadline: .seconds(5)) { _ in
            try? await Task.sleep(for: .milliseconds(400))
            return UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
        }
        #expect(images.count == 2)
        #expect(ContinuousClock.now - start < .milliseconds(700), "frames loaded one after the other")
    }

    @Test func slowFramesStopAtTheDeadline() async {
        let start = ContinuousClock.now
        let images = await FrameLoader.load(urls, deadline: .milliseconds(300)) { _ in
            try? await Task.sleep(for: .seconds(5))
            if Task.isCancelled { return nil }
            return UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
        }
        #expect(images.isEmpty)
        #expect(ContinuousClock.now - start < .seconds(2), "deadline not enforced")
    }

    @Test func framesKeepTheirOrderAndFailuresAreDropped() async {
        let first = image(width: 3), second = image(width: 7)
        let both = await FrameLoader.load(urls, deadline: .seconds(5)) { url in
            if url.lastPathComponent == "a" { try? await Task.sleep(for: .milliseconds(200)); return first }
            return second
        }
        #expect(both.map(\.size.width) == [3, 7])
        let one = await FrameLoader.load(urls, deadline: .seconds(5)) { url in
            url.lastPathComponent == "a" ? first : nil
        }
        #expect(one.map(\.size.width) == [3])
    }
}
