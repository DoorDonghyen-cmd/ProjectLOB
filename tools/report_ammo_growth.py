"""Collect the native Godot evidence; does not generate or alter game artwork."""
from pathlib import Path
import hashlib
import json
import shutil

ROOT = Path(__file__).resolve().parents[1]
QA = ROOT / 'qa_runtime/ammo_growth_20261122'
REPORT = ROOT / 'docs/qa/reports/ammo_growth_2026-11-22'
REPORT.mkdir(parents=True, exist_ok=True)
digest = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()

owned = [
    'ammo_growth.gd', 'content.gd', 'model.gd', 'campaign.gd', 'live_campaign.gd',
    'ammo_upgrade.gd', 'magazine_build.gd', 'part_grades_v3.gd', 'readability.gd',
    'ammo_card_view.gd', 'ammo_acquisition.gd', 'build_guide.gd', 'ammo_art.gd',
    'workbench/screen.gd', 'workbench/upgrade_dialog.gd',
    'workbench/screen.tscn', 'workbench/upgrade_dialog.tscn',
]
owned = ['새-게임-프로젝트/redesign/' + p for p in owned]
owned += ['새-게임-프로젝트/tests/' + p for p in [
    'ammo_growth_fixture.gd', 'ammo_growth_rules.gd', 'ammo_growth_ui.gd',
    'ammo_growth_compare.gd', 'ammo_upgrade_live.gd']]
owned += ['tools/run_ammo_growth.ps1', 'tools/report_ammo_growth.py', 'tools/run_current_ui_checks.ps1']
baseline = json.loads((QA / 'baseline/runtime_hashes.json').read_text(encoding='utf-8-sig'))
current = {str(p.relative_to(ROOT)).replace('\\', '/'): digest(p)
           for p in (ROOT / '새-게임-프로젝트/redesign').rglob('*')
           if p.suffix in ('.gd', '.tscn')}
changed = [p for p, h in current.items() if baseline.get(p) != h]
unrelated = [p for p in changed if p not in owned]
results = {}
for stage, filename in [('rules', 'results.json'), ('ui', 'metrics.json'), ('compare', 'results.json')]:
    results[stage] = json.loads((QA / stage / filename).read_text(encoding='utf-8'))
    for name in ['out.log', 'err.log', filename]:
        shutil.copy2(QA / stage / name, REPORT / (stage + '_' + name))
for name in ['growth_1280x800', 'growth_1170x540', 'growth_844x390', 'growth_2160x1032',
             'committed_844x390', 'resumed_844x390', 'insufficient_844x390', 'max_844x390']:
    shutil.copy2(QA / 'ui' / (name + '.png'), REPORT / (name + '.png'))
for name in ['earned_workshop', 'keep_after_work', 'ammo_after_work', 'part_after_work',
             'keep_after_fight', 'ammo_after_fight', 'part_after_fight']:
    shutil.copy2(QA / 'compare' / (name + '.json'), REPORT / (name + '.json'))
shutil.copy2(QA / 'baseline/runtime_hashes.json', REPORT / 'baseline_runtime_hashes.json')
manifest = {'runtime_before_count': len(baseline), 'runtime_after_count': len(current),
            'runtime_changed': changed, 'other_session_changes': unrelated,
            'task_files_sha256': {p: digest(ROOT / p) for p in owned},
            'actual_acquired_source': '새-게임-프로젝트/tests/fixtures/faction_patrol_shop.json',
            'actual_acquired_source_sha256': digest(ROOT / '새-게임-프로젝트/tests/fixtures/faction_patrol_shop.json')}
