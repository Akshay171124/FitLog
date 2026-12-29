import SwiftUI
import UIKit

// Pictures for the how-to guides, from RepDB's free exercise illustrations
// (repdb.co). This table is plan text only: it is never saved in the log.
// The images load from RepDB's site when a guide opens. Their licence allows
// showing them in the app with a visible credit, but not redistributing them,
// so never commit RepDB images or its exercises.json to this repo.

nonisolated struct RepDBVisual: Equatable, Sendable {
    /// RepDB's exercise slug, such as "db-goblet-squat".
    let id: String
    /// True when RepDB has a start and a peak frame; false when it has one main image.
    let twoFrames: Bool
}

nonisolated enum RepDB {
    static var baseURL: URL { URL(string: "https://exercise-dataset.com/")! }

    /// `[start, peak]` for two-frame exercises, `[main]` otherwise.
    static func imageURLs(for visual: RepDBVisual) -> [URL] {
        let names = visual.twoFrames ? ["start", "peak"] : ["main"]
        return names.map { baseURL.appendingPathComponent("images/flat/\(visual.id)-\($0).webp") }
    }
}

/// Our exercise and stretch ids mapped to RepDB slugs.
let exerciseVisuals: [String: RepDBVisual] = [
    // Lower A
    "gsq": RepDBVisual(id: "db-goblet-squat", twoFrames: true),
    "drdl": RepDBVisual(id: "dumbbell-romanian-deadlift", twoFrames: true),
    "rlunge": RepDBVisual(id: "reverse-lunge", twoFrames: true),
    "lcurl": RepDBVisual(id: "seated-leg-curl", twoFrames: true),
    "calf": RepDBVisual(id: "standing-calf-raise", twoFrames: true),
    "deadbug": RepDBVisual(id: "dead-bug", twoFrames: true),
    // Upper A
    "dbbench": RepDBVisual(id: "db-bench-press", twoFrames: true),
    "cablerow": RepDBVisual(id: "seated-cable-row", twoFrames: true),
    "incdb": RepDBVisual(id: "incline-db-press", twoFrames: true),
    "dbrow": RepDBVisual(id: "single-arm-db-row", twoFrames: true),
    "facepull": RepDBVisual(id: "face-pull", twoFrames: true),
    "pushdown": RepDBVisual(id: "tricep-pushdown", twoFrames: true),
    "dbcurl": RepDBVisual(id: "bicep-curl", twoFrames: true),
    // Lower B
    "legpress": RepDBVisual(id: "leg-press", twoFrames: true),
    "hipthrust": RepDBVisual(id: "dumbbell-hip-thrust", twoFrames: true),
    "backext": RepDBVisual(id: "back-extension", twoFrames: true),
    "stepup": RepDBVisual(id: "db-step-up-to-balance", twoFrames: true),
    "legext": RepDBVisual(id: "leg-extension", twoFrames: true),
    "sideplank": RepDBVisual(id: "side-plank", twoFrames: false),
    // Upper B
    "pulldown": RepDBVisual(id: "lat-pulldown", twoFrames: true),
    "dbohp": RepDBVisual(id: "seated-db-press", twoFrames: true),
    "chestpress": RepDBVisual(id: "chest-press-machine", twoFrames: true),
    "csrow": RepDBVisual(id: "chest-supported-db-row", twoFrames: true),
    "latraise": RepDBVisual(id: "lateral-raise", twoFrames: true),
    "hammer": RepDBVisual(id: "hammer-curl", twoFrames: true),
    "ohext": RepDBVisual(id: "seated-dumbbell-tricep-extension", twoFrames: true),
    // Added for the training builder
    "bbsquat": RepDBVisual(id: "squat", twoFrames: true),
    "bbbench": RepDBVisual(id: "bench-press", twoFrames: true),
    "bbohp": RepDBVisual(id: "ohp", twoFrames: true),
    "bbrdl": RepDBVisual(id: "romanian-deadlift", twoFrames: true),
    "bwsquat": RepDBVisual(id: "bodyweight-squat", twoFrames: true),
    "splitsq": RepDBVisual(id: "split-squat", twoFrames: true),
    "bss": RepDBVisual(id: "bulgarian-split-squat", twoFrames: true),
    "bwlunge": RepDBVisual(id: "bodyweight-reverse-lunge", twoFrames: true),
    "bwgm": RepDBVisual(id: "bodyweight-good-morning", twoFrames: true),
    "slrdl": RepDBVisual(id: "single-leg-romanian-deadlift", twoFrames: true),
    "glutebridge": RepDBVisual(id: "glute-bridge", twoFrames: true),
    "slbridge": RepDBVisual(id: "single-leg-glute-bridge", twoFrames: true),
    "wallsit": RepDBVisual(id: "wall-sit", twoFrames: false),
    "pushup": RepDBVisual(id: "push-up", twoFrames: true),
    "inclinepu": RepDBVisual(id: "incline-push-ups", twoFrames: true),
    "invrow": RepDBVisual(id: "inverted-row", twoFrames: true),
    "fevrow": RepDBVisual(id: "inverted-row", twoFrames: true),
    "widerow": RepDBVisual(id: "inverted-row", twoFrames: true),
    "uhrow": RepDBVisual(id: "inverted-row", twoFrames: true),
    "pikepu": RepDBVisual(id: "pike-push-ups", twoFrames: true),
    "superman": RepDBVisual(id: "superman", twoFrames: true),
    "dbpullover": RepDBVisual(id: "db-pullover", twoFrames: true),
    "dbrevfly": RepDBVisual(id: "dumbbell-reverse-fly", twoFrames: true),
    "machrevfly": RepDBVisual(id: "machine-reverse-fly", twoFrames: true),
    "bwlatraise": RepDBVisual(id: "bodyweight-lateral-raise", twoFrames: true),
    "cablelat": RepDBVisual(id: "cable-lateral-raise", twoFrames: true),
    "diamondpu": RepDBVisual(id: "diamond-push-ups", twoFrames: true),
    "benchdip": RepDBVisual(id: "bench-dips", twoFrames: true),
    "cablecurl": RepDBVisual(id: "cable-curl", twoFrames: true),
    "machrow": RepDBVisual(id: "chest-supported-machine-row", twoFrames: true),
    "plank": RepDBVisual(id: "plank", twoFrames: false),
    "birddog": RepDBVisual(id: "bird-dog", twoFrames: true),
    "pallof": RepDBVisual(id: "cable-pallof-press", twoFrames: true),
    // Mobility
    "hipflexor": RepDBVisual(id: "kneeling-hip-flexor-stretch", twoFrames: false),
    "hamstring": RepDBVisual(id: "banded-hamstring-stretch", twoFrames: false),
    "tspine": RepDBVisual(id: "thread-the-needle", twoFrames: false),
    "childpose": RepDBVisual(id: "childs-pose", twoFrames: false)
]

