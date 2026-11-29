"""Per-gun balance summary of a zone_pressure tag (2026-11-22, 총기별 밸런스).

Usage: python -X utf8 tools/summarize_gun_balance.py TAG [BASE_TAG]

For each gun: completions, mean region reached, where runs end (region-floor and fight kind),
loss causes (contact / projectile / other), and the median enemy actions per fight by region.
With BASE_TAG the completions of the same seeds are shown side by side.
"""
from pathlib import Path
from collections import Counter, defaultdict
import json
import statistics
import sys

ROOT = Path(__file__).resolve().parents[1] / "qa_runtime/zone_pressure_20261115"
NAMES = {"single": "리벳", "burst": "래칫", "scatter": "스플린터", "heavy": "리액터", "amplifier": "스파이크", "rewinder": "리와인더", "deadbolt": "데드볼트"}


def load(tag):
    runs = defaultdict(dict)
    for folder in sorted((ROOT / tag).iterdir()):
        report = folder / "balance.json"
        if not report.exists():
            continue
        gun, seed = folder.name.rsplit("_", 1)
        data = json.loads(report.read_text(encoding="utf-8"))
        if data.get("endpoints"):  # unfinished runs have no endpoint yet
            runs[gun][int(seed)] = data
    return runs


def ending(data):
    end = data["endpoints"][0]
    if end.get("won"):
        return "완주", ""
    last = data["battles"][-1] if data["battles"] else {}
    kind = " 보스" if last.get("boss") else " 정예" if last.get("elite") else ""
    metrics = last.get("metrics", {})
    enemies = metrics.get("loss_enemies") or []
    cause = "압력탄" if metrics.get("loss") == "projectile" else "접촉" if any(int(e[2]) == 0 for e in enemies) else "기타"
    return "%s-%s%s" % (last.get("region"), last.get("floor"), kind), cause


def main(tag, base=None):
    runs = load(tag)
    base_runs = load(base) if base else {}
    print("| 총 | 완주 | 도달 구역 | 지는 곳 | 원인 | 구역별 적 행동 중앙값 |" + (" 기준 완주 |" if base else ""))
    print("| --- | ---: | ---: | --- | --- | --- |" + (" ---: |" if base else ""))
    for gun in ["single", "burst", "scatter", "heavy", "amplifier", "rewinder", "deadbolt"]:
        seeds = runs.get(gun, {})
        if not seeds:
            continue
        wins, regions, places, causes, turns = 0, [], Counter(), Counter(), defaultdict(list)
        for data in seeds.values():
            place, cause = ending(data)
            if place == "완주":
                wins += 1
                regions.append(5)
            else:
                regions.append(int(place.split("-")[0]))
                places[place] += 1
                causes[cause] += 1
            for battle in data["battles"]:
                if battle.get("metrics"):
                    turns[battle["region"]].append(int(battle["metrics"].get("turns", 0)))
        place_text = ", ".join("%s ×%d" % (k, v) for k, v in places.most_common(4))
        cause_text = ", ".join("%s %d" % (k, v) for k, v in causes.most_common())
        turn_text = " · ".join("%d구역 %s" % (r, statistics.median(v)) for r, v in sorted(turns.items()))
        row = "| %s | %d/%d | %.2f | %s | %s | %s |" % (NAMES.get(gun, gun), wins, len(seeds), statistics.mean(regions), place_text or "—", cause_text or "—", turn_text)
        if base:
            same = [s for s in seeds if s in base_runs.get(gun, {})]
            base_wins = sum(1 for s in same if base_runs[gun][s]["endpoints"][0].get("won"))
            row += " %d/%d |" % (base_wins, len(same))
        print(row)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
