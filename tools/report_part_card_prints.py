"""Archive art explorations and untouched native captures; no production changes."""
from pathlib import Path
import hashlib
import json
import shutil
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/"art_source/ui/part_cards_v3_20261121"
QA=ROOT/"qa_runtime/part_card_prints_20261121/capture"
OUT=ROOT/"docs/qa/reports/part_card_prints_2026-11-21"
SAMPLE="새-게임-프로젝트/redesign/samples/part_card_prints_20261121"


def read(path): return json.loads(path.read_text(encoding="utf-8-sig"))
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    baseline=read(SOURCE/"production_baseline.json")
    assert all(sha(ROOT/f)==h for f,h in baseline.items()),"production part UI changed during study"
    exports=read(SOURCE/"exports.json")
    assert len(exports)==6
    for row in exports:
        path=ROOT/row["file"]
        assert sha(path)==row["sha256"]
        image=Image.open(path).convert("RGBA")
        assert image.size==(64,74)
        assert set(image.getchannel("A").tobytes()) <= {0,255}
    old=read(ROOT/"새-게임-프로젝트/assets/art/parts_weapon_style_20261121/exports.json")
    assert all(sha(ROOT/r["file"])==r["sha256"] for r in old)
    for file,size in [("comparison.png",(1280,900)),("native_size.png",(900,520))]:
        assert Image.open(QA/file).size==size
        shutil.copy2(QA/file,OUT/file)
    assert "CAPTURE COMPLETE" in (QA/"out.log").read_text(encoding="utf-8-sig")
    assert not (QA/"err.log").read_text(encoding="utf-8-sig").strip()
    for file in ["out.log","err.log"]: shutil.copy2(QA/file,OUT/file)
    for family in ["A","B"]:
        shutil.copy2(SOURCE/f"{family}_prompt.json",OUT/f"{family}_prompt.json")
        shutil.copy2(SOURCE/f"{family}_result.json",OUT/f"{family}_result.json")
    shutil.copy2(ROOT/"docs/qa/reports/part_grade_concept_v2_2026-11-21/overview.png",OUT/"previous_v2.png")
    manifest={"status":"two art-direction studies; not integrated; user taste review pending",
              "date":"2026-11-21","user_feedback":"v2 feels dated/gaudy; no grade words or ordinal marks on cards",
              "director_recommendation":"A for item focus and clear large value/color groups; B is the more expressive collectible finish",
              "source":"built-in imagegen; actual registered gun sheet used as direct image input; no text/item sprite baked into generated plates",
              "reference":"art_source/parts/weapon_style_20261121/current_weapons.png",
              "normalization":"alpha128 connected bodies; nearest64x74; A16/B20color median-cut without dithering; 2x native display",
              "runtime_composition":"current part bitmaps and game font drawn over separate texture plates in isolated sample scene",
              "native_card":[128,148],"overview_scale":2,"native_scale":1,"exports":exports,
              "production_ui_unchanged":baseline,"unchanged_part_textures":len(old),
              "not_verified":["user taste","real phone","live reward/shop/slot integration","selection/motion states"],
              "sources":{f:sha(ROOT/f) for f in [f"{SAMPLE}/card.gd",f"{SAMPLE}/board.gd",f"{SAMPLE}/board.tscn","새-게임-프로젝트/tests/part_card_prints_capture.gd"]}}
    (OUT/"manifest.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    note='''# 파츠 카드 v3 — 인쇄 표찰 / 금속 인쇄

2026-11-21 · 사용자 ‘아쉽고 촌스러운 것 같다’. **새 방향 탐색 시안이며 본편 미적용이다.**

v2는 등급 차이를 테두리 두께·나사·잠금장치에 집중시켜 파츠보다 액자가 먼저 보였다. 그 시안을 채택하지 않고 두 인쇄 마감으로 다시 탐색했다. 둘 다 등급명/1·2·3표시를 쓰지 않고, 같은 가속 총열과 같은 이름/값을 넣어 카드 면의 표현을 비교한다. 동일 파츠의 세 등급 버전이나 승급 기능을 뜻하지 않는다.

![두 새 방향 · 2배 확대](comparison.png)

## A · 인쇄 표찰 — 디렉터 권장

먹색 무광 → 산화 적색 인쇄 → 아이보리 바탕과 적색 가장자리. 넓은 색면/명도 반전으로 등급을 나누고 얇은 외곽만 남겼다. 일부 인쇄 마모는 있지만 큰 고정쇠·나사는 없다. 현재 파츠를 화면의 주인공으로 두는 쪽이며, 정돈된 표현과 판독성 때문에 이 방향을 권장한다. 흰 면이 가장 밝아져 에픽 카드가 시선을 강하게 받는 점은 사용자 미감 확인 대상이다.

## B · 금속 인쇄

먹빛 강철 → 퇴색한 구리 인쇄 → 적갈색 바탕과 절제한 밝은 박 인쇄. 두꺼운 프레임 대신 비스듬한 인쇄 무늬와 재질 마감으로 수집 카드의 인상을 만든다. 장비를 획득하는 느낌은 더 강하지만 무늬가 파츠와 경쟁할 수 있어 A보다 표현이 강한 대안으로 둔다. 이번에는 정적인 인쇄 그림만 만들었고 박 애니메이션은 구현하지 않았다.

![실제128×148 크기](native_size.png)

## 제작과 검수 범위

- 실제 등록 총기7종의 원본 시트를 내장 imagegen에 직접 입력하고, 빈 카드 표면3종씩 두 가족을 제작했다. 파츠/한국어/효과 수치는 별도 Godot 렌더다. 생성 원본은 art_source/ui/part_cards_v3_20261121의 A_source/B_source.png, 실제 프롬프트는 A_prompt/B_prompt.json이다.
- 기술 내보내기는 알파 연결 몸체3개 분리·64×74 최근접 축소·A16색/B20색 팔레트 정리·0/255알파다. 현재 카드128×148에 정확히2배로 표시한다. 원본/크롭 경계/출력 해시는 exports와 manifest에 있다. 이 해상도/팔레트는 이번 시안의 선택이며 다른 자산의 영구 규칙이 아니다.
- 샘플 board.tscn에6개 카드가 대표 배치로 보인다. 실제 게임 폰트/현행 파츠 원화를 얹어1280×900의2배 비교와900×520의 실제128×148 비교를 Godot4.7에서 새로 캡처했다. 캡처 스케일은 비정수 stretch를 사용하지 않는다. 런타임 오류 없음·6개 표면 등록/크기/알파 확인. 장식과 큰 색면이 실제 크기에서 어떻게 보이는지 내부 시각 확인했다.
- 본편 카드/공용 등급 프레임/파츠 원화 경로4개는 작업 전 해시와 같고 기존104PNG도 같다. 본편 수치/배치/입력/저장/보상 규칙은 이번 작업에서 수정하지 않았다. 다른 세션의 성장 작업을 손대지 않았다.
- **시안 갤러리 확인**이며 본편 보상·상점·슬롯에 적용한 화면이나 전체 기능 회귀 통과를 의미하지 않는다. 사용자 미감, 실제 Galaxy, 작은 가로 슬롯/128×128 압축 배치와 선택/등장 연출은 디자인 선택 뒤 연결할 범위다. APK·커밋·푸시 없음.

재현: 고정 PixelOE 환경의 Python으로 tools/prepare_part_card_prints.py(해당 환경의 OpenCV/Pillow만 사용) → tools/capture_part_card_prints.ps1 → python tools/report_part_card_prints.py. 게임의 정본 방향은 docs/direction/part-visuals.md이며 이 문서는 시안과 증거 기록이다.

![재검토한 이전 v2](previous_v2.png)
'''
    (OUT/"README.md").write_text(note,encoding="utf8")
    page='''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>파츠 카드 · 두 새 방향</title><style>body{max-width:1280px;margin:28px auto;padding:0 20px;background:#1b1d1b;color:#e4ddce;font:17px/1.65 system-ui}h1{font-size:28px}a{color:#d0ad72}img{max-width:100%;height:auto;margin:12px 0 24px}</style><h1>파츠 카드 · 인쇄 표찰 / 금속 인쇄</h1><p>검토용 시안 · 본편 미적용. 같은 파츠와 같은 정보로 비교.</p><p><a href="README.md">판단·검수 범위</a> · <a href="manifest.json">원본/프롬프트/출력 목록</a></p><img src="comparison.png" alt="A인쇄 표찰 B금속 인쇄"><h2>실제128×148</h2><img src="native_size.png" alt="실제 크기"><h2>이전 v2 · 재검토</h2><img src="previous_v2.png" alt="이전 액자형 시안"></html>'''
    (OUT/"index.html").write_text(page,encoding="utf8")
    print("PRINT STUDIES",len(exports),"materials; production UI and104partPNGs unchanged")
    print(OUT)


if __name__=="__main__": main()
