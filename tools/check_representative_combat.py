"""Assemble unchanged native QA frame samples; this never edits game art."""
from pathlib import Path
import json
import shutil
from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "qa_runtime/representative_combat_20261124"
REPORT = ROOT / "docs/qa/reports/representative_combat_2026-11-24"
REPORT.mkdir(parents=True, exist_ok=True)
FONT = ImageFont.truetype(str(ROOT / "새-게임-프로젝트/assets/fonts/NeoDunggeunmoPro-Regular.ttf"), 18)
summary = {}
for label in ("before", "after", "after_live"):
    result = json.loads((RUNTIME / label / "results.json").read_text(encoding="utf-8-sig"))
    assert not result["failures"], (label, result["failures"])
    summary[label] = {"checks": result["checks"], "failures": 0}

for gun, title in (("single", "리벳"), ("deadbolt", "데드볼트")):
    box = (170, 380, 470, 640)
    width, height = box[2] - box[0], box[3] - box[1]
    sheet = Image.new("RGB", (width * 4, (height + 38) * 2), "#111817")
    draw = ImageDraw.Draw(sheet)
    for row, stage in enumerate(("before", "after")):
        for col, (key, caption) in enumerate((("ready", "조준"), ("kick", "반동"), ("recover", "회복"), ("return", "복귀"))):
            path = RUNTIME / stage / f"{gun}_1920x1080_{key}.png"
            with Image.open(path) as frame:
                assert frame.size == (1920, 1080), (path, frame.size)
                sheet.paste(frame.crop(box), (col * width, row * (height + 38) + 34))
            draw.text((col * width + 8, row * (height + 38) + 8), f"{title} · {'이전' if row == 0 else '현재'} · {caption}", font=FONT, fill="#e8ddc1")
    sheet.save(REPORT / f"{gun}_comparison.png")
    with Image.open(RUNTIME / "before" / f"{gun}_1920x1080_ready.png") as a, Image.open(RUNTIME / "after" / f"{gun}_1920x1080_ready.png") as b:
        unchanged = ImageChops.difference(a.crop(box).convert("RGB"), b.crop(box).convert("RGB")).getbbox() is None
        assert unchanged, f"neutral reference changed: {gun}"
        summary.setdefault("neutral_reference_matches", {})[gun] = unchanged

recoil = json.loads((ROOT / "qa_runtime/recoil_20261120/pose_continuity_20261124/result.json").read_text(encoding="utf-8-sig"))
assert not recoil["failures"], recoil["failures"]
summary["seven_gun_native_pixels"] = {
    "checks": recoil["checks"], "samples": len(recoil["rendered"]),
    "max_abs_boot_shift": max(abs(row["boots_dx"]) for row in recoil["rendered"]),
    "chest_shift_range": [min(row["chest_dx"] for row in recoil["rendered"]), max(row["chest_dx"] for row in recoil["rendered"])],
}
live_dir = RUNTIME / "after_live/single_natural_1920x1080_normal"
paths = sorted(live_dir.glob("*.png"))
frames = []
for path in paths:
    with Image.open(path) as frame:
        frames.append(frame.convert("RGB").crop((0, 110, 1920, 650)).resize((960, 270), Image.Resampling.NEAREST))
if frames:
    frames[0].save(REPORT / "rivet_live.webp", save_all=True, append_images=frames[1:], duration=50, loop=0, lossless=True, method=4)
    summary["natural_clip"] = {"frames": len(frames), "sample_ms": 50, "crop": [0, 110, 1920, 650], "preview_scale": 0.5, "audio": False}
rows = json.loads((RUNTIME / "after_live/results.json").read_text(encoding="utf-8-sig"))["trace"]
first_rows = [row for row in rows if row["tag"] == live_dir.name]
if paths:
    peak = max(range(len(first_rows)), key=lambda i: first_rows[i]["flash"])
    shutil.copyfile(paths[peak], REPORT / "rivet_live_peak.png")
follow_dir = live_dir.parent / (live_dir.name + "_followup")
follow_paths = sorted(follow_dir.glob("*.png"))
follow_rows = [row for row in rows if row["tag"] == follow_dir.name]
if follow_paths:
    frames = []
    for path in follow_paths:
        with Image.open(path) as frame:
            frames.append(frame.convert("RGB").crop((0,110,1920,650)).resize((960,270),Image.Resampling.NEAREST))
    frames[0].save(REPORT / "rivet_death_live.webp",save_all=True,append_images=frames[1:],duration=50,loop=0,lossless=True,method=4)
    selected = [min(range(len(follow_rows)),key=lambda i:abs(follow_rows[i]["pulse"]-p) if follow_rows[i]["death"] else 10) for p in (0.0,0.25,0.5,0.8)]
    sheet = Image.new("RGB",(960,270*len(selected)),"#111817")
    for j, i in enumerate(selected): sheet.paste(frames[i],(0,270*j))
    sheet.save(REPORT / "natural_death_frames.png")
    summary["natural_followup"] = {"frames":len(frames),"death_frames":sum(row["death"] for row in follow_rows),"sample_ms":50,"audio":False}
shutil.copyfile(RUNTIME / "after/single_1920x1080_hit_30.png", REPORT / "human_hit.png")
shutil.copyfile(RUNTIME / "after/single_1920x1080_death_50.png", REPORT / "human_death.png")
(REPORT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps(summary, ensure_ascii=False))
