"""Package the original-grade-hue palette study and verify its production boundary."""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/"art_source/ui/part_cards_grade_color_20261121"
QA=ROOT/"qa_runtime/part_card_grade_colors_20261121/capture"
OUT=ROOT/"docs/qa/reports/part_card_grade_colors_2026-11-21"

def read(path): return json.loads(path.read_text(encoding="utf-8-sig"))
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    baseline=read(SOURCE/"production_baseline.json")
    assert all(sha(ROOT/f)==h for f,h in baseline.items())
    exports=read(SOURCE/"exports.json")
    amber=SOURCE.name=="epic_amber"
    if amber: exports=[r for r in read(SOURCE.parent/"exports.json") if r["grade"]<2]+exports
    assert len(exports)==3
    for row in exports:
        path=ROOT/row["file"]
        assert sha(path)==row["sha256"]
        image=Image.open(path).convert("RGBA")
        assert image.size==(64,74) and set(image.getchannel("A").tobytes())<={0,255}
    old=read(ROOT/"새-게임-프로젝트/assets/art/parts_weapon_style_20261121/exports.json")
    assert all(sha(ROOT/r["file"])==r["sha256"] for r in old)
    OUT.mkdir(parents=True,exist_ok=True)
    for name,size in [("overview.png",(1280,520)),("native_comparison.png",(900,520))]:
        assert Image.open(QA/name).size==size
        shutil.copy2(QA/name,OUT/name)
    assert "CAPTURE COMPLETE" in (QA/"out.log").read_text(encoding="utf-8-sig")
    assert not (QA/"err.log").read_text(encoding="utf-8-sig").strip()
    for name in ["out.log","err.log"]: shutil.copy2(QA/name,OUT/name)
    for name in ["prompt.json","result.json","exports.json"]: shutil.copy2(SOURCE/name,OUT/name)
    manifest={"status":"amber epic proposal; production not integrated" if amber else "original-grade-hue background proposal; production not integrated",
              "basis":"Reuse original gray/blue bitmaps unchanged; only epic gets new amber material. Grade text would share the amber hue upon integration; live grade code unchanged." if amber else "Original ui/part_grade_style.gd.COLORS: gray/blue/violet. Current enabled material override is gray/copper/ivory; that code is unchanged.",
              "text_reference_hex":["a3aea8","62b9ef","d5af68" if amber else "bf93f4"],"principle":"same hue family for grade text, edge and darker background; warm-neutral item name/effect for contrast",
              "source":"built-in imagegen edit of A print plates; prompt/result copied here","exports":exports,
              "render":"native Godot4.7;128x148 card at1x and2x; same part/text; no grade labels or ordinal marks on card",
              "production_frame_sources_unchanged":baseline,"unchanged_part_pngs":len(old),
              "not_verified":["user palette preference","production integration","real phone","compact slots and selection/motion states"]}
    (OUT/"manifest.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print("GRADE COLOR STUDY 3materials; production4sources/104partPNGs unchanged")
    print(OUT)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--amber",action="store_true")
    args=parser.parse_args()
    if args.amber:
        SOURCE=SOURCE/"epic_amber"
        QA=ROOT/"qa_runtime/part_card_grade_colors_20261121/epic_amber/capture"
        OUT=ROOT/"docs/qa/reports/part_card_epic_amber_2026-11-21"
    main()
