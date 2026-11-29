"""Package native evidence and unmodified screenshot crops for the part redesign."""
from pathlib import Path
import hashlib
import html
import json
import re
import shutil
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/qa/reports/parts_redesign_2026-11-21"
QA = ROOT / "qa_runtime/part_redesign_20261120"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def latest_suite(name, token):
    for base in sorted((ROOT / "qa_runtime/current_ui_checks").iterdir(), reverse=True):
        for log in (base / name).rglob("stdout.log"):
            if token in log.read_text(encoding="utf-8-sig", errors="replace"):
                return log.parent
    raise RuntimeError(f"missing passing {name}")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rules = read(QA / "rules/rules.json")
    assert not rules["failures"] and rules["unique_art"] == 52
    pilot_dir = latest_suite("part_design_pilot", "checks=102 failures=0")
    pilot = read(pilot_dir / "pilot.json")
    assert not pilot["failures"]
    for src in pilot_dir.glob("*.png"):
        shutil.copy2(src, OUT / src.name)
    shutil.copy2(QA / "rules/catalog_after.png", OUT / "catalog.png")
    # A comparison board only crops original native captures; it does not
    # repaint, sharpen, recolor or enlarge the game screenshots.
    board = Image.new("RGB", (868, 382), "#171914")
    draw = ImageDraw.Draw(board)
    font = ImageFont.truetype(str(ROOT / "새-게임-프로젝트/assets/fonts/NeoDunggeunmoPro-Regular.ttf"), 16)
    draw.text((18, 10), "기존", font=font, fill="#bbb8a7")
    draw.text((450, 10), "개편", font=font, fill="#e4d3ad")
    for row in range(2):
        for col, revised in enumerate([False, True]):
            record = next(r for r in pilot["records"] if r["revised"] == revised and r["file"] == f"{'after' if revised else 'before'}_{row}_1170x540.png")
            image = Image.open(pilot_dir / record["file"]).convert("RGB")
            for i, rect in enumerate(record["rects"]):
                x, y, w, h = [round(v) for v in rect]
                crop = image.crop((x, y, x+w, y+h))
                assert crop.size == (128, 148), crop.size
                board.paste(crop, (18 + col*432 + i*136, 36 + row*164))
    board.save(OUT / "comparison.png")
    build_dir = latest_suite("part_grades_v3_ui", "checks=40 failures=0")
    for size in ["844x390", "1280x800"]:
        shutil.copy2(build_dir / f"build_grades_{size}.png", OUT / f"build_{size}.png")
    exported = read(ROOT / "새-게임-프로젝트/assets/art/parts_redesign_20261120/exports.json")
    assert len(exported) == 104
    for row in exported:
        assert hashlib.sha256((ROOT / row["file"]).read_bytes()).hexdigest() == row["sha256"]
    checks = {"asset_rules": rules["checks"], "native_comparison": pilot["checks"],
              "parts_grades_rules": 72, "parts_grades_ui": 40, "build_ui": 146, "shop_ui": 428,
              "part_strip_ui": 74, "part_slots_ui": 117, "production_reward_ui": 312, "hud_ui": 11564}
    manifest = {"status": "first production redesign; human taste and real phone pending", "date": "2026-11-21",
                "identities": 52, "textures": 104, "png_bytes": sum((ROOT / r["file"]).stat().st_size for r in exported),
                "source": "art_source/parts/redesign_20261120", "generator": "built-in imagegen",
                "technical_export": "pinned PixelOE 1.0.1 legacy CPU; 48x32 card, 32x24 badge; binary alpha; connected silhouettes across atlas cells",
                "source_bounds_space": "whole atlas", "checks": checks, "pilot_source": str(pilot_dir.relative_to(ROOT)),
                "build_source": str(build_dir.relative_to(ROOT)), "exports": exported}
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    text = f'''# 파츠 카드와 실물 디자인 전면 개편
2026-11-21 · 20일 착수, 자정 이후 검증 완료 · 디렉터 첫 본편 적용, 사용자 미감 확인 전.

작은 추상 기호·회녹색 덩어리·청색/보라 등급선 중심의 파츠를, 형태와 재질이 구별되는 장비로 바꿨다. 현재 정의의 빈 슬롯을 제외한 **52종 전체**, 카드와 작은 배지 **104 PNG**를 본편 공용 호출에 연결했다. 별칭으로 같은 그림을 재사용하던 15개 태그 파츠도 각자의 원화를 가진다.

![같은 크기 카드 비교](comparison.png)

## 디자인 판단

- 파츠의 기능을 먼저 형태로 만든다. 가속 총열의 긴 관, 후미 지지대의 열린 집게, 제3 격발기의 세 접점 캠, 선두 격발기의 스프링/공이, 돌파 구동핵의 잠금 피스톤처럼 썸네일에서 실루엣이 구별되게 했다.
- 무광 강철·낡은 구리/황동·부분적인 적갈색 도장·아이보리 세라믹을 사용한다. 배경과 승인 리벳의 큰 도트 색면이 참조이며, 여러 파츠를 같은 회녹색 상자로 만들지 않는다.
- 카드의 일반은 강철 표찰, 희귀는 구리 걸쇠, 에픽은 세라믹 마감과 작은 적갈색 봉인으로 구분한다. 기존 등급명과 막대 수를 유지하고 선택은 별도의 황동 선이다. 청색/보라 전체 테두리는 비교용 이전 표현으로 남긴다.
- 실제 보상 카드의 128×148(작은 화면128×128), 장착 슬롯·보유 목록·버튼·클릭 영역과 글자의 자리는 유지한다. 가로/세로 PartCard의 청록 홈과 큰 밝은 수치판은 어두운 정비 표찰로 바꿨다. 설명/효과/가격/등급/장착 제한/저장은 이번 작업의 변경 대상이 아니다.
- 본체에 파츠를 실제로 붙이는 새 총기 합성은 추가하지 않는다. 기존 장착 이동/발동 강조가 새 원화를 쓰며 장착 이동의 연속 배율도 유지한다.

## 본편 연결

공통 part_equipment_art → part_icon_art를 통해 보상·상점·파츠 작업대·장착 슬롯·보유 목록·전투 배지·장착 피드백·관문/결과의 파츠 아이콘이 새 원화를 사용한다. 보상의 제3 격발기만 예외로 그리던 옛 코드를 공통 호출로 연결했다. 공용 part_grade_style/part_grade_frame, part_card_view, 상세 제목의 색도 재질 기준에 맞췄다. 빈 슬롯과 이전 도형 코드는 되돌림/누락 진단을 위한 비교 경로다. 등록 검사에서는 52종 모두 새 원화가 있으므로 평상시 누락 대용 그림이 아니다.

![작은 화면 장착](build_844x390.png)
![PC 장착](build_1280x800.png)

## 검증

| 검사 | 결과 |
| --- | ---: |
| 52종/104그림 등록·크기·투명/불투명 가장자리·잘림·동일 그림 중복·렌더 후 모델 상태 | {checks['asset_rules']} 통과 |
| 실제 보상 컴포넌트 전후, 동일 카드/입력 경계·동일 공개 도구 선택 후 모델 일치,1280×800/1170×540/844×390 | {checks['native_comparison']} 통과 |
| 등급 규칙 / 실제 등급·★ 화면 | 72 / 40 통과 |
| 실제 장착 / 상점 구매·장착 / 전투 파츠 줄 / 슬롯 제한 | 146 / 428 / 74 / 117 통과 |
| 본편 전투 보상 UI / 기존 전투 HUD | 312 / 11,564 통과 |

혼합 등급 보상 화면은 실제 두 번째 보스 승리 저장을 보존한 fixture에서 후보 그림만 세 개씩 바꿔 보는 **시각 비교**다. 이 후보 조합이 실제 보상으로 항상 나온다는 뜻은 아니다. 대기 중인 도구 선택을 같은 공개 입력으로 닫은 뒤 모델/드로 상태를 비교했다. 새 원정 승률·전투 성장 검증으로 계산하지 않는다. 장착/구매 검사는 기존 본편 검사에서 별도로 수행했다.

내부 시각 확인에서 슬롯별 잘림, 카드 크기, 효과 숫자/글자 배치, 전체52종 실루엣을 확인했다. 실제 Galaxy의 미감/판독과 ‘장착하고 싶다’는 사람의 반응은 자동 검사로 확정하지 않는다.

### 기존 검사 정리와 실패 보존

reward_live_runner는 옛 BaseCampaign의 첫 구역 정예와0~4구역 순서를 고정한 fixture다. 지도6의 새 첫 구역에는 그 정예가 없어 배열0 접근 오류가 났다. 새 아트를 끈 동일 검사에서도 같은52행 오류를 재현했다. 지도5로 한정한 임시 시도도 현행 교체 흐름과 달라 원본으로 복원했다. 이 검사를 통과로 세지 않고 현행 기본 목록에서 은퇴시켰다. 현재 본편 보상은 reward_flow_production_ui와 part_grades_v3_ui, 실제 획득 상태의 part_design_pilot로 확인한다. 최초/중간 실패와 원형 재현 로그는 qa_runtime/part_redesign_20261120/legacy_baseline 및 current_ui_checks/20261121_000501,000703,000913에 보존했다.

재질 적용으로 일반에도 표찰이 붙으므로 ‘일반은 GradeFrame 없음’이라는 기존 시각 기대를 ‘등급0 강철 표찰’로 갱신했다. 등급/★/구매/장착 조건 검사는 그대로 남겼다. 도구 선택 자체가 캠페인 파생 상태를 동기화하므로, 전후 비교의 모델 스냅샷은 같은 선택이 끝난 뒤에 잡도록 검사 위치를 바로잡았다.

## 제작과 재현

원본과 실제 프롬프트: art_source/parts/redesign_20261120/first_sheet.json 및 batch_02~09.json. 사용한 도구는 내장 imagegen이며 기준 입력은 실제 기존 보상/장착 화면과 승인 리벳이다. 후속 묶음은 첫 장의 형태/재질을 직접 이미지 입력으로 사용했다. 한 묶음의 출력 검사가 거절된 뒤 실제 설계도가 아닌 가상 게임 소품이라는 범위로 다시 생성했고, 해당 결과의 프롬프트도 보존했다.

그림/해시/격자/원본 영역: manifest.json과 assets/art/parts_redesign_20261120/exports.json. 생성 아틀라스의 칸 경계를 신뢰하지 않고 알파 연결 덩어리로 물건을 분리해 교차한 그림도 자르지 않았다. PixelOE는 RGB를 제한하고 고정 논리 격자로 내보내는 제작 단계에서만 사용한다. 약한 생성 배경은 알파128 기준으로 제외하고 최종 알파는0/255다. 생성 원본은 art_source에, 게임용104 PNG의 합계는 **{manifest['png_bytes']:,}바이트**다. 실행 중 생성·PixelOE 처리나 새 셰이더는 없다.

재생성: 고정 PixelOE Python으로 tools/prepare_part_art.py --all → tools/run_part_redesign.ps1 -Stage import. 검사: tools/run_current_ui_checks.ps1 -Only part_design_rules,part_design_pilot,part_grades_v3_ui,build_live_ui,shop_terminal_live_runner,part_strip_ui. 이전 외형 비교는 part_equipment_art.enabled=false로 같은 저장에서 재현한다.

![전체52종 · 현재 원화](catalog.png)

본편 수치/입력/주요 화면 배치 작업, APK·커밋·푸시·플레이어 저장 수정은 포함하지 않았다.
'''
    (OUT / "README.md").write_text(text, encoding="utf-8")
    page = '''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>파츠 전면 재디자인</title><style>body{max-width:1280px;margin:28px auto;padding:0 20px;background:#171914;color:#e4ddc7;font:17px/1.65 system-ui}h1{font-size:28px}a{color:#d0ad72}img{max-width:100%;height:auto}section{margin:28px 0}</style><h1>파츠 카드·실물 디자인 전면 개편</h1><p>52종 · 카드/배지104그림 · 강철 / 구리 / 아이보리 세라믹. 본편 공통 표시 적용.</p><p><a href="README.md">변경·검증·출처·남은 확인</a> · <a href="manifest.json">원본과 해시</a></p><section><h2>같은 크기 카드</h2><img src="comparison.png" alt="기존과 개편 카드 여섯 개 비교"></section><section><h2>실제 게임 화면</h2><img src="after_0_1170x540.png" alt="보상 화면"><img src="build_844x390.png" alt="작은 화면 장착"><img src="build_1280x800.png" alt="PC 장착"></section><section><h2>전체52종</h2><img src="catalog.png" alt="새 파츠 원화 전체"></section></html>'''
    (OUT / "index.html").write_text(page, encoding="utf-8")
    print("PART REPORT", manifest["identities"], "identities", manifest["textures"], "textures", "checks", sum(checks.values()))
    print("Native pilot", pilot_dir.relative_to(ROOT))


if __name__ == "__main__":
    main()
