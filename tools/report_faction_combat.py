"""Package actual Godot captures and paired combat measurements without image edits."""
from pathlib import Path
from collections import defaultdict
import hashlib
import html
import json
import shutil
import statistics
from datetime import datetime, timezone

REPO = Path(__file__).resolve().parents[1]
QA = REPO / "qa_runtime/faction_counters_20261120"
REPORT = REPO / "docs/qa/reports/faction_counters_2026-11-20"
GUNS = {"single": "리벳", "amplifier": "스파이크", "deadbolt": "데드볼트"}
VARIANTS = {"keep": "주력 유지", "no_iron": "철갑·파쇄 제외", "iron": "철갑 보강",
            "shatter": "파쇄 보강", "fire": "소이 보강", "support": "우회·차단·전격 보강"}

def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))

def main():
    REPORT.mkdir(parents=True, exist_ok=True)
    rules = load(QA / "rules/rules.json")
    ui = load(QA / "ui/ui.json")
    data = load(QA / "compare/compare.json")
    late = load(QA / "late/late.json")
    assert not any(x["failures"] for x in [rules, ui, data, late])
    for folder, filename in [("rules", "rules.json"), ("ui", "ui.json"), ("compare", "compare.json"), ("late", "late.json")]:
        shutil.copy2(QA / folder / filename, REPORT / filename)
    captures = []
    for extent in ["1280x800", "844x390"]:
        captures.extend(f"{kind}_{extent}_impact.png" for kind in ["basic_p5", "pierce_p5", "shatter"])
        captures.extend(f"support_{extent}_{state}.png" for state in ["linked", "interrupted", "details"])
    captures += ["garden_recovery_844x390.png", "garden_recovery_impact.png"]
    for name in captures:
        shutil.copy2(QA / "ui" / name, REPORT / name)
    groups = defaultdict(list)
    for row in data["comparisons"]:
        groups[(row["gun"], row["display_region"], row["role"], row["baseline"], row["variant"])].append(row)
    for row in late["comparisons"]:
        groups[(row["gun"], 3, "late", row["baseline"], row["variant"])].append(row)
    metric_rows = []
    for gun in GUNS:
        for region, role in [(2, "normal"), (2, "boss"), (3, "normal"), (3, "elite"), (3, "late")]:
            label = f"{GUNS[gun]} · {region}구역 · " + {"normal": "일반", "boss": "관문", "elite": "정예", "late":"후반 일반"}[role]
            values = []
            for variant in VARIANTS:
                samples = groups[(gun, region, role, False, variant)]
                values.append(f"<td>{statistics.mean(x['shots'] for x in samples):.1f}<small>{statistics.mean(x['turns'] for x in samples):.1f}행동 · {sum(x['won'] for x in samples)}/3 통과</small></td>")
            metric_rows.append(f"<tr><th>{label}</th>{''.join(values)}</tr>")
    updated = [r for r in data["comparisons"] if not r["baseline"]]
    no_iron = [r for r in updated if r["variant"] == "no_iron"]
    summary = {
        "normalized_math": {"before_armor": 20, "armor": 5, "ordinary": 10, "penetration5": 20},
        "native_ui": {"ordinary_raw": 6, "ordinary_landed": 3, "iron_raw": 6, "iron_landed": 6},
        "rules_checks": rules["checks"], "ui_checks": ui["checks"],
        "comparison_checks": data["checks"], "paired_battles": len(data["comparisons"]),
        "current_wins": sum(r["won"] for r in updated), "current_battles": len(updated),
        "no_iron_wins": sum(r["won"] for r in no_iron), "no_iron_battles": len(no_iron),
        "late_paired_battles": len(late["comparisons"]),
        "late_current_wins": sum(r["won"] for r in late["comparisons"] if not r["baseline"]),
        "late_current_battles": sum(not r["baseline"] for r in late["comparisons"]),
        "current_recycles": sum(r["recycles"] for r in updated),
        "current_emergency": sum(r["counts"]["supply"] for r in updated),
        "prefixes": [{"gun": p["gun"], "baseline": p["baseline"], "end": p["end"],
                      "battles": len(p["battles"]), "assisted": p["assisted"]} for p in data["prefixes"]],
        "limits": "Three guns; one natural campaign seed17 through region2, earned region3 entry. Paired authored encounters use three draw seeds17/43/60 and controlled unpaid deck substitutions. No six-region full-climb, physical Galaxy or human-fun claim.",
    }
    (REPORT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    source_files = list((REPO / "새-게임-프로젝트/redesign").rglob("*.gd"))
    source_files += list((REPO / "새-게임-프로젝트/tests").glob("faction_combat*.gd"))
    source_files += [REPO / "tools/run_faction_combat.ps1", REPO / "tools/report_faction_combat.py"]
    manifest = {"captured_utc": datetime.now(timezone.utc).isoformat(),
                "kind": "source snapshot after verification; not a retroactive run-start manifest",
                "files": {str(p.relative_to(REPO)).replace("\\", "/"): hashlib.sha256(p.read_bytes()).hexdigest() for p in source_files}}
    (REPORT / "source_hashes.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    style = """body{max-width:1500px;margin:24px auto;padding:0 16px;background:#171a19;color:#e8e1d3;font:15px/1.7 system-ui,sans-serif}p{color:#c7c9c0}a{color:#dfbd80}img{width:100%;height:auto;image-rendering:pixelated}.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}.pair{display:grid;grid-template-columns:1fr 1fr;gap:12px}.scroll{overflow:auto}table{border-collapse:collapse;min-width:1100px;width:100%}td,th{text-align:left;border-bottom:1px solid #49504b;padding:9px}td small{display:block;color:#adb9b0;white-space:nowrap}section{margin:36px 0}@media(max-width:850px){.grid,.pair{grid-template-columns:1fr}}"""
    gallery = "".join(f'<div><b>{title}</b><img src="{name}_1280x800_impact.png"></div>'
                      for name, title in [("basic_p5", "일반탄 · 원피해6 → 3"), ("pierce_p5", "철갑탄 · 원피해6 → 6"), ("shatter", "파쇄탄 · HP 피해 없이 장갑5 → 2")])
    document = f"""<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>구역별 대응과 중장갑 — 본편 검증</title><style>{style}</style>
<h1>구역별 대응과 중장갑</h1>
<p>2구역 금형 계열·6구역 중장병 장갑5 / 3구역 감시기의 전열 방호 연결 / 4구역 도약 후 노출 직접 피해+25%. 1구역 무리와 5구역 차폐는 기존 특징 유지.</p>
<p>장갑 공식은 1당10% 그대로. 실제 감쇠·관통·파쇄에 다른 반응을 주며 파츠별 피해 색은 유지한다. 아래 이미지는 Godot 원본 캡처다.</p>
<p>기능 {rules['checks']} · 실제 UI {ui['checks']} 통과. 대표 변경안 {sum(r['won'] for r in updated)}/{len(updated)}, 철갑·파쇄 제외 {sum(r['won'] for r in no_iron)}/{len(no_iron)} 통과. 후반 보호막+방호 편성도 추가108비교에서 변경안54/54 통과. 비교는 자동 정책의 가능성·선택 비용이며 사람 재미의 확정이 아니다.</p>
<p><a href="README.md">결정·검증 범위</a> · <a href="summary.json">요약 수치</a> · <a href="compare.json">원본 비교</a> · <a href="source_hashes.json">검증 후 코드 해시</a></p>
<section><h2>중장갑 — 같은 실제 원피해6</h2><div class="grid">{gallery}</div><details><summary>844×390 작은 화면</summary><div class="grid">""" + "".join(f'<img src="{name}_844x390_impact.png">' for name in ["basic_p5", "pierce_p5", "shatter"]) + """</div></details></section>
<section><h2>3구역 — 지원 연결과 차단</h2><p>감시기 바로 앞 기계에 방호+2. 감시기는 우회탄이 닿는 두 번째 위치로 배치한다. 감시기 처치 또는 방호받는 적을 차단하면 연결이 해제된다. HP 카드의 연결 아이콘 옆 화살표는 현재 대상 번호다.</p>
<div class="pair"><div><b>연결 · 유효 장갑5</b><img src="support_844x390_linked.png"></div><div><b>앞 적 차단 · 방호 해제</b><img src="support_844x390_interrupted.png"></div></div><details><summary>실제 터치로 연 상세</summary><img src="support_844x390_details.png"></details></section>
<section><h2>4구역 — 도약 후 노출</h2><p>이미 있는 휴식 상태를 ‘노출’로 읽고 직접 화력을 모을 기회를 준다. 아래는 실제 공개 사격을 확인하기 위해 보스를 앞으로 둔 통제된 도약 직후 상태다.</p><img src="garden_recovery_844x390.png"></section>
<section><h2>같은 획득 덱 · 평균 발수 / 적 행동</h2><p>리벳·스파이크·데드볼트, 셔플17/43/60. 각 칸은 평균 발수이며 아래는 평균 적 행동과 통과 수다. 탄종 교체는 비용 없는 통제 비교로, 실제 상점 구매의 기대값이나 전 구역 균형을 뜻하지 않는다.</p><div class="scroll"><table><tr><th>전투</th>""" + "".join(f"<th>{html.escape(v)}</th>" for v in VARIANTS.values()) + "</tr>" + "".join(metric_rows) + """</table></div></section>
<p>원정 시드17의 실제 보상·구매로 세 총기 모두 2구역 관문을 지나 3구역 입구까지 도달했다. 3구역 일반·정예는 이 입구 저장을 복제한 대표 전투 비교다. 전체 6구역 완주·갤럭시 실기기·청취 및 사람의 선택 이해도는 후속.</p></html>"""
    (REPORT / "index.html").write_text(document, encoding="utf-8")
    print(json.dumps({k: summary[k] for k in ["rules_checks", "ui_checks", "paired_battles", "current_wins", "current_battles", "no_iron_wins", "no_iron_battles"]}, ensure_ascii=False))

if __name__ == "__main__":
    main()