// MARK: Loading

nonisolated enum FrameLoader {
    typealias Fetch = @Sendable (URL) async -> UIImage?

    /// Loads every frame at the same time and returns the ones that arrived,
    /// in URL order. One overall deadline caps the wait: URLRequest's timeout
    /// only fires when the connection goes quiet, so a trickling download
    /// could otherwise keep the spinner up far longer.
    static func load(_ urls: [URL], deadline: Duration, fetch: @escaping Fetch) async -> [UIImage] {
        var found: [Int: UIImage] = [:]
        await withTaskGroup(of: (Int, UIImage?)?.self) { group in
            for (i, url) in urls.enumerated() {
                group.addTask { (i, await fetch(url)) }
            }
            group.addTask {
                try? await Task.sleep(for: deadline)
                return nil   // the deadline passed
            }
            var pending = urls.count
            while pending > 0, let result = await group.next() {
                guard let (i, image) = result else { break }
                pending -= 1
                if let image { found[i] = image }
            }
            group.cancelAll()
        }
        return urls.indices.compactMap { found[$0] }
    }

    /// One frame from the web: an HTTP 200 with data UIImage can read, or nil.
    @Sendable static func fetchFromWeb(_ url: URL) async -> UIImage? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return UIImage(data: data)
    }
}

// MARK: View

/// The RepDB picture at the top of a guide. Two frames switch back and forth
/// so the movement reads at a glance; one frame just sits still. Anything that
/// fails to load is left out, so the guide text never waits on the network.
struct ExerciseIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let name: String
    let visual: RepDBVisual
    @State private var phase: Phase = .loading
    @State private var frame = 0
    @State private var loadedID: String?

    private enum Phase {
        case loading, loaded([UIImage]), failed
    }

    init(name: String, visual: RepDBVisual) {
        self.name = name
        self.visual = visual
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                RoundedRectangle(cornerRadius: 16)
                    .fill(Theme.inset.color)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 260)
                    .overlay(ProgressView())
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Loading picture")
            case .loaded(let images):
                loaded(images)
            case .failed:
                EmptyView()
            }
        }
        .task(id: visual) { await load() }
        .task(id: loopKey) { await loop() }
    }

    private func loaded(_ images: [UIImage]) -> some View {
        VStack(spacing: 6) {
            ZStack {
                ForEach(images.indices, id: \.self) { i in
                    Image(uiImage: images[i])
                        .resizable()
                        .scaledToFit()
                        .opacity(i == frame % images.count ? 1 : 0)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .frame(maxWidth: 260)
            .contentShape(Rectangle())
            .onTapGesture { if canTap { switchFrame() } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(images.count > 1 ? "\(name), start and end positions" : name)
            .accessibilityAddTraits(.isImage)
            .accessibilityAction(named: "Show the other position") { if canTap { switchFrame() } }

            Link("Illustration: RepDB (repdb.co)", destination: URL(string: "https://repdb.co")!)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText.color)
        }
        .frame(maxWidth: .infinity)
    }

    private var frameCount: Int {
        if case .loaded(let images) = phase { return images.count }
        return 0
    }

    private var canTap: Bool { reduceMotion && frameCount > 1 }

    // Restarts the loop when the frames arrive or Reduce Motion changes.
    private var loopKey: String { "\(frameCount)-\(reduceMotion)" }

    private func switchFrame() {
        withAnimation(.easeInOut(duration: 0.3)) { frame = (frame + 1) % max(frameCount, 1) }
    }

    private func loop() async {
        guard frameCount > 1 else { return }
        guard !reduceMotion else { frame = 0; return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1.2))
            if Task.isCancelled { return }
            switchFrame()
        }
    }

    // Group hands its modifiers to whichever branch is showing, so this task
    // can start again when the picture replaces the spinner: loadedID makes
    // that a no-op instead of a reload loop.
    private func load() async {
        guard loadedID != visual.id else { return }
        phase = .loading
        frame = 0
        let images = await FrameLoader.load(RepDB.imageURLs(for: visual), deadline: .seconds(10), fetch: FrameLoader.fetchFromWeb)
        if Task.isCancelled { return }
        loadedID = visual.id
        phase = images.isEmpty ? .failed : .loaded(images)
    }
}
