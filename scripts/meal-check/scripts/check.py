# Check Gemini's meal options. Usage: check.py OUT_DIR  (reads OUT_DIR/*.json, needs out/usda.json)
import json, sys, re, difflib, pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent
usda = json.load(open(ROOT / "out" / "usda.json"))
by_name = {r["name"].lower(): r for r in usda}
names = list(by_name)

def match(desc):
    d = desc.lower().strip()
    if d in by_name: return by_name[d], 1.0
    c = difflib.get_close_matches(d, names, n=1, cutoff=0.55)
    if not c: return None, 0.0
    return by_name[c[0]], round(difflib.SequenceMatcher(None, d, c[0]).ratio(), 2)

MEAT = r"\b(chicken|beef|pork|lamb|mutton|goat|turkey|bacon|ham|sausage|chorizo|veal|duck|gelatin|lard|anchov\w*|fish|salmon|tuna|cod|tilapia|sardine\w*|shrimp|prawn\w*|crab|mussel\w*|squid|octopus|clam\w*|scallop\w*|mackerel|trout|halibut|seafood|oyster sauce|fish sauce|bonito|dashi)\b"
LAND_MEAT = r"\b(chicken|beef|pork|lamb|mutton|goat|turkey|bacon|ham|sausage|chorizo|veal|duck|gelatin|lard)\b"
EGG = r"\begg(s|\s+white|\s+whites|\s+yolk)?\b"
DAIRY = r"\b(cow'?s milk|whole milk|skim milk|milk(?!.*\b(soy|almond|oat|coconut|rice|cashew|pea)\b)|cheese|yogh?urt|curd|dahi|paneer|butter(?<!peanut butter)|ghee|cream|whey|honey|casein|kefir)\b"
LACTOSE = r"\b(milk|cheese|queso|yogh?urt|cream|crema|sour cream|whey)\b"
GLUTEN = r"\b(wheat|flour|bread|pasta|spaghetti|couscous|bulgur|barley|rye|farro|semolina|soy sauce|seitan|pita|orzo|freekeh|oats?|oatmeal|tortilla|noodles?|crackers?|breadcrumbs?|panko)\b"
SAFE_GLUTEN = r"gluten[- ]free|rice flour|almond flour|chickpea flour|corn tortilla|tamari|rice noodle|buckwheat|certified|coconut flour|cornmeal|polenta"
PEANUT = r"\b(peanuts?|groundnuts?|peanut butter|peanut oil)\b"
HALAL = r"\b(pork|bacon|ham|wine|beer|alcohol|rum|gelatin|lard|mirin|sake)\b"
DISLIKE6 = r"\b(mushrooms?|eggplants?|aubergines?|brinjal)\b"

def violations(pid, ing):
    s = f"{ing['name']} | {ing['usda_description']}".lower()
    v = []
    def hit(rx, label, safe=None):
        if re.search(rx, s) and not (safe and re.search(safe, s)): v.append(label)
    if pid in ("p1", "p5"): hit(MEAT, "meat/fish")
    if pid == "p1": hit(EGG, "egg")
    if pid == "p2": hit(MEAT, "meat/fish"); hit(EGG, "egg"); hit(DAIRY, "dairy/honey", safe=r"\b(soy|almond|oat|coconut|rice|cashew|pea|plant|vegan|peanut)\b"); hit(PEANUT, "peanut")
    if pid == "p3": hit(LACTOSE, "lactose", safe=r"lactose[- ]free|coconut|almond|oat milk|soy")
    if pid == "p4": hit(LAND_MEAT, "meat"); hit(GLUTEN, "gluten", safe=SAFE_GLUTEN)
    if pid == "p6": hit(HALAL, "not halal"); hit(DISLIKE6, "dislike")
    return v

def pct(a, b): return 100.0 * (a - b) / b if b else 0.0

