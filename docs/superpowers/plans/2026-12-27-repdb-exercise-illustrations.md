# RepDB Exercise Illustrations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show each exercise’s RepDB illustration at the top of its guide sheet, switching between start and end frames to show the movement.

**Architecture:** A new `ExerciseVisuals.swift` maps our exercise and stretch ids to RepDB ids and builds image URLs by RepDB’s naming rule. A small view loads the frames from RepDB’s site, alternates them, and disappears on failure. `ExerciseGuideSheet` shows it under the name; nothing else in the app changes.

**Tech Stack:** SwiftUI (iOS 17+), Swift Testing, `URLSession` and `UIImage` (WebP decodes natively), XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-27-repdb-exercise-illustrations-design.md`

## Global Constraints

- iOS 17.0+, no third-party packages. Must build with no warnings in Swift 5, `SWIFT_VERSION=6`, and `SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`.
- Image URL rule: `https://exercise-dataset.com/images/flat/<id>-start.webp` and `<id>-peak.webp` for two frames; `<id>-main.webp` for one.
- Never commit RepDB images or its catalogue. Only the id table is committed.
- No persisted-data or JSON changes: visuals are plan text only.
- Frames switch every 1.2 s with a crossfade of about 0.3 s, only after both frames have loaded. Reduce Motion: stay on the start frame; tap switches.
- Credit caption: “Illustration: RepDB (repdb.co)” linking to https://repdb.co. README line: “Exercise data by RepDB (repdb.co)”.
- Accessibility label: “<name>, start and end positions” for two frames, “<name>” for one.
- UI text: sentence case, no em dashes, ’ for apostrophes. Views with parameters and `@State private var` get an explicit `init`. No non-Sendable `static let`.
- Work on branch `repdb-illustrations`. Merging to `main` and pushing happen only after the user says so.

## Review Focus

1. Offline, or RepDB’s site down: the sheet shows its text and “Watch a demo” at once, with no blank gap or endless spinner. (Task 2: reviewer checks the failure path; simulator check with a broken base URL in a scratch run.)
2. One frame loads and the other fails: show the loaded frame still, never switch to an empty frame. (Task 2 code path; reviewer.)
3. Closing the sheet while frames load, or reopening it quickly: no crash, no switching timer left running. (Task 2: work tied to the view’s `.task`, so it cancels on dismiss.)
4. A RepDB id in the table that doesn’t exist on the site: caught before shipping. (Task 2 Step 5 checks every URL returns HTTP 200.)
5. Large text sizes and dark mode: the picture keeps its square shape and the light RepDB background doesn’t clash with the dark card. (Task 2 simulator screenshots in light and dark.)

---

### Task 1: Visual table and URL building

**Files:**
- Create: `FitLog/ExerciseVisuals.swift`
- Test: `FitLogTests/ExerciseVisualTests.swift`

**Interfaces:**
- Produces:
  - `nonisolated struct RepDBVisual: Equatable, Sendable { let id: String; let twoFrames: Bool }`
  - `nonisolated enum RepDB { static var baseURL: URL; static func imageURLs(for visual: RepDBVisual) -> [URL] }`, returning `[start, peak]` or `[main]`
  - `let exerciseVisuals: [String: RepDBVisual]`, keyed by our exercise and stretch ids

- [ ] **Step 1: Create the branch**

Run: `git switch -c repdb-illustrations`
Expected: `Switched to a new branch 'repdb-illustrations'`

- [ ] **Step 2: Write the failing tests** in `FitLogTests/ExerciseVisualTests.swift`

```swift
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
```

- [ ] **Step 3: Run the tests and watch them fail**

Run: `xcodegen generate && xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:FitLogTests/ExerciseVisualTests`
Expected: build fails with “cannot find 'exerciseVisuals' in scope” (and `RepDB`, `RepDBVisual`).

- [ ] **Step 4: Implement `FitLog/ExerciseVisuals.swift`**

`RepDBVisual`, `RepDB.baseURL` (computed, `https://exercise-dataset.com/`), `RepDB.imageURLs(for:)` following the URL rule, and `exerciseVisuals` with all 30 rows of the spec’s match table (★ rows are `twoFrames: false`). Top comment: plan text only, never saved; images load from RepDB’s site and must never be committed (licence).

- [ ] **Step 5: Run the tests and watch them pass**

Run: the Step 3 test command.
Expected: `Test run with 5 tests ... passed`.

- [ ] **Step 6: Run the full suite**

Run: `xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`
Expected: `** TEST SUCCEEDED **`, 46 tests.

- [ ] **Step 7: Commit**

```bash
git add FitLog/ExerciseVisuals.swift FitLogTests/ExerciseVisualTests.swift
git commit -m "Add RepDB visual table and image URL building"
```

### Task 2: Illustration in the guide sheet

**Files:**
- Modify: `FitLog/ExerciseVisuals.swift` (add the view)
- Modify: `FitLog/ExerciseGuides.swift` (`ExerciseGuideSheet`, `GuideButton`)

**Interfaces:**
- Consumes: `RepDBVisual`, `RepDB.imageURLs(for:)`, `exerciseVisuals` from Task 1.
- Produces:
  - `struct ExerciseIllustration: View`, with `init(name: String, visual: RepDBVisual)`
  - `ExerciseGuideSheet(name: String, guide: ExerciseGuide, visual: RepDBVisual?)`

- [ ] **Step 1: Write `ExerciseIllustration`** in `ExerciseVisuals.swift`

