"""Technical export of reference-generated cartridge art. No semantic repainting."""
from pathlib import Path
import hashlib
import json
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art_source/ammo/parts_style_20261122"
OUT = ROOT / "새-게임-프로젝트/assets/art/ammo_parts_style_20261122"
BATCHES = [
    ["basic", "pierce", "precise", "charge", "cool", "arc"],
    ["push", "bore", "shatter", "detonate", "chase", "bypass"],
    ["_retired_thermal", "vent", "spread", "charge_heat", "charge_hot", "sequence"],
    ["prepare", "disrupt", "_empty1", "_empty2", "_empty3", "_empty4"],
]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def baseline():
    target = ROOT / "qa_runtime/ammo_parts_style_20261122/baseline"
    target.mkdir(parents=True, exist_ok=True)
    files = list((ROOT / "새-게임-프로젝트/redesign").rglob("*.gd"))
    files += list((ROOT / "새-게임-프로젝트/redesign").rglob("*.tscn"))
    hashes = {p.relative_to(ROOT).as_posix(): digest(p) for p in files}
    (target / "runtime_hashes.json").write_text(json.dumps(hashes, ensure_ascii=False, indent=2), encoding="utf8")
    for name in ["ammo_art.gd", "ammo_card_face.gd", "ammo_hand_face.gd", "ammo_card_view.gd"]:
        (target / name).write_bytes((ROOT / "새-게임-프로젝트/redesign" / name).read_bytes())
    print("baseline", len(hashes))


def export(count):
    # Reuse the pinned PixelOE and established global connected-alpha extraction.
    from prepare_part_art import export as export_sheet
    OUT.mkdir(parents=True, exist_ok=True)
    rows = []
    for number, ids in enumerate(BATCHES[:count], 1):
        rows += export_sheet(SOURCE / f"batch_{number:02}.png", ids, OUT,
                             [("card", (14, 28), (12, 26), 20),
                              ("small", (12, 24), (10, 22), 16)])
    # PixelOE's final resize can restore intermediate RGB shades. Enforce the
    # declared palette only after sizing; alpha and every occupied pixel stay fixed.
    for row in rows:
        path = ROOT / row["file"]
        image = Image.open(path).convert("RGBA")
        alpha = image.getchannel("A")
        reduced = image.convert("RGB").quantize(colors=row["colors"],
                    method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGBA")
        reduced.putalpha(alpha)
        reduced.save(path)
        row["sha256"] = digest(path)
        row["palette_enforcement"] = "post-size RGB median cut, no dithering; alpha unchanged"
        row["actual_colors"] = len([color for count, color in reduced.getcolors(65536) if color[3]])
        assert row["actual_colors"] <= row["colors"]
    (OUT / "exports.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    print("exported", len(rows), "textures")


def contact():
    rows = json.loads((OUT / "exports.json").read_text(encoding="utf8"))
    images = [r for r in rows if r["kind"] == "card"]
    board = Image.new("RGB", (960, 230 * ((len(images) + 5) // 6)), "#171817")
    draw = ImageDraw.Draw(board)
    font = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 15)
    for i, row in enumerate(images):
        x, y = i % 6 * 160, i // 6 * 230
        obj = Image.open(ROOT / row["file"]).convert("RGBA")
        board.paste(obj.resize((56, 112), Image.Resampling.NEAREST), (x + 52, y + 18), obj.resize((56, 112), Image.Resampling.NEAREST))
        # Exact 2x game-size object next to the enlarged explanation specimen.
        small = obj.resize((28, 56), Image.Resampling.NEAREST)
        board.paste(small, (x + 66, y + 140), small)
        draw.text((x + 18, y + 205), row["id"], font=font, fill="#ddd2b8")
    target = SOURCE / "contact.png"
    board.save(target)
    print(target)


if __name__ == "__main__":
    SOURCE.mkdir(parents=True, exist_ok=True)
    if sys.argv[1] == "baseline":
        baseline()
    elif sys.argv[1] == "contact":
        contact()
    else:
        export(int(sys.argv[1]))
