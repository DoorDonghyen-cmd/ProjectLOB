"""빌드 다양성 (2026-11-22): 같은 총 15시드의 마지막 파츠 조합이 얼마나 다른지. docs/qa/reports/part_concentration_2026-11-23"""
import json, os, itertools, collections, sys
base = r"d:\ProjectLoB\worktrees\core-redesign\qa_runtime\zone_pressure_20261115\gunr4"
NAMES = {"single":"리벳","burst":"래칫","scatter":"스플린터","heavy":"리액터","amplifier":"스파이크","rewinder":"리와인더","deadbolt":"데드볼트"}
runs = collections.defaultdict(list)
root = os.path.dirname(base)
latest = {}
for r in ["gunr1","gunr2","gunr3","gunr4"]:
    for folder in os.listdir(os.path.join(root, r)):
        latest[folder] = os.path.join(root, r, folder)
for folder, full in sorted(latest.items()):
    path = os.path.join(full, "balance.json")
    if not os.path.exists(path): continue
    d = json.load(open(path, encoding="utf-8"))
    if not d.get("endpoints"): continue
    e = d["endpoints"][-1]
    fam = lambda r: r.split("_")[0]
    deck_fams = collections.Counter(fam(r) for r in e["deck"] if fam(r) != "basic")
    runs[e["gun"]].append({"seed": e["seed"], "parts": frozenset(e["parts"]), "region": e["region"], "phase": e["phase"],
                           "top": tuple(f for f, _ in deck_fams.most_common(2))})
def jacc(a, b): return len(a & b) / len(a | b) if a | b else 1.0
all_parts = collections.Counter()
print("총 | 판 | 파츠 겹침 평균(자카드) | 서로 다른 파츠 조합 | 가장 흔한 파츠(판 수) | 주력 탄 2종 조합 수")
for gun, rs in runs.items():
    pairs = [jacc(a["parts"], b["parts"]) for a, b in itertools.combinations(rs, 2)]
    counts = collections.Counter(p for r in rs for p in r["parts"])
    all_parts.update(counts)
    common = ", ".join(f"{p}({n})" for p, n in counts.most_common(3))
    tops = len(set(frozenset(r["top"]) for r in rs))
    print(f"{NAMES[gun]} | {len(rs)} | {sum(pairs)/len(pairs):.2f} | {len(set(r['parts'] for r in rs))} | {common} | {tops}")
total = sum(len(v) for v in runs.values())
print("\n전체 판", total, "· 한 번이라도 쓰인 파츠", len(all_parts))
print("가장 흔한 파츠:", ", ".join(f"{p}({n})" for p, n in all_parts.most_common(8)))
