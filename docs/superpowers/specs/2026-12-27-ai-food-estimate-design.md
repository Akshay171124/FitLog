# AI food estimate: design

Date: 2026-12-27. Status: draft for approval.

## Intent

When the user eats something that isn’t one of the plan’s meal options, they type what they ate and today must also type calories, protein, carbs and fat themselves. They usually don’t know those numbers, so they guess or skip logging. This feature lets them type a plain description ("2 rotis with dal and a bowl of rice"), tap one button, and get the four numbers filled in by AI, which they check and correct before it counts.

It must be free. The user’s iPhone supports Apple Intelligence, so Apple’s on-device model (Foundation Models framework, iOS 26+) is the engine: free, private, offline, no account, no key.

## What we learned before designing (spikes on this Mac, macOS 27.3)

- The on-device model returns typed structs through guided generation (`@Generable`). Each answer took 2 to 7 seconds.
- Asking for one total gave numbers that contradicted themselves (biryani: macros worth about 1,900 kcal, stated 1,200) and were often far too low (paneer butter masala with 2 naan: 320 kcal).
- Asking for a list of items, each with an amount and macros, and summing in code made the totals consistent and showed the assumed portions. Estimates were still often 30 to 50% low.
- Adding a short reference table of common foods with per-serving macros to the instructions brought in-table foods close to reality (masala dosa with sambar 527 vs about 530; Big Mac meal 1,111 vs about 1,100; paneer butter masala with 2 naan 1,054 vs about 1,000) and helped foods outside the table too (chole bhature 776 vs about 800). One miss: "2 rotis with dal and a bowl of rice" came out at 1,171 vs about 700, which is why the item list must be visible.
- One prompt wording tripped the model’s safety filter on an ordinary meal ("Response may contain sensitive or unsafe content"). The itemized wording didn’t. Blocks must be handled gracefully.
- Apple’s larger Private Cloud Compute model is in the iOS 27 SDK but needs a managed entitlement Apple grants on request with eligibility rules; a free Personal Team can’t use it. Not part of this design.

## Goals

- One "Estimate" button in both places the user types their own food: "Something else" for a meal slot, and "Add your own extra".
- The model splits the text into items; the app sums the items’ protein, carbs and fat and computes calories from them, fills the four fields, and shows the item list with the assumed amounts.
- A built-in reference table of about 50 common foods, given to the model as grounding.
- The user can change any number before and after. The estimate never saves anything the user couldn’t have typed.

## Non-goals

- Photos, barcodes, voice.
- Cloud AI of any kind (Claude, free tiers, Ollama, Apple’s server model). The estimator sits behind a small protocol so a second source can be added later, but none is built now.
- Saving the item breakdown. Only the four numbers and the name are stored, exactly as today.
- Editing the item list itself, or learning from the user’s corrections.
- Estimating the plan’s preset meals (they already have exact macros).

## Anti-goals (a failure even if it works)

- The AI writing numbers the user never saw, or saving on its own.
- A crash, freeze or broken screen on a phone without Apple Intelligence, on iOS 17 to 25, or when the model is still downloading.
- Presenting the estimate as exact.
- Any change to the JSON format, or anything that breaks the web tracker’s compatibility.
- Personal data in the public repo.

## Constraints

- Deployment target stays iOS 17.0. All model code is behind `#if canImport(FoundationModels)` and `@available(iOS 26.0, *)`. No third-party packages.
- Builds with no warnings in Swift 5, Swift 6, and Swift 6 with default MainActor isolation. `@Generable` types may need `nonisolated` under MainActor isolation.
- All CLAUDE.md rules apply: data changes only through `store.update`; colours only from `Theme` and `TabTheme` (food tab accent); UI text in sentence case with ’ and no em dashes; views with parameters and `@State private var` get an explicit `init`; no non-Sendable `static let`.
- Stored values still pass the existing ranges (`sane`: kcal 0 to 20,000, grams 0 to 2,000).

