"""Package untouched native captures and nearest-neighbor asset contact sheets."""
from pathlib import Path
import hashlib
import json
import re
import shutil
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/qa/reports/parts_weapon_style_2026-11-21"
QA = ROOT / "qa_runtime/parts_weapon_style_20261121"
SOURCE = ROOT / "art_source/parts/weapon_style_20261121"
ART = ROOT / "새-게임-프로젝트/assets/art"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def contact():
    OUT.mkdir(parents=True, exist_ok=True)
    rows = [r for r in read(ART / "parts_weapon_style_20261121/exports.json") if r["kind"] == "card"]
    font = ImageFont.truetype(str(ROOT / "새-게임-프로젝트/assets/fonts/NeoDunggeunmoPro-Regular.ttf"), 12)
    board = Image.new("RGB", (1024, 13*112+40), "#1c1e1b")
    draw = ImageDraw.Draw(board)
    draw.text((16, 10), "52 PARTS / each pair: previous physical art - weapon-matched redraw", font=font, fill="#d2c6af")
    for i, row in enumerate(rows):
        x, y = (i%4)*256, (i//4)*112+36
        draw.text((x+10, y), row["id"], font=font, fill="#b5b4a7")
        for j, (family, scale) in enumerate([("parts_redesign_20261120", 2), ("parts_weapon_style_20261121", 3)]):
            image = Image.open(ART / family / (row["id"]+"_card.png")).convert("RGBA")
            image = image.resize((image.width*scale, image.height*scale), Image.Resampling.NEAREST)
            board.paste(image, (x+14+j*124, y+26+(64-image.height)//2), image)
    board.save(OUT / "all_parts_comparison.png")
    shutil.copy2(SOURCE / "current_weapons.png", OUT / "current_weapons.png")


def native():
    pilot = read(QA / "ui/pilot.json")
    rules = read(QA / "rules/rules.json")
    assert not pilot["failures"] and not rules["failures"]
    for path in (QA / "ui").glob("*.png"):
        shutil.copy2(path, OUT / path.name)
    shutil.copy2(QA / "rules/catalog_after.png", OUT / "catalog.png")
    board = Image.new("RGB", (868, 382), "#171914")
    draw = ImageDraw.Draw(board)
    font = ImageFont.truetype(str(ROOT / "새-게임-프로젝트/assets/fonts/NeoDunggeunmoPro-Regular.ttf"), 16)
    draw.text((18, 10), "직전", font=font, fill="#bbb8a7")
    draw.text((450, 10), "총기풍 맞춤", font=font, fill="#e4d3ad")
    for row in range(2):
        for col, revised in enumerate([False, True]):
            name = f"{'after' if revised else 'before'}_{row}_1170x540.png"
            record = next(r for r in pilot["records"] if r["file"] == name)
            image = Image.open(QA / "ui" / name).convert("RGB")
            for i, rect in enumerate(record["rects"]):
                x, y, w, h = [round(v) for v in rect]
                crop = image.crop((x, y, x+w, y+h))
                assert crop.size == (128, 148), crop.size
                board.paste(crop, (18+col*432+i*136, 36+row*164))
    board.save(OUT / "comparison.png")


def package():
    exported = read(ART / "parts_weapon_style_20261121/exports.json")
    assert len(exported) == 104 and len({r["id"] for r in exported}) == 52
    for row in exported:
        assert hashlib.sha256((ROOT / row["file"]).read_bytes()).hexdigest() == row["sha256"]
        assert hashlib.sha256((ROOT / row["source"]).read_bytes()).hexdigest() == row["source_sha256"]
    references = read(SOURCE / "weapon_references.json")
    assert len(references) == 7
    assert all(hashlib.sha256((ROOT / r["file"]).read_bytes()).hexdigest() == r["sha256"] for r in references)
    previous = read(ART / "parts_redesign_20261120/exports.json")
    assert all(hashlib.sha256((ROOT / r["file"]).read_bytes()).hexdigest() == r["sha256"] for r in previous)
    baseline = read(QA / "baseline/runtime_hashes.json")
    changed = [p for p, digest in baseline.items() if hashlib.sha256((ROOT / p).read_bytes()).hexdigest() != digest]
    assert changed == ["새-게임-프로젝트/redesign/part_equipment_art.gd"], changed
    pilot = read(QA / "ui/pilot.json")
    rules = read(QA / "rules/rules.json")
    assert pilot["checks"] == 120 and rules["checks"] == 471
    checks = {"asset_rules": 471, "native_comparison": 120}
    paths = {"asset_rules": str((QA / "rules").relative_to(ROOT)), "native_comparison": str((QA / "ui").relative_to(ROOT))}
    expected = {"part_grades_v3_ui": 40, "build_live_ui": 146, "shop_terminal_live_runner": 428, "part_strip_ui": 74}
    for name, count in expected.items():
        found = None
        for parent in sorted((ROOT / "qa_runtime/current_ui_checks").iterdir(), reverse=True):
            for path in (parent / name).rglob("stdout.log"):
                if path.stat().st_mtime < (ART / "parts_weapon_style_20261121/exports.json").stat().st_mtime:
                    continue
                if f"checks={count} failures=0" in path.read_text(encoding="utf-8-sig", errors="replace"):
                    found = path
                    break
            if found:
                break
        assert found, name
        error = found.with_name("stderr.log").read_text(encoding="utf-8-sig", errors="replace")
        assert not re.search(r"SCRIPT ERROR|Parse Error", error), error
        checks[name] = count
        paths[name] = str(found.parent.relative_to(ROOT))
    hud = ROOT / "qa_runtime/combat_hud_20261031/prototype_20261101/ui"
    assert "COMPLETE checks=11564 failures=0" in (hud / "stdout.log").read_text(encoding="utf-8-sig")
    assert (hud / "stdout.log").stat().st_mtime >= (ART / "parts_weapon_style_20261121/exports.json").stat().st_mtime
    checks["prototype_hud"] = 11564
    paths["prototype_hud"] = str(hud.relative_to(ROOT))
    for name, folder in paths.items():
        target = OUT / "logs" / name
        target.mkdir(parents=True, exist_ok=True)
        for path in (ROOT / folder).glob("*.log"):
            shutil.copy2(path, target / path.name)
    recipes = {"card": {"canvas": [32,20], "object_envelope": [30,18], "colors": 24, "full_card_scale": 3},
               "badge": {"canvas": [32,24], "object_envelope": [30,20], "colors": 20}}
    catalog = {"date": "2026-11-21", "status": "production integrated; internal visual check passed; human taste/phone pending",
               "references": references, "generator": "built-in imagegen", "recipes": recipes,
               "ids": [r["id"] for r in exported if r["kind"] == "card"],
               "source_prompts": [f"batch_{i:02}.json" for i in range(1,10)],
               "rejected": {"files": ["rejected_seed_repeat_04.png", "rejected_seed_repeat_05.png"],
                            "reason": "Copied the first-six reference identities instead of each target; never exported or integrated. Regenerated with target image first and weapon sheet second."}}
    (SOURCE / "catalog.json").write_text(json.dumps(catalog, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    manifest = {"date": "2026-11-21", "status": catalog["status"], "identities": 52, "textures": 104,
                "png_bytes": sum((ROOT / r["file"]).stat().st_size for r in exported), "recipes": recipes,
                "checks": checks, "evidence_paths": paths, "runtime_changes_from_task_baseline": changed,
                "unchanged_runtime_files": len(baseline)-len(changed), "unchanged_previous_textures": len(previous),
                "unchanged_weapon_sources": references, "sources": catalog, "exports": exported}
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    text = f'''# 파츠52종 — 현재 총기 도트풍 맞춤

2026-11-21 · 사용자 요청 ‘현재 총기 도트풍과 맞춰 줘’ 적용. 내부 시각 검수 완료, 사용자 미감/실제 폰 확인 전.

현재 등록된 총기7종의 원본을 다시 모아 직접 이미지 입력으로 사용했다. 직전 파츠의 검은 외곽선·밝은 금속 반짝임·촘촘한 명암을 줄이고, 무광 철제·퇴색한 올리브·낡은 구리·작은 적갈색 도장과 넓은 픽셀 색면으로52종을 다시 그렸다. 기존 부품의 기능별 형태는 유지했다. 카드 틀/등급 재질·배치·입력·수치·저장은 이번 작업에서 바꾸지 않았다.

![같은 크기 실제 카드 · 왼쪽 직전 / 오른쪽 총기풍 맞춤](comparison.png)

## 총기와 함께 확인

실제 보존된 상점 저장을 복원하고 공개 ‘파츠’ 입력으로 작업대를 열어 비교했다. 총기와5개 장착 슬롯의 경계, 보상 카드의 경계, 같은 공개 입력 후 전투/드로 상태가 동일하다. 아래 캡처는 실제 Godot 렌더이며 그림을 덧칠하거나 색을 바꾸지 않았다.

![PC1280×800 작업대](workbench_after_1280x800.png)
![작은 창844×390 작업대](workbench_after_844x390.png)

## 자산과 제작

- 게임용: assets/art/parts_weapon_style_20261121. 카드32×20/24색, 배지32×24/20색의104 PNG, 합계 **{manifest['png_bytes']:,}바이트**. 넓은 카드에서3배, 짧은 홈/슬롯은 별도 배지로 표시한다. 기존96×64 카드/배지 선택 범위를 유지해 최소 크기와 배치를 바꾸지 않았다. 이 해상도는 이 자산 계열의 현재 선택이다.
- 원화/실제 프롬프트/총기 참조 해시: art_source/parts/weapon_style_20261121. 내장 imagegen으로 각 원래 부품을 편집했다. 고정 PixelOE1.0.1의 색면 정리와 연결 알파 영역 분리로 기술 내보내기하며 알파는0/255다. 게임 실행 중 이미지 생성·새 셰이더·후처리는 없다.
- 중간04/05 묶음이 첫6종의 형태를 반복해 폐기했다. rejected 파일로 보존하고 원래 대상 그림을 첫 입력으로 바꿔 재제작했다. 폐기본은104 PNG에 포함하지 않았다. 전체52종의 전후를 직접 확인해 탄창/코일/축전기/레일 등 대상이 뒤바뀌지 않았는지 검수했다. 해시 중복 통과만으로 형태 일치를 판정하지 않았다.
- 직전52종/104그림과 총기7종은 파일 해시가 그대로다. 작업 시작 시 redesign 전체 스냅샷과 대조했을 때 변경된 실행 코드는 공용 part_equipment_art 하나다. 파츠 카드/등급 틀/계산/저장 소스는 동일하며 기존 작업 트리를 보존했다.

## 이번 최종 자산으로 재검증

| 검사 | 통과 |
| --- | ---: |
|52종/104그림 등록·논리 격자·알파·잘림·중복·렌더 상태 |471|
|직전 실물형 대비 보상3크기/작업대2크기·동일 경계와 모델 |120|
|등급/장착/상점/전투 파츠 줄 |40 /146 /428 /74|
|기존 run_prototype_hud.ps1 -Mode ui -Fast |11,564|

검사 원본 경로와 로그는 manifest.json 및 logs에 보존했다. 첫 목록 호출의 PowerShell 인자 형식 오류를 수정하고 같은4개 검사 모두 최종 자산으로 다시 실행했다. 가져오기 중 기존 Android build-tools 경고는 남아 있으나 APK 생성은 이번 범위가 아니다.

기능 검사와 내부 시각 검수는 통과했다. 실제 Galaxy S26, 사람의 수집/장착 욕구, 새 원정 밸런스는 이번 아트 수정으로 검증했다고 주장하지 않는다. 작은 창 렌더를 실제 기기 테스트로 세지 않는다. APK·커밋·푸시를 수행하지 않았다.

재현: 고정 PixelOE Python으로 tools/prepare_weapon_style_parts.py → tools/run_parts_weapon_style.ps1 -Stage import → -Stage rules와 -Stage ui. 관련 회귀는 tools/run_current_ui_checks.ps1의 part_grades_v3_ui,build_live_ui,shop_terminal_live_runner,part_strip_ui. parts_weapon_style_rules/ui도 공통 목록에 등록했다.

![현재 실제 총기7종 참조](current_weapons.png)
![52종 전체 · 각 쌍 왼쪽 직전 / 오른쪽 총기풍 맞춤](all_parts_comparison.png)

직전 전면 개편의 프레임/정보/연결 작업은 [이전 보고서](../parts_redesign_2026-11-21/README.md)에 보존한다.
'''
    (OUT / "README.md").write_text(text, encoding="utf-8")
    page = '''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>파츠 · 총기 도트풍 맞춤</title><style>body{max-width:1280px;margin:28px auto;padding:0 20px;background:#171914;color:#e4ddc7;font:17px/1.65 system-ui}h1{font-size:28px}a{color:#d0ad72}img{max-width:100%;height:auto}section{margin:28px 0}</style><h1>파츠52종 · 현재 총기 도트풍 맞춤</h1><p>외곽선과 광택을 낮추고, 큰 도트 색면과 무광 재질로 정리. 카드 틀·배치·효과·입력 유지.</p><p><a href="README.md">변경·검증·출처·미확인 범위</a> · <a href="manifest.json">원본과 해시/로그</a></p><section><h2>같은 크기 실제 카드</h2><img src="comparison.png" alt="직전과 총기풍 맞춤"></section><section><h2>실제 작업대</h2><img src="workbench_after_1280x800.png" alt="PC작업대"><img src="workbench_after_844x390.png" alt="작은창 작업대"></section><section><h2>현재 총기 참조</h2><img src="current_weapons.png" alt="등록 총기7종"></section><section><h2>전체52종</h2><img src="all_parts_comparison.png" alt="직전과 수정52종"></section></html>'''
    (OUT / "index.html").write_text(page, encoding="utf-8")
    assert all((OUT / ref).is_file() for ref in re.findall(r'(?:src|href)="([^"]+)"', page))
    print("PART WEAPON STYLE", len(exported), "textures;", sum(checks.values()), "passing checks")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--contact-only", action="store_true")
    args = parser.parse_args()
    contact()
    if not args.contact_only:
        native()
        package()
    print(OUT)
