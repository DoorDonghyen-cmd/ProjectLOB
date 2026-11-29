"""Read-only native captures -> QA crops, contact sheets and silent motion previews."""
from pathlib import Path
import json
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "qa_runtime/boss_signals_20261125"
OUT = ROOT / "docs/qa/reports/boss_signals_2026-11-25"
OUT.mkdir(parents=True, exist_ok=True)
font = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", 20)
before = json.loads((DATA / "before/result.json").read_text(encoding="utf-8"))
after = json.loads((DATA / "after/result.json").read_text(encoding="utf-8"))
edges = json.loads((DATA / "edges/result.json").read_text(encoding="utf-8"))
crop = (1120, 280, 1850, 662)
results = []

def stage(row):
    return row.get("motion", {}).get("0", {})

for region, role, name in [(0, "boss", "chief"), (1, "boss", "overseer"), (2, "elite", "foldrunner"), (2, "boss", "watermother")]:
    label = f"region{region}_{role}_1920x1080_normal"
    source = edges if region == 0 else after
    folder = "edges" if region == 0 else "after"
    rows = [r for r in source["frames"] if r["case"] == label]
    base = [r for r in before["frames"] if r["case"] == label]
    chosen = []
    sheet = Image.new("RGB", (730 * 3, 412 * 2), "#15191a")
    draw = ImageDraw.Draw(sheet)
    for col, phase in enumerate(["brace", "travel", "settle"]):
        candidates = [r for r in rows if stage(r).get("stage") == phase]
        row = min(candidates, key=lambda r: abs(stage(r)["progress"] - (0.5 if phase != "settle" else 0.25)))
        old = min(base, key=lambda r: abs(r["distance"] - row["distance"]) * 30 + abs(r["march"] - row["march"]))
        for y, r, subdir, caption in [(0, old, "before", "Before"), (412, row, folder, "After")]:
            image = Image.open(DATA / subdir / label / f"{r['frame']:03}.png").convert("RGB")
            sheet.paste(image.crop(crop), (col * 730, y + 30))
            draw.text((col * 730 + 10, y + 4), f"{caption} / {phase}", font=font, fill="#dddbc9")
        chosen.append({"stage": phase, "after": row["frame"], "before": old["frame"], "progress": stage(row)["progress"]})
    sheet.save(OUT / f"{name}_comparison.png")
    first = next(i for i, r in enumerate(rows) if stage(r).get("stage") == "brace")
    last = next((i for i in range(first + 1, len(rows)) if not stage(rows[i]) and stage(rows[i - 1]).get("stage") == "settle"), len(rows) - 1)
    movie = [Image.open(DATA / folder / label / f"{r['frame']:03}.png").convert("RGB").crop(crop) for r in rows[max(0, first - 3):min(len(rows), last + 4)]]
    movie[0].save(OUT / f"{name}.webp", save_all=True, append_images=movie[1:], duration=66, loop=0, lossless=True)
    results.append({"name": name, "source": folder, "samples": chosen, "frames": len(movie), "crop": crop})
(OUT / "media.json").write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps(results, ensure_ascii=False))
