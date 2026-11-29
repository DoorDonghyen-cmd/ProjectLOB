"""에픽·첫 탄 공정 비교 (2026-11-23, 후반 고착 2단계).
측정 정책은 자기 구동핵을 늘 고르고 장착하며, 돌파 계열 4총은 첫 탄으로 늘 철갑탄을 고른다.
QA_EPIC_TAKE=<에픽>(epic_take_<에픽>)과 QA_BUILD=<방향>(first_round_<방향>)의 결과를
같은 7시드의 funnel_shop(현행 기본값, 자기 구동핵 · 정해진 첫 탄)과 견준다.
완료 판정: balance.json에 endpoints가 있고 economy.json이 있는 판만 센다."""
import json, os, collections
base = r"d:\ProjectLoB\worktrees\core-redesign\qa_runtime\zone_pressure_20261115"
SEEDS = {17, 43, 60, 5, 29, 71, 88}
GUNS = ["single", "burst", "scatter", "heavy", "amplifier", "rewinder", "deadbolt"]
NAMES = {"single": "리벳", "burst": "래칫", "scatter": "스플린터", "heavy": "리액터", "amplifier": "스파이크", "rewinder": "리와인더", "deadbolt": "데드볼트"}
OWN = {"single": "siege_drive", "amplifier": "siege_drive", "rewinder": "siege_drive", "deadbolt": "siege_drive", "burst": "volley_drive", "scatter": "volley_drive", "heavy": "thermal_drive"}
EPICS = {"siege_drive": "돌파", "volley_drive": "연쇄", "thermal_drive": "열압", "resonator": "공명기", "inferno": "열폭주", "arc_splitter": "분기"}
BUILDS = {"direct": "철갑탄", "control": "정밀탄", "fire": "천공탄"}

def load(tag):
    out = {}
    folder = os.path.join(base, tag)
    if not os.path.isdir(folder): return out
    for name in os.listdir(folder):
        gun, _, seed = name.rpartition("_")
        if int(seed) not in SEEDS: continue
        try:
            d = json.load(open(os.path.join(folder, name, "balance.json"), encoding="utf-8"))
            if not d.get("endpoints") or not os.path.exists(os.path.join(folder, name, "economy.json")): continue
        except Exception: continue
        e = d["endpoints"][-1]
        out[(gun, int(seed))] = (e["phase"] == "won", int(e["region"]))
    return out

def cell(rows, gun):
    xs = [v for k, v in rows.items() if k[0] == gun]
    if not xs: return "-"
    return f"{sum(w for w, _ in xs)}/{len(xs)} · {sum(r for _, r in xs) / len(xs):.1f}"

base_rows = load("funnel_shop")
print("== 2구역 보스에서 고른 에픽별 완주/판 · 평균 도달 구역 (7시드) ==")
print("| 총 | 자기 구동핵(현행) | " + " | ".join(EPICS.values()) + " |")
print("| --- | ---: | " + " | ".join("---:" for _ in EPICS) + " |")
for gun in GUNS:
    cells = []
    for epic in EPICS:
        cells.append("(자기)" if OWN[gun] == epic else cell(load("epic_take_" + epic), gun))
    print(f"| {NAMES[gun]} | {cell(base_rows, gun)} | " + " | ".join(cells) + " |")
print("\n== 첫 탄 방향 (돌파 계열 4총, 7시드) ==")
print("| 총 | 철갑탄(현행) | 정밀탄 | 천공탄 |")
print("| --- | ---: | ---: | ---: |")
for gun in ["single", "amplifier", "rewinder", "deadbolt"]:
    print(f"| {NAMES[gun]} | {cell(base_rows, gun)} | {cell(load('first_round_control'), gun)} | {cell(load('first_round_fire'), gun)} |")