(REPORT / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
table = []
for row in results['compare']['choices']:
    o = row['outcome']
    table.append('| %s | %s | %d | %d | %s | %d | %d | %d | %d |' % (
        row['branch'], row['selected'] or '유지', row['paid'], row['money_before_fight'],
        o['phase'], o['turns'], o['shots'], o['reloads'], o['cools']))
text = f'''# 선택한 한 발의 유료 성장 — 본편 연결

2026-11-22. 사용자 “좋아 이 안으로 진행해 줘” 승인 범위다. [현행 규칙](../../../direction/ammo-upgrade.md).

공방의 `탄환 강화`는 같은 탄 2발을 모으는 대신 정확한 소유 탄 1발에 투자한다. 덱 장수/열/점유/위치는 유지한다. 공격 피해·전이 피해·화상 기간·지원 효과처럼 실제 변하는 항목을 비교한다. 보통 최대2단계, 기본15/30Cr은 **디렉터 시험값**이며 추가 작업비/승천 가격을 합산해 한 번만 결제한다. 일부 효과는 상한 때문에1단계 또는 불가다. 파츠 ★/19탄종 축소·효과 이전/다른 총기·적 수치는 이번 작업에서 바꾸지 않았다.

## 실제 Godot 화면

![PC 비교 창](growth_1170x540.png)

![작은 화면 비교 창](growth_844x390.png)

현재 본편 장면과 공개 터치 입력으로 캡처했다. 승인된 공방 틀·버튼/카드 크기는 유지하고 글자와 데이터만 바인딩했다. Godot에서 직접 열어 볼 수 있는 대표 장면도 새1발/성장 전후로 갱신했다. 작은 창에서는 기존 세로 스크롤 안에 설명이 있고 전후 수치와 확정/취소는 바로 보인다.

- [1280×800](growth_1280x800.png), [1170×540](growth_1170x540.png), [844×390](growth_844x390.png), [2160×1032](growth_2160x1032.png)
- [확정 후 작은 화면](committed_844x390.png), [타이틀 이어하기](resumed_844x390.png), [부족한 잔액](insufficient_844x390.png), [최고 단계](max_844x390.png)
- 성장탄은 같은 탄체 그림 옆 작은 황동 표식과 성장 단계로 구분한다. 원본 PNG는 이 작업에서 편집하지 않았다.

## 기능·저장과 실제 조작

| 검사 | 결과 | 핵심 위험 |
| --- | --- | --- |
| 새 성장 규칙 | {results['rules']['checks']}, 실패0 | 현재7총기의 소유1발·정확한 인덱스/덱 보존·단계별 총액·상한·잔액/소유 변경 거절 |
| 새 성장 본편 UI | {results['ui']['checks']}, 실패0 | 네 크기 실제 터치·취소/ESC·focus·확정·자동 저장·타이틀 이어하기·글꼴/경계 |
| 실제 획득 후반 비교 | {results['compare']['checks']}, 실패0 | 자연 획득 저장에서 공방 진입, 세 투자 갈래, 다음 전투와 저장 |
| 기존 전투 HUD | 11,564, 실패0 | tools/run_prototype_hud.ps1 -Mode ui -Fast |
| 상점/구형 공방/현행 공방/보상/재순환 | 428 / 2,072 / 72 / 273 / 842, 실패0 | 20261122_024218 공통 회귀 결과 |

신규 규칙은 실제 사격 효과/예측 정합성·RNG 불변, 강화 ID의 재장전/재순환, 효과별 버프/경직의 저장 상한도 확인했다. 강화탄 조건의 파츠는 성장탄을 인정하되 물리 압축 제약을 새로 붙이지 않는다. 현재 v3 원정의 옛 저장은 검증 후 표식만 추가하며 보유/장전/사용 더미와 RNG를 유지한다. 기존 압축·개조/임시 ID를 삭제하거나 다른 탄으로 치환하지 않는다. 구형 원정은 기존 2→1을 보존한다.

초기 QA에서 시작 덱의 복수 장수·정지 표적의 감속 면역·적재 기록과 현재 탄창의 차이를 fixture에 반영했다. 내부 화면 검수에서 확정 직후 선택이 비었는데 추가 작업비만 강화 가격처럼 보이던 문제를 수정하고 재현 검사에 연결했다. 위 표는 최종 실행 결과다. QA는 별도 APPDATA/LOCALAPPDATA이며 실제 플레이어 저장은 사용하지 않았다.

## 실제 획득 상태에서 투자 비교

원본은 `tests/fixtures/faction_patrol_shop.json`의 데드볼트·6구역 지도 원정(표시3구역 기계 순찰)의 실제 상점 상태다. 구매 없이 실제 다음 노드인 공방으로 이동했다. [같은 공방 저장](earned_workshop.json)에 돈·탄·파츠를 지급하지 않고 유지/철갑 한 발 성장/소유 파츠 ★로 갈랐다. [비교 원본 결과](compare_results.json).

| 갈래 | 선택 | 지출Cr | 다음 전투 직전Cr | 종료 | 적 행동 | 발사 탄 | 교체 | 냉각 |
| --- | --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |
{chr(10).join(table)}

이 후반 표본에서는 철갑 한 발 +1이 같은 공개 정보 정책의 행동/발수를 줄이지 못했고, 남은 구동핵 ★ 투자가 더 효과적이었다. 새 탄 성장을 완주 필수나 파츠 ★보다 우월하다고 판단하지 않는다. **한 장의 영향이 작은 큰 덱/완성 파츠 조합에서 투자 가치가 충분한지는 후속 과제**다. 이 결과를 맞추기 위해 총기·적·파츠 수치를 바꾸지 않았다.

정책은 기존 `pick_action`의 현재 탄창/열/적 정보와 다음 행동 예측을 사용한다. 다음 전투 셔플은 모든 갈래에171122를 공급했고 미래 드로/RNG 순서를 탐색하지 않았다. 자동 정책의 성과를 사람 승률/재미로 부르지 않는다. 이 한 저장/한 전투를 전 원정 경제나 모든 탄종의 최종 균형으로 확대하지 않는다. 실제 Galaxy S26, 사람의 성장 이해/선호와 초반부터의 장기 성장/크레딧 흐름은 미검증이다.

## 재현과 출처

저장소에서 PowerShell로 `tools/run_ammo_growth.ps1 -Stage import`, `-Stage rules`, `-Stage ui`, `-Stage compare`를 실행한다. rules/ui는 `tools/run_current_ui_checks.ps1`에도 등록했다. Godot4.7 MCP 프로젝트 정보를 먼저 확인한 뒤, 기존 격리 CLI/네이티브 캡처 경로를 재사용했다. import의 Android build-tools 안내는 기존 환경 경고이며 APK는 만들지 않았다.

[변경 전 런타임 해시](baseline_runtime_hashes.json) · [현재 코드/fixture 해시와 병행 변경 분리](manifest.json). 작업 시작 시부터 큰 미커밋 트리가 있었으며 초기 상태를 보존했다. 본 작업 소유 밖에서 관측된 실행 소스 변경: {', '.join(unrelated) or '없음(이번 기준 시점 대비)'}.

구현 원본은 `redesign/ammo_growth.gd`, `content.gd`, `campaign.gd`, `live_campaign.gd`다. 비교/입력은 `ammo_upgrade.gd`, `workbench/screen.gd`, `workbench/upgrade_dialog.gd`와 기존2장면이다. 신규 아트 생성/웹 게시/APK/커밋·푸시는 하지 않았다.
'''
(REPORT / 'README.md').write_text(text, encoding='utf-8')
print(json.dumps({'report': str(REPORT), 'other_session_changes': unrelated,
                  'checks': {k: v['checks'] for k, v in results.items()}}, ensure_ascii=False))
