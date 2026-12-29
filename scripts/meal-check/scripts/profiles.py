# Six made-up people. Nothing here belongs to a real person.
PROFILES = [
  dict(id="p1", sex="male", age=29, height=174, weight=80, goal=72, activity=1.375, meals=3,
       diet="vegetarian, no eggs (dairy is fine)", cuisine="Gujarati home cooking",
       allergies="none", dislikes="none", budget="minimal", cook_minutes="no limit"),
  dict(id="p2", sex="female", age=34, height=162, weight=71, goal=62, activity=1.2, meals=3,
       diet="vegan", cuisine="East Asian (Chinese, Japanese, Korean)",
       allergies="peanuts", dislikes="none", budget="moderate", cook_minutes="30"),
  dict(id="p3", sex="male", age=42, height=186, weight=102, goal=88, activity=1.55, meals=4,
       diet="eats meat", cuisine="Mexican",
       allergies="lactose intolerant (no milk, cheese, yogurt, cream unless lactose-free)",
       dislikes="none", budget="no limit", cook_minutes="no limit"),
  dict(id="p4", sex="female", age=27, height=169, weight=68, goal=61, activity=1.375, meals=3,
       diet="pescatarian (fish and seafood, no other meat)", cuisine="Mediterranean",
       allergies="celiac disease: strictly gluten-free", dislikes="none", budget="moderate", cook_minutes="45"),
  dict(id="p5", sex="male", age=21, height=177, weight=76, goal=70, activity=1.375, meals=3,
       diet="vegetarian, eggs are fine", cuisine="South Indian",
       allergies="none", dislikes="none", budget="minimal (student)", cook_minutes="15"),
  dict(id="p6", sex="female", age=46, height=157, weight=84, goal=70, activity=1.2, meals=3,
       diet="halal (no pork, no alcohol)", cuisine="Middle Eastern",
       allergies="none", dislikes="mushrooms, eggplant", budget="moderate", cook_minutes="no limit"),
]

SPLITS = {3: [("breakfast", .30), ("lunch", .35), ("dinner", .35)],
          4: [("breakfast", .25), ("lunch", .30), ("snack", .15), ("dinner", .30)]}

def targets(p):
    """The formulas proposed for the app: Mifflin-St Jeor x activity, minus 500,
    no more than 25% below maintenance, floors 1500 (men) / 1200 (women);
    protein 1.8 g/kg of goal weight, fat 25% of calories, carbs the rest."""
    bmr = 10*p["weight"] + 6.25*p["height"] - 5*p["age"] + (5 if p["sex"] == "male" else -161)
    tdee = bmr * p["activity"]
    kcal = max(tdee - 500, tdee * 0.75, 1500 if p["sex"] == "male" else 1200)
    kcal = round(kcal / 10) * 10
    protein = round(1.8 * p["goal"])
    fat = round(kcal * 0.25 / 9)
    carbs = round((kcal - 4*protein - 9*fat) / 4)
    meals = [dict(slot=s, kcal=round(kcal*f), protein=round(protein*f)) for s, f in SPLITS[p["meals"]]]
    return dict(maintenance=round(tdee), kcal=kcal, protein=protein, fat=fat, carbs=carbs, meals=meals)

if __name__ == "__main__":
    for p in PROFILES:
        t = targets(p); print(p["id"], p["diet"][:20], t["kcal"], "kcal", t["protein"], "g protein", [m["kcal"] for m in t["meals"]])
