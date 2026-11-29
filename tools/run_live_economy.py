"""Fresh production economy measurements. Only isolated qa_runtime storage is used."""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess
from datetime import datetime, timezone

REPO = Path(__file__).resolve().parents[1]
PROJECT = next(p.parent for p in REPO.glob("*/project.godot"))
ENGINE = Path("D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", default="baseline")
    parser.add_argument("--seeds", default="17,43")
    parser.add_argument("--gun", default="single")
    parser.add_argument("--arms", default="keep,upgrade,swap,bundle")
    parser.add_argument("--prefix", choices=["prefix", "build"], default="prefix")
    parser.add_argument("--source", type=Path, help="Resume the supplied naturally earned fork for paired arms")
    parser.add_argument("--parallel", type=int, default=3)
    parser.add_argument("--assisted", action="store_true", help="Search only encounters the fixed public policy loses")
    parser.add_argument("--kit", choices=["", "shield", "heat"], default="")
    args = parser.parse_args()
    if not args.tag.replace("_", "").replace("-", "").isalnum():
        parser.error("tag must contain letters, digits, underscores or hyphens")
    base = REPO / "qa_runtime/live_economy_20261118" / args.tag
    base.mkdir(parents=True, exist_ok=True)
    measurement = PROJECT / "tests/live_economy_journey.gd"
    (base / "measurement.gd").write_bytes(measurement.read_bytes())
    manifest = vars(args).copy()
    manifest["source"] = str(args.source.resolve()) if args.source else None
    manifest["source_sha256"] = hashlib.sha256(args.source.read_bytes()).hexdigest() if args.source else None
    manifest["started_utc"] = datetime.now(timezone.utc).isoformat()
    manifest["measurement_sha256"] = hashlib.sha256(measurement.read_bytes()).hexdigest()
    (base / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    hashes = {str(p.relative_to(REPO)): hashlib.sha256(p.read_bytes()).hexdigest()
              for p in (PROJECT / "redesign").rglob("*.gd")}
    (base / "source_hashes.json").write_text(json.dumps(hashes, indent=2), encoding="utf-8")

    def execute(seed, arm, source=None):
        folder = base / f"{args.gun}_{seed}" / arm
        folder.mkdir(parents=True, exist_ok=True)
        env = os.environ.copy()
        env.update(APPDATA=str(folder / "Roaming"), LOCALAPPDATA=str(folder / "Local"),
                   QA_OUTPUT_DIR=str(folder), QA_SEED=str(seed), QA_GUN=args.gun,
                   QA_ARM=arm, QA_SOURCE=str(source or ""), QA_ASSISTED="1" if args.assisted else "", QA_KIT=args.kit)
        with (folder / "out.log").open("w", encoding="utf-8") as out, (folder / "err.log").open("w", encoding="utf-8") as err:
            result = subprocess.run([str(ENGINE), "--headless", "--path", str(PROJECT),
                                     "--script", "res://tests/live_economy_journey.gd"],
                                    env=env, stdout=out, stderr=err, timeout=600, cwd=REPO)
        report_path = folder / "audit.json"
        report = json.loads(report_path.read_text(encoding="utf-8")) if report_path.exists() else {}
        print(json.dumps({"seed": seed, "arm": arm, "exit": result.returncode,
                          "completed": report.get("completed"), "end": report.get("end"),
                          "failures": report.get("failures")}, ensure_ascii=False), flush=True)
        return folder, result.returncode, report

    futures = []
    prefix_results = []
    with ThreadPoolExecutor(max_workers=args.parallel) as pool:
        prefixes = {} if args.source else {pool.submit(execute, int(seed), args.prefix): int(seed) for seed in args.seeds.split(",")}
        if args.source:
            source = args.source.resolve()
            seed = int(json.loads(source.read_text(encoding="utf-8"))["campaign"]["seed"])
            (base / f"{args.gun}_{seed}").mkdir(exist_ok=True)
            futures.extend(pool.submit(execute, seed, arm, source) for arm in args.arms.split(","))
        for future in as_completed(prefixes):
            seed = prefixes[future]
            folder, code, report = future.result()
            prefix_results.append((folder, code, report))
            source = folder / "fork.json"
            if code == 0 and source.exists():
                futures.extend(pool.submit(execute, seed, arm, source) for arm in args.arms.split(","))
        results = [future.result() for future in as_completed(futures)]
    print(f"Artifacts: {base}", flush=True)
    return int(any(code for _, code, _ in prefix_results + results))


if __name__ == "__main__":
    raise SystemExit(main())
