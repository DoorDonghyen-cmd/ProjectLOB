"""후반 고착 분석 (2026-11-23, 사용자: "판마다 다른 흐름으로 가기는 한데, 결국 고착화 되는 것 같아").
rarefit_new 105판: 구역별로 같은 총의 빌드가 얼마나 같아지는지, 2구역 보스 에픽 선택, 총마다 거의 늘 들어가는 파츠."""
import json, os, itertools, collections
base = r"d:\ProjectLoB\worktrees\core-redesign\qa_runtime\zone_pressure_20261115\rarefit_new"
NAMES = {"single": "리벳", "burst": "래칫", "scatter": "스플린터", "heavy": "리액터", "amplifier": "스파이크", "rewinder": "리와인더", "deadbolt": "데드볼트"}
def jacc(a, b): return len(a & b) / len(a | b) if a | b else 1.0
runs = []
for folder in sorted(os.listdir(base)):
    b = os.path.join(base, folder, "balance.json"); e = os.path.join(base, folder, "economy.json")
    d = json.load(open(b, encoding="utf-8")); ledger = json.load(open(e, encoding="utf-8"))["ledger"]
    end = d["endpoints"][-1]
    # Parts at the first battle of each region (node 10000 * region + ...).
    at = {}
    for x in d["battles"]:
        region = int(x.get("node", 0)) // 10000
        if region not in at: at[region] = frozenset(x["parts"])
    gates = [i for i, x in enumerate(ledger) if x["action"] == "gate"]
    boss = []
    for g in gates:
        prev = [x for x in ledger[:g] if x["action"] == "reward"]
        boss.append(str(prev[-1]["id"]) if prev else None)
    deck_main = collections.Counter(r.split("_")[0] for r in end["deck"] if not r.startswith("basic"))
    runs.append({"gun": end["gun"], "won": end["phase"] == "won", "at": at, "final": frozenset(end["parts"]), "boss": boss,
                 "main": deck_main.most_common(1)[0][0] if deck_main else "-"})
print("== 구역 입장 때 같은 총 빌드의 겹침 (1 = 완전히 같음) ==")
for region in range(1, 5):
    vals = []
    for gun in NAMES:
        ps = [r["at"][region] for r in runs if r["gun"] == gun and region in r["at"]]
        vals += [jacc(a, b) for a, b in itertools.combinations(ps, 2)]
    print(f"{region + 1}구역 입장: 겹침 {sum(vals)/len(vals):.2f} ({len(vals)}쌍)" if vals else f"{region+1}구역 입장: -")
print("\n== 2구역 보스 에픽 선택 ==")
for gun in NAMES:
    picks = collections.Counter(r["boss"][1] for r in runs if r["gun"] == gun and len(r["boss"]) > 1)
    print(f"{NAMES[gun]}: " + ", ".join(f"{k}({v})" for k, v in picks.most_common()))
print("\n== 5구역까지 간 판에서 총마다 70% 이상 들어간 파츠 ==")
for gun in NAMES:
    late = [r for r in runs if r["gun"] == gun and 4 in r["at"]]
    if not late: continue
    counts = collections.Counter(p for r in late for p in r["at"][4])
    core = [f"{p}({n}/{len(late)})" for p, n in counts.most_common() if n / len(late) >= 0.7]
    mains = collections.Counter(r["main"] for r in late)
    print(f"{NAMES[gun]} ({len(late)}판): {', '.join(core) or '없음'} · 주력 탄 {dict(mains.most_common(3))}")
