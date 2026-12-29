# Better USDA matching: same head word, word overlap, penalties for processed forms.
import json, re, sys, pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent
usda = json.load(open(ROOT / "out" / "usda.json"))
BAD = {"puffs", "babyfood", "fast", "restaurant", "frozen", "fried", "breaded", "prepared", "dehydrated", "powder",
       "imitation", "candied", "sweetened", "pie", "infant", "formula", "sauce", "soup", "mix", "dried", "roe", "back",
       "neck", "wing", "skin", "giblets", "canned", "cooked", "boiled", "roasted", "baked", "grilled", "stewed"}
def toks(s): return [t for t in re.split(r"[^a-z0-9%]+", s.lower()) if t and t not in {"and", "or", "with", "of", "the", "a", "in", "without", "added", "salt", "ns", "as", "to"}]
U = [(r, toks(r["name"])) for r in usda]
def score(q, c):
    qs, cs = set(q), set(c)
    s = len(qs & cs) - 0.12 * len(cs - qs)
    if q and c and q[0].rstrip("s") == c[0].rstrip("s"): s += 1.5
    s -= sum(1.0 for t in cs - qs if t in BAD)
    return s
def best(desc, n=3):
    q = toks(desc)
    return sorted(((score(q, c), r) for r, c in U), key=lambda x: -x[0])[:n]
if __name__ == "__main__":
    distinct = json.load(open(ROOT / "out" / "distinct.json"))
    auto, review = {}, []
    for desc, info in distinct.items():
        cands = best(desc)
        claimed = info["claimed_kcal_per100"]; mid = sorted(claimed)[len(claimed)//2] if claimed else 0
        top = cands[0][1]
        if mid and abs(top["kcal"] - mid) <= max(15, 0.15 * top["kcal"]):
            auto[desc] = top["id"]
        else:
            review.append((desc, info["n"], claimed, [(round(s,1), r["id"], r["name"], r["kcal"]) for s, r in cands]))
    json.dump(auto, open(ROOT / "out" / "map_auto.json", "w"), indent=0)
    print(f"auto-accepted {len(auto)}, to review {len(review)}")
    with open(ROOT / "out" / "review.txt", "w") as f:
        for desc, n, claimed, cands in review:
            f.write(f"## {desc} | n={n} | claimed kcal/100g {claimed}\n")
            for s, i, name, k in cands: f.write(f"   {i} {k:>5.0f}  {name}  ({s})\n")
