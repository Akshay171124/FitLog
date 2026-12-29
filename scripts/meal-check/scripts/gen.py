# Ask Gemini for meal options for one made-up profile. Usage: gen.py MODEL PROFILE_ID TAG
import json, sys, time, urllib.request, urllib.error, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from profiles import PROFILES, targets

ROOT = pathlib.Path(__file__).resolve().parent.parent
import os
KEY = os.environ.get("GEMINI_API_KEY") or (ROOT / "gemini.key").read_text().strip()  # never commit gemini.key
model, pid, tag = sys.argv[1], sys.argv[2], sys.argv[3]
p = next(x for x in PROFILES if x["id"] == pid)
t = targets(p)

NUM = {"type": "NUMBER"}
ING = {"type": "OBJECT", "properties": {
    "name": {"type": "STRING"}, "grams": NUM,
    "usda_description": {"type": "STRING"},
    "kcal": NUM, "protein": NUM, "carbs": NUM, "fat": NUM},
    "required": ["name", "grams", "usda_description", "kcal", "protein", "carbs", "fat"]}
OPT = {"type": "OBJECT", "properties": {
    "name": {"type": "STRING"}, "prep_minutes": NUM,
    "ingredients": {"type": "ARRAY", "items": ING},
    "steps": {"type": "ARRAY", "items": {"type": "STRING"}},
    "kcal": NUM, "protein": NUM, "carbs": NUM, "fat": NUM},
    "required": ["name", "prep_minutes", "ingredients", "steps", "kcal", "protein", "carbs", "fat"]}
SCHEMA = {"type": "OBJECT", "properties": {"meals": {"type": "ARRAY", "items": {
    "type": "OBJECT", "properties": {"slot": {"type": "STRING"}, "options": {"type": "ARRAY", "items": OPT}},
    "required": ["slot", "options"]}}}, "required": ["meals"]}

meal_lines = "\n".join(f"- {m['slot']}: {m['kcal']} kcal, at least {m['protein']} g protein" for m in t["meals"])
prompt = f"""Write meal options for one person on a fat-loss plan.

Their food answers:
- Diet: {p['diet']}
- Cuisine they like: {p['cuisine']}
- Allergies or restrictions: {p['allergies']}
- Dislikes: {p['dislikes']}
- Budget: {p['budget']}
- Cooking time per meal (minutes): {p['cook_minutes']}

Daily target: {t['kcal']} kcal, {t['protein']} g protein, {t['carbs']} g carbs, {t['fat']} g fat.
Meal targets:
{meal_lines}

Rules:
- For every meal, write 3 different options the person could cook at home.
- Each option's calories must be within 5% of that meal's target, and its protein must be at least that meal's protein target minus 5 g.
- Give every ingredient in grams as bought: raw or dry weight (dry lentils, raw rice, raw meat), including cooking oil, ghee and butter, measured.
- For each ingredient, give the closest USDA FoodData Central SR Legacy food description, and the calories, protein, carbs and fat for the grams used.
- Each option's totals must equal the sum of its ingredients.
- Follow the diet, allergies and dislikes strictly. Prefer the cuisine, stay within the budget and the cooking time.
- Steps: 3 to 6 short steps."""

body = {"systemInstruction": {"parts": [{"text": "You are a registered dietitian writing meal options for a fat-loss app. Be accurate with nutrition numbers."}]},
        "contents": [{"role": "user", "parts": [{"text": prompt}]}],
        "generationConfig": {"responseMimeType": "application/json", "responseSchema": SCHEMA}}
req = urllib.request.Request(
    f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
    data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-goog-api-key": KEY})
out = ROOT / "out" / model; out.mkdir(parents=True, exist_ok=True)
for attempt in range(4):
    start = time.time()
    try:
        with urllib.request.urlopen(req, timeout=600) as r:
            resp = json.load(r); break
    except urllib.error.HTTPError as e:
        msg = e.read().decode()[:400]
        print(f"{pid}: HTTP {e.code} on attempt {attempt+1}: {msg}")
        if e.code in (429, 500, 503) and attempt < 3: time.sleep(20 * (attempt + 1)); continue
        sys.exit(1)
    except (TimeoutError, OSError) as e:
        print(f"{pid}: {type(e).__name__} on attempt {attempt+1}")
        if attempt < 3: continue
        sys.exit(1)
secs = round(time.time() - start, 1)
text = resp["candidates"][0]["content"]["parts"][0]["text"]
plan = json.loads(text)
json.dump({"profile": p, "targets": t, "seconds": secs, "usage": resp.get("usageMetadata"),
           "model_version": resp.get("modelVersion"), "plan": plan},
          open(out / f"{pid}-{tag}.json", "w"), indent=1)
print(f"{pid}-{tag}: {secs}s, {sum(len(m['options']) for m in plan['meals'])} options, usage {resp.get('usageMetadata', {}).get('totalTokenCount')} tokens")
