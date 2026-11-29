"""Archive native Godot evidence for the approved printed part cards.

Pillow only crops/composes unmodified engine captures; no art is repainted.
"""
from __future__ import annotations

import hashlib
import json
import shutil
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/qa/reports/part_cards_release_2026-11-21"
QA = ROOT / "qa_runtime/part_cards_release_20261121"
PROJECT = "새-게임-프로젝트"


def read(path: Path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def relative(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def copy(source: Path, name: str):
    target = OUT / name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)
    return {"source": relative(source), "file": name, "sha256": sha(target)}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    pilot = read(QA / "ui/pilot.json")
    assert pilot["checks"] == 174 and not pilot["failures"]
    scenes = read(QA / "scenes/scenes.json")
    assert scenes["checks"] == 17 and not scenes["failures"]

    exports = read(ROOT / PROJECT / "assets/ui/part_cards_20261121/exports.json")
    assert len(exports) == 6
    for item in exports:
        assert sha(ROOT / item["source"]) == item["source_sha256"]
        assert sha(ROOT / item["file"]) == item["sha256"]
    icons = read(ROOT / PROJECT / "assets/art/parts_weapon_style_20261121/exports.json")
    assert len(icons) == 104
    assert all(sha(ROOT / item["file"]) == item["sha256"] for item in icons)

    # Same native 128x148 rectangles, no rescaling and no post-processing.
    board = Image.new("RGB", (868, 382), "#10110f")
    draw = ImageDraw.Draw(board)
    font = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 17)
    small = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 12)
    for column, revised in enumerate((False, True)):
        left = 18 + 434 * column
        draw.text((left, 10), "본편 적용" if revised else "기존 표현", font=font, fill="#e1d6bd")
        for lineup in (0, 1):
            name = f"{'after' if revised else 'before'}_{lineup}_1170x540.png"
            record = next(row for row in pilot["records"] if row["file"] == name)
            image = Image.open(QA / "ui" / name)
            for index, rect in enumerate(record["rects"]):
                x, y, width, height = map(round, rect)
                assert (width, height) == (128, 148)
                board.paste(image.crop((x, y, x + width, y + height)),
                            (left + 136 * index, 40 + 160 * lineup))
    draw.text((18, 365), "Godot 1170×540 캡처에서 카드만 1:1로 잘라 배치 · 파츠 그림/배치/모델 동일", font=small, fill="#b6b0a0")
    board.save(OUT / "comparison.png")

    pictures = [
        copy(QA / "ui/after_0_1170x540.png", "reward_1170x540.png"),
        copy(QA / "ui/after_1_844x390.png", "reward_844x390.png"),
        copy(QA / "ui/workbench_after_844x390.png", "workbench_844x390.png"),
        copy(ROOT / "qa_runtime/current_ui_checks/20261121_235527/part_grades_v3_ui/qa_runtime/part_grades_20261119/ui/build_grades_1280x800.png", "stored_parts_1280x800.png"),
        copy(ROOT / "qa_runtime/current_ui_checks/20261121_234453/shop_terminal_live_runner/qa_runtime/shop_terminal_live/stock_1170x540.png", "shop_1170x540.png"),
        copy(ROOT / "qa_runtime/current_ui_checks/20261121_235157/place_roles_ui/qa_runtime/place_roles_20261119/ui/part_tune_844x390.png", "workshop_844x390.png"),
        copy(ROOT / "docs/qa/reports/part_card_epic_amber_2026-11-21/overview.png", "approved_mockup.png"),
        copy(QA / "ui/native_caption_states.png", "native_caption_states.png"),
    ]

    checks = []

    def evidence(name: str, count: int, log: Path):
        output = log.read_text(encoding="utf-8-sig", errors="replace")
        assert f"checks={count}" in output, (name, output[-300:])
        assert "failures=0" in output, (name, output[-300:])
        saved = copy(log, f"logs/{name}/stdout.log")
        sibling = log.with_name("stderr.log")
        if not sibling.exists():
            sibling = log.with_name("err.log")
        if sibling.exists():
            copy(sibling, f"logs/{name}/stderr.log")
        checks.append({"suite": name, "checks": count, "failures": 0, **saved})

    evidence("printed_cards", 174, QA / "ui/out.log")
    evidence("authored_scenes", 17, QA / "scenes/out.log")
    specs = [
        ("part_grades_v3_ui", 44, "20261121_235527", "part_grades_20261119/ui"),
        ("build_live_ui", 146, "20261121_235527", "build_live"),
        ("shop_terminal_live_runner", 428, "20261121_234453", "shop_terminal_live"),
        ("part_strip_ui", 74, "20261121_234453", "part_strip"),
        ("part_slots_ui", 117, "20261121_234936", "part_slots"),
        ("workshop_standard_ui", 2072, "20261121_234936", "workshop_standard"),
        ("place_roles_ui", 72, "20261121_235157", "place_roles_20261119/ui"),
        ("reward_flow_production_ui", 312, "20261121_235157", "reward_flow_production/ui"),
    ]
    for name, count, batch, suffix in specs:
        folder = ROOT / "qa_runtime/current_ui_checks" / batch / name / "qa_runtime"
        log = folder / suffix / "stdout.log"
        if not log.exists():
            candidates = [p for p in folder.rglob("stdout.log") if "Roaming" not in p.parts]
            assert len(candidates) == 1, (name, candidates)
            log = candidates[0]
        evidence(name, count, log)
    evidence("prototype_hud", 11564, ROOT / "qa_runtime/combat_hud_20261031/prototype_20261101/ui/stdout.log")
    copy(QA / "ui/pilot.json", "pilot.json")
    copy(QA / "scenes/scenes.json", "scenes.json")
    failed = ROOT / "qa_runtime/current_ui_checks/20261121_234453/part_slots_ui/qa_runtime"
    for path in failed.rglob("*.log"):
        if "Roaming" not in path.parts:
            copy(path, "logs/initial_part_slots_expectation_failure/" + path.name)

    baseline = read(QA / "baseline/runtime_hashes.json")
    changed = [{"file": path, "before": digest, "after": sha(ROOT / path)}
               for path, digest in baseline.items() if sha(ROOT / path) != digest]
    owned = {
        "part_card_view.gd", "shop_terminal_live.gd", "part_mount_view.gd", "part_mount.tscn",
        "part_slot.tscn", "screen.gd", "screen.tscn", "offer.gd", "epic_reveal.gd",
        "part_grade_frame.gd", "part_grade_style.gd",
    }
    other = [item for item in changed if Path(item["file"]).name not in owned]
    assert all(Path(item["file"]).name == "foundry_workers.gd" for item in other), other
    protected = [path for path in baseline if Path(path).name in {
        "model.gd", "campaign.gd", "campaign_content.gd", "content.gd", "forecast.gd",
        "part_grades.gd", "data.gd", "save.gd", "save_store.gd",
    }]
    assert protected and all(sha(ROOT / p) == baseline[p] for p in protected)
    source_files = [ROOT / item["file"] for item in changed if Path(item["file"]).name in owned]
    source_files += [ROOT / PROJECT / "redesign/ui/part_card_skin.gd"]
    manifest = {
        "status": "user-approved palette; production integrated; native UI and regression checks passed",
        "completed_local": datetime.now().astimezone().isoformat(),
        "palette": {"common": "#a3aea8", "rare": "#62b9ef", "epic": "#d5af68"},
        "textures": exports, "unchanged_part_icons": len(icons),
        "runtime_baseline_changes": changed,
        "unrelated_change_preserved": other,
        "unrelated_note": "foundry_workers.gd differs from the task baseline; this task did not patch it. Do not claim the entire runtime was unchanged.",
        "protected_files_unchanged": protected,
        "runtime_sources": [{"file": relative(p), "sha256": sha(p)} for p in source_files],
        "checks": checks, "pictures": pictures,
        "before_comparison": "Current executable with Style.printed=false, same artwork and model; not a byte-exact historical build.",
        "not_verified": ["physical Galaxy S26", "human rarity recognition or collecting desire", "new gameplay balance conclusions"],
        "scope": "Appearance, detail rarity color/text, authored representative faces, native Button caption overlay; geometry, prices, controls and save data unchanged by this task.",
    }
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"report": relative(OUT), "completed": manifest["completed_local"],
                      "suites": len(checks), "icons_unchanged": len(icons),
                      "unrelated_changes": [x["file"] for x in other]}, ensure_ascii=False))


if __name__ == "__main__":
    main()
