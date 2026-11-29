"""Record source references and aspect-preserving PC/compact exports."""
import hashlib
import json
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
SOURCE = REPO / "docs/art/source-backups/enemy_projectiles_20261119_v2"
OUTPUT = REPO / "새-게임-프로젝트/assets/art/enemy_projectiles_20261119_v2"


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def relative(path):
    return str(path.relative_to(REPO)).replace("\\", "/")


def main():
    inputs = json.loads((SOURCE / "generation.json").read_text(encoding="utf-8"))
    assets = {}
    for name, data in inputs.items():
        raw = Image.open(SOURCE / f"{name}.png").convert("RGBA")
        bounds = raw.getchannel("A").point(lambda a: 255 if a >= 128 else 0).getbbox()
        exports = {}
        for variant in ("desktop", "compact"):
            path = OUTPUT / f"{name}_{variant}.png"
            image = Image.open(path).convert("RGBA")
            pixels = list(image.get_flattened_data())
            assert {px[3] for px in pixels} <= {0, 255}
            exports[variant] = {
                "file": path.name, "sha256": sha(path), "canvas": image.size,
                "occupied": image.getchannel("A").getbbox(),
                "opaque_colors": len({p for p in pixels if p[3]}),
                "display_scale": 1,
            }
        assets[name] = {
            "source": relative(SOURCE / f"{name}.png"), "source_sha256": sha(SOURCE / f"{name}.png"),
            "source_occupied": [bounds[2] - bounds[0], bounds[3] - bounds[1]],
            "prompt": data["prompt"],
            "references": [{"path": relative(Path(p)), "sha256": sha(Path(p))} for p in data["refs"]],
            "exports": exports,
        }
    foundry = REPO / "새-게임-프로젝트/assets/art/pressure_projectile_20261119/pressure_slug.png"
    result = {
        "date": "2026-11-19",
        "status": "Implemented revision after visual audit and user request including region 1. User visual approval pending; see validation.",
        "generator": "Built-in image_gen, one new transparent image per family with shooter, world and industrial-slug material references.",
        "exporter": "tools/export_enemy_projectiles_v2.gd",
        "export": "Alpha threshold before trim; aspect-preserving fit with transparent padding; independent nearest PC/compact exports; material palette; binary alpha.",
        "assets": assets,
        "retained_foundry": {"path": relative(foundry), "sha256": sha(foundry), "desktop_scale": 2, "compact_scale": 1},
        "runtime": "redesign/pressure_projectile_art.gd; species mapping retained; integer texture scales; independent touch bounds.",
        "direction": "docs/direction/enemy-projectile-art.md",
        "validation": "docs/qa/reports/enemy_projectiles_v2_2026-11-19/README.md",
    }
    (OUTPUT / "provenance.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("Registered 8 PC/compact sprites, binary alpha, source/reference/output hashes; foundry PNG retained.")


if __name__ == "__main__":
    main()
