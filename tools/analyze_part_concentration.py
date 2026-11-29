"""파츠 쏠림 분석 (2026-11-23): 총기 밸런스 최종 회차(gunr1~4)의 105판에서 많이 쓰인 파츠의 출처와, 3구역 진입 시점·같은 총 기준의 완주 차이. docs/qa/reports/part_concentration_2026-11-23"""
import json, os, collections
root = r"d:\ProjectLoB\worktrees\core-redesign\qa_runtime\zone_pressure_20261115"
latest = {}
for r in ["gunr1", "gunr2", "gunr3", "gunr4"]:
    for folder in os.listdir(os.path.join(root, r)):
        latest[folder] = os.path.join(root, r, folder)
FOCUS = ["third_striker", "opening", "capacitor", "lens", "afterburner", "support_link"]
DRIVES = {"siege_drive", "volley_drive", "thermal_drive"}
source = {p: collections.Counter() for p in FOCUS}
boss1 = collections.Counter()
rows = []
for folder, full in sorted(latest.items()):
    b = os.path.join(full, "balance.json"); e = os.path.join(full, "economy.json")
    if not (os.path.exists(b) and os.path.exists(e)): continue
    end = json.load(open(b, encoding="utf-8"))["endpoints"][-1]
    ledger = json.load(open(e, encoding="utf-8"))["ledger"]
    picks = {}
    first_gate = next((i for i, x in enumerate(ledger) if x["action"] == "gate"), None)
    boss_pick = None
    if first_gate is not None:
        prev = [x for x in ledger[:first_gate] if x["action"] == "reward"]
        if prev: boss_pick = str(prev[-1]["id"])
    if boss_pick: boss1[boss_pick] += 1
    rewarded = {str(x["id"]) for x in ledger if x["action"] == "reward"}
    for p in FOCUS:
        if p not in end["parts"]: continue
        if p == boss_pick: source[p]["1구역 보스"] += 1
        elif p in rewarded: source[p]["전투·정예 보상"] += 1
        else: source[p]["상점·단말기"] += 1
    rows.append({"gun": end["gun"], "won": end["phase"] == "won", "region": int(end["region"]), "parts": set(end["parts"]), "boss_pick": boss_pick})
print("1구역 보스에서 고른 것 (판 수):", ", ".join(f"{k}({v})" for k, v in boss1.most_common(8)))
print()
for p in FOCUS:
    print(f"{p}: " + ", ".join(f"{k} {v}" for k, v in source[p].most_common()))
print()
# Outcome among runs that passed the first boss, with and without each part.
passed = [r for r in rows if r["region"] >= 1]
print(f"1구역 보스를 넘긴 판 {len(passed)} / {len(rows)}")
for p in FOCUS:
    have = [r for r in passed if p in r["parts"]]; lack = [r for r in passed if p not in r["parts"]]
    rate = lambda xs: f"{sum(r['won'] for r in xs)}/{len(xs)} ({100*sum(r['won'] for r in xs)/len(xs):.0f}%)" if xs else "-"
    print(f"{p}: 있음 {rate(have)} · 없음 {rate(lack)}")

print("\n== 시점 맞춤: 3구역 첫 전투 때 가진 파츠 → 그 뒤 완주 ==")
entry_rows = []
for folder, full in sorted(latest.items()):
    b = os.path.join(full, "balance.json")
    if not os.path.exists(b): continue
    d = json.load(open(b, encoding="utf-8"))
    end = d["endpoints"][-1]
    region3 = [x for x in d["battles"] if int(x.get("node", 0)) >= 20000]
    if not region3: continue
    entry_rows.append({"gun": end["gun"], "won": end["phase"] == "won", "parts": set(region3[0]["parts"])})
print(f"3구역에 들어선 판 {len(entry_rows)} / {len(rows)} · 그중 완주 {sum(r['won'] for r in entry_rows)}")
counts = collections.Counter(p for r in entry_rows for p in r["parts"])
for p, n in counts.most_common(12):
    have = [r for r in entry_rows if p in r["parts"]]; lack = [r for r in entry_rows if p not in r["parts"]]
    rate = lambda xs: f"{sum(r['won'] for r in xs)}/{len(xs)} ({100*sum(r['won'] for r in xs)/len(xs):.0f}%)" if xs else "-"
    print(f"{p:16} 보유 {n:2} · 있음 {rate(have)} · 없음 {rate(lack)}")

print("\n== 같은 총 안에서만 비교 (3구역 진입 시점, 있음/없음이 둘 다 있는 총만) ==")
by_gun = collections.defaultdict(list)
for r in entry_rows: by_gun[r["gun"]].append(r)
for p in ["third_striker", "opening", "siege_drive", "lens", "magazine_tail", "volley_drive", "tally", "support_link", "capacitor", "afterburner"]:
    diffs, weight, detail = 0.0, 0, []
    for gun, rs in by_gun.items():
        have = [r for r in rs if p in r["parts"]]; lack = [r for r in rs if p not in r["parts"]]
        if not have or not lack: continue
        d = sum(r["won"] for r in have)/len(have) - sum(r["won"] for r in lack)/len(lack)
        n = min(len(have), len(lack)); diffs += d * n; weight += n
        detail.append(f"{gun}:{sum(r['won'] for r in have)}/{len(have)} vs {sum(r['won'] for r in lack)}/{len(lack)}")
    if weight: print(f"{p:14} 차이 {100*diffs/weight:+.0f}%p  ({'; '.join(detail)})")
    else: print(f"{p:14} 비교할 총 없음")
