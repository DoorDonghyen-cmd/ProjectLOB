"""Technical atlas separation and indexed native-grid export, no semantic redraw."""
from pathlib import Path
import argparse
import hashlib
import json
import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art_source/ui/part_cards_v3_20261121"
OUT = ROOT / "새-게임-프로젝트/redesign/samples/part_card_prints_20261121/art"


def main():
    parser=argparse.ArgumentParser()
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument("--grade-colors",action="store_true")
    mode.add_argument("--epic-amber",action="store_true")
    args=parser.parse_args()
    source=ROOT/"art_source/ui/part_cards_grade_color_20261121" if args.grade_colors else SOURCE
    output=ROOT/"새-게임-프로젝트/redesign/samples/part_card_grade_colors_20261121/art" if args.grade_colors else OUT
    recipes=[("C",18)] if args.grade_colors else [("A",16),("B",20)]
    if args.epic_amber:
        source=ROOT/"art_source/ui/part_cards_grade_color_20261121/epic_amber"
        output=ROOT/"새-게임-프로젝트/redesign/samples/part_card_grade_colors_20261121/art"
        recipes=[("D",18)]
    output.mkdir(parents=True,exist_ok=True)
    rows=[]
    for family, colors in recipes:
        path=source / f"{family}_source.png"
        image=Image.open(path).convert("RGBA")
        pixels=np.asarray(image)
        mask=(pixels[:,:,3]>=128).astype(np.uint8)
        n,labels,stats,centroids=cv2.connectedComponentsWithStats(mask,8)
        components=sorted([i for i in range(1,n) if stats[i,cv2.CC_STAT_AREA]>image.width*image.height*0.03],key=lambda i:centroids[i][0])
        assert len(components)==3,(family,len(components))
        for grade,i in enumerate(components):
            if args.epic_amber and grade!=2: continue
            x,y,w,h,area=stats[i].tolist()
            crop=image.crop((x,y,x+w,y+h))
            alpha=Image.fromarray(((labels[y:y+h,x:x+w]==i)*255).astype(np.uint8))
            crop.putalpha(alpha)
            # A 64x74 plate at2x preserves a consistent2px UI surface grid.
            native=crop.resize((64,74),Image.Resampling.NEAREST)
            rgb=native.convert("RGB").quantize(colors=colors,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE).convert("RGBA")
            rgb.putalpha(native.getchannel("A"))
            target=output / f"{family}_{grade}.png"
            rgb.save(target)
            rows.append({"family":family,"grade":grade,"source":str(path.relative_to(ROOT)),"source_sha256":hashlib.sha256(path.read_bytes()).hexdigest(),
                         "bounds":[x,y,w,h],"logical_size":[64,74],"display_size":[128,148],"palette":colors,
                         "file":str(target.relative_to(ROOT)),"sha256":hashlib.sha256(target.read_bytes()).hexdigest(),"alpha":"0/255; largest atlas body only"})
    (source/"exports.json").write_text(json.dumps(rows,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print("CARD MATERIALS",len(rows),"plates; native64x74,2x display")


if __name__=="__main__": main()
