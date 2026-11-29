"""Archive unretouched Godot captures and technical art provenance."""
from pathlib import Path
from datetime import datetime
import hashlib
import json
import shutil
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "새-게임-프로젝트"
QA = ROOT / "qa_runtime/ammo_parts_style_20261122"
OUT = ROOT / "docs/qa/reports/ammo_parts_style_2026-11-22"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def rel(path):
    return path.relative_to(ROOT).as_posix()


def copy(source, name):
    target = OUT / name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)
    return {"file": name, "source": rel(source), "sha256": sha(target)}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    result = read(QA / "ui/result.json")
    assert not result["failures"]
    rows = read(PROJECT / "assets/art/ammo_parts_style_20261122/exports.json")
    assert len(rows) == 38 and len({row["id"] for row in rows}) == 19
    for row in rows:
        assert sha(ROOT / row["file"]) == row["sha256"]
        assert sha(ROOT / row["source"]) == row["source_sha256"]
        im = Image.open(ROOT / row["file"]).convert("RGBA")
        assert set(value for count, value in im.getchannel("A").getcolors(256)).issubset({0, 255})
        colors = [value for count, value in im.getcolors(65536) if value[3]]
        assert len(colors) <= row["colors"]
    assert len({row["sha256"] for row in rows if row["kind"] == "card"}) == 19
    icons = read(PROJECT / "assets/art/parts_weapon_style_20261121/exports.json")
    assert len(icons) == 104 and all(sha(ROOT / row["file"]) == row["sha256"] for row in icons)
    copy(QA / "ui/result.json", "result.json")
    pictures = []
    for name in [
        "combat_before_1170x540.png", "combat_after_1170x540.png",
        "combat_before_844x390.png", "combat_after_844x390.png",
        "shop_after_1170x540.png", "shop_after_844x390.png",
        "cards_before_0.png", "cards_after_0.png", "cards_after_1.png",
        "cards_after_2.png", "card_states.png", "reloaded_844x390.png",
    ]:
        pictures.append(copy(QA / "ui" / name, name))
    font = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 17)
    board = Image.new("RGB", (1170, 400), "#111310")
    draw = ImageDraw.Draw(board)
    for index, revised in enumerate((False, True)):
        y = index * 200
        draw.text((12, y + 4), "변경 후 · 파츠와 같은 인쇄 표면" if revised else "변경 전", font=font, fill="#ddd1b7")
        source = Image.open(QA / "ui" / f"combat_{'after' if revised else 'before'}_1170x540.png")
        board.paste(source.crop((0, 378, 1170, 540)), (0, y + 32))
    board.save(OUT / "comparison.png")

    gallery = Image.new("RGB", (1140, 650), "#171817")
    draw = ImageDraw.Draw(gallery)
    large = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 21)
    draw.text((22, 12), "현재 탄환 19종 · 새 파츠와 같은 무광 금속 / 도트 색면", font=large, fill="#ddd1b7")
    for i, item in enumerate(result["catalog"]):
        x, y = 12 + (i % 5) * 226, 56 + (i // 5) * 146
        texture = PROJECT / f"assets/art/ammo_parts_style_20261122/{item['source']}_card.png"
        sprite = Image.open(texture).convert("RGBA").resize((56, 112), Image.Resampling.NEAREST)
        gallery.paste(sprite, (x + 82, y), sprite)
        draw.text((x + 14, y + 116), item["name"], font=font, fill="#d3c9b3")
    gallery.save(OUT / "gallery.png")

    suites = []
    def suite(name, count, path):
        text = path.read_text(encoding="utf-8-sig", errors="replace")
        assert f"checks={count}" in text and "failures=0" in text
        suites.append({"suite": name, "checks": count, "failures": 0,
                       **copy(path, f"logs/{name}/stdout.log")})
        error = path.with_name("err.log" if path.name == "out.log" else "stderr.log")
        if error.exists():
            assert "SCRIPT ERROR" not in error.read_text(encoding="utf-8-sig", errors="replace")
            copy(error, f"logs/{name}/stderr.log")
    suite("ammo_parts_style_ui", result["checks"], QA / "ui/out.log")
    suite("prototype_hud", 11564, ROOT / "qa_runtime/combat_hud_20261031/prototype_20261101/ui/stdout.log")
    candidates = sorted((ROOT / "qa_runtime/current_ui_checks").glob("20261122_*"), reverse=True)
    base = next(p for p in candidates if all((p / name).is_dir() for name in
                ["shop_terminal_live_runner", "workshop_standard_ui", "reward_flow_production_ui"]))
    for name, count in [("shop_terminal_live_runner", 428), ("workshop_standard_ui", 2072), ("reward_flow_production_ui", 273)]:
        logs = [p for p in (base / name).rglob("stdout.log") if "Roaming" not in p.parts]
        assert len(logs) == 1
        suite(name, count, logs[0])
    for p in (QA / "initial_ejection_expectation").iterdir():
        copy(p, f"logs/initial_ejection_expectation/{p.name}")
    baseline = read(QA / "baseline/runtime_hashes.json")
    changed = [{"file": path, "before": old, "after": sha(ROOT / path)}
               for path, old in baseline.items() if sha(ROOT / path) != old]
    expected = {"ammo_art.gd", "ammo_card_face.gd", "ammo_hand_face.gd", "frame.gd", "prototype_round_icon.gd"}
    owned = [row for row in changed if Path(row["file"]).name in expected]
    concurrent = [row for row in changed if Path(row["file"]).name not in expected]
    assert {Path(row["file"]).name for row in owned} == expected, owned
    source = ROOT / "art_source/ammo/parts_style_20261122"
    manifest = {
        "status": "User requested matching the approved parts; director-selected cartridge family integrated and internally verified. User taste/physical phone review pending.",
        "completed_local": datetime.now().astimezone().isoformat(),
        "assets": rows,
        "active_visual_families": 19,
        "retired_thermal": "Current content merges thermal into bore. Unused thermal concept preserved outside game; no new ammo type introduced.",
        "source_files": [{"file": rel(p), "sha256": sha(p)} for p in sorted(source.glob("batch*"))],
        "runtime_changes_from_task_baseline": owned,
        "concurrent_runtime_changes_preserved": concurrent,
        "concurrent_scope": "Balance is explicitly being handled separately. These files were not patched by this art task; UI tests describe their execution-time model and do not certify later concurrent balance edits.",
        "other_baseline_runtime_files_unchanged": len(baseline) - len(changed),
        "unchanged_parts_pngs": len(icons), "checks": suites, "pictures": pictures,
        "native_grid": "14x28 card / 12x24 small; integer upscales, 0.5x downsample for the existing tiny decoration call sites",
        "preserved": ["layout", "input hit rectangles", "existing combat selection and state signals", "ammo grades and compression rules", "damage/heat/prices/save data"],
        "not_verified": ["physical Galaxy S26", "human recognition of every small silhouette", "new balance conclusions"],
        "scope": "Inventory/HUD cartridge bodies and card surface only; travelling projectile geometry and FX unchanged.",
    }
    (OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    print(json.dumps({"report": rel(OUT), "checks": result["checks"], "textures": len(rows),
                      "families": 19, "unchanged_parts": len(icons)}, ensure_ascii=False))


if __name__ == "__main__":
    main()
