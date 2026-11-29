"""QA media from native Godot frames; never edits runtime source bitmaps."""
from pathlib import Path
import hashlib
import json
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "qa_runtime/command_devices_20261125"
OUT = ROOT / "docs/qa/reports/command_devices_2026-11-25"
OUT.mkdir(parents=True, exist_ok=True)
before = json.loads((DATA / "before/result.json").read_text(encoding="utf-8"))
after = json.loads((DATA / "after/result.json").read_text(encoding="utf-8"))
assert not after["failures"], after["failures"]
font = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", 20)
crop = (960, 260, 1810, 660)
media = []

for tag in ["noble_relock", "central_advance", "central_shield"]:
    label = tag + "_1920x1080_normal"
    old = [r for r in before["frames"] if r["case"] == label]
    new = [r for r in after["frames"] if r["case"] == label]
    phases = ["lock", "lock_hold", "lock_settle"] if tag.startswith("noble") else ["command_prepare", "command_release", "command_recover"]
    sheet = Image.new("RGB", (850 * 3, 430 * 2), "#171b1c")
    draw = ImageDraw.Draw(sheet)
    samples = []
    for column, phase in enumerate(phases):
        candidates = [r for r in new if r["motion"].get("0", {}).get("stage") == phase]
        assert candidates, (tag, phase)
        row = min(candidates, key=lambda r: abs(r["motion"]["0"]["progress"] - 0.5)) if phase not in ["lock_hold", "command_release"] else candidates[len(candidates)//2]
        previous = old[round(row["frame"] / max(1, len(new)-1) * (len(old)-1))]
        for y, item, folder, heading in [(0, previous, "before", "Before"), (430, row, "after", "After")]:
            frame = Image.open(DATA / folder / label / f"{item['frame']:03}.png").convert("RGB")
            sheet.paste(frame.crop(crop), (850 * column, y + 30))
            draw.text((850 * column + 10, y + 4), heading + " / " + phase, font=font, fill="#ddd8c4")
        samples.append({"phase": phase, "before": previous["frame"], "after": row["frame"]})
    sheet.save(OUT / (tag + "_comparison.png"))
    movie = [Image.open(DATA / "after" / label / f"{row['frame']:03}.png").convert("RGB").crop(crop) for row in new]
    movie[0].save(OUT / (tag + ".webp"), save_all=True, append_images=movie[1:], duration=66, loop=0, lossless=True)
    media.append({"case": tag, "crop": crop, "frames": len(movie), "samples": samples})

(OUT / "media.json").write_text(json.dumps(media, ensure_ascii=False, indent=2), encoding="utf-8")
manifest = {"date": "2026-11-25", "scope": "Noble relock and central command presentation only", "before": {"checks": before["checks"], "failures": before["failures"]}, "after": {"checks": after["checks"], "failures": after["failures"], "cases": after["cases"]}, "runtime_sources": {}, "unchanged_rules": []}
for name in ["enemy_command_device.gd", "noble_battle_view.gd", "central_battle_view.gd"]:
    manifest["runtime_sources"][name] = hashlib.sha256((ROOT / "새-게임-프로젝트/redesign" / name).read_bytes()).hexdigest()
for entry in json.loads((DATA / "baseline/rule_hashes.json").read_text(encoding="utf-8-sig")):
    current = hashlib.sha256(Path(entry["Path"]).read_bytes()).hexdigest().upper()
    assert current == entry["Hash"], entry["Path"]
    manifest["unchanged_rules"].append({"path": entry["Path"], "sha256": current})
(OUT / "summary.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps({"checks": after["checks"], "failures": after["failures"], "media": media}, ensure_ascii=False))
