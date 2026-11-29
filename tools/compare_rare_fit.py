"""1구역 보스 희귀 첫 장 분산 비교 (2026-11-23): rarefit_old(이전 첫 장, QA_RARE_FIT_LEGACY=1) vs rarefit_new.
같은 코드, 7총 × 15시드. 완주, 1구역 보스에서 고른 파츠, 마지막 빌드의 다양성. docs/qa/reports/part_concentration_2026-11-23"""
import json, os, itertools, collections, sys
root = r"d:\ProjectLoB\worktrees\core-redesign\qa_runtime\zone_pressure_20261115"
NAMES = {"single": "리벳", "burst": "래칫", "scatter": "스플린터", "heavy": "리액터", "amplifier": "스파이크", "rewinder": "리와인더", "deadbolt": "데드볼트"}

def load(tag):
    runs = {}
    base = os.path.join(root, tag)
    for folder in os.listdir(base):
        b = os.path.join(base, folder, "balance.json"); e = os.path.join(base, folder, "economy.json")
        if not (os.path.exists(b) and os.path.exists(e)): continue
        d = json.load(open(b, encoding="utf-8"))
        if not d.get("endpoints"): continue
        end = d["endpoints"][-1]
        ledger = json.load(open(e, encoding="utf-8"))["ledger"]
        gate = next((i for i, x in enumerate(ledger) if x["action"] == "gate"), None)
        boss = None
        if gate is not None:
            prev = [x for x in ledger[:gate] if x["action"] == "reward"]
            if prev: boss = str(prev[-1]["id"])
        runs[(end["gun"], int(end["seed"]))] = {"won": end["phase"] == "won", "region": int(end["region"]), "parts": frozenset(end["parts"]), "boss": boss}
    return runs

old, new = load("rarefit_old"), load("rarefit_new")
keys = sorted(set(old) & set(new))
print(f"비교 판 {len(keys)} (이전 {len(old)}, 새 {len(new)})\n")
print("총 | 이전 완주 | 새 완주 | 이전 도달 | 새 도달 | 이전 조합 수 | 새 조합 수")
def jacc(a, b): return len(a & b) / len(a | b) if a | b else 1.0
for gun in NAMES:
    ks = [k for k in keys if k[0] == gun]
    if not ks: continue
    o = [old[k] for k in ks]; n = [new[k] for k in ks]
    print(f"{NAMES[gun]} | {sum(r['won'] for r in o)}/{len(ks)} | {sum(r['won'] for r in n)}/{len(ks)} | "
          f"{sum(r['region'] for r in o)/len(ks):.2f} | {sum(r['region'] for r in n)/len(ks):.2f} | "
          f"{len(set(r['parts'] for r in o))} | {len(set(r['parts'] for r in n))}")
o_all = [old[k] for k in keys]; n_all = [new[k] for k in keys]
print(f"합계 | {sum(r['won'] for r in o_all)}/{len(keys)} | {sum(r['won'] for r in n_all)}/{len(keys)} | "
      f"{sum(r['region'] for r in o_all)/len(keys):.2f} | {sum(r['region'] for r in n_all)/len(keys):.2f}")
for label, rs in [("이전", o_all), ("새", n_all)]:
    print(f"\n{label} · 1구역 보스에서 고른 것: " + ", ".join(f"{k}({v})" for k, v in collections.Counter(r["boss"] for r in rs).most_common(10)))
    parts = collections.Counter(p for r in rs for p in r["parts"])
    print(f"{label} · 마지막 빌드에 많은 파츠: " + ", ".join(f"{k}({v})" for k, v in parts.most_common(8)))
    pairs = []
    for gun in NAMES:
        g = [r for r in rs if (r in rs)]
    by_gun = collections.defaultdict(list)
    for k in keys: by_gun[k[0]].append((old if label == "이전" else new)[k]["parts"])
    overlap = [jacc(a, b) for ps in by_gun.values() for a, b in itertools.combinations(ps, 2)]
    print(f"{label} · 같은 총 빌드 겹침 평균 {sum(overlap)/len(overlap):.2f}")
changed = [k for k in keys if old[k]["won"] != new[k]["won"]]
print("\n승패가 바뀐 판: " + ", ".join(f"{NAMES[g]} {s} {'승→패' if old[(g, s)]['won'] else '패→승'}" for g, s in changed))
