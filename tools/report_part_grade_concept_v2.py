"""Package a rarity-label-free frame proposal; preserve the first proposal."""
from pathlib import Path
import hashlib
import json
import shutil
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
QA = ROOT / "qa_runtime/part_grade_concept_v2_20261121"
OUT = ROOT / "docs/qa/reports/part_grade_concept_v2_2026-11-21"
SAMPLE = "새-게임-프로젝트/redesign/samples/part_grade_concept_v2_20261121"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    result = read(QA / "capture/capture.json")
    assert result["checks"] == 18 and not result["failures"]
    expected_sizes = {"overview.png": (1280,520), "native_scale.png": (900,650),
                      "current_1170x540.png": (1170,540), "proposed_1170x540.png": (1170,540),
                      "current_844x390.png": (844,390), "proposed_844x390.png": (844,390)}
    OUT.mkdir(parents=True, exist_ok=True)
    for name, size in expected_sizes.items():
        path = QA / "capture" / name
        assert Image.open(path).size == size
        shutil.copy2(path, OUT / name)
    for name in ["capture.json", "out.log", "err.log"]:
        shutil.copy2(QA / "capture" / name, OUT / name)
    baseline = read(QA / "baseline.json")
    protected = ["redesign/part_equipment_art.gd", "redesign/part_card_view.gd", "redesign/ui/part_grade_style.gd",
                 "redesign/ui/part_grade_frame.gd", "redesign/weapon_art.gd"]
    protected = ["새-게임-프로젝트/"+f for f in protected]
    assert all(digest(ROOT / f) == baseline[f] for f in protected)
    concurrent = [f for f,h in baseline.items() if digest(ROOT / f) != h]
    old_art = read(ROOT / "새-게임-프로젝트/assets/art/parts_weapon_style_20261121/exports.json")
    assert all(digest(ROOT / row["file"]) == row["sha256"] for row in old_art)
    sources = [f"{SAMPLE}/card.gd", f"{SAMPLE}/gallery.gd", f"{SAMPLE}/gallery.tscn", "새-게임-프로젝트/tests/part_grade_concept_v2_capture.gd"]
    manifest = {"status": "v2 proposal; no rarity labels or ordinal grade marks on proposed cards; not integrated",
                "generator": "Godot code-authored pixel frames, current font and part bitmaps",
                "source_sha256": {f: digest(ROOT/f) for f in sources}, "screens": expected_sizes,
                "unchanged_production_frame_sources": {f: baseline[f] for f in protected}, "unchanged_part_pngs": len(old_art),
                "other_baseline_source_differences_during_session": concurrent,
                "compile_fix": {"file": "redesign/ui/epic_reveal.gd", "change": "Explicit Vector2 for p, instead of inferring from untyped TWINKLES entry; no timing/color/logic change",
                                "original_failure": str((QA / "failed_epic_reveal_compile").relative_to(ROOT))},
                "capture_checks": result,
                "human_review": "Internal visual inspection only. User taste and real Galaxy S26 recognition pending."}
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf8")
    note = '''# 등급명 없이 구별하는 카드 시안 v2

2026-11-21 · 사용자 ‘일반/희귀/에픽 텍스트가 안 붙고 카드 디자인만으로 등급이 느껴져야 한다’. **시안이며 본편 카드 스타일은 적용 전이다.**

첫 시안의 등급명·1/2/3표시와 빈 표찰 영역을 없앴다. 얇고 직선적인 철판, 깎인 모서리의 구리 이중 레일/쌍 고정쇠, 넓고 밝은 계단형 세라믹 장갑/봉인 잠금쇠로 구조 자체의 차이를 늘렸다. 상단도 빈 제목 띠 대신 실제 접힌 금속/고정 장치로 그렸다. 판별을 돕기 위해 아이콘을 달리하지 않고 **같은 파츠·같은 내용**을 넣어 비교한다. 같은 가속 총열을 세 틀에 넣은 것은 외형 비교이며 등급 승급 규칙이 아니다.

![같은 파츠로 외형만 비교 · 2배 확대](overview.png)

왼쪽부터 일반 / 희귀 / 에픽 제안이다. 카드 겉면에는 해당 단어와 단계 표시가 없다. 선택은 별도의 황동 바깥 모서리로 유지했다. 그림/이름/효과는 현재 콘텐츠와 폰트로 그린다.

![현재 / 문구 없는 시안 / 선택 표시 · 실제128×148](native_scale.png)

## 동일 보상 화면 위 미리보기

실제 승리 fixture를 격리 환경에서 복원하고 카드의 표시만 덮어 보았다.1170×540·844×390의 카드 경계와 전투/드로 상태 비교18항목 통과. 갤러리의1배/2배 확대도 비정수 stretch 없이 캡처했다. 자동 통과는 등급이 사람에게 직관적으로 느껴진다는 증명이 아니며 사용자 미감·실제 폰 확인은 남아 있다.

![1170×540 미리보기](proposed_1170x540.png)
![844×390 미리보기](proposed_844x390.png)

## 작업 범위와 출처

기존 코드형 프레임을 바탕으로 별도 v2 시안 card.gd/gallery.tscn을 제작했다. 이전 시안과 보고서는 보존했다. 본편 part_grade_style/frame·part_card_view·part_equipment_art·weapon_art의 해시는 그대로이며 기존 파츠104PNG도 그대로다. 새 카드 스타일/선택·장착·보상 계산은 본편에 연결하지 않았다.

전체 소스 해시에서는 병행 작업에 따른 변경이 관찰되어 전체 실행 소스가 무변경이라고 주장하지 않는다. 해당 경로는 manifest에 기록했고 보존했다. 보상 캡처를 막던 epic_reveal.gd44행의 추론 오류는 p를 Vector2로 명시하는 한 줄로 수정했다. 최초 오류 로그는 qa_runtime/part_grade_concept_v2_20261121/failed_epic_reveal_compile에 보존하며, 수정 뒤 같은 두 크기의 캡처가 통과했다. 그 연출의 시간/색/규칙은 바꾸지 않았다.

재현: tools/capture_part_grade_concept_v2.ps1 → python tools/report_part_grade_concept_v2.py. 원본 캡처/18검사/소스 해시/보호된 본편 파일과 출력 규격은 manifest.json 및 capture.json. APK·커밋·푸시 없음.
'''
    (OUT / "README.md").write_text(note, encoding="utf8")
    page = '''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>등급명 없는 카드 시안 v2</title><style>body{max-width:1280px;margin:28px auto;padding:0 20px;background:#171914;color:#e4ddc7;font:17px/1.65 system-ui}h1{font-size:28px}a{color:#d0ad72}img{max-width:100%;height:auto;margin:12px 0 24px}</style><h1>카드 외형 비교 · 시안 v2</h1><p>같은 파츠 · 같은 크기 · 등급명/단계 표시 없음 · 본편 미적용</p><p><a href="README.md">방향·검증 범위</a> · <a href="manifest.json">출처·규격</a></p><img src="overview.png" alt="외형만 비교"><h2>현재 / 문구 없는 시안 / 선택 표시 · 실제 크기</h2><img src="native_scale.png" alt="실제 크기"><h2>보상 화면 위 미리보기</h2><img src="proposed_1170x540.png" alt="큰 창"><img src="proposed_844x390.png" alt="작은 창"></html>'''
    (OUT / "index.html").write_text(page, encoding="utf8")
    print("LABEL-FREE CARD PROPOSAL", result["checks"], "capture checks; protected frame files and104partPNG unchanged")
    print(OUT)


if __name__ == "__main__": main()