## Approaches considered

1. **Apple on-device model, with a reference table (chosen).** Free, private, offline, works anywhere. Needs iPhone 15 Pro or newer with Apple Intelligence on. Estimates are good for foods in the table and rougher outside it. Costs one more data file to maintain.
2. **Apple on-device model alone.** Less to build, but spikes showed estimates often 30 to 50% low, the bad direction for fat loss.
3. **Claude Haiku with the user’s own key.** Most accurate, any iPhone, about $0.0003 per food. Not free, so rejected.
4. **Ollama on the user’s Mac, free cloud tiers, or an open model bundled on the phone.** Ollama needs the Mac awake and reachable; free tiers need a key and have shifting limits and data terms; a bundled model needs a third-party package and a 2 GB download for no gain over Apple’s. Rejected.

The user picked approach 1.

## The design

### What the user sees

In "Something else" (meal) and "Add your own extra", under the "What you ate" / "What you had" field:

```
What you ate
[ 2 rotis with dal and a bowl of rice    ]
[ ✨ Estimate ]
  Roti, 2 medium · Dal, 1 cup · Rice, 1 cup cooked
  AI estimate. Check it and change anything that looks off.
Calories   Protein   Carbs   Fat
[ 555 ]    [ 19 ]    [ 93 ]  [ 11 ]
```

- The button is disabled while the text is empty, and while an estimate runs it shows a spinner in place of the sparkles.
- On success the four number fields show the estimate (replacing whatever was there), and two lines appear under the button: the item list (each item as "Name, amount", joined with " · ") and the note.
- On failure one line appears: "Couldn’t estimate this one. Try rewording it, or type the numbers in." The numbers are left as they were.
- If the model isn’t available (older phone, iOS before 26, Apple Intelligence off, model not downloaded yet), the button and its lines don’t appear at all; everything else is as today. Availability is checked when the fields appear.
- In "Something else" the estimate is saved the moment it fills the fields, exactly as if typed, through the existing `edit` path. In "Add your own extra" it fills the fields and the user still taps "Add extra".
- The item list and note live only in the view. They disappear when the user edits the text or leaves the screen. They are never saved.

### How an estimate is made

1. Trim the text and cut it to 200 characters.
2. Start a model session whose instructions say: split the meal into its foods and drinks; for each, assume a typical Indian home or restaurant serving unless an amount is given; estimate its weight, then protein, carbohydrate and fat; use the reference servings when they fit and scale by amount. The reference table follows, rendered as one line per food.
3. Ask for a `@Generable` result: a list of at most 8 items, each with name, amount (such as "2 rotis"), grams, protein, carbs and fat.
4. If the model’s safety filter blocks the request, try once more with a different prompt wording. Any other error, or a second block, is a failure. The whole attempt, retries included, has a 20 second deadline; past it, the estimate is a failure.
5. Clean the items: drop any item with a negative, NaN or infinite value, or protein, carbs or fat above 300 g. If no items remain, it’s a failure.
6. Sum protein, carbs and fat. Calories = 4 × protein + 4 × carbs + 9 × fat, rounded to the nearest 5. Protein, carbs and fat round to whole grams for display. If calories come out below 1 or above 6,000, it’s a failure.

Computing calories from the macros keeps the four numbers consistent with each other, which the model alone didn’t manage.

The values saved are the rounded ones shown in the fields (kcal to the nearest 5, grams to whole numbers), so what is stored always matches what the user sees. (Builder’s call.)

An "unsupported language or locale" error is treated like any other failure. (Builder’s call.)

### The reference table

About 50 foods, each with a name, optional aliases (such as "chapati" for roti), a serving description, and kcal, protein, carbs and fat for that serving. It covers:

