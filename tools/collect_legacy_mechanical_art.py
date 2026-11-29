"""Collect existing sprites unchanged with a portable local gallery."""
import hashlib
import html
import json
import shutil
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SOURCE = REPO / "새-게임-프로젝트/assets/art/actor_cohesion_20261005"
OUTPUT = REPO / "docs/art/collections/mechanical-patrol-20261119"
ITEMS = [
    ("wall", "중장갑 인간형", "앞서 확인한 4종", "큰 어깨 장갑과 주황색 눈을 가진 인간형.", [172,139,921,1038]),
    ("runner", "개 형태 사족형", "앞서 확인한 4종", "낮은 머리와 네 다리, 등 장치와 꼬리를 가진 기동형.", [61,243,1152,875]),
    ("evader", "타조 형태 이족형", "앞서 확인한 4종", "긴 목과 가는 두 다리, 작은 머리가 특징인 형태.", [237,105,756,1076]),
    ("caster", "부유 파수기형", "앞서 확인한 4종", "주황색 렌즈와 두 안테나, 아래쪽 장치를 가진 부유형.", [272,255,723,735]),
    ("absorber", "흡수 구체형", "같은 계열 추가 2종", "큰 청록색 중심부와 돌출 장치를 가진 구체형.", [181,231,888,848]),
    ("stance", "전개 포대형", "같은 계열 추가 2종", "넓게 펼친 지지부와 긴 전면 장치가 있는 형태.", [62,330,1155,712]),
]


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def relative(path):
    return str(path.relative_to(REPO)).replace("\\", "/")


def main():
    (OUTPUT / "images").mkdir(parents=True, exist_ok=True)
    records = []
    for number, (identity, title, group, detail, crop) in enumerate(ITEMS, 1):
        source = SOURCE / f"{identity}_grouped_v2.png"
        filename = f"{number:02}_{identity}.png"
        target = OUTPUT / "images" / filename
        shutil.copy2(source, target)
        assert sha(source) == sha(target)
        records.append({
            "number": number, "id": identity, "label": title, "group": group, "description": detail,
            "file": f"images/{filename}", "source": relative(source), "sha256": sha(source),
            "preview_crop": crop,
            "previous_versions": [
                relative(SOURCE / f"{identity}_grouped_v1.png"),
                f"새-게임-프로젝트/assets/art/pixel_20261003/source/{identity}.png",
            ],
        })
    manifest = {
        "date": "2026-11-19", "purpose": "Existing mechanical monster concept collection; no new monsters or gameplay changes.",
        "labels": "Descriptive collection labels, not new canonical enemy names.",
        "selection": "Four user-discussed silhouettes plus two visually related mechanical silhouettes.",
        "registration": "새-게임-프로젝트/assets/art/actor_cohesion_20261005/actors.tres",
        "usage_note": "Registered basic art; regional species artwork can override it. This collection does not assert current encounter frequency.",
        "files": records,
    }
    (OUTPUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    cards = []
    for r in records:
        cards.append(
            f'<article><p class="group">{r["group"]}</p><h2>{r["number"]:02} · {r["label"]}</h2>'
            f'<a class="picture" href="{r["file"]}"><img src="{r["file"]}" alt="{r["label"]}"></a>'
            f'<p>{r["description"]}</p><a href="{r["file"]}">원본 크기로 열기 ↗</a></article>'
        )
    page = """<!doctype html><html lang="ko"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>이전 기계형 몬스터 모음</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#191b1e;color:#ded6c4;font-family:system-ui,sans-serif}
main{max-width:1240px;margin:auto;padding:32px 24px}h1{font-size:26px;margin:0 0 12px}
header p{max-width:820px;line-height:1.7;color:#aaa69c}section{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:18px;margin-top:28px}
article{background:#202226;border:1px solid #4a4440;padding:18px;min-width:0}h2{font-size:18px;margin:10px 0}
.group{font-size:12px;color:#ba8b62;margin:0}.picture{display:flex;align-items:center;justify-content:center;height:270px;background:#15171a}
img{display:block;width:100%;height:100%;object-fit:contain;image-rendering:pixelated}
article p:not(.group){line-height:1.7;font-size:14px;min-height:48px;color:#aaa69c}
a{color:#d1b68d;font-size:14px}footer{margin-top:28px;color:#aaa69c;font-size:13px;line-height:1.8}
@media(max-width:900px){section{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:550px){main{padding:24px 14px}section{grid-template-columns:1fr}.picture{height:300px}}
</style><main><header><h1>이전 기계형 몬스터 모음</h1>
<p>앞서 확인한 인간형·개형·타조형·파수기형 4종과 같은 계열의 추가 2종입니다.
철제 청회색 몸체, 적색 표식, 주황빛 렌즈가 공통입니다. 각 그림을 누르면 보존된 PNG를 엽니다.</p></header>
<section>""" + "".join(cards) + """</section><footer>
<a href="main_four.png">확인한 4종 모음</a> · <a href="overview.png">관련 6종 모음</a> · <a href="manifest.json">출처와 파일 목록</a>
<br>2026-11-19 · 기존 v2 PNG를 바이트 그대로 복사했습니다. 명칭은 수집용 설명이며, 게임 내 크기·편성·등장 구역을 새로 정한 것은 아닙니다.
</footer></main></html>"""
    (OUTPUT / "index.html").write_text(page, encoding="utf-8")
    rows = "\n".join(f'| {r["number"]:02} | {r["label"]} | {r["group"]} | [PNG]({r["file"]}) | {r["id"]} |' for r in records)
    readme = f"""# 이전 기계형 몬스터 모음

2026-11-19. 사용자가 확인한 4종을 중심으로 같은 조형·재질 계열의 2종을 추가 수집했다.

[그림별 갤러리](index.html) · [확인한 4종](main_four.png) · [관련 6종](overview.png) · [원본 위치·해시·이전 버전 경로](manifest.json)

| 번호 | 수집용 이름 | 구분 | 원본 크기 그림 | 기존 ID |
| --- | --- | --- | --- | --- |
{rows}

## 보존과 사용 범위

- images의 6개 PNG는 기존 actor_cohesion_20261005의 v2 파일을 수정 없이 복사했다. 각각 SHA256이 원래 파일과 같다.
- 명칭은 대상을 찾기 위한 설명이며 새 공식 몬스터 이름이나 능력·등장 구역의 결정이 아니다.
- 기본 등록은 assets/art/actor_cohesion_20261005/actors.tres에 남아 있다. 실제 본편은 구역·종별 전용 그림을 우선할 수 있다. 수집만으로 현재 편성에 여섯 종류가 모두 등장한다고 판단하지 않는다.
- 이전 v1과 원본은 원래 위치에 보존되어 있고 manifest.json에서 찾을 수 있다. 주인공·두꺼비·다른 조형의 최근 주조장/귀족/친위대 계열은 이번 모음에서 제외했다.
- 모음판은 등록된 영역을 최근접 보간으로 배치한 비교 자료다. 이미지 크기와 상대 크기는 게임 내 크기를 뜻하지 않는다. 복사한 PNG나 본편 등록·계산·저장을 바꾸지 않았다.

모음판 재생성: tools/render_legacy_mechanical_collection.gd. 출처·복사·갤러리 재생성: tools/collect_legacy_mechanical_art.py.
"""
    (OUTPUT / "README.md").write_text(readme, encoding="utf-8")
    print(f"Collected {len(records)} unchanged PNGs; all source/copy hashes match. {relative(OUTPUT)}")


if __name__ == "__main__":
    main()
