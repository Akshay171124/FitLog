# Accuracy with reviewed USDA matches. Usage: check2.py MODEL [MODEL...]
import json, sys, pathlib, statistics as st
ROOT = pathlib.Path(__file__).resolve().parent.parent
rows = {r["id"]: r for r in json.load(open(ROOT / "out" / "usda.json"))}
auto = json.load(open(ROOT / "out" / "map_auto.json")); manual = json.load(open(ROOT / "out" / "map_manual.json"))
def pct(a, b): return 100.0 * (a - b) / b if b else 0.0
for model in sys.argv[1:]:
    opts, unchecked_kcal, total_kcal, worst = [], 0, 0, []
    for f in sorted((ROOT / "out" / model).glob("p*.json")):
        d = json.load(open(f)); tg = {m["slot"]: m for m in d["targets"]["meals"]}
        for meal in d["plan"]["meals"]:
            t = tg[meal["slot"].lower()]
            for o in meal["options"]:
                real = {"kcal": 0.0, "protein": 0.0}
                for i in o["ingredients"]:
                    k = i["usda_description"].strip()
                    fid = None if "paneer" in i["name"].lower() else (manual[k] if k in manual else auto.get(k))
                    if fid:
                        r = rows[fid]
                        for n in real: real[n] += r[n] * i["grams"] / 100
                    else:
                        unchecked_kcal += i["kcal"]
                        for n in real: real[n] += i[n]
                    total_kcal += i["kcal"]
                e = pct(real["kcal"], o["kcal"])
                opts.append(dict(e=e, t=pct(real["kcal"], t["kcal"]), pshort=t["protein"] - 5 - real["protein"], tc=pct(o["kcal"], t["kcal"])))
                worst.append((abs(e), f"{f.stem} {meal['slot']}: {o['name']} claimed {o['kcal']:.0f}, real {real['kcal']:.0f}"))
    n = len(opts); share = lambda p: f"{sum(1 for o in opts if p(o))}/{n}"
    print(f"=== {model}  ({n} options; {100*unchecked_kcal/total_kcal:.0f}% of calories from ingredients USDA lacks, taken as claimed)")
    print(f"  Gemini's number within 10% of the real calories: {share(lambda o: abs(o['e']) <= 10)}")
    print(f"  Gemini's number within 15% of the real calories: {share(lambda o: abs(o['e']) <= 15)}")
    print(f"  Typical error (median |error|): {st.median(abs(o['e']) for o in opts):.1f}%   average signed error: {st.mean(o['e'] for o in opts):+.1f}%")
    print(f"  Claimed calories within 5% of the meal target:  {share(lambda o: abs(o['tc']) <= 5)}")
    print(f"  Real calories within 10% of the meal target:    {share(lambda o: abs(o['t']) <= 10)}")
    print(f"  Real protein no more than 5 g under the target: {share(lambda o: o['pshort'] <= 0)}")
    print("  Worst five:"); [print("    ", w) for _, w in sorted(worst, reverse=True)[:5]]
