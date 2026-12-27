# RepDB exercise illustrations in the guide sheet: design

Date: December 27, 2026. Size: small change.

## Intent

Each exercise’s how-to guide shows a picture of the movement, so the user can check their form at a glance instead of only reading steps or leaving the app for YouTube. The picture source has to be free and open-ended: when FitLog gets profiles and personalized plans, any exercise in the catalogue should get a picture the same way, not just today’s 30.

## Decisions (made with the user)

- **Source: RepDB free tier** ([github.com/RepDB/exercise-dataset](https://github.com/RepDB/exercise-dataset)). 708 exercises, flat-style 512 px WebP illustrations, free for personal and commercial in-app use with a visible credit. Chosen over ExerciseDB (unreliable free API, non-commercial terms), wger (few images) and free-exercise-db (image rights unknown). Research notes are in the conversation of December 27, 2026.
- **Online is fine.** The phone is online. Pictures load from RepDB’s site when a guide opens.
- **Placement: in the guide sheet only (option A).** Training cards don’t change. The picture sits at the top of the sheet, under the exercise name.
- **Approach: build image links from the RepDB id.** Every RepDB image follows `images/flat/<id>-start.webp` and `<id>-peak.webp` (two frames, 523 exercises) or `<id>-main.webp` (one image, 185 exercises). Checked against all 708 entries on December 27, 2026.

## Approaches considered

1. **Store the RepDB id and build links from it (chosen).** Least code; any future exercise only needs an id. If RepDB renames files, pictures stop loading and the sheet falls back to text.
2. **Download RepDB’s 2.6 MB catalogue in the app and look up paths.** Survives renames and starts a catalogue, but adds a large download, caching and loading states for nothing the app uses yet. The catalogue belongs on the server that profiles will need.
3. **Copy the images into the app.** Puts RepDB images in the public repo, which their licence forbids (no redistribution), and stays limited to 30. Ruled out.

## Goals

- Every exercise and mobility stretch in the plan shows its RepDB illustration in the guide sheet.
- Two-frame exercises show motion by switching between the start and end frames.
- The link-building works for any RepDB id, so future exercises need only an id.
- The guide never gets worse: while loading, offline or on failure, the sheet still shows the written steps and “Watch a demo”.

## Non-goals

- Thumbnails on Training cards (option B).
- Downloading or browsing RepDB’s catalogue, or using its text in place of our guides. Our guides stay, with their tested safety cues.
- Animations from RepDB’s paid tier, or any other source.
- Offline pictures. The system’s normal web cache may keep them, but nothing depends on it.

## Anti-goals

- RepDB images or their catalogue committed to the repo. Only our exercise-to-id list is committed.
- RepDB images used as input to any AI image tool (their licence forbids it).
- A missing or slow picture that blocks, blanks or shifts the sheet’s text.

## Design

**Data (new file `FitLog/ExerciseVisuals.swift`).** A `RepDBVisual` value with the RepDB `id` and whether it has two frames, and a dictionary `exerciseVisuals: [String: RepDBVisual]` keyed by our exercise or stretch id. Plan text only, never saved in the log, so no JSON or persisted-id changes. A function returns the image URLs for a visual: start and end for two frames, main for one. Base URL: `https://exercise-dataset.com/` (RepDB’s own site for this repo).

**Matches** (our id → RepDB id; ★ = one image, no motion):

| Ours | RepDB | Ours | RepDB |
|---|---|---|---|
| gsq | db-goblet-squat | incdb | incline-db-press |
| drdl | dumbbell-romanian-deadlift | dbrow | single-arm-db-row |
| rlunge | reverse-lunge | chestpress | chest-press-machine |
| lcurl | seated-leg-curl | csrow | chest-supported-db-row |
| calf | standing-calf-raise | facepull | face-pull |
| deadbug | dead-bug | dbcurl | bicep-curl |
| dbbench | db-bench-press | hammer | hammer-curl |
| cablerow | seated-cable-row | ohext | seated-dumbbell-tricep-extension |
| dbohp | seated-db-press | backext | back-extension |
| pulldown | lat-pulldown | sideplank | side-plank ★ |
| latraise | lateral-raise | hipflexor | kneeling-hip-flexor-stretch ★ |
| pushdown | tricep-pushdown | hamstring | banded-hamstring-stretch ★ |
| legpress | leg-press | tspine | thread-the-needle ★ |
| hipthrust | dumbbell-hip-thrust | childpose | childs-pose ★ |
| stepup | db-step-up-to-balance | legext | leg-extension |

Approximate matches the user should know about: reverse lunge (RepDB shows no dumbbells), step-up (RepDB adds a knee drive at the top), thoracic rotation (RepDB’s thread the needle is a close kneeling rotation), leg curl (RepDB shows the seated machine; gyms vary).

**Sheet.** Under the name, a square picture area (up to about 260 pt wide, centred, rounded corners). While loading it shows a placeholder of the same size, so the text below never jumps. Two-frame pictures switch between start and end every 1.2 seconds with a short crossfade, starting only once both frames have loaded. With Reduce Motion on, the picture stays on the start frame and a tap switches frames. If loading fails, the picture area is removed and the sheet looks as it does today. Accessibility label: “<name>, start and end positions” (or “<name>” for one image).

**Credit.** A small caption under the picture, “Illustration: RepDB (repdb.co)”, that opens repdb.co. The README gets the licence’s exact line, “Exercise data by RepDB (repdb.co)”, linking to repdb.co.

**Tests.** Every exercise in the plan and every mobility stretch has a visual entry (the same coverage rule as guides). URL building gives `-start`/`-peak` for two frames and `-main` for one, under the base URL. RepDB ids are lowercase slugs. Network loading isn’t unit tested; it’s checked on the simulator.

**Docs.** `CLAUDE.md`: files table gains `ExerciseVisuals.swift`; rule that every exercise needs an `exerciseVisuals` entry; note that pictures need a connection while the rest of the app works offline. `docs/PROJECT.md`: guide sheet description and the RepDB source and licence. README: credit line.

## Left to the builder

The view’s structure, how frames are preloaded before switching, crossfade timing details within about 0.3 seconds, the exact placeholder look within the theme, and whether a failed load retries once.
