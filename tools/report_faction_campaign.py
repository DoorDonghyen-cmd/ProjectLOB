"""Summarize earned late journeys without counting pilots as final samples."""
from pathlib import Path
import hashlib
import html
import json
import shutil

ROOT = Path(__file__).resolve().parents[1]
QA = ROOT / "qa_runtime/faction_campaign_20261120"
OUT = ROOT / "docs/qa/reports/faction_campaign_2026-11-20"
GUNS = {"single": "리벳", "amplifier": "스파이크", "deadbolt": "데드볼트"}
ARMS = {"keep": "주력 유지·개조", "iron": "철갑 보강", "response": "다른 대응탄"}


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def relative(path):
    return path.relative_to(ROOT).as_posix()


def metrics(run):
    battles = run["battles"]
    transactions = run["transactions"]
    return {
        "completed": run["completed"], "battles": len(battles),
        "shots": sum(b["shots"] for b in battles),
        "elapsed": sum(b["turns"] for b in battles),
        "inputs": sum(len(b["actions"]) for b in battles),
        "recycles": sum(b["recycles"] for b in battles),
        "emergencies": sum(b["counts"]["supply"] for b in battles),
        "reloads": sum(b["counts"]["reload"] for b in battles),
        "cooling": sum(b["counts"]["cool"] for b in battles),
        "forced": sum(b["counts"]["forced"] for b in battles),
        "minimum_distance": min(b["minimum_distance"] for b in battles),
        "pre_final_credits": run["milestones"]["before_final"]["credits"],
        "end_credits": run["end"]["credits"],
        "paid": sum(t["before"] - t["after"] for t in transactions),
        "purchases": [t for t in transactions if t["action"] == "purchase"],
        "extra_work": [t for t in transactions if t["action"] == "extra_workshop"],
        "tool_uses": run.get("tool_uses", []),
    }


