"""파츠 획득 시점 집계 (2026-12-02). tests/v3_flow_probe.gd 를 QA_TIMELINE=1 로 돌린 출력에서
구역(진행 순서)별 제시(OFFER)·획득(GOT)·첫 파츠·칸이 찬 시점·보관으로 간 파츠를 센다.

    python tools/analyze_part_timeline.py docs/qa/reports/part_timing_2026-12-02/default_v10.txt ...
"""
import re, sys, collections
sys.stdout.reconfigure(encoding="utf-8")
LABEL_TO_ORD = {1:1, 2:2, 6:3, 3:4, 4:5, 5:6}
G = {0:"일반",1:"희귀",2:"에픽"}
def load(path):
    runs = {}; offers=[]; gots=[]
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"RUN (\S+) (\d+) → (\w+) region=(\d+)", line)
        if m: runs[(m[1],m[2])] = (m[3], LABEL_TO_ORD[int(m[4])]); continue
        m = re.match(r"OFFER (\S+) (\d+) z(\d+) (?:f(\d+) )?(\w+) parts=(\S+)(?: rares=(\d+))?(?: credits=(\d+))? ?(?:slots=(\d+))?", line)
        if m:
            parts = [p.split("@")[0].split(":") for p in m[6].split(",")]
            offers.append(dict(gun=m[1], seed=m[2], z=int(m[3]), f=int(m[4] or 0), src=m[5], parts=[(a,int(b)) for a,b in parts], rares=int(m[7] or 0), slots=int(m[9] or -1)))
            continue
        m = re.match(r"GOT (\S+) (\d+) z(\d+) f(\d+) (\w+) (\S+):(\d+) equipped=(\w+)", line)
        if m: gots.append(dict(gun=m[1], seed=m[2], z=int(m[3]), f=int(m[4]), src=m[5], id=m[6], g=int(m[7]), eq=m[8]=="yes"))
    return runs, offers, gots
for path in sys.argv[1:]:
    runs, offers, gots = load(path)
    print("=====", path, "runs", len(runs), "wins", sum(1 for r in runs.values() if r[0]=="won"))
    reach = {z: sum(1 for r in runs.values() if r[1] >= z or r[0]=="won") for z in range(1,7)}
    print("zone reached:", reach)
    # offers per zone/source (runs that showed at least one), and gots
    for kind, rows in (("OFFER", offers), ("GOT", gots)):
        tab = collections.Counter((r["z"], r["src"]) for r in rows)
        print(kind, "per zone (count / runs reaching):")
        for z in range(1,7):
            cells = [f"{s}={tab[(z,s)]}" for s in ("combat","elite","boss","shop","gate") if tab[(z,s)]]
            print(f"  z{z} ({reach[z]} runs): " + " ".join(cells))
    gg = collections.Counter((r["z"], r["g"]) for r in gots)
    print("GOT grade by zone:", {z: {G[g]: gg[(z,g)] for g in range(3) if gg[(z,g)]} for z in range(1,7)})
    # first part
    first = {}
    for r in gots:
        k=(r["gun"],r["seed"])
        if k not in first: first[k]=(r["z"],r["f"],r["src"])
    fc = collections.Counter(first.values())
    print("first part (zone,floor,src):", sorted(fc.items(), key=lambda x:-x[1])[:8], "runs without part:", len(runs)-len(first))
    # parts held at each zone start ~ count of gots before zone
    per_run = collections.defaultdict(list)
    for r in gots: per_run[(r["gun"],r["seed"])].append(r)
    for z in range(2,7):
        vals=[sum(1 for g in per_run[k] if g["z"]<z) for k,r in runs.items() if r[1]>=z or r[0]=="won"]
        if vals: print(f"  parts owned entering z{z}: median {sorted(vals)[len(vals)//2]} range {min(vals)}-{max(vals)} (n={len(vals)})")
    # slots full: first GOT not equipped
    full = collections.Counter()
    for k, lst in per_run.items():
        miss=[g for g in lst if not g["eq"]]
        if miss: full[miss[0]["z"]]+=1
    print("first part that could not be equipped, by zone:", dict(sorted(full.items())))
    stored = collections.Counter((g["src"], G[g["g"]]) for g in gots if not g["eq"])
    print("arrived unequipped (src,grade):", dict(stored))
    # boss/elite with rare competition
    comp = collections.Counter((o["z"], o["src"]) for o in offers if o["src"] in ("boss","elite") and o["rares"]>0)
    print("boss/elite part offers that also had rare cards:", dict(sorted(comp.items())))
    took = collections.Counter((o["z"], o["src"]) for o in offers if o["src"] in ("boss","elite"))
    print("boss/elite part offers:", dict(sorted(took.items())))
    # epic first seen
    ep = collections.Counter()
    for o in offers:
        if any(g==2 for _,g in o["parts"]): ep[(o["z"],o["src"])]+=1
    print("offers containing epic:", dict(sorted(ep.items())))
    shop_aff = [(o["z"]) for o in offers if o["src"]=="shop"]
    print("shop visits with parts by zone:", dict(sorted(collections.Counter(shop_aff).items())))