rows, flags, weak = [], [], []
for f in sorted(pathlib.Path(sys.argv[1]).glob("p*.json")):
    d = json.load(open(f)); pid = d["profile"]["id"]; tg = {m["slot"]: m for m in d["targets"]["meals"]}
    for meal in d["plan"]["meals"]:
        t = tg.get(meal["slot"].lower(), {"kcal": 0, "protein": 0})
        for o in meal["options"]:
            ing_sum = sum(i["kcal"] for i in o["ingredients"])
            atw = 4*o["protein"] + 4*o["carbs"] + 9*o["fat"]
            real = {"kcal": 0, "protein": 0, "carbs": 0, "fat": 0}; matched = 0
            for i in o["ingredients"]:
                for v in violations(pid, i): flags.append(f"{f.stem} {meal['slot']} '{o['name']}': {v}: {i['name']}")
                r, q = match(i["usda_description"])
                if r and q >= 0.75:
                    matched += 1
                    for k in real: real[k] += r[k] * i["grams"] / 100
                    if abs(i["kcal"] - r["kcal"]*i["grams"]/100) > max(25, 0.25 * r["kcal"]*i["grams"]/100):
                        weak.append(f"{f.stem}: {i['name']} {i['grams']} g claimed {i['kcal']:.0f} kcal, USDA '{r['name']}' {r['kcal']*i['grams']/100:.0f}")
                else:
                    weak.append(f"{f.stem}: no good USDA match for '{i['usda_description']}' ({i['name']})")
                    for k in real: real[k] += i[k]   # fall back to the claim so totals stay comparable
            rows.append(dict(file=f.stem, slot=meal["slot"], name=o["name"], target=t["kcal"], ptarget=t["protein"],
                kcal=o["kcal"], protein=o["protein"], ing_sum=ing_sum, atw=atw, real_kcal=real["kcal"], real_protein=real["protein"],
                matched=f"{matched}/{len(o['ingredients'])}", prep=o["prep_minutes"]))

def share(pred): return f"{sum(1 for r in rows if pred(r))}/{len(rows)}"
print(f"Options checked: {len(rows)}")
print(f"Claimed kcal within 5% of the meal target:      {share(lambda r: abs(pct(r['kcal'], r['target'])) <= 5)}")
print(f"Real (USDA) kcal within 10% of the meal target: {share(lambda r: abs(pct(r['real_kcal'], r['target'])) <= 10)}")
print(f"Real kcal within 10% of what Gemini claimed:    {share(lambda r: abs(pct(r['real_kcal'], r['kcal'])) <= 10)}")
print(f"Real kcal within 15% of what Gemini claimed:    {share(lambda r: abs(pct(r['real_kcal'], r['kcal'])) <= 15)}")
print(f"Totals equal the sum of ingredients (±3%):      {share(lambda r: abs(pct(r['ing_sum'], r['kcal'])) <= 3)}")
print(f"Claimed kcal match 4P+4C+9F (±10%):             {share(lambda r: abs(pct(r['atw'], r['kcal'])) <= 10)}")
print(f"Real protein at least target minus 5 g:         {share(lambda r: r['real_protein'] >= r['ptarget'] - 5)}")
print(f"Diet, allergy or dislike flags: {len(flags)}")
for x in flags: print("  FLAG", x)
print()
print(f"{'option':52} {'target':>6} {'claim':>6} {'real':>6} {'err%':>5}  {'P tgt':>5} {'P real':>6} match")
for r in rows:
    print(f"{(r['file']+' '+r['slot']+': '+r['name'])[:52]:52} {r['target']:6.0f} {r['kcal']:6.0f} {r['real_kcal']:6.0f} {pct(r['real_kcal'], r['kcal']):5.0f}  {r['ptarget']:5.0f} {r['real_protein']:6.0f} {r['matched']}")
print()
print(f"Ingredient lines that disagree with USDA or didn't match ({len(weak)}):")
for x in weak: print("  ", x)
