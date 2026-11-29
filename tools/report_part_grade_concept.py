"""Archive the isolated native design proposal without changing production UI."""
from pathlib import Path
import hashlib
import json
import shutil

ROOT = Path(__file__).resolve().parents[1]
QA = ROOT / "qa_runtime/part_grade_concept_20261121"
OUT = ROOT / "docs/qa/reports/part_grade_concept_2026-11-21"
SAMPLE = "새-게임-프로젝트/redesign/samples/part_grade_concept_20261121"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def main():
    capture = read(QA / "capture/capture.json")
    assert not capture["failures"] and capture["checks"] == 18
    baseline = read(QA / "baseline.json")
    changed = [f for f, digest in baseline.items() if hashlib.sha256((ROOT / f).read_bytes()).hexdigest() != digest]
    assert not changed, changed
    OUT.mkdir(parents=True, exist_ok=True)
    for path in (QA / "capture").glob("*.png"):
        shutil.copy2(path, OUT / path.name)
    for name in ["out.log", "err.log", "capture.json"]:
        shutil.copy2(QA / "capture" / name, OUT / name)
    files = [f"{SAMPLE}/card.gd", f"{SAMPLE}/gallery.gd", f"{SAMPLE}/gallery.tscn", "새-게임-프로젝트/tests/part_grade_concept_capture.gd"]
    manifest = {"status": "visual proposal only; awaiting user taste review; production unchanged", "date": "2026-11-21",
                "method": "Godot native code-authored pixel frames, current game font, unchanged weapon-matched part textures",
                "samples": ["magazine_tail", "third_striker", "siege_drive"],
                "comparison_only": "native_scale.png repeats lens across 3 frames to isolate grade appearance; no item promotion rule",
                "overview": {"logical_card": [128,148], "integer_scale": 2, "viewport": [1280,620]},
                "native_scale": {"logical_card": [128,148], "integer_scale": 1, "viewport": [900,650]},
                "context": {"viewports": [[1170,540],[844,390]], "source": "tests/fixtures/part_art_reward.json",
                            "note": "actual restored reward component, with a preview-only visual cover; no new live flow"},
                "source_sha256": {f: hashlib.sha256((ROOT / f).read_bytes()).hexdigest() for f in files},
                "existing_runtime_sources_unchanged": len(baseline), "checks": capture}
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    text = '''# 일반·희귀·에픽 카드 디자인 시안

2026-11-21 · 사용자 ‘셋의 명확한 차이가 느껴지도록 카드 디자인, 시안부터’. **검토용 시안이며 본편 스타일은 유지했다.**

기존은 세 등급 모두 어두운 평면과 가는 외곽선이고 작은 모서리 장식만 달라 멀리서 차이가 약하다. 등급을 작은 색 표시에서 **프레임 구조·재질·명도·상단 표찰의 조합**으로 옮기는 제안이다.

![2배 확대 시안](overview.png)

| 등급 | 구조와 재질 | 구별되는 신호 |
| --- | --- | --- |
| 일반 | 얇게 접은 회색 철판, 두 나사, 평평한 어두운 면 | 가장 가는 외곽, 조용한 회색 표찰, 표시1개 |
| 희귀 | 두꺼운 구리 레일, 계단형 어깨, 좌우 두 쌍의 고정쇠 | 구리색 프레임 전체, 이중 경계와 옆 걸쇠, 표시2개 |
| 에픽 | 두꺼운 아이보리 세라믹 외피와 네 모서리 장갑, 적갈색 봉인 | 밝은 큰 외곽, 적갈색 상단/이름판, 별도 봉인, 표시3개 |

등급명은 같은 상단에 고정한다. 선택은 등급과 별개인 바깥 황동 모서리로 통일한다. 파츠 자체는 직전 총기 도트풍 원화를 그대로 사용한다. 카드 바깥 크기는128×148이며 기존 작은 화면128×128에도 동일한 틀을 맞춰 보았다. 작은 카드에서는 기존과 같은 별도 배지 크기를 사용한다.

![동일 파츠의 현재/시안/선택 표시 · 실제128×148](native_scale.png)

이 표는 **같은 가속 총열을 세 등급 틀에 반복 배치한 외형 비교**다. 해당 파츠가 세 등급으로 승급하거나 새 보상 규칙을 갖는다는 뜻이 아니다.

## 보상 화면에 얹은 검토

보존된 실제 승리 저장을 격리 환경에서 복원하고, 대기 중인 도구 선택을 공개 입력으로 닫은 뒤 기존 보상 카드의 그림만 시안으로 덮었다. 원래 카드 경계와 모델·드로 상태를 비교한18항목 통과. 아래는 본편 적용 완료 화면이 아닌 **동일 화면의 시안 미리보기**다. 현재 상단 표찰/새 이름판은 제안이며 최종 컴포넌트 연결은 아직 하지 않았다.

![1170×540 현재](current_1170x540.png)
![1170×540 시안](proposed_1170x540.png)
![844×390 시안](proposed_844x390.png)

## 제작·범위·재현

기존 코드형 프레임 계열에 맞춰 Godot에서 새 시안 틀을 직접 그렸다. 글자/숫자/현재 파츠 PNG를 분리해 실제 픽셀 격자로 렌더했다. 갤러리는 스케일을 끄고1:1 원본과 정확한2배 확대를 따로 캡처했다. 흐릿한 비정수 확대를 검토 근거로 쓰지 않는다. gallery.tscn은 에디터에서 대표 구성이 보이는 독립 시안이다.

- 시안: redesign/samples/part_grade_concept_20261121/card.gd, gallery.gd, gallery.tscn.
- 실행/원본 캡처: tools/capture_part_grade_concept.ps1 → qa_runtime/part_grade_concept_20261121/capture.
- 보고서 재생성: python tools/report_part_grade_concept.py. manifest.json에 소스 해시·화면 규격·검사 기록 보존.
- 시작 시 기존 redesign의 모든 gd/tscn/tres 해시와 비교해 변경0을 확인했다. 시안 파일만 추가했고 본편 프레임/카드·파츠 원화·장착/구매/저장 규칙은 그대로다.
- 내부 시각 확인에서는 축소 상태에서도 외곽 두께/밝기/걸쇠 차이가 보인다. 사용자 미감·실제 Galaxy S26 이해도는 확인 전이다. 자동 검사18개를 미감이나 실제 휴대폰 검증으로 세지 않는다.

제안 검토 후 승인된 표현을 보상·상점·장착 슬롯의 크기별 공용 카드로 연결하는 것이 후속이다. 이번에는 APK·커밋·푸시를 수행하지 않았다.
'''
    (OUT / "README.md").write_text(text, encoding="utf-8")
    page = '''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>일반·희귀·에픽 카드 시안</title><style>body{max-width:1280px;margin:28px auto;padding:0 20px;background:#171914;color:#e4ddc7;font:17px/1.65 system-ui}h1{font-size:28px}a{color:#d0ad72}img{max-width:100%;height:auto;margin:12px 0 24px}section{margin:28px 0}</style><h1>일반 · 희귀 · 에픽 카드 시안</h1><p>검토용 시안 · 본편 미적용. 얇은 철제 → 구리 보강 → 세라믹 장갑 케이스.</p><p><a href="README.md">판단 근거·검증·미확인 범위</a> · <a href="manifest.json">원본과 규격</a></p><section><h2>등급별 외형 · 2배 확대</h2><img src="overview.png" alt="일반 희귀 에픽 시안"></section><section><h2>동일 파츠 · 현재 / 시안 / 선택 · 실제128×148</h2><img src="native_scale.png" alt="같은 파츠의 등급 틀 비교"></section><section><h2>기존 보상 화면 위 미리보기</h2><img src="current_1170x540.png" alt="현재"><img src="proposed_1170x540.png" alt="시안1170"><img src="proposed_844x390.png" alt="시안844"></section></html>'''
    (OUT / "index.html").write_text(page, encoding="utf-8")
    print("PART GRADE MOCKUP", capture["checks"], "checks; existing runtime sources unchanged", len(baseline))
    print(OUT)


if __name__ == "__main__":
    main()
