"""후반 고착 풀기 비교 (2026-11-23): funnel_old(QA_FUNNEL_LEGACY=1) vs funnel_new, 같은 코드 7총 × 15시드.
완주·도달, 구역 입장 때 같은 총 빌드 겹침, 2구역 보스 에픽 선택, 5구역 빌드의 고정 파츠, 주력 탄.
사용: python tools/compare_funnel.py [old_tag new_tag]"""
import json, os, sys, itertools, collections
root = r"d:\ProjectLoB\worktrees\core-redesign\qa_runtime\zone_pressure_20261115"
NAMES = {"single": "리벳", "burst": "래칫", "scatter": "스플린터", "heavy": "리액터", "amplifier": "스파이크", "rewinder": "리와인더", "deadbolt": "데드볼트"}
old_tag, new_tag = (sys.argv[1], sys.argv[2]) if len(sys.argv) > 2 else ("funnel_old", "funnel_new")
def jacc(a, b): return len(a & b) / len(a | b) if a | b else 1.0

def load(tag):
    runs = {}
    base = os.path.join(root, tag)
    for folder in sorted(os.listdir(base)):
        b = os.path.join(base, folder, "balance.json"); e = os.path.join(base, folder, "economy.json")
        if not (os.path.exists(b) and os.path.exists(e)): continue
        d = json.load(open(b, encoding="utf-8"))
        if not d.get("endpoints"): continue
        end = d["endpoints"][-1]; ledger = json.load(open(e, encoding="utf-8"))["ledger"]
        at = {}
        for x in d["battles"]:
            region = int(x.get("node", 0)) // 10000
            if region not in at: at[region] = frozenset(x["parts"])
        boss = []
        for g in [i for i, x in enumerate(ledger) if x["action"] == "gate"]:
            prev = [x for x in ledger[:g] if x["action"] == "reward"]
            boss.append(str(prev[-1]["id"]) if prev else None)
        mains = collections.Counter(r.split("_")[0] for r in end["deck"] if not r.startswith("basic"))
        runs[(end["gun"], int(end["seed"]))] = {"won": end["phase"] == "won", "region": int(end["region"]), "at": at, "boss": boss,
                                                 "main": mains.most_common(1)[0][0] if mains else "-"}
    return runs

old, new = load(old_tag), load(new_tag)
keys = sorted(set(old) & set(new))
print(f"비교 판 {len(keys)} (이전 {len(old)}, 새 {len(new)})\n")
print("총 | 이전 완주 | 새 완주 | 이전 도달 | 새 도달")
for gun in NAMES:
    ks = [k for k in keys if k[0] == gun]
    if not ks: continue
    print(f"{NAMES[gun]} | {sum(old[k]['won'] for k in ks)}/{len(ks)} | {sum(new[k]['won'] for k in ks)}/{len(ks)} | "
          f"{sum(old[k]['region'] for k in ks)/len(ks):.2f} | {sum(new[k]['region'] for k in ks)/len(ks):.2f}")
print(f"합계 | {sum(old[k]['won'] for k in keys)}/{len(keys)} | {sum(new[k]['won'] for k in keys)}/{len(keys)} | "
      f"{sum(old[k]['region'] for k in keys)/len(keys):.2f} | {sum(new[k]['region'] for k in keys)/len(keys):.2f}")

print("\n== 구역 입장 때 같은 총 빌드 겹침 (이전 → 새) ==")
for region in range(1, 5):
    out = []
    for runs in (old, new):
        vals = []
        for gun in NAMES:
            ps = [runs[k]["at"][region] for k in keys if k[0] == gun and region in runs[k]["at"]]
            vals += [jacc(a, b) for a, b in itertools.combinations(ps, 2)]
        out.append(f"{sum(vals)/len(vals):.2f}" if vals else "-")
    print(f"{region + 1}구역 입장: {out[0]} → {out[1]}")

print("\n== 2구역 보스 에픽 선택 ==")
for label, runs in (("이전", old), ("새", new)):
    picks = collections.Counter(runs[k]["boss"][1] for k in keys if len(runs[k]["boss"]) > 1)
    print(f"{label}: " + ", ".join(f"{p}({n})" for p, n in picks.most_common()))

print("\n== 5구역까지 간 판: 총마다 70% 이상 들어간 파츠 / 주력 탄 ==")
for gun in NAMES:
    for label, runs in (("이전", old), ("새", new)):
        late = [runs[k] for k in keys if k[0] == gun and 4 in runs[k]["at"]]
        if not late: print(f"{NAMES[gun]} {label}: 5구역 도달 없음"); continue
        counts = collections.Counter(p for r in late for p in r["at"][4])
        core = [f"{p}({n}/{len(late)})" for p, n in counts.most_common() if n / len(late) >= 0.7]
        mains = dict(collections.Counter(r["main"] for r in late).most_common(3))
        print(f"{NAMES[gun]} {label} ({len(late)}판): {', '.join(core) or '없음'} · 주력 {mains}")
