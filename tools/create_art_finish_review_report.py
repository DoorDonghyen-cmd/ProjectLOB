"""Package native production screenshots; no screenshot pixels are modified."""
from pathlib import Path
import hashlib
import html
import json
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "qa_runtime/art_finish_20261125"
REPORT = ROOT / "docs/qa/reports/art_finish_review_2026-11-25"
LABELS = {
    "title": "타이틀", "settings": "설정", "preparation": "출발 장비",
    "map": "지도", "map_selected": "지도 선택", "build_empty": "빈 파츠 창",
    "combat_opening": "실제 첫 교전", "combat_parts_detail": "전투 파츠 상세",
    "first_result": "실제 첫 승리 정산", "shop": "상점", "shop_selected": "상점 선택",
    "shop_purchased": "구매 후", "build_owned": "보유 파츠", "build_comparison": "장착 미리보기",
    "build_equipped": "장착 후", "build_earned_full": "실제 획득 5개 장착 상태",
    "forge_ammo": "현행 공방", "forge_selected": "공방 강화 선택",
    "forge_upgraded": "실제 강화 후", "forge_parts": "공방 파츠 탭", "event": "조우",
    "gate": "관문", "boss_region_0": "1구역 인간형", "boss_region_1": "2구역 주조장",
    "boss_region_2": "4구역 정원", "boss_region_3": "5구역 귀족",
    "boss_region_4": "6구역 최종", "boss_region_5": "3구역 기계 순찰",
    "restoration": "통제 복구 상태", "homecoming": "통제 귀환 상태",
    "results_win": "통제 승리 결과", "results_loss": "통제 실패 결과",
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    data = json.loads((SOURCE / "screens.json").read_text(encoding="utf-8-sig"))
    assert data["checks"] == 30 and not data["failures"]
    assert len(data["screens"]) == 64
    assert not (SOURCE / "stderr.log").read_text(encoding="utf-8-sig").strip()
    REPORT.mkdir(parents=True, exist_ok=True)
    compact = []
    for screen in data["screens"]:
        name = screen["name"]
        source = SOURCE / (name + ".png")
        assert source.exists(), source
        shutil.copy2(source, REPORT / source.name)
        key = name.rsplit("_", 1)[0]
        compact.append({k: v for k, v in screen.items() if k != "texts"} | {
            "key": key, "label": LABELS[key], "file": source.name,
            "sha256": digest(source),
        })
    for old, new in [("screens.json", "screen-inventory.json"), ("stdout.log", "stdout.log"),
                     ("stderr.log", "stderr.log"), ("source-baseline.json", "source-baseline.json")]:
        shutil.copy2(SOURCE / old, REPORT / new)
    baseline = json.loads((SOURCE / "source-baseline.json").read_text(encoding="utf-8-sig"))
    sources = [{"path": row["path"], "before": row["sha256"],
                "after": digest(ROOT / row["path"])} for row in baseline]
    assert all(row["before"] == row["after"] for row in sources), "Production source drift: inspect before repackaging"
    summary = {
        "date": "2026-11-25", "review": "current production art finish and UI/UX diagnostic",
        "branch": subprocess.check_output(["git", "branch", "--show-current"], cwd=ROOT, text=True).strip(),
        "commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "working_tree": "pre-existing extensive changes preserved; commit alone does not reproduce current tree",
        "engine": "Godot 4.7 stable / gl_compatibility", "captures": len(compact),
        "sizes": [[1920, 1080], [1280, 800]], "capture_preparation_checks": data["checks"],
        "failures": data["failures"], "stderr_bytes": (SOURCE / "stderr.log").stat().st_size,
        "production_source_baselines": sources, "screens": compact,
        "helper_sources": [{"path": p, "sha256": digest(ROOT / p)} for p in [
            "tools/run_art_finish_review.ps1", "tools/create_art_finish_review_report.py",
            "새-게임-프로젝트/tests/art_finish_review.gd"]],
        "boundaries": [
            "Production presentation review only: no art, gameplay, UI layout or save-format changes.",
            "Separate magazine-pressure and PC-ratio prototypes remain pending human home testing.",
            "Fresh real opening and automatic first-win solve; places and endings include controlled QA fixtures.",
            "Full build uses earned inventory with controlled map phase; not a new natural-route completion.",
            "Code-informed author diagnostic, not independent black-box or first-time human testing.",
            "Zero endpoint statistics in controlled fixtures do not prove a statistics defect.",
            "Tutorial, all weapon/outfit animations, real pad/Deck, OS DPI, ultrawide, contrast and audio not newly verified.",
        ],
    }
    (REPORT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    options = "".join(f'<option value="{html.escape(k)}">{html.escape(v)}</option>' for k, v in LABELS.items())
    page = '''<!doctype html>
<html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>ORVASK 본편 아트·UI/UX 검토 — 2026-11-25</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#111311;color:#ece7d6;font:16px/1.65 system-ui,sans-serif}
header,main{max-width:1800px;margin:auto;padding:24px}h1{font-size:25px;margin:0 0 8px}p{margin:8px 0}
a{color:#e0be7a}label{display:inline-block;margin:10px 18px 0 0}select{font:inherit;max-width:100%;padding:8px;background:#24251f;color:inherit;border:1px solid #817761}
button{font:inherit;padding:8px 14px;background:#24251f;color:inherit;border:1px solid #817761;cursor:pointer}
.views{display:grid;grid-template-columns:1.25fr 1fr;gap:20px;align-items:start}figure{margin:0;min-width:0}figcaption{margin-bottom:8px;color:#d0c7b2}
img{display:block;max-width:100%;height:auto;border:1px solid #5c5649}body.pixel img{image-rendering:pixelated}.context{font-size:14px;overflow-wrap:anywhere;color:#beb9ab}
@media(max-width:1000px){.views{grid-template-columns:1fr}}.note{color:#c6bdab;font-size:14px}
</style>
<header><h1>ORVASK 본편 아트풍·마감·UI/UX 검토</h1>
<p>최신 본편32상태 × PC 두 크기. 실제 엔진 캡처를 가공 없이 보관했습니다.</p>
<p><a href="README.md">검토 내용</a> · <a href="summary.json">범위·해시·준비 검사</a> · <a href="screen-inventory.json">텍스트 인벤토리</a></p>
<p class="note">통제 상점·보스·엔딩 상태를 포함합니다. 전투 재미·사람의 선호·출시 품질 합격을 의미하지 않습니다. PC 비율/시간 압박 비교판은 별도입니다.</p>
<label>화면 <select id="scene">OPTIONS</select></label>
<label><input id="pixel" type="checkbox"> 브라우저 축소 보간 끄기</label><button id="prev">이전</button> <button id="next">다음</button>
<p class="note">나란히 보기는 브라우저 폭에 맞춰 축소됩니다. 정확한 도트/글자 크기는 원본 링크를 열고100%로 확인하세요.</p></header>
<main><div class="views"><figure><figcaption>1920 × 1080 · <a id="a0">원본 PNG</a></figcaption><img id="i0"><p class="context" id="c0"></p></figure>
<figure><figcaption>1280 × 800 · <a id="a1">원본 PNG</a></figcaption><img id="i1"><p class="context" id="c1"></p></figure></div></main>
<script>
const screens=SCREENS, picker=document.getElementById('scene');
function draw(){for(const [n,size] of [[0,'1920x1080'],[1,'1280x800']]){const row=screens.find(r=>r.name===picker.value+'_'+size),img=document.getElementById('i'+n),link=document.getElementById('a'+n);img.src=row.file;img.alt=row.label+' '+size;link.href=row.file;document.getElementById('c'+n).textContent=row.context+' | logical '+row.logical+' | scale '+row.scale;}history.replaceState(null,'','#'+picker.value);}
picker.onchange=draw;document.getElementById('pixel').onchange=e=>document.body.classList.toggle('pixel',e.target.checked);
for(const [id,step] of [['prev',-1],['next',1]])document.getElementById(id).onclick=()=>{picker.selectedIndex=(picker.selectedIndex+step+picker.options.length)%picker.options.length;draw();};
const key=decodeURIComponent(location.hash.slice(1));if([...picker.options].some(o=>o.value===key))picker.value=key;draw();
</script></html>'''.replace('OPTIONS', options).replace('SCREENS', json.dumps(compact, ensure_ascii=False))
    (REPORT / "index.html").write_text(page, encoding="utf-8")
    print(f"Packaged {len(compact)} unmodified native PNGs; {len(sources)} production hashes stable; checks={data['checks']}, failures=0")


if __name__ == "__main__":
    main()