Behaviour:
- **States:** loading, loaded with `[UIImage]`, or failed.
- **Loading:** one `.task` loads every URL with `URLSession.shared.data(from:)` and `UIImage(data:)`. While loading, show a square placeholder on `Theme.inset`, the same size as the picture, with a `ProgressView`.
- **Failures:** if nothing loads, show nothing (`EmptyView`). If only the start frame loads, show it still (Review Focus 2).
- **Frame switching:** with two frames loaded and Reduce Motion off (`@Environment(\.accessibilityReduceMotion)`), switch every 1.2 s with a 0.3 s ease-in-out crossfade. Run the loop inside a `.task` so it stops when the sheet closes. With Reduce Motion on, a tap switches frames.
- **Size:** square, `maxWidth: 260`, centred, 16 pt corner radius, `scaledToFit`.
- **Accessibility:** label as in Global Constraints, as a single image element.
- **Credit:** under the picture, `Link("Illustration: RepDB (repdb.co)", destination: URL(string: "https://repdb.co")!)` in caption size, `Theme.secondaryText`. Shown only when a frame has loaded.

- [ ] **Step 2: Wire it into the sheet**

- `ExerciseGuideSheet` gains `let visual: RepDBVisual?` in its explicit init. When it isn’t nil, it shows `ExerciseIllustration(name: name, visual: v)` right after the name `Text`.
- `GuideButton` passes `exerciseVisuals[id]`.

- [ ] **Step 3: Build in Swift 6 with MainActor isolation**

Run: `xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor build 2>&1 | grep -E "\*\* BUILD|\.swift:[0-9]+:[0-9]+: (warning|error)"`
Expected: `** BUILD SUCCEEDED **` and no warning lines.

- [ ] **Step 4: Run the full suite**

Run: the Task 1 Step 6 command.
Expected: `** TEST SUCCEEDED **`, 46 tests.

- [ ] **Step 5: Check every URL exists on RepDB’s site** (Review Focus 4)

Run, from the repo root:
```bash
grep -oE 'RepDBVisual\(id: "[a-z0-9-]+", twoFrames: (true|false)\)' FitLog/ExerciseVisuals.swift \
 | sed -E 's/.*id: "([^"]+)", twoFrames: (true|false).*/\1 \2/' | sort -u \
 | while read id two; do for f in $([ "$two" = true ] && echo "start peak" || echo main); do
     curl -s -o /dev/null -w "%{http_code} $id-$f\n" "https://exercise-dataset.com/images/flat/$id-$f.webp"; done; done \
 | grep -v '^200' || echo "all URLs OK"
```
Expected: `all URLs OK`. That's 55 requests: 25 × 2 + 5.

- [ ] **Step 6: Simulator check** (scratch UI test project in the session scratchpad, not committed)

Open the guide for Goblet squat, take two screenshots 0.7 s apart, and confirm the frames differ. Then do the same for Side plank (one image, no switching), in light and dark mode.

Also run once with `RepDB.baseURL` temporarily pointed at a non-existent host. Confirm the sheet shows its text and the demo button with no picture area, then revert (Review Focus 1). Close a sheet while it’s loading, then reopen it (Review Focus 3).

- [ ] **Step 7: Commit**

```bash
git add FitLog/ExerciseVisuals.swift FitLog/ExerciseGuides.swift
git commit -m "Show RepDB illustrations in exercise guides"
```

### Task 3: Docs, credit and full verification

**Files:**
- Modify: `README.md`, `CLAUDE.md`, `docs/PROJECT.md`

- [ ] **Step 1: Update the docs**

- **README:**
  - add a “Credits” section with “Exercise data by RepDB (repdb.co)”, linking to https://repdb.co
  - update the Swift file count from 11 to 12
- **CLAUDE.md:**
  - the files table gets an `ExerciseVisuals.swift` row: “RepDB illustration ids per exercise and stretch, image URL building, `ExerciseIllustration` view”
  - under rules: “Every exercise needs an entry in `exerciseVisuals` (a RepDB id); the unit tests fail otherwise. Never commit RepDB images or its catalogue.”
  - one line noting that guide pictures need a connection, while the rest of the app works offline
- **docs/PROJECT.md:**
  - the Training tab’s how-to guides paragraph mentions the illustration (frames switch, Reduce Motion, falls back to text)
  - a short “Exercise illustrations” note in section 7 covering the source, the URL rule, the licence terms (credit, no redistribution, no AI use) and the base URL

- [ ] **Step 2: Full verification**

Run:
```bash
xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
xcodebuild test -project FitLog.xcodeproj -scheme FitLog -destination 'platform=iOS Simulator,name=iPhone 18 Pro' SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor
for m in "" "SWIFT_VERSION=6" "SWIFT_VERSION=6 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor"; do
  xcodebuild -project FitLog.xcodeproj -scheme FitLog -destination 'generic/platform=iOS Simulator' $m clean build 2>&1 | grep -E "\*\* BUILD|\.swift:[0-9]+:[0-9]+: warning"; done
git ls-files | grep -iE '\.webp$|exercises\.json' || echo "no RepDB files tracked"
```
Expected: `** TEST SUCCEEDED **` twice (46 tests), `** BUILD SUCCEEDED **` three times with no warning lines, and `no RepDB files tracked`.

- [ ] **Step 3: Commit**

```bash
git add README.md CLAUDE.md docs/PROJECT.md docs/superpowers/specs/2026-12-27-repdb-exercise-illustrations-design.md docs/superpowers/plans/2026-12-27-repdb-exercise-illustrations.md
git commit -m "Document RepDB illustrations and credit"
```

- [ ] **Step 4: Ask the user before merging into `main` and pushing.**