- the foods inside the plan’s nine meal options and the quick extras (moong dal chilla, sprouts, hung curd, oats, soya chunks, rotli, dal, rice, shaak, rajma, khichdi, kadhi, tofu, palak paneer, pulao, raita, chai, banana, roasted chana, whey and so on);
- common Indian meals, snacks, street food and sweets (dosa, idli, sambar, poha, upma, paratha, samosa, pav bhaji, chole bhature, biryani, paneer dishes, naan, gulab jamun and similar);
- eggs, chicken, milk, curd, common fruit;
- common fast food and drinks (burger, fries, pizza slice, cola, coffee drinks).

Values are approximate per-serving figures from public references (India’s IFCT 2017 tables, USDA FoodData Central, chain nutrition pages). Each entry’s kcal must agree with 4p + 4c + 9f within 15% or 15 kcal, whichever is larger; a unit test enforces it. The rendered table must stay under 6,000 characters so the instructions, prompt and answer fit the on-device model’s context; a unit test enforces that too.

### Code shape

- `FitLog/FoodReference.swift`: the table (plan data, like `Plan.swift`) and the function that renders it as instruction text.
- `FitLog/FoodEstimate.swift`:
  - pure types for an estimated item and a finished estimate (items, totals as `Macros`, the "Name, amount · ..." summary), and the cleaning and summing rules above, all unit tested;
  - a `FoodEstimator` protocol (`estimate(_ text: String) async throws -> FoodEstimate`);
  - the on-device implementation behind the availability guards, holding the `@Generable` types, instructions, the one retry and the deadline;
  - a function that returns an estimator only when the model is available.
  The retry and deadline logic takes the model call as an injected closure, so it’s unit tested with a fake: block then success; block twice; a slow call past the deadline; another error.
- A small shared view for the button, spinner, item list, note and failure line, used by `CustomMealFields` and `ExtrasSection`. It hands the finished `Macros` back to its parent.
- `CustomMealFields` writes the estimate through its existing `edit` closure and changes an id on the number fields, so `NumberField`’s own `@State` text resets to the new values (it otherwise keeps what was typed). `ExtrasSection` sets its four `@State` strings.
- If the view disappears mid-estimate (day change, tab change, `DayScreen`’s reset id), the task is cancelled and its result dropped.

### Tests

- Reference table: names unique (case-insensitive, aliases included); every serving non-empty; every value in range; kcal consistent with macros as above; rendered text under 6,000 characters.
- Estimate rules: sums; calories from macros rounded to 5; bad items dropped; failure for no items, below 1 or above 6,000 kcal; summary format; text trimmed and cut to 200 characters.
- Retry and deadline with a fake model call, as listed above.
- Manual accuracy check during the build: about 15 descriptions, at least 5 not in the table, run against the real model (simulator on this Mac, which has Apple Intelligence, or a macOS script), compared with reference values. Target: most within ±25%, none below 60% of the reference. Results go in the build notes. This isn’t a unit test because the model isn’t deterministic.
- Simulator checks in light and dark: both places, success, failure, empty text, and the button hidden when the model isn’t available.

### Docs

CLAUDE.md (files table, the new rules on the table and on estimates only filling fields, the iOS 26 note), `docs/PROJECT.md` (feature, limitations), README file count.

## Left to the builder

- Exact SF Symbol, spacing and layout of the new lines, within the food tab’s existing style.
- Whether to prewarm the session when the fields appear.
- The second prompt wording used on a retry.
- Whether VoiceOver announces the result.
- How the simulator check reaches the "unavailable" state.

## Instructions, table and the accuracy check

The user asked the builder to write the model instructions, since the builder holds the spike results. The builder also drafts the reference table. The build doesn’t pause for the user.

The accuracy check is a report, not a gate. If it misses the target, the builder gets one round of tuning: it may change the instructions, add or fix table entries, or both, then reruns the check. Whatever the second result, the feature ships with both runs’ results in the build notes and the final report, so the user can see which foods ran low or high. The on-screen note already tells the user to check the numbers.