def main():
    names = [f"{gun}_{seed}_quality" for seed in [17, 18] for gun in GUNS]
    names.append("deadbolt_43_quality")
    sources, results = [], []
    for name in names:
        path = QA / name / "summary.json"
        data = read(path)
        assert data["reached_fork"] and not data["failures"] and len(data["runs"]) == 3, name
        sources.append({"path": relative(path), "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                        "owned_tools": data["owned_tools"], "checks": data["checks"],
                        "prefix_source": data["prefix"]["source"]})
        for run in data["runs"]:
            assert not any(b["used_search"] for b in run["battles"])
            final = run["battles"][-1]
            assert final["kind"] == "boss" and final["phase"] == "reward"
            assert all(e["hp"] <= 0 for e in final["end_enemies"]), "last active escort survived"
            result = {"gun": run["gun"], "seed": run["seed"], "arm": run["arm"],
                      "start": run["start"], "metrics": metrics(run), "source": run["source"],
                      "decisions": run["decisions"], "transactions": run["transactions"],
                      "battles": [{k: v for k, v in b.items() if k not in ["actions", "end_enemies"]}
                                  for b in run["battles"]]}
            results.append(result)
    OUT.mkdir(parents=True, exist_ok=True)
    for path in (QA / "restore_ui").glob("*.png"):
        shutil.copy2(path, OUT / path.name)
    checks = read(QA / "restore_check/checks.json")
    ui = read(QA / "restore_ui/ui.json")
    assert not checks["failures"] and not ui["failures"]
    final_hashes = read(QA / names[0] / "source_hashes.json")["files"]
    assert all(read(QA / name / "source_hashes.json")["files"] == final_hashes for name in names)
    assert all(hashlib.sha256((ROOT / path).read_bytes()).hexdigest() == value
               for path, value in final_hashes.items()), "runtime code changed during measurement"
    early = []
    for gun in ["single", "amplifier"]:
        data = read(QA / f"{gun}_43/summary.json")
        loss = data["prefix"]["battles"][-1]
        tools = read(QA / f"{gun}_43_tools/summary.json")
        early.append({"gun": gun, "seed": 43, "region": 2, "floor": 7,
                      "loss": loss["loss"], "remaining": loss["remaining"],
                      "end_enemies": loss["end_enemies"],
                      "owned_tools_retry_passed": tools["reached_fork"],
                      "tool_uses": tools["prefix"].get("tool_uses", []),
                      "source": relative(QA / f"{gun}_43/summary.json")})
    summary = {"sources": sources, "runs": results, "early_losses": early,
               "completions": sum(r["metrics"]["completed"] for r in results),
               "battles": sum(r["metrics"]["battles"] for r in results),
               "actual_ammo_purchase_arms": sum(bool(r["metrics"]["purchases"]) for r in results if r["arm"] != "keep"),
               "restore_checks": checks, "restore_ui": ui,
               "runtime_hashes": final_hashes,
               "policy_sha256": hashlib.sha256((ROOT / "새-게임-프로젝트/tests/faction_campaign_journey.gd").read_bytes()).hexdigest()}
    (OUT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = [
        "# 구역 대응을 합친 실제 후반 진행",
        "2026-11-20 · 지도6 · 해진 작업복 · 승천0 · 리벳/스파이크/데드볼트",
        "",
        "실제 획득한 7개 후반 진입 저장에서 주력 유지·철갑 보강·다른 대응탄을 비교했다. "
        f"최종 비교 {len(results)}경로/{summary['battles']}전투가 모두 마지막 호위와 최종 보스를 처치했다. "
        "재순환·일반 비상 보급은 0회였다. **추가 철갑 구매가 필수인 결과는 나오지 않았다.** "
        "유지 덱에도 원래 철갑/특수탄이 있으므로 ‘철갑 없이 자연 완주’를 뜻하지 않는다.",
        "",
        "반면 충분히 성장한 조합은 후반 대부분을 넉넉히 넘기고, 대응탄을 사도 최종전 직전 크레딧이 많이 남았다. "
        "시드43의 리벳/스파이크는 2구역 관문에서 막혔다. **후반 균형 완료가 아니라 성장 편차·후반 소비 가치가 다음 과제라는 결과**다. "
        "이번 본편 수정은 새 3구역 상점의 이어하기 결함 한 건이며 적 HP·파츠·보상·가격은 유지했다.",
        "",
        "## 같은 저장의 세 선택",
        "",
        "| 총기·시드 | 선택 | 완주 | 발사한 탄 | 경과 행동 | 냉각/교체 | 강제 냉각 | 지출 | 최종전 직전 Cr |",
        "| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for r in results:
        m = r["metrics"]
        lines.append(f"| {GUNS[r['gun']]} {r['seed']} | {ARMS[r['arm']]} | {'통과' if m['completed'] else '패배'} | {m['shots']} | {m['elapsed']} | {m['cooling']}/{m['reloads']} | {m['forced']} | {m['paid']:.0f} | {m['pre_final_credits']:.0f} |")
    lines += [
        "",
        "발사한 탄·경과 행동·입력 수는 구분한다. 표의 경과 행동은 모델의 turns 차이이며, 입력/요격/층별 수치는 summary.json에 남겼다. "
        "다른 구매로 이후 진열·획득도 달라질 수 있어 여정 전체의 비교다. 한 발의 피해 인과 비교로 해석하지 않는다.",
        "",
        "## 선택 가치와 남은 문제",
        "",
        "- 리벳17: 유지 146발/167행동 → 다른 대응탄 130발/135행동. 전이·방열과 소이·방열을 실제 구매했다. "
        "철갑은 141발/158행동이다. 모든 구매가 같은 정도로 좋지는 않다.",
        "- 스파이크17: 유지 138발/234행동 → 철갑 141발/233행동, 다른 대응탄 125발/203행동. "
        "철갑을 더 샀다고 총 발수가 무조건 줄지는 않았다.",
        "- 데드볼트 등 일부 진열에는 원하는 철갑이 없거나 보유한 대응탄이 이미 목표 수량을 채웠다. "
        "실제로 거래하지 못한 분기는 **구매 성공 사례로 세지 않는다**. 구매/거절/진열을 전부 원본과 요약에 남겼다.",
        f"- 대응탄 두 갈래 14회 중 실제 구매가 일어난 갈래는 {summary['actual_ammo_purchase_arms']}회다. "
        "데드볼트17/43의 철갑 갈래는 진열된 철갑이 없어 미구매다. 최종전 직전 잔액은 249~358Cr으로, 후반 소비 과제가 남는다.",
        "- 17/18의 후반 진입 조합은 모두 돌파 구동핵을 보유한다. 자동 획득 정책이 현재 제시된 에픽을 우선 고른 결과다. "
        "이 표본으로 일반·희귀만의 완주나 구동핵 비필수를 결론내릴 수 없다.",
        "- 후기 상점의 진열이 원래 탄 계열·빌드에 묶이는 것과 초기 목표 수량이 채워지는 것을 구분해야 한다. "
        "돈이 없어서 못 산 상황과 구매를 끝낸 상황을 섞어 가격 문제로 처리하지 않는다.",
        "- 구매 필수를 만들거나 적 HP를 한꺼번에 올리지 않았다. 다음 비교는 같은 획득/공개 운용에서 "
        "에픽을 다른 파츠로 대체한 성장 경로와 돌파 조합을 나누고, 후반 진열이 새 구역의 위협에도 맞는지 보는 것이다.",
        "",
        "## 출처·운용·범위",
        "",
        "- 원정 시드17/18/43, 세 총기 총 9개 획득 경로를 사용했다. 7개가 4구역 입구까지 왔고 각 3갈래로 나눴다. "
        "17의 앞 두 구역은 이전 구역 대응 검증의 실제 획득 저장을 재사용했고, 18/43은 이번 새 원정이다. "
        "6구역 순서는 내부 번호0/1/5/2/3/4다. report의 display_region이 실제 화면의 구역 번호다.",
        "- 각 분기는 동일한 4구역 입구 저장에서 시작한다. 실제 제시 보상/재고/가격과 획득 크레딧만 사용했다. "
        "덱/파츠 무료 주입, 강제 승리, 미래 드로 탐색은 없다. 비교용 장전 난수는 원정별로 고정했으며 실제 본편은 독립 난수를 사용한다.",
        "- 유지: 새 대응탄을 사지 않고 무료 작업, 가능할 때 구역당 기존 파츠 추가 작업 1회. "
        "철갑: 진열된 철갑을 목표 수량까지 구매. 다른 대응탄: 정원 차단·충격/소이·방열, 귀족 전격/정밀/우회, 중앙 파쇄/우회/전격/차단을 우선한다. "
        "한 상점에서 한 번 구매하며 재진열하지 않는다. 상위 압축탄은 시작 특수탄과 따로 센다. 빈 장착 칸과 관문 성장은 공통 정책이다.",
        "- 공개 탄창/열/거리/예고로 정하는 기존 생존 운용이다. 시드18은 실제 보유 도구의 선택도 허용했고 사용 내역을 별도 기록했다. "
        "시드43 실패의 도구 재시도도 원본과 분리했다. 이를 사람 승률·숙련도·재미로 부르지 않는다.",
        "- 초기 목표 수량이 압축탄도 같은 계열로 셌던 비교는 *_17, *_18, deadbolt_43_fixed에 보존했다. "
        "최종 표에는 *_quality 7개의 결과만 사용한다. 복구 수정 전 deadbolt_43의 실패도 보존했다. "
        "원본 경로/해시/출처 사슬은 summary.json, 모든 입력과 전후 저장은 qa_runtime/faction_campaign_20261120에 있다.",
        "",
        "## 새 3구역 상점 이어하기 수정",
        "",
        "원인: 실제 상점 진열은 새 주거 통제구(내부5)를 중반 묶음 대상으로 포함했지만 Live의 저장 검사에서는 내부1/2만 허용했다. "
        "데드볼트43의 3구역5층에서 실제 소이·전이 묶음 저장이 거절됐다. 지도6의 내부5에만 중반 묶음 검사를 확장했다. "
        "옛 지도, 가격·탄 구성·거래 중복 검사는 유지한다. 실패 저장은 tests/fixtures/faction_patrol_shop.json에 의미 변경 없이 보존했다.",
        "",
        "- 구매 전 재고/덱/보유금, 실제 18Cr 구매와 두 장 교체, 구매 후/퇴장 후 저장, 중복 구매 거절, "
        "잘못된 가격/구성/ID/교체 수량 거절, 구지도 범위: **18검사 통과**.",
        "- 실제 타이틀의 ‘원정 계속’ → 상점 → 묶음 터치 구매 → 화면 재생성 → ‘원정 계속’: "
        "**1280×800·844×390, 28검사 통과**. 작은 화면의 버튼과 구매 표시를 내부 시각 확인했다. 실기기 판독/체감은 아직 확인 전이다.",
        "- 관련 회귀: 본편 정산734, 본편 정산 UI312, 상점 단말428, 구역 대응215, 6구역 규칙330 통과. "
        "새 두 검사는 tools/run_current_ui_checks.ps1에 등록했다. 전투 HUD 전체는 이번 저장 수정 뒤 다시 실행하지 않았으며 이전 통과 기록과 구분한다.",
        "",
        "![작은 화면 구매 전](before_844x390.png)",
        "![작은 화면 구매 후 이어하기](after_844x390.png)",
        "![PC 구매 후 이어하기](after_1280x800.png)",
        "",
        "## 재현",
        "",
        "도구: tools/run_faction_campaign.ps1 -Gun single -Seed 18 -OwnedTools. "
        "기존 출력은 덮어쓰지 않으므로 재측정은 -Label로 새 이름을 사용한다. "
        "-Source에는 실제 진입 저장을 줄 수 있다. 검사는 격리 APPDATA/LOCALAPPDATA에서만 실행한다.",
        "",
        "저장 회귀: tools/run_current_ui_checks.ps1 -Only faction_shop_restore,faction_shop_restore_ui -Parallel 2.",
        "",
        "APK·커밋·푸시·실제 플레이어 저장 변경 없음. 자동 완주와 사람 재미, PC 작은 창과 Galaxy 실기기 검증은 별개다.",
    ]
    text = "\n".join(lines) + "\n"
    (OUT / "README.md").write_text(text, encoding="utf-8")
    table = "<table><thead><tr>" + "".join(f"<th>{s}</th>" for s in ["총기/시드", "선택", "탄", "경과 행동", "지출", "최종전 직전 Cr"]) + "</tr></thead><tbody>"
    for r in results:
        m = r["metrics"]
        table += "<tr>" + "".join(f"<td>{html.escape(str(v))}</td>" for v in [GUNS[r["gun"]]+" "+str(r["seed"]), ARMS[r["arm"]], m["shots"], m["elapsed"], int(m["paid"]), int(m["pre_final_credits"])]) + "</tr>"
    table += "</tbody></table>"
    page = f'''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>6구역 후반 진행 검증</title>
<style>body{{font:17px/1.65 system-ui;background:#191916;color:#e7e4d9;margin:36px auto;padding:0 22px;max-width:1100px}}h1{{font-size:28px}}a{{color:#dac78f}}table{{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums}}th,td{{padding:8px;border-bottom:1px solid #45453c;text-align:left}}img{{max-width:100%;image-rendering:auto}}section{{margin:30px 0}}p{{max-width:950px}}</style>
<h1>6구역 후반 진행·상점 이어하기</h1><p>2026-11-20 · 실제 획득 저장 7개 × 세 선택 = {len(results)}경로 · {summary['battles']}전투</p>
<p>최종 비교는 모두 완주했다. 추가 철갑 구매가 필수인 결과는 없었지만, 초기 성장 편차와 남는 후반 크레딧은 여전히 과제다. 유지 덱에도 원래 철갑과 특수탄이 있으며, 이 결과는 에픽 없는 완주를 증명하지 않는다.</p>
<p>새 3구역 상점의 대응탄 묶음 저장이 불러오기에 실패하는 결함을 수정했다. 실제 구매와 타이틀 이어하기를 PC·작은 화면에서 확인했다. 게임의 피해·HP·가격은 유지했다.</p>
<p><a href="README.md">출처·정책·실패·검증 한계 전체</a> · <a href="summary.json">수치·거래·층별 결과</a></p>{table}
<section><h2>구매 전·후 이어하기</h2><p>상점 구매 전과 구매 후 재시작. 잔액56→38 Cr, 묶음은 한 번만 결제된다.</p><img src="before_844x390.png" alt="작은 화면 구매 전"><img src="after_844x390.png" alt="작은 화면 구매 후 이어하기"><img src="after_1280x800.png" alt="PC 구매 후 이어하기"></section></html>'''
    (OUT / "index.html").write_text(page, encoding="utf-8")
    print(json.dumps({k: summary[k] for k in ["completions", "battles", "actual_ammo_purchase_arms"]}))
    print("pre-final range", min(r["metrics"]["pre_final_credits"] for r in results), max(r["metrics"]["pre_final_credits"] for r in results))
    print("written", relative(OUT))


if __name__ == "__main__":
    main()
