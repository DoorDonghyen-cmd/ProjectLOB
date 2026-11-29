"""Export weapon-matched parts from imagegen redraws, retaining the old family."""
from pathlib import Path
import argparse
import json
import cv2
from prepare_part_art import export

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art_source/parts/weapon_style_20261121"
OUTPUT = ROOT / "새-게임-프로젝트/assets/art/parts_weapon_style_20261121"
RECIPES = [("card", (32, 20), (30, 18), 24), ("badge", (32, 24), (30, 20), 20)]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed-only", action="store_true")
    args = parser.parse_args()
    cv2.setNumThreads(1)
    catalog = json.loads((ROOT / "art_source/parts/redesign_20261120/catalog.json").read_text(encoding="utf8"))
    rows = export(SOURCE / "batch_01.png", catalog["first_six"], OUTPUT, RECIPES)
    if not args.seed_only:
        for i, batch in enumerate(catalog["batches"]):
            rows += export(SOURCE / f"batch_{i+2:02}.png", [r[0] for r in batch], OUTPUT, RECIPES)
        assert len(rows)==104 and len({r["id"] for r in rows})==52
    (OUTPUT / "exports.json").write_text(json.dumps(rows,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print("WEAPON STYLE",len({r["id"] for r in rows}),"identities",len(rows),"textures")


if __name__ == "__main__": main()
