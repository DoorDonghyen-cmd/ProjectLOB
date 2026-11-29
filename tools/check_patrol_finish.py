"""Native Godot QA frames -> read-only comparisons and silent previews."""
from pathlib import Path
import hashlib
import json
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "qa_runtime/patrol_finish_20261125"
OUT = ROOT / "docs/qa/reports/patrol_finish_2026-11-25"
OUT.mkdir(parents=True, exist_ok=True)
before = json.loads((DATA / "before/result.json").read_text(encoding="utf-8"))
after = json.loads((DATA / "after/result.json").read_text(encoding="utf-8"))
checks = json.loads((DATA / "checks/result.json").read_text(encoding="utf-8"))
probe_old = json.loads((DATA / "probe_before/result.json").read_text(encoding="utf-8"))
probe_new = json.loads((DATA / "probe_after/result.json").read_text(encoding="utf-8"))
assert not after["failures"] and not checks["failures"] and not probe_new["failures"]
font = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", 20)
media = []

for tag in ["support", "artillery", "boss_open", "boss_fire", "wreck", "death"]:
    label = tag + "_1920x1080_normal"
    old = [r for r in before["frames"] if r["case"] == label]
    new = [r for r in after["frames"] if r["case"] == label]
    crop = (430, 280, 1330, 670) if tag == "wreck" else (930, 270, 1830, 660)
    if tag == "support": active = [r for r in new if r.get("receipt")]
    elif tag == "artillery": active = [r for r in new if r["motion"].get("0", {}).get("stage") == "deploy"]
    elif tag == "boss_fire": active = [r for r in new if r.get("shot")]
    elif tag in ["wreck", "death"]: active = [r for r in new if r["hp"] == 0 and 0.0 < r["pulse"] < 1.0]
    else: active = [r for r in new if r["phase"] == "prepare"]
    assert active, tag
    middle = active[len(active)//2]["frame"]
    if tag == "boss_fire": middle = min(active, key=lambda r: abs(r["shot"]["progress"] - 0.25))["frame"]
    indices = [max(0, middle - 2), middle, min(len(new)-1, middle + 2)]
    sheet = Image.new("RGB", (2700, 420 if tag == "death" else 840), "#161b1c")
    draw = ImageDraw.Draw(sheet)
    samples = []
    for col, index in enumerate(indices):
        row = new[index]
        old_index = round(index / max(1,len(new)-1) * (len(old)-1))
        pairs = [(0, row, "after", "Actual defeat")] if tag == "death" else [(0, old[old_index], "before", "Before"), (420, row, "after", "After")]
        for y, item, folder, heading in pairs:
            frame = Image.open(DATA / folder / label / f"{item['frame']:03}.png").convert("RGB")
            sheet.paste(frame.crop(crop), (900*col,y+30))
            draw.text((900*col+10,y+4), heading + " / " + ["early","active","settling"][col], font=font, fill="#ddd8c4")
        samples.append({"before": None if tag == "death" else old_index, "after": index})
    sheet.save(OUT / (tag + ("_sequence.png" if tag == "death" else "_comparison.png")))
    clip_rows=new
    if tag=="death":
        first=next(i for i,r in enumerate(new) if r["hp"]==0)
        last=max(i for i,r in enumerate(new) if r["hp"]==0 and 0.0<r["pulse"]<1.0)
        clip_rows=new[max(0,first-3):min(len(new),last+4)]
    movie = [Image.open(DATA / "after" / label / f"{r['frame']:03}.png").convert("RGB").crop(crop) for r in clip_rows]
    movie[0].save(OUT / (tag + ".webp"), save_all=True, append_images=movie[1:], duration=66, loop=0, lossless=True)
    media.append({"case":tag,"crop":crop,"frames":len(movie),"samples":samples})

compact = Image.new("RGB", (1688,420), "#161b1c")
draw = ImageDraw.Draw(compact)
for x, folder, title in [(0,"probe_before","Before compact-scale fix"),(844,"probe_after","After compact-scale fix")]:
    compact.paste(Image.open(DATA / folder / "compact_gatekeeper.png").convert("RGB"),(x,30))
    draw.text((x+10,5),title,font=font,fill="#ddd8c4")
compact.save(OUT / "compact_comparison.png")
(OUT / "media.json").write_text(json.dumps(media,ensure_ascii=False,indent=2),encoding="utf-8")
manifest={"date":"2026-11-25","scope":"Patrol visual signals, registered launch recoil, compact scale and existing foundry wreck reveal; no patrol wreck mechanic","checks":{"before":before["checks"],"after":after["checks"],"edge_and_save":checks["checks"],"compact":probe_new["checks"]},"failures":[],"compact_before":probe_old["compact"],"compact_after":probe_new["compact"],"runtime_sources":{},"unchanged_rules":[]}
for name in ["redesign/patrol_signal.gd","redesign/campaign_hud/patrol_view.gd","redesign/samples/ranged_battle_view.gd","redesign/battle_view.gd"]:
    manifest["runtime_sources"][name]=hashlib.sha256((ROOT / "새-게임-프로젝트" / name).read_bytes()).hexdigest()
for entry in json.loads((DATA / "baseline/rule_hashes.json").read_text(encoding="utf-8-sig")):
    digest=hashlib.sha256(Path(entry["Path"]).read_bytes()).hexdigest().upper()
    assert digest==entry["Hash"],entry["Path"]
    manifest["unchanged_rules"].append({"path":entry["Path"],"sha256":digest})
rows=[r for r in after["frames"] if "pivot_error" in r]
manifest["native_launch"]={"samples":len(rows),"maximum_pivot_error":max(r["pivot_error"] for r in rows),"maximum_radians":max(abs(r["rotation"]) for r in rows)}
(OUT / "summary.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding="utf-8")
print(json.dumps({"checks":manifest["checks"],"compact_before":probe_old["compact"]["error"],"compact_after":probe_new["compact"]["error"],"media":media},ensure_ascii=False))
