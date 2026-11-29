"""Summarise zone_pressure climbs (tools/run_zone_pressure.ps1) per tag and region.

Usage: python -X utf8 tools/summarize_zone_pressure.py TAG [TAG ...]
Counts only battles the climb actually played; a lost run stops adding battles.
"""
from pathlib import Path
import json
import statistics
import sys

ROOT = Path(__file__).resolve().parents[1] / "qa_runtime/zone_pressure_20261115"


def load(tag):
    runs = []
    for folder in sorted((ROOT / tag).iterdir()):
        report = folder / "balance.json"
        if folder.is_dir() and report.exists():
            runs.append((folder.name, json.loads(report.read_text(encoding="utf-8"))))
    return runs


def summarise(tag):
    runs = load(tag)
    wins, ends, regions = 0, [], {}
    for name, data in runs:
        end = data["endpoints"][0] if data["endpoints"] else {}
        battles = data["battles"]
        last = battles[-1] if battles else {}
        if end.get("won"):
            wins += 1
        else:
            kind = "boss" if last.get("boss") else "elite" if last.get("elite") else "normal"
            ends.append(f"{name}: {last.get('region')}구역 {last.get('floor')}층 {kind}")
        for b in battles:
            m = b.get("metrics", {})
            if not m:
                continue
            row = regions.setdefault(b["region"], {"n": 0, "turns": [], "spent": 0, "total": 0, "icpt_fights": 0, "icpt": 0, "emerg": 0, "lost": 0, "tools": 0})
            row["tools"] += len(m.get("tools", []))
            row["n"] += 1
            row["turns"].append(m["turns"])
            row["total"] += m["turns"]
            row["spent"] += m.get("cool_turns", 0) + m.get("reload_turns", 0) + m.get("emergency_turns", 0)
            row["icpt"] += m.get("intercepts", 0)
            row["icpt_fights"] += int(m.get("intercepts", 0) > 0)
            row["emerg"] += m.get("emergency", 0)
            row["lost"] += int(not b.get("solved"))
    print(f"## {tag}: 완주 {wins}/{len(runs)}")
    print("| 구역 | 전투 | 적 행동 중앙값 | 냉각·교체·보급 비중 | 요격 전투 / 요격 탄 | 비상 보급 | 정비 도구 | 패배 |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for region in sorted(regions):
        r = regions[region]
        share = round(100 * r["spent"] / r["total"]) if r["total"] else 0
        print(f"| {region}구역 | {r['n']} | {statistics.median(r['turns'])} | {share}% | {r['icpt_fights']} / {r['icpt']} | {r['emerg']} | {r['tools']} | {r['lost']} |")
    if ends:
        print("패배 위치: " + "; ".join(ends))
    print()


if __name__ == "__main__":
    for tag in sys.argv[1:]:
        summarise(tag)
