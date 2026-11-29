"""Verify the integrated replay and assemble native QA images, never runtime art."""
from pathlib import Path
import hashlib
import json
import re
from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "qa_runtime/combat_flow_20261125"
OUT = ROOT / "docs/qa/reports/combat_flow_2026-11-25"
OUT.mkdir(parents=True, exist_ok=True)

def read(folder):
    return json.loads((DATA / folder / "result.json").read_text(encoding="utf-8"))

before, after, capture, modes = [read(p) for p in ["before", "after", "after_capture", "after_modes"]]
for result in [before, after, capture, modes]:
    assert not result["failures"], result["failures"]
old_capture = read("before_capture")
old = next(a for a in old_capture["actions"] if a["action"] == "Reload")
new = next(a for a in capture["actions"] if a["action"] == "Reload")
assert not old["concurrent"] and new["concurrent"]
font = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", 18)

def pictures(folder, action):
    paths = sorted((DATA / folder / action["frames"]).glob("*.png"))
    if "image_count" in action:
        assert len(paths) == action["image_count"]
    elif folder == "after_capture":
        # This preserved final take predates the explicit frame count. Reject
        # older tails by its independently completed, non-capture run boundary.
        paths = [p for p in paths if p.stat().st_mtime > (DATA / "after/result.json").stat().st_mtime]
    assert paths and [p.name for p in paths] == [f"{i:03d}.png" for i in range(len(paths))]
    return paths

def webp(path, frames):
    assert frames
    frames[0].save(OUT / path, save_all=True, append_images=frames[1:], duration=100, loop=0, lossless=False, quality=85, method=4)

# Same wall-time samples. Hold the completed action while the old serial replay finishes.
old_pics, new_pics = pictures("before_capture", old), pictures("after_capture", new)
crop = (750, 340, 1200, 600)
movie = []
for i in range(max(len(old_pics), len(new_pics))):
    panel = Image.new("RGB", (900, 286), "#171b1c")
    draw = ImageDraw.Draw(panel)
    for x, files, heading in [(0, old_pics, "Before / serial movement"), (450, new_pics, "After / same-tick movement")]:
        panel.paste(Image.open(files[min(i, len(files)-1)]).convert("RGB").crop(crop), (x, 26))
        draw.text((x+8, 3), heading, font=font, fill="#e0d8c0")
    movie.append(panel)
webp("salvo_comparison.webp", movie)
movie[len(movie)*3//4].save(OUT / "salvo_contact.png")
ImageOps.grayscale(movie[len(movie)*3//4]).save(OUT / "salvo_contact_gray.png")
reload_pair = Image.new("RGB", (2560,828), "#171b1c")
draw = ImageDraw.Draw(reload_pair)
for x, files, index, heading in [(0,old_pics,16,"Before / extra cooling during a separate swap"),(1280,new_pics,15,"After / whole two-tick swap")]:
    reload_pair.paste(Image.open(files[min(index,len(files)-1)]).convert("RGB"),(x,28))
    draw.text((x+8,4),heading,font=font,fill="#e0d8c0")
reload_pair.save(OUT / "reload_comparison.png")

media = []
for case, name in [("natural_opening_1280x800", "opening_flow.webp"), ("earned_final_1280x800", "final_flow.webp")]:
    files = [p for a in capture["actions"] if a["case"] == case for p in pictures("after_capture", a)]
    native = [Image.open(p).convert("RGB") for p in files]
    webp(name, native)
    media.append({"case":case,"file":name,"size":[1280,800],"frames":len(native),"sample_ms":100,"cuts":"between-action test setup and PNG-writing waits omitted; action order unchanged","silent":True})
    # Actual first contact/settle images, independently of the before/after crop.
    selected = [files[len(files)*n//4] for n in [1,2,3]]
    sheet = Image.new("RGB", (1280*3,800))
    for i,p in enumerate(selected):sheet.paste(Image.open(p).convert("RGB"),(1280*i,0))
    sheet.save(OUT / ("opening_sequence.png" if case.startswith("natural") else "final_sequence.png"))

saved = []
for name in ["natural_opening_1280x800_resume.json", "earned_final_1280x800_resume.json"]:
    states = [json.loads((DATA / folder / name).read_text(encoding="utf-8")) for folder in ["before","after","after_capture"]]
    assert states[0] == states[1] == states[2], name
    digest = hashlib.sha256(json.dumps(states[0],sort_keys=True,ensure_ascii=False).encode()).hexdigest()
    saved.append({"file":name,"entire_campaign_combat_profile_equal":True,"canonical_sha256":digest})

sources = []
for entry in json.loads((DATA / "baseline/sources.json").read_text(encoding="utf-8")):
    current = hashlib.sha256((ROOT / "새-게임-프로젝트" / entry["path"]).read_bytes()).hexdigest()
    changed = current != entry["sha256"]
    assert changed == (entry["path"] in ["redesign/samples/ranged_battle_view.gd","redesign/samples/risk_battle_view.gd"]), entry
    sources.append({**entry,"after_sha256":current,"changed":changed})

timing = []
for folder,result in [("before",before),("after",after)]:
    row=next(a for a in result["actions"] if a["case"].startswith("salvo_") and a["action"]=="Reload")
    timing.append({"stage":folder,"elapsed_ms":row["elapsed_ms"],"concurrent":row["concurrent"],"groups":row["groups"]})
summary = {"date":"2026-11-25","checks":{k:v["checks"] for k,v in [("before",before),("after",after),("after_capture",capture),("after_modes",modes)]},"failures":[],"timing":timing,"runs":after["runs"],"exact_saved_states":saved,"sources":sources,"media":media,"limits":["Native Windows GL capture; not a 60fps movie or benchmark","1280x800 and 1920x1080 Windows; no Deck/mobile device evidence","Fixed public input sequence is not human enjoyment or balance evidence","No new source art or audio; no listening-quality claim"]}
summary["regressions"] = {}
for name, folder in [("hud", "qa_runtime/combat_hud_20261031/steam_sync_20261124/ui"),("patrol_edges_and_save", "qa_runtime/patrol_finish_20261125/checks")]:
    log=(ROOT / folder / "stdout.log").read_text(encoding="utf-8-sig")
    match=re.search(r"COMPLETE checks=(\d+) failures=(\d+)",log)
    assert match and int(match[2])==0,name
    summary["regressions"][name]={"checks":int(match[1]),"failures":0,"stdout":folder+"/stdout.log"}
(OUT / "summary.json").write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding="utf-8")
print(json.dumps({"checks":summary["checks"],"timing":timing,"media":media},ensure_ascii=False))
