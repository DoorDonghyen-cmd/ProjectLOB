"""Slice approved printed faces into engine panels; preserve palette, pixels and alpha."""
from pathlib import Path
import hashlib
import json
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"새-게임-프로젝트/assets/ui/part_cards_20261121"
INPUTS=["C_0.png","C_1.png","D_2.png"]

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    rows=[]
    for grade,name in enumerate(INPUTS):
        source=ROOT/"새-게임-프로젝트/redesign/samples/part_card_grade_colors_20261121/art"/name
        image=Image.open(source).convert("RGBA")
        assert image.size==(64,74)
        panel=Image.new("RGBA",(64,56))
        panel.paste(image.crop((0,0,64,48)),(0,0))
        panel.paste(image.crop((0,66,64,74)),(0,48))
        footer=image.crop((0,54,64,74))
        for kind,result in [("panel",panel),("footer",footer)]:
            path=OUT/f"{grade}_{kind}.png"
            result.save(path)
            rows.append({"grade":grade,"kind":kind,"source":str(source.relative_to(ROOT)),
                         "source_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),
                         "operation":"rows0:48 +66:74" if kind=="panel" else "rows54:74",
                         "file":str(path.relative_to(ROOT)),"size":list(result.size),
                         "sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
    (OUT/"exports.json").write_text(json.dumps(rows,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print("PART CARD SKIN",len(rows),"approved-material slices")

if __name__=="__main__":main()
