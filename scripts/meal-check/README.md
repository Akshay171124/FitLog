# Meal check

Scripts that ask Gemini for meal options for six made-up people and measure how good the answers are. They were used to choose the model chain in the app (`MealModels.chain` in `FitLog/Meals/MealWriter.swift`) and to write the test fixtures (`FitLogTests/MealFixtures.swift`). The app doesn’t run them. You only need them when the model chain changes.

The scripts use only Python 3 and its standard library. They call Google’s Gemini API directly, not Firebase. Nothing here holds a real person’s data: `scripts/profiles.py` has six made-up people.

## Folders

All commands below run from `scripts/meal-check/` (the folder holding this file).

- `scripts/`: the scripts, `profiles.py` (the six people and their targets) and `map_manual.json` (hand-reviewed food matches).
- `results/<model>/`: committed results (`p1-a.json` to `p6-a.json`, one file per person) that the model chain was chosen from.
- `usda/`, `out/` and `gemini.key`: yours, never committed. Git ignores all three. `usda/` is the USDA download, `out/` is scratch output, and `gemini.key` is your API key.

## Before you start

1. Get a Gemini API key from Google AI Studio. Either put it in the environment as `GEMINI_API_KEY`, or save it as the only text in `gemini.key` in this folder. Never commit the key.
2. Download the USDA FoodData Central SR Legacy data as CSV from <https://fdc.nal.usda.gov/download-datasets.html> and unzip it into `usda/`, so `usda/food.csv` and `usda/food_nutrient.csv` exist.

## Run order

1. Build the USDA table (kcal, protein, carbs and fat per 100 g). `out/` must exist first:

   ```
   mkdir -p out
   python3 scripts/build_usda.py usda out/usda.json
   ```

2. Ask Gemini. For every person and every model, this writes `out/<model>/p1-<tag>.json` to `p6-<tag>.json`:

   ```
   python3 scripts/run_all.py gemini-3.6-flash,gemini-3-flash-preview a
   ```

   The first argument is a comma-separated list of model names (they run side by side, the people in order for each). The second is a tag that ends each file name. To run one person on one model, use `python3 scripts/gen.py MODEL PROFILE_ID TAG`, for example `python3 scripts/gen.py gemini-3.6-flash p3 a`. A run can take several minutes, and the API can answer busy: the script waits and tries again up to four times.

3. Report on the answers:

   ```
   python3 scripts/check.py out/gemini-3.6-flash
   ```

   It prints, over all options: how many were checked, how close the claimed and the real (USDA) calories are to the targets, whether the totals match the ingredients and the macros, whether the real protein reaches the target, and any diet, allergy or dislike flags. Pass `results/<model>` instead to read the committed results.

4. Check the accuracy against reviewed USDA matches. This part needs two files in `out/` that no script here builds from scratch:

   - `out/distinct.json`: every distinct ingredient description in the answers, as `{ "<description>": { "n": <how many times it appears>, "claimed_kcal_per100": [<the kcal per 100 g Gemini claimed for each use>] } }`. `match2.py` reads it.
   - `out/map_manual.json`: your reviewed matches. Start from `scripts/map_manual.json` (`cp scripts/map_manual.json out/map_manual.json`), a map from an ingredient description to a USDA food ID, or `null` for a food USDA doesn’t have.

   Then:

   ```
   python3 scripts/match2.py
   python3 scripts/check2.py gemini-3.6-flash
   ```

   `match2.py` matches each description to a USDA food, accepts the close ones into `out/map_auto.json` and lists the rest in `out/review.txt` with the best candidates. Add the ones you decide on to `out/map_manual.json` (and to `scripts/map_manual.json` to keep them). `check2.py` takes model names (one or more) and prints the accuracy using those matches. It reads `out/<model>/`, so copy `results/<model>` into `out/` first if you want to check committed results.

## When the model chain changes

Run steps 2 to 4 for the new model, compare it with the current chain, then:

- Update `MealModels.chain` in `FitLog/Meals/MealWriter.swift`.
- Update `FitLogTests/MealFixtures.swift` from the new results, and run the tests.
- Commit the new `results/<model>/` files. Never commit `usda/`, `out/` or the key.
