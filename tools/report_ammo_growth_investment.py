"""Publish local evidence from the frozen, matched Godot investment study."""
from pathlib import Path
import hashlib
import json
import shutil

REPO = Path(__file__).resolve().parents[1]
QA = REPO / 'qa_runtime/ammo_growth_investment_20261122'
FROZEN = QA / 'frozen_project'
STUDY = QA / 'frozen_study'
OUT = REPO / 'docs/qa/reports/ammo_growth_investment_2026-11-22'
OUT.mkdir(parents=True, exist_ok=True)
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
read = lambda p: json.loads(p.read_text(encoding='utf-8-sig'))

data = {name: read(STUDY / name / 'results.json') for name in ['current', 'impact2']}
starts = {name: read(STUDY / name / 'source_hashes.json') for name in data}
assert starts['current'] == starts['impact2'], 'A/B sources must match exactly.'
end = {str(p.relative_to(REPO)).replace('/', '\\'): sha(p)
       for p in (FROZEN / 'redesign').rglob('*') if p.suffix in ['.gd', '.tscn']}
assert starts['current'] == end, 'Frozen runtime must remain unchanged.'
rows = []
for profile, report in data.items():
    assert not report['failures']
    baseline = {(r['case'], r['shuffle']): r for r in report['branches'] if r['choice']['kind'] == 'keep'}
    for r in report['branches']:
        row = {'profile': profile, 'case': r['case'], 'shuffle': r['shuffle'], **r['choice'],
               'price': r.get('price'), 'affordable': r.get('affordable', False)}
        if row['affordable']:
            b = baseline[r['case'], r['shuffle']]
            total = lambda entry, key: sum(f[key] for f in entry['battles'])
            row.update(shots=total(r, 'shots'), turns=total(r, 'turns'),
                       shots_delta=total(r, 'shots') - total(b, 'shots'),
                       turns_delta=total(r, 'turns') - total(b, 'turns'),
                       battles=len(r['battles']), end=r['phase_end'],
                       grown_fired=sum(f['counts']['grown_fired'] for f in r['battles']),
                       wallet_after_work=r['wallet_after_work'], wallet_end=r['wallet_end'])
            comparable = len(r['battles']) == len(b['battles']) and r['phase_end'] in ['reward', 'won'] and b['phase_end'] in ['reward', 'won']
            row['comparable_success'] = comparable
            row['efficient'] = comparable and row['shots_delta'] <= 0 and row['turns_delta'] <= 0 and min(row['shots_delta'], row['turns_delta']) < 0
        rows.append(row)
    (OUT / f'{profile}_results.json').write_text(json.dumps(report, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    for name in ['out.log', 'err.log', 'source_hashes.json', 'study.gd.txt']:
        shutil.copy2(STUDY / profile / name, OUT / f'{profile}_{name}')
shutil.copy2(STUDY / 'cases.json', OUT / 'cases.json')
for case in data['current']['cases']:
    folder = OUT / 'states'; folder.mkdir(exist_ok=True)
    shutil.copy2(case['path'], folder / (case['id'] + '.json'))
runtime = REPO / 'qa_runtime/ammo_growth_20261122'
for stage, filename in [('rules', 'results.json'), ('ui', 'metrics.json')]:
    for name in ['out.log', 'err.log', filename]:
        shutil.copy2(runtime / stage / name, OUT / f'live_{stage}_{name}')
for name in ['growth_1170x540.png', 'growth_844x390.png', 'resumed_844x390.png']:
    shutil.copy2(runtime / 'ui' / name, OUT / name)
stats = {}
for profile in data:
    single = [r for r in rows if r['profile'] == profile and r['kind'] == 'grow_ammo' and r.get('comparable_success')]
    stats[profile] = {'quoted_rows': len(data[profile]['branches']),
                      'executed_branches': sum(r.get('affordable', False) for r in data[profile]['branches']),
                      'battles': sum(len(r.get('battles', [])) for r in data[profile]['branches']),
                      'single_growth_success_rows': len(single),
                      'single_growth_efficient_rows': sum(r['efficient'] for r in single),
                      'successful_contexts': len({(r['case'],r['shuffle']) for r in single}),
                      'contexts_with_efficient_single_growth': len({(r['case'],r['shuffle']) for r in single if r['efficient']}),
                      'single_growth_unused_rows': sum(r['grown_fired'] == 0 for r in single),
                      'checks': data[profile]['checks']}
(OUT / 'summary.json').write_text(json.dumps({'stats': stats, 'rows': rows}, ensure_ascii=False, indent=2), encoding='utf-8')
owned = ['redesign/ammo_growth.gd', 'redesign/workbench/screen.tscn', 'redesign/workbench/upgrade_dialog.tscn',
         'tests/ammo_growth_investment.gd', 'tests/ammo_growth_price_trial.gd', 'tests/ammo_growth_rules.gd']
game = REPO / '새-게임-프로젝트'
initial = read(QA / 'baseline/runtime_hashes.json')
main_changed = [p for p, h in initial.items() if sha(REPO / p) != h]
owned_runtime = ['새-게임-프로젝트/' + p for p in owned[:3]]
manifest = {'frozen_source_count': len(end), 'ab_identical': True, 'frozen_still_identical': True,
            'frozen_sources': end, 'production_files_sha256': {p: sha(game / p) for p in owned},
            'frozen_study_script_sha256': sha(FROZEN / 'tests/ammo_growth_investment.gd'),
            'tool_files_sha256': {p: sha(REPO / p) for p in ['tools/freeze_ammo_growth_study.py', 'tools/run_ammo_growth_investment.ps1', 'tools/report_ammo_growth_investment.py']},
            'task_runtime_changes': [p for p in main_changed if p in owned_runtime],
            'other_session_runtime_changes': [p for p in main_changed if p not in owned_runtime]}
(OUT / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
assert sha(OUT / 'current_study.gd.txt') == sha(OUT / 'impact2_study.gd.txt') == manifest['frozen_study_script_sha256']
rules = read(runtime / 'rules/results.json')['checks']
ui = read(runtime / 'ui/metrics.json')['checks']
for a, case, kind, ammo, shuffle, expected in [
    ('current','fresh_amplifier_r1','grow_ammo','precise_p1','171122',(21,34)),
    ('impact2','fresh_amplifier_r1','grow_ammo','precise_p1','171122',(18,27)),
    ('impact2','fresh_amplifier_r1','grow_ammo','arc_starter','431122',(21,30)),
    ('current','fresh_amplifier_r2','two_ammo','bore_starter','171122',(19,28)),
    ('current','mid_deadbolt_r3','part_tune','siege_drive','171122',(30,27))]:
    found = next(r for r in rows if r['profile']==a and r['case']==case and r['kind']==kind and r['id']==ammo and r['shuffle']==shuffle)
    assert (found['shots'],found['turns'])==expected, 'Report example must match the actual record.'
hud = REPO / 'qa_runtime/combat_hud_20261031/prototype_20261101/ui'
for name in ['stdout.log','stderr.log']:
    shutil.copy2(hud / name, OUT / ('hud_'+name))
regression = REPO / 'qa_runtime/current_ui_checks/20261122_133357'
for suite in ['workshop_standard_ui','place_roles_ui','ammo_recycle_rules']:
    for name in ['stdout.log','stderr.log']:
        path = next((regression / suite).rglob(name))
        shutil.copy2(path, OUT / (suite+'_'+name))
table = '\n'.join(f'| {p} | {s["quoted_rows"]} | {s["executed_branches"]} | {s["battles"]} | {s["single_growth_efficient_rows"]}/{s["single_growth_success_rows"]} |' for p, s in stats.items())
text = f'''# 한 발 성장과 파츠 ★ — 실제 투자 비교와 본편 보강

2026-11-22. 앞서 구현한 한 발 성장의 투자 가치 확인을 이어갔다. [현행 규칙](../../../direction/ammo-upgrade.md).

**반영:** 공격 피해와 전이 피해의 성장량만 단계당 +1→+2. 기존 비용15/30Cr, 최대2단계, 덱 장수/열/점유/위치, 화상 기간과 순수 지원 효과, 파츠/총기/적 수치는 이번 작업에서 바꾸지 않았다. 기존 성장 ID와 저장 단계는 유지하며 새 공용 수치로 계산한다. 큰 효과를 모두 두 배로 만들거나 탄종 효과를 파츠로 옮긴 작업이 아니다.

## 비교를 고정한 방법

- 리벳17·스파이크17·데드볼트18을 현재 코드 사본에서 실제 출발/보상/상점/관문으로 진행해1·2구역 공방6개를 얻었다. 나머지는 실제 중반 데드볼트 상점과 최종 구역 스파이크8층 전투 저장을 이어 공방에 도달했다. 준비519검사, 실패0. [8개 원본 상태와 획득 정보](cases.json).
- 보유한 모든 성장 후보/파츠 ★를 제시하고 유지, 탄1단계, 같은 탄2단계, 파츠 ★, 파츠 ★+탄1단계를 비교했다. 실제 잔액으로 살 수 없는 선택은 실행하지 않았다. 한 번의 공방에서 지출은 각각0/15/65/0/35Cr이며 추가 작업비를 포함한다. 미리보기용 복사본만 결제액 계산에 충분한 잔액을 쓰고, 그 복사본은 전투/저장에 사용하지 않는다.
- 다음 전투 셔플171122/431122와 공개 다음 사격/위험 예측 정책을 공유했다. 이후 구매는 건너뛰고 관문 성장은 동일하게 고정해 최대 두 전투를 보았다. 최종전은 한 전투다. 미래 드로/RNG 순서를 탐색하지 않았고 조건별 최적의 미래 선택을 대신 고르지 않았다.
- 다른 세션의 파츠/총기 변경이 도중 관측되어 최종 비교는 **독립 복사한 Godot 프로젝트**로 고정했다. A/B 시작 해시와 종료의461개 실행 소스가 모두 같음을 검사했다. 이전 탐색 결과는 별도 qa_runtime 폴더에 보존하고, 아래 표와 섞지 않았다.

| 최종 동일 코드 비교 | 제시행(셔플 포함) | 실제 예산으로 실행 | 전투 수 | 성공 문맥에서 탄1단계가 발수/행동을 줄인 행 |
| --- | ---: | ---: | ---: | ---: |
{table}

이는 자동 정책의 관측값이며 사람 선택률/승률이 아니다. ‘줄인 행’은 같은 전투 수/성공 문맥에서 발수·적 행동 모두 늘지 않고 하나 이상 줄어든 조건이다. 실패 뒤 전투가 짧아진 경우를 이득으로 세지 않았다. [전체 요약](summary.json) · [원형 결과](current_results.json) · [채택안 결과](impact2_results.json).

탄1단계를 실제 예산으로 실행하고 두 전투/최종전을 성공한12개 상태·셔플 문맥 중, 발수/행동을 줄이는 후보가 하나 이상 있었던 문맥은3→6개였다. 이는 결과를 본 뒤 후보를 분류한 진단 지표이며 플레이어가 미래 셔플을 안다는 뜻은 아니다.

## 무엇이 달라졌는가

| 실제 문맥 | 이전 성장 | 반영한 성장 | 관찰 |
| --- | --- | --- | --- |
| 1구역 스파이크 · 연타탄1발 · 셔플171122 | 다음 두 전투21발/34적 행동 | 18발/27적 행동 | 같은15Cr로3발·7행동 감소 |
| 1구역 스파이크 · 전격탄1발 · 셔플431122 | 다음 두 전투22발/32적 행동 | 21발/30적 행동 | 전이 쪽에서도 선택 차이가 생김 |
| 2구역 스파이크 · 소이탄2단계 · 셔플171122 | 유지23발/37행동 → 성장19발/28행동 | 동일 | 기간 성장은 이미 두 단계 투자에서 역할이 있어 유지 |
| 3구역 데드볼트 · 구동핵 ★ | 유지34발/36행동 →30발/27행동 | 동일 | 파츠가 여러 탄을 연결해 키우는 역할 보존 |
| 최종 구역 스파이크 | 유지12~13발/19~23행동 | 탄 성장 후에도 동일 | 한 장 강화로 완성 파츠의 과잉 화력 문제를 해결했다고 하지 않음 |

초반에 탄1단계를 고르는 이유가 늘었지만 대부분의 후보가 항상 행동을 줄이는 것은 아니다. 강화탄이 두 전투에서1~3번만 발사되거나 아예 나오기 전에 승리하는 사례가 있다. 기본탄·철갑·연타·전이의 성장 축은 보강하고, 불·지원/배율을 한꺼번에 키우지 않은 이유다. 더 큰 일괄+3/효과+2 실험과 첫 성장 무료 실험도 했으나 수치 증가가 항상 발수/행동 개선으로 이어지지 않아 그대로 채택하지 않았다.

## 남은 문제와 판단 기준

- **탄 한 장 성장:** 고른 탄의 처치선/고유 효과를 키운다. **파츠 ★:** 여러 탄에 적용되는 조건/연결을 키운다. 값과 승률을 동일하게 만드는 목표가 아니다. 파츠 ★가 끝나거나 조건이 맞지 않는 상황, 낮은 열의 주력 탄/특정 대응탄을 집중시키는 상황도 본다.
- 가격만 낮추면 살 수 있는 선택은 늘지만 성능 차이가 생기지는 않는다. 주력 탄1발 성장, ★, 두 작업을 같이 하는 비용과 다음 상점 잔액을 나눠 비교한다. 두 단계65Cr은 실제로 초기 잔액 때문에 불가능한 상태도 많았다.
- 데드볼트의2구역 보스는 이 공개 정책과 두 셔플에서 유지/탄/파츠 모두 패배했다. 새 탄 강화가 필수 구매라는 뜻도, 승리가 불가능하다는 뜻도 아니다. 이 사례는 별도 전투/총기 밸런스 검토로 남기며 이를 고치려고 이번에 HP를 내리지 않았다.
- 최종 구역의 기존 완성 조합은 성장 없이도 승리하고340Cr에서 남는다. 여기에 탄 성장만 얹어 후반 소비/과잉 화력이 해결됐다고 하지 않는다.
- 실제 획득8상태/3총기/원정 시드17·18의 범위다. 순수 지원탄이 없는 획득 상태가 많아 지원 성장량을 바꿀 근거로 확대하지 않았다. 전체 원정에서 투자를 누적한 경제,4·5구역의 별도 대표 상태, 승천, 사람의 강화 인지·선호, 실제Galaxy S26는 후속이다.

## 본편 통합 검증

새 규칙{rules}·실제 UI{ui}검사 통과. 한 발만 교체/장수 유지, 비용·상한·잔액·구형 저장/성장 ID·타이틀 이어하기·재장전/재순환·예측을 확인했다. 추가로 작은 표적의 한 발 처치 경계, 현행 비율 장갑에서 일반탄 감쇠/철갑의 가치, 전이 성장의 주 표적 피해 불변/뒤쪽 피해 상승을 실제 발사로 검사했다. 초기 장갑 검사에 옛 고정 차감을 기대한 가정을 현행 비율 규칙의 실제 결과 비교로 수정했다.

기존 HUD11,564·구형 공방2,072·현행 공방72·재순환842 회귀도 실패0이다. 원본 로그는 이 폴더에 별도로 보존했다.

![실제 작은 화면 비교 창](growth_844x390.png)

[PC1170×540](growth_1170x540.png) · [작은 화면844×390](growth_844x390.png) · [타이틀 이어하기](resumed_844x390.png). 승인된 공방 레이아웃·카드/버튼 크기는 유지했고 에디터 대표 수치도 갱신했다. Godot MCP로 프로젝트를 먼저 확인한 후 기존 격리 CLI/캡처를 사용했다. 실제 폰 검증으로 간주하지 않는다.

## 재현·코드 상태

`python tools/freeze_ammo_growth_study.py`로 새 QA 사본을 만든 뒤 `tools/run_ammo_growth_investment.ps1 -Snapshot -Stage prepare`와 서로 다른 라벨의 비교를 실행한다. 기존 사본/결과를 덮어쓰지 않는다. **이 보고서에 남긴 기존 사본**은 반영 전이므로 `-Snapshot -Label current -Profile current`가 +1 기준, `-Snapshot -Label impact2 -Profile impact2`가 +2 비교다. **반영 뒤 새 사본**에서는 `-Profile legacy1`로 +1 기준을 명시하고 `-Profile impact2`와 비교한다. 탐색 실험은 `-Profile damage2/focus/opportunity`로 별도 라벨에서 실행한다. [실행 소스/fixture·동일 코드/병행 변경 분리](manifest.json).

본편 직접 변경은 `ammo_growth.gd`의 두 성장량과 기존 공방2장면의 대표 숫자뿐이다. 신규 아트/레이아웃 개편/APK/커밋·푸시/플레이어 저장 변경은 없다. 파츠/총기/적의 병행 변경은 그대로 보존했다.
'''
(OUT / 'README.md').write_text(text, encoding='utf-8')
print(json.dumps({'report': str(OUT), 'stats': stats, 'runtime_owned': manifest['task_runtime_changes'],
                  'runtime_other': manifest['other_session_runtime_changes']}, ensure_ascii=False))
