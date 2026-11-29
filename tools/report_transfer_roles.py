"""Keep accepted rules, rejected experiments and integration evidence distinct."""
from pathlib import Path
import difflib
import hashlib
import json
import re
import shutil
import zipfile

repo = Path(__file__).resolve().parents[1]
study = repo / 'qa_runtime/ammo_growth_transfer_roles_20261123'
integrated = repo / 'qa_runtime/ammo_growth_transfer_integration_20261123/frozen_project'
live = next(p for p in repo.iterdir() if (p / 'project.godot').is_file())
out = repo / 'docs/qa/reports/transfer_roles_2026-11-23'
out.mkdir(parents=True, exist_ok=True)
read = lambda p: json.loads(p.read_text(encoding='utf-8-sig'))
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()

labels = ['smoke1','matrix1','landing1','journey1','preparation2',
          'topology_matrix1','topology_journey1','integrated_rules1','integrated_ui1','integrated_journey1']
results = {label: read(study / label / 'result.json') for label in labels}
for label, result in results.items():
    assert not result['failures'], label

manifest = read(integrated / 'snapshot_manifest.json')['files']
assert all(sha(live / r) == h for r,h in manifest.items()), 'Runtime changed after integration snapshot.'
promotion = read(study / 'promotion.json')
diff = []
for row in promotion:
    rel = row['file']
    assert sha(live / rel) == row['after'], rel
    before = (study / 'promotion_backups' / rel).read_text(encoding='utf-8')
    after = (live / rel).read_text(encoding='utf-8')
    diff.extend(difflib.unified_diff(before.splitlines(True), after.splitlines(True),
                                  fromfile='pre-transfer/' + rel, tofile='current/' + rel))
(out / 'runtime.diff').write_text(''.join(diff), encoding='utf-8')

baseline = read(study / 'frozen_project/snapshot_manifest.json')['files']
peer = [
    'redesign/build_guide.gd','redesign/campaign.gd','redesign/content.gd',
    'redesign/part_grades_v3.gd','redesign/run_insight.gd']
audit = {'runtime_count': len(manifest), 'live_matches_integrated_snapshot': True,
         'own_runtime_changes': promotion, 'concurrent_epic_changes_preserved': peer,
         'ab_scope': 'Topology matrix and rejected gates use the initial frozen snapshot. Integrated 8-route journey, 7-gun rules, actual UI and regressions include concurrent Epic work. No exclusive attribution of Epic outcomes.',
         'post_matrix_changes': 'Only compact part wording, log metadata and runtime default mask 5; no damage/target-selection delta from tested mask 5. Formatting corrected before integration. QA defaults later point to 0/5; per-run policy snapshots retained.'}
(out / 'source_audit.json').write_text(json.dumps(audit, ensure_ascii=False, indent=2), encoding='utf-8')

def routes(label):
    rows = []
    for r in results[label]['runs']:
        before = r['milestones']['before_final']
        rows.append({'case':r['case'],'variant':r['variant'],'prepared_policy':r.get('prepared_policy',False),
                     'completed':r['completed'],'battles':len(r['battles']),
                     'shots':sum(b['shots'] for b in r['battles']),'turns':sum(b['turns'] for b in r['battles']),
                     'emergency':sum(b.get('emergency',0) for b in r['battles']),
                     'final_shots':r['battles'][-1]['shots'],'final_turns':r['battles'][-1]['turns'],
                     'before_final_credits':before['credits'],'preparation_choices':r.get('preparation_choices',[])})
    return rows

matrix = results['topology_matrix1']['comparisons']
pairs = []
for new in matrix:
    if new['variant'] != 5: continue
    old = next(r for r in matrix if r['variant']==0 and
               (r['case'],r['shuffle'],r['policy'])==(new['case'],new['shuffle'],new['policy']))
    assert old['phase'] == new['phase'], new['case']
    pairs.append({'case':new['case'],'draw':new['shuffle'],'policy':new['policy'],
                  'old_phase':old['phase'],'new_phase':new['phase'],
                  'old_turns':old['turns'],'new_turns':new['turns'],
                  'old_shots':old['shots'],'new_shots':new['shots'],
                  'old_distance':old['minimum_distance'],'new_distance':new['minimum_distance']})

journeys = routes('integrated_journey1')
for new in results['integrated_journey1']['runs']:
    assert new['completed'] and not any(b.get('emergency',0) for b in new['battles'])
    if new['variant'] == 5:
        old = next(r for r in results['integrated_journey1']['runs'] if r['variant']==0 and r['case']==new['case'])
        assert old['route'] == new['route'] and old['draw_seeds'] == new['draw_seeds'], new['case']

checks = {label: results[label]['checks'] for label in labels}
regressions = {'engine':repo/'qa_runtime/damage_engines/transfer_20261123',
               'growth':repo/'qa_runtime/ammo_growth_20261122/transfer_20261123',
               'hud':repo/'qa_runtime/combat_hud_20261031/transfer_20261123',
               'supply':study/'regression_supply_fixed'}
