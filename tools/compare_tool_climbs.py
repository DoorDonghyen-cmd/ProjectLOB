"""Paired comparison of zone_pressure climbs with and without 정비 도구 (2026-11-17).

Usage: python -X utf8 tools/compare_tool_climbs.py OFF_TAG USE_TAG

Two climbs of the same gun and seed are identical until the first tool is used; after that the
draws diverge. So the fair comparison is the battle where each run first used a tool: both runs
entered it from the same state. Later battles are reported only as the run outcome.
"""
from pathlib import Path
import json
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


def spent(m):
    return m.get("cool_turns", 0) + m.get("reload_turns", 0) + m.get("emergency_turns", 0)


def main(off_tag, use_tag):
    off, use = runs(off_tag), runs(use_tag)
    first_rows, outcome_rows, uses = [], [], Counter()
    for name in sorted(set(off) & set(use)):
        a, b = off[name], use[name]
        a_end = a["endpoints"][0] if a["endpoints"] else {}
        b_end = b["endpoints"][0] if b["endpoints"] else {}
        a_last = a["battles"][-1] if a["battles"] else {}
        b_last = b["battles"][-1] if b["battles"] else {}
        used = [(bt, bt.get("metrics", {}).get("tools", [])) for bt in b["battles"] if bt.get("metrics", {}).get("tools")]
        for _, tools in used:
            uses.update(tools)
        outcome_rows.append((name, a_end.get("won"), f"{a_last.get('region')}-{a_last.get('floor')}", b_end.get("won"), f"{b_last.get('region')}-{b_last.get('floor')}", len(used), b_end.get("tools_left", [])))
        if not used:
            continue
        first, tools = used[0]
        twin = next((bt for bt in a["battles"] if bt["node"] == first["node"]), None)
        if twin is None:
            continue
        ma, mb = twin.get("metrics", {}), first.get("metrics", {})
        kind = "boss" if first.get("boss") else "elite" if first.get("elite") else "normal"
        first_rows.append((name, first["region"], first["node"], kind, "+".join(tools), twin.get("solved"), first.get("solved"), ma.get("turns"), mb.get("turns"), spent(ma), spent(mb), ma.get("emergency", 0), mb.get("emergency", 0)))
    print(f"## 짝 비교 — 처음 도구를 쓴 전투 ({off_tag} 대 {use_tag})")
    print("| 판 | 구역 | 장소 | 종류 | 쓴 도구 | 승리 끔→켬 | 적 행동 끔→켬 | 냉각·교체·보급 행동 끔→켬 | 비상 보급 끔→켬 |")
    print("| --- | ---: | ---: | --- | --- | --- | --- | --- | --- |")
    better = worse = same = 0
    for r in first_rows:
        print(f"| {r[0]} | {r[1]} | {r[2]} | {r[3]} | {r[4]} | {r[5]}→{r[6]} | {r[7]}→{r[8]} | {r[9]}→{r[10]} | {r[11]}→{r[12]} |")
        if r[6] and not r[5]: better += 1
        elif r[5] and not r[6]: worse += 1
        elif r[8] is not None and r[7] is not None:
            if r[8] < r[7]: better += 1
            elif r[8] > r[7]: worse += 1
            else: same += 1
    print(f"\n도구 쪽이 나음 {better} · 나쁨 {worse} · 같음 {same} (승패가 같으면 적 행동 수로 판정)\n")
    print("## 판 결과 (첫 사용 뒤로는 진행이 갈라져 우연이 섞임)")
    print("| 판 | 끔: 완주 · 끝난 곳 | 켬: 완주 · 끝난 곳 | 도구 쓴 전투 | 끝에 남은 도구 |")
    print("| --- | --- | --- | ---: | --- |")
    for r in outcome_rows:
        print(f"| {r[0]} | {'완주' if r[1] else '패배'} · {r[2]} | {'완주' if r[3] else '패배'} · {r[4]} | {r[5]} | {', '.join(r[6]) or '-'} |")
    print("\n쓴 도구: " + ", ".join(f"{k} {v}" for k, v in uses.most_common()))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
