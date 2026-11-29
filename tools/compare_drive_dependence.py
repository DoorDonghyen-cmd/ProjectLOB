"""Per-gun completion table across zone_pressure tags (drive dependence and 파츠 등급 v3, 2026-11-19).

Usage: python -X utf8 tools/compare_drive_dependence.py TAG [TAG ...]
"""
import json, statistics as st, sys
from pathlib import Path
from collections import Counter
root=Path("qa_runtime/zone_pressure_20261115")
D={"volley_drive","thermal_drive","siege_drive","resonator"}
def load(tag):
    out={}
    for f in sorted((root/tag).iterdir()):
        p=f/"balance.json"
        if p.exists():
            d=json.loads(p.read_text(encoding="utf-8")); e=d["endpoints"][0]
            last=d["battles"][-1] if d["battles"] else {}
            epic=sorted(D & set(e.get("parts",[])))
            out[f.name]=dict(won=bool(e.get("won")), reg=5 if e.get("won") else int(last.get("region",1)), pv=e.get("parts_version"), epic=epic, work=e.get("workshop_work",{}), judged=e.get("workshop_judged",[]))
    return out
tags=sys.argv[1:]
data=[load(t) for t in tags]
print("| 총 | "+" | ".join(tags)+" |")
guns=sorted(set(k.split("_")[0] for k in data[0]))
for g in guns:
    row=[]
    for d in data:
        rs=[d[k] for k in d if k.startswith(g+"_")]
        row.append(f"{sum(r['won'] for r in rs)}/3 ("+" ".join('완' if r['won'] else str(r['reg']) for r in rs)+")")
    print(f"| {g} | "+" | ".join(row)+" |")
for t,d in zip(tags,data):
    w=Counter()
    for v in d.values(): w.update(v["work"])
    print(t,"wins",sum(v['won'] for v in d.values()),"region",round(st.mean(v['reg'] for v in d.values()),2),"pv",set(v['pv'] for v in d.values()),"epic held",sum(1 for v in d.values() if v['epic']),"work",dict(w))