for name,path in regressions.items():
    log = (path/'out.log').read_text(encoding='utf-8')
    assert re.search(r'failures=0',log), name
    assert 'ERROR:' not in (path/'err.log').read_text(encoding='utf-8'), name
    checks['regression_' + name] = int(re.findall(r'checks[=:](\d+)',log)[-1])

summary = {'accepted_mask':5,'rejected_preparation_mask':7,'checks':checks,
           'total_checks':sum(checks.values()),'failures':0,'final_integrated_routes':journeys,
           'rejected_initial_routes':routes('journey1'),'rejected_restock_routes':routes('preparation2'),
           'accepted_matrix_pairs':pairs,'accepted_no_new_losses':True,
           'same_integrated_route_and_draw':True,
           'scope_limit':'One seed 394886; two entry draws. Actual natural middle continuations: Rivet/Spike only. Historical Deadbolt points are combat probes, not a new full route. No human/physical S26 fun or global balance claim.'}
(out/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')

table = ['# 동일 저장 실제 획득 경로', '',
         '|출발|규칙|완주|전투|발수|행동|보급|최종전 발수/행동|최종전 전 Cr|',
         '|---|---|---|---:|---:|---:|---:|---|---:|']
for r in journeys:
    table.append('|'+ '|'.join(map(str,[r['case'],'기존' if r['variant']==0 else '방향·요격 분리',
                  r['completed'],r['battles'],r['shots'],r['turns'],r['emergency'],
                  str(r['final_shots'])+'/'+str(r['final_turns']),r['before_final_credits']]))+'|')
(out/'table.md').write_text('\n'.join(table)+'\n',encoding='utf-8')

for name in ['detail_844x390.png','bypass_5_1280x800_after.png','bypass_0_1280x800_after.png',
             'intercept_5_844x390_after.png']:
    shutil.copy2(study/'integrated_ui1'/name,out/name)

readme = '''# 돌파 구동핵 — 단타와 전달 범위

2026-11-23 · 사용자 ‘다음 스텝’ 지시 · 본편 적용은 방향/요격 분리만.

## 채택한 규칙

- 단타 배율 ×2/★1 ×2.3/★2 ×2.6, 처치 후 최초 잔여 피해 75%, 전달 수/장갑·차폐·잔해 계산은 유지한다.
- 맞은 적과 같은 위치나 더 뒤에 있는 적에게만 잔여 피해를 전달한다. 우회탄으로 후열을 맞혔다고 전열로 되돌아오지 않는다.
- 적 발사체를 요격한 피해는 NPC로 전달하지 않는다. NPC에서 나온 전달도 적 발사체를 요격하지 않는다. 전격탄의 고유 후열 전이는 별개이며 유지한다.
- 연쇄 구동핵의 남은 타격, 직접 요격, 탄·파츠·숙련/가격/HP/입력은 유지한다. 신규 지도6 현행 원정과 기존 원정의 다음 교전에서 `engine_transfer_version=1`. 진행 중 구형 교전의 계산/저장/미리 제시된 상품은 유지한다.
- 파츠 상세와 ★별 요약을 실제 규칙으로 바꾸고, 내보내는 로그에 현재/교전별 규칙과 전달 기점·대상 거리를 남긴다.

## 준비탄 필수 조건은 제외

초기 후보는 자동 순번 파츠와 무관하게 **실제로 증폭·배율 지원을 받은 공격에만** 전달을 허용했다. 첫 표적 직접 피해는 같았고, 일부 정원 관문에서 반복 사격과 대응의 승패가 갈렸다. 그러나 실제 획득 4개 출발의 21전투 연속 경로는 전부 지원 없이도 완주했고 행동은 219→318, 216→352, 202→317, 221→323으로 늘었다. 준비탄을 우선 고르고 상점에서 1회 유료 재진열하는 별도 정책도 실제 새 후보 진열에서 필요한 지원탄을 확보하지 못한 경우가 많았다. 예를 들어 스파이크 혼합은 이 정책으로 352→423행동까지 늘었다. 이 결과를 선택 개선으로 판정하지 않았다.

첫 준비 정책은 보상에서 파츠를 먼저 고르는 상위 정책을 덮지 않았으므로 주된 획득 증거로 쓰지 않는다. `preparation2`는 실제 제시된 지원 보상을 파츠보다 먼저 선택하고, 공개된 상점만 1회 유료 재진열했다. 미래 진열/드로 탐색이나 탄 지급은 없다. 이 보완 후에도 필수 조건의 획득/호흡 문제를 해소하지 못해 채택하지 않았다. 냉각 착지 정책도 모든 저장에서 우월하지 않았으며 실패 반례를 `landing1`에 보존했다.

## 채택안의 결과와 한계

같은 실제 획득 29입장 × 2드로 × 2운용 × 기존/채택안 = **232대조**. 채택안으로 추가된 패배는 없다. 반복 운용 56/58, 대응 운용 57/58 통과로 기존과 같다. 초반 기존 실패도 그대로 남겼다. 개별 신규 공급 정예전에서 10→16행동으로 길어진 반례가 있어 전역 재미 개선으로 단정하지 않는다.

동시 진행 중이던 에픽 파츠 변경을 보존한 최종 통합본에서도 **4개 중반 저장 × 기존/채택 = 8갈래, 168전투**, 전부 비상 보급 없이 완주. 합법 보상/구매/공방만 사용했고 경로와 드로 스트림이 같다. 전체 행동은 리벳 혼합 219→245, 스파이크 혼합216→242, 집중202→225, 성장 복제 제한221→225. 최종전 발수/행동은 세 경로 동일, 복제 제한만10/15→11/16. 최종전 전 잔액은 각각5→1,19→19,14→14,4→4Cr.

**후반에 생각 없이 반복 사격해도 통과하는 문제는 남아 있다.** 이번 채택은 후열/요격 대응 범위를 바로잡는 한정 변경이다. 증폭탄 구매 의무, 매 교전 실패 유도, 화력에 비례한 HP 자동 상향으로 해결하지 않는다. 다음 비교는 첫 발·제3격발기·숙련/구동핵의 중복 배율과 그 조합을 무시하는 대표 후반 위협을 연결해야 한다. 다른 세션의 에픽 격차 검토와 통합하되 별도 기여를 구분한다.

## 검증과 증거

- 최종 통합 규칙622: 같은 직접 피해, 준비 없는 전달 보존, 방향·동일선·실제 발사체, 장갑/관통·차폐·잔해, 연쇄 잔타 불변, 7총기×6구역 기능/예측, 29실제 구형 저장 보존과 다음 교전 저장/재개, 잘못된 버전 거절, 로그/★ 문구.
- 실제 Godot UI63: PC1280×800·작은 화면844×390, 네이티브 터치/실제 Fire와 오라클 비교, 방향/요격 전후/피격, 파츠 상세, 기본 새 출발·저장·타이틀 재개. 실제 S26 검증은 아니다.
- 기존 구동핵671·탄 성장682·공급915·HUD 회귀 검사 통과. HUD는 `run_prototype_hud.ps1 -Mode ui -Fast`와 같은 `combat_hud_ui.gd`/빠른 플래그를 별도 저장 경로에서 실행했다.
- 초기 설명의 `%` 포맷 오류를 수정했다. 신규 로그 표식의 비교 정규화/교전 행 인덱스, 테스트 실행 환경의 누락 입력 경로도 고쳤다. 실패 실행을 보존하고 최종 통과만 완료 근거로 사용한다.
- 단일 시드394886·입장 드로 원래/43이 중심이다. 데드볼트는 과거 획득의 후반 입장 대조이며 신규 자연 완주 검증은 아니다. 다른5총기 자연 후반·여러 시드/승천·사람의 체감은 미검증.

[실제 경로 수치](table.md) · [전체 요약](summary.json) · [소스/동시 변경 감사](source_audit.json) · [이번 작업만의 런타임 차이](runtime.diff)

![기존 우회 전달: 앞쪽 피해](bypass_0_1280x800_after.png)
![채택한 우회 전달: 뒤쪽 피해](bypass_5_1280x800_after.png)
![작은 화면 실제 파츠 상세](detail_844x390.png)

재실행: `tools/run_transfer_roles.ps1 -Kind rules -Label 새고유이름 -Integrated`, `-Kind journey -Masks '0,5'`, `-Kind ui`. 채택안 대조는 `-Kind compare -Masks '0,5'`. 거절한 가설은 보존된 정책과 `-Masks '0,1,2,4,7'`/`-Preparation`으로 구분한다. 근거 프로젝트/격리 저장은 `qa_runtime/ammo_growth_transfer_roles_20261123`과 `ammo_growth_transfer_integration_20261123`에 있다. APK/커밋/푸시는 수행하지 않았다.
'''
(out/'README.md').write_text(readme,encoding='utf-8')

with zipfile.ZipFile(out/'evidence.zip','w',zipfile.ZIP_DEFLATED) as z:
    for file in out.iterdir():
        if file.name!='evidence.zip':z.write(file,file.name)
    for label in labels:
        for name in ['result.json','source_hashes.json','policy.gd.txt','out.log','err.log']:
            p=study/label/name
            if p.exists():z.write(p,f'runs/{label}/{name}')
    for p in (integrated/'redesign').rglob('*'):
        if p.suffix in ['.gd','.tscn']:z.write(p,'integrated_runtime/'+str(p.relative_to(integrated)).replace('\\','/'))
    for name in ['candidate_patches.json','final_candidate_patches.json','promotion.json','cases.json']:
        z.write(study/name,'study/'+name)
    for name in ['run_transfer_roles.ps1','run_transfer_regression.ps1','report_transfer_roles.py']:
        z.write(repo/'tools'/name,'tools/'+name)
print('Transfer roles report:',summary['total_checks'],'checks, 0 final failures; 232 selected comparisons; 8 integrated routes /168 fights; five owned runtime changes.')
