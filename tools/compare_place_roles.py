"""Compare zone_pressure climbs on map version 4 and 5 (place roles, 2026-11-19).

Usage: python -X utf8 tools/compare_place_roles.py V4_TAG V5_TAG

Reads each run's endpoint (won, region reached, credits, workshop work) and battles (enemy
actions, emergency resupplies). The maps differ only on two floors, so the runs are paired by
gun and seed, but they diverge from the first changed place on.
"""
from pathlib import Path
import json
import statistics
import sys
from collections import Counter

ROOT = Path(__file__).resolve().parents[1] / "qa_runtime/zone_pressure_20261115"


def runs(tag):
    found = {}
    for folder in sorted((ROOT / tag).iterdir()):
        report = folder / "balance.json"
        if folder.is_dir() and report.exists():
            found[folder.name] = json.loads(report.read_text(encoding="utf-8"))
    return found


def summary(tag):
    data = runs(tag)
    wins, regions, credits, work, emergency, fights = 0, [], [], Counter(), 0, 0
    turns = {}
    for name, d in data.items():
        end = d["endpoints"][0] if d["endpoints"] else {}
        wins += int(bool(end.get("won")))
        last = d["battles"][-1] if d["battles"] else {}
        regions.append(5 if end.get("won") else int(last.get("region", 1)))
        credits.append(int(end.get("credits", 0)))
        work.update(end.get("workshop_work", {}))
        for b in d["battles"]:
            m = b.get("metrics", {})
            if not m:
                continue
            fights += 1
            emergency += int(m.get("emergency", 0))
            turns.setdefault(b["region"], []).append(int(m.get("turns", 0)))
    return {"runs": len(data), "wins": wins, "region_mean": round(statistics.mean(regions), 2) if regions else 0,
            "credits_median": statistics.median(credits) if credits else 0, "work": dict(work), "emergency": emergency,
            "fights": fights, "turns": {r: statistics.median(v) for r, v in sorted(turns.items())}}, data


def main(v4, v5):
    a, da = summary(v4)
    b, db = summary(v5)
    print(f"| | 지도 4 ({v4}) | 지도 5 ({v5}) |")
    print("| --- | ---: | ---: |")
    print(f"| 완주 | {a['wins']}/{a['runs']} | {b['wins']}/{b['runs']} |")
    print(f"| 도달 구역 평균 | {a['region_mean']} | {b['region_mean']} |")
    print(f"| 끝난 때 크레딧 중앙값 | {a['credits_median']} | {b['credits_median']} |")
    print(f"| 전투 수 | {a['fights']} | {b['fights']} |")
    print(f"| 비상 보급 | {a['emergency']} | {b['emergency']} |")
    print(f"| 공방 작업 | {a['work']} | {b['work']} |")
    for r in sorted(set(a["turns"]) | set(b["turns"])):
        print(f"| {r}구역 적 행동 중앙값 | {a['turns'].get(r, '-')} | {b['turns'].get(r, '-')} |")
    print()
    print("| 판 | 지도 4: 결과 · 끝난 곳 | 지도 5: 결과 · 끝난 곳 | 지도 5 공방 작업 |")
    print("| --- | --- | --- | --- |")
    for name in sorted(set(da) & set(db)):
        ea = da[name]["endpoints"][0] if da[name]["endpoints"] else {}
        eb = db[name]["endpoints"][0] if db[name]["endpoints"] else {}
        la = da[name]["battles"][-1] if da[name]["battles"] else {}
        lb = db[name]["battles"][-1] if db[name]["battles"] else {}
        print(f"| {name} | {'완주' if ea.get('won') else '패배'} · {la.get('region')}-{la.get('floor')} | {'완주' if eb.get('won') else '패배'} · {lb.get('region')}-{lb.get('floor')} | {eb.get('workshop_work', {})} |")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
