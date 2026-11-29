"""Package native Godot captures; WEBP only encodes unchanged captured pixels."""
import hashlib
import html
import json
import shutil
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parents[1]
QA = REPO / "qa_runtime/patrol_motion_20261120/ui"
REPORT = REPO / "docs/qa/reports/patrol_walk_2026-11-20"
ART = REPO / "새-게임-프로젝트/assets/art/patrol_motion_20261120"
SOURCES = REPO / "docs/art/source-backups/patrol_motion_20261120"

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    REPORT.mkdir(parents=True, exist_ok=True)
    result = json.loads((QA / "result.json").read_text(encoding="utf-8"))
    assert result["failures"] == []
    shutil.copy2(QA / "result.json", REPORT / "result.json")
    for label in ["opening", "late", "elite", "boss"]:
        for extent in ["1280x800", "844x390"]:
            for state in ["idle", "after"]:
                name = f"{label}_{extent}_{state}.png"
                shutil.copy2(QA / name, REPORT / name)
    for label in ["opening", "late", "elite"]:
        directory = QA / f"{label}_1280x800_clip"
        times = json.loads((directory / "times.json").read_text())
        files = sorted(directory.glob("*.png"))
        assert len(files) == len(times) and len(files) > 4
        frames = [Image.open(path).convert("RGBA") for path in files]
        durations = [max(10, times[i+1]-times[i]) for i in range(len(times)-1)]
        durations.append(durations[-1])
        frames[0].save(REPORT / f"{label}.webp", format="WEBP", save_all=True,
                       append_images=frames[1:], lossless=True, method=3,
                       duration=durations, loop=0)
        print(label, len(frames), sum(durations), "ms")
    before = REPO / "qa_runtime/patrol_motion_review_20261120"
    if (before / "opening_idle.png").exists():
        shutil.copy2(before / "opening_idle.png", REPORT / "before.png")
    generation = json.loads((SOURCES / "generation.json").read_text(encoding="utf-8"))
    registration = json.loads((ART / "registration.json").read_text(encoding="utf-8"))
    records = {}
    for name, spec in registration.items():
        original = REPO / f"새-게임-프로젝트/assets/art/actor_cohesion_20261005/{spec['kind']}_grouped_v2.png"
        paths = [SOURCES / f"{name}.png", original, ART / f"{name}.png", ART / f"{name}_frames.tres"]
        records[name] = {
            "generation": generation[name], "registration": spec,
            "files": {str(p.relative_to(REPO)).replace("\\", "/"): digest(p) for p in paths},
            "transform": "alpha >= 0.8 cutout; regular 2x2 split; one uniform nearest ratio per sheet; fixed sheet X and common feet; original idle + 4 generated walk poses",
        }
        references = []
        for original_path in generation[name]["referenced_image_paths"]:
            path = Path(original_path)
            # The first generated sheet is also copied inside the repository.
            stored = path if path.is_relative_to(REPO) else SOURCES / "hound.png"
            references.append({"tool_input": original_path,
                               "preserved": str(stored.relative_to(REPO)).replace("\\", "/"),
                               "sha256": digest(stored)})
        records[name]["references"] = references
    (ART / "provenance.json").write_text(json.dumps({
        "date": "2026-11-20", "tool": "image_gen.imagegen",
        "scope": "region 3 patrol ground movement; no game rule/legacy atlas edits",
        "technical_export": "tools/bake_patrol_motion.gd",
        "review": "internal native screen/motion review; user preference and Galaxy physical device pending",
        "actors": records,
    }, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    cards = []
    for label, title in [("opening", "초반 · 순찰견 / 장각 / 경비기"),
                         ("late", "후반 · 부유 감시기 / 흡수 경비기"),
                         ("elite", "정예 · 전개 포대")]:
        cards.append(f'<article><h2>{title}</h2><p>실제 전투 이동 2행동 반복. 렌더 프레임을 색/크기 수정 없이 lossless WEBP로 인코딩.</p><img src="{label}.webp" alt="{title} 실제 이동"><details><summary>844×390 작은 화면</summary><img src="{label}_844x390_after.png"></details></article>')
    (REPORT / "index.html").write_text("""<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>3구역 기계형 보행 · Godot 검증</title>
<style>body{margin:24px auto;max-width:1400px;padding:0 16px;background:#161919;color:#e6e0d4;font-family:system-ui,sans-serif}p{line-height:1.6;color:#c5c6bf}img{width:100%;height:auto;image-rendering:pixelated}.pair{display:grid;grid-template-columns:1fr 1fr;gap:12px}article{margin:40px 0}a{color:#dfbd80}@media(max-width:800px){.pair{grid-template-columns:1fr}}</style>
<h1>3구역 기계형 이동 — 본편 적용</h1><p>순찰견·장각 순찰기·차단 경비기·전개 포대는 기존 대기 1 + 신규 보행 4자세. 부유형 2종은 단일 원화와 강체 활공. 폐쇄 당직은 고정형·문판 2자세 유지.</p>
<p>Godot 전용 417 / 6구역 화면 164 검사 통과. 1280×800·844×390에서 확인. 실제 휴대폰과 사용자 미감은 확인 전. 전투 밸런스 완주 검사가 아니다.</p>
<p><a href="README.md">구현·재현·한계</a> · <a href="result.json">세부 검사</a></p>
<h2>동일 본편 화면 — 적용 전 / 적용 후</h2><div class="pair"><div><p>이전 단일 자세</p><img src="before.png"></div><div><p>적용 후 대기 (기존 원화 유지)</p><img src="opening_1280x800_idle.png"></div></div>
"""+ "\n".join(cards) + '<h2>고정형 관문 유지</h2><img src="boss_1280x800_after.png"></html>', encoding="utf-8")
    print("Packaged", REPORT)

if __name__ == "__main__":
    main()
