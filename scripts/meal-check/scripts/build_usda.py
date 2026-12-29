# Build a per-100 g table (kcal, protein, carbs, fat) from USDA SR Legacy CSVs.
import csv, json, sys
src, dst = sys.argv[1], sys.argv[2]
want = {"1008": "kcal", "1003": "protein", "1005": "carbs", "1004": "fat"}
foods = {}
with open(f"{src}/food.csv", newline="") as f:
    for r in csv.DictReader(f):
        foods[r["fdc_id"]] = {"name": r["description"]}
with open(f"{src}/food_nutrient.csv", newline="") as f:
    for r in csv.DictReader(f):
        k = want.get(r["nutrient_id"])
        if k and r["fdc_id"] in foods:
            foods[r["fdc_id"]][k] = float(r["amount"])
rows = [dict(id=i, **v) for i, v in foods.items() if all(k in v for k in want.values())]
json.dump(rows, open(dst, "w"))
print(len(rows), "foods with all four values")
