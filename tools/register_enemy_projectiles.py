"""Record generated source, technical exports, and material references."""
import hashlib
import json
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
SOURCE = REPO / "docs/art/source-backups/enemy_projectiles_20261119"
OUTPUT = REPO / "새-게임-프로젝트/assets/art/enemy_projectiles_20261119"


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    inputs = json.loads((SOURCE / "generation.json").read_text(encoding="utf-8"))
    assets = {}
    for name, data in inputs.items():
        image = Image.open(OUTPUT / f"{name}.png").convert("RGBA")
        pixels = list(image.get_flattened_data())
        colors = {px for px in pixels if px[3]}
        assert {px[3] for px in pixels} <= {0, 255}
        assets[name] = {
            "source": str((SOURCE / f"{name}.png").relative_to(REPO)).replace("\\", "/"),
            "source_sha256": sha(SOURCE / f"{name}.png"),
            "prompt": data["prompt"],
            "references": [
                {"path": str(Path(p).relative_to(REPO)).replace("\\", "/"), "sha256": sha(Path(p))}
                for p in data["refs"]
            ],
            "export": f"{name}.png",
            "export_sha256": sha(OUTPUT / f"{name}.png"),
            "native_size": image.size,
            "opaque_colors": len(colors),
        }
    retained = REPO / "새-게임-프로젝트/assets/art/pressure_projectile_20261119/pressure_slug.png"
    result = {
        "date": "2026-11-19",
        "status": "Runtime implementation; internal visual and regression QA. User aesthetic review pending.",
        "generator": "Built-in image_gen, one transparent asset per call, referenced actual shooter + world background.",
        "exporter": "tools/export_enemy_projectiles.gd",
        "export_rules": "Resolve alpha threshold 0.5, trim transparent margins, nearest resize, material palette, binary alpha.",
        "assets": assets,
        "retained_foundry": {"path": str(retained.relative_to(REPO)).replace("\\", "/"), "sha256": sha(retained)},
        "runtime": "redesign/pressure_projectile_art.gd; species first, region fallback; no combat state fields.",
        "direction": "docs/direction/enemy-projectile-art.md",
        "validation": "docs/qa/reports/enemy_projectiles_2026-11-19/README.md",
    }
    (OUTPUT / "provenance.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("Registered 4 generated sprites + unchanged foundry sprite; binary alpha verified.")


if __name__ == "__main__":
    main()
