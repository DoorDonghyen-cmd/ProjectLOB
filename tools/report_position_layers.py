"""Audit unchanged balance, rejected numeric probes and the additive log patch."""
from pathlib import Path
import collections
import difflib
import hashlib
import json
import shutil
import zipfile

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_position_layers_20261123'
frozen=study/'frozen_project'
live=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
out=repo/'docs/qa/reports/position_layers_2026-11-23'
out.mkdir(parents=True,exist_ok=True)
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
labels=['diagnosis2','numeric1','joint_final1','ledger_rules2','live_ui1']
results={name:read(study/name/'result.json') for name in labels}
for label,r in results.items():assert not r['failures'],label
diagnosis=results['diagnosis2']['comparisons']
numeric=results['numeric1']['comparisons']
joint=results['joint_final1']['comparisons']

manifest=read(frozen/'snapshot_manifest.json')['files']
changed=[rel for rel,h in manifest.items() if sha(live/rel)!=h]
assert changed==['redesign/model.gd'],changed
ledger=read(study/'ledger_patch.json')
body=(live/'redesign/model.gd').read_text(encoding='utf-8')
reverse=body
for before,after in reversed(ledger['patches']):
    assert reverse.count(after)==1
    reverse=reverse.replace(after,before,1)
original=(study/'model.before_promotion.gd.txt').read_text(encoding='utf-8')
assert reverse==original
assert (live/'redesign/model.gd').read_bytes()==(frozen/'redesign/model.gd').read_bytes()
probes=read(study/'numeric_probes.json')['patches']
for rel,patches in probes.items():
    trial=(frozen/rel).read_text(encoding='utf-8')
    for before,after in reversed(patches):
        assert trial.count(after)==1
        trial=trial.replace(after,before,1)
    assert trial==(live/rel).read_text(encoding='utf-8'),rel
audit={'runtime_count':len(manifest),'changed_runtime':changed,
       'ledger_inverse_exact':True,'numeric_probes_promoted':False,
       'numeric_overlay_reverses_to_production':list(probes),
       'other_runtime_unchanged':True,'production_hashes':{rel:sha(live/rel) for rel in manifest},
       'limits':'Study modes 1/2/3 are isolated arithmetic alternatives. Actual production has only the optional math.mastery and math.ordinal_factor receipt inputs. Metadata does not assert a trigger or attribute final damage.'}
(out/'source_audit.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2),encoding='utf-8')
(out/'runtime.diff').write_text(''.join(difflib.unified_diff(original.splitlines(True),body.splitlines(True),fromfile='before/redesign/model.gd',tofile='after/redesign/model.gd')),encoding='utf-8')

final_table=[]
names={'single_mixed':'리벳 혼합','amplifier_mixed':'스파이크 혼합','amplifier_focus':'스파이크 전격 집중','amplifier_no_copy':'스파이크 성장품 복제 거절'}
for identity in names:
    point=next(r['case'] for r in diagnosis if r['case'].startswith(identity+'_394886') and r['region']==6)
    d={r['layer']:r for r in diagnosis if r['case']==point and r['shuffle']=='original' and r['policy']=='routine'}
    j=next(r for r in joint if r['case']==point and r['layer']==15 and r['shuffle']=='original' and r['policy']=='routine')
    final_table.append({'case':point,'name':names[identity],
                        'turns_by_layer':{str(k):d[k]['turns'] for k in [0,1,2,4,3,7,8]},
                        'joint15_turns':j['turns'],'joint15_shots':j['shots'],'joint15_distance':j['minimum_distance'],
                        'phase_by_layer':{str(k):d[k]['phase'] for k in d}})

aggregates=[]
for variant in [0,1,2,3]:
    for policy in ['routine','aware']:
        values=[r for r in numeric if r['current_acquisition'] and r['region']>=4 and r['variant']==variant and r['policy']==policy]
        aggregates.append({'variant':variant,'policy':policy,'n':len(values),'phases':dict(collections.Counter(r['phase'] for r in values)),
                           'turns':sum(r['turns'] for r in values)})
regressions=[]
for r in numeric:
    if r['variant']==0:continue
    b=next(old for old in numeric if old['variant']==0 and (old['case'],old['shuffle'],old['policy'])==(r['case'],r['shuffle'],r['policy']))
    if r['phase']=='lost' and b['phase']!='lost':
        regressions.append({k:r[k] for k in ['case','variant','current_acquisition','shuffle','policy','turns','loss']})

boss_events=[]
for r in diagnosis:
    if r['layer']!=0 or r['region']!=6 or r['shuffle']!='original' or r['policy']!='routine':continue
    species=r['initial_foes'][0]['species']
    death=next((t['turn'] for t in r['timeline'] if not any(e['species']==species for e in t['foes'])),None)
    released=[{'turn':p['elapsed'],'order':p['event']['order'],'tactic':p['event'].get('tactic')} for p in r['patterns'] if p['event']['kind']=='central_command' and p['event'].get('released')]
    pulls=[{'turn':p['elapsed'],'target':p['event']['target'],'distance':p['event']['from']-p['event']['to'],'tactic':p['event'].get('tactic','advance')} for p in r['patterns'] if p['event']['kind']=='pull']
    boss_events.append({'case':r['case'],'boss_hp':r['initial_foes'][0]['hp'],'boss_start_distance':r['initial_foes'][0]['distance'],
                        'boss_death_turn':death,'battle_end_turn':r['turns'],'released':released,'actual_pulls':pulls})

summary={'decision':'Keep opening/third/mastery/drive numbers. Numeric candidates rejected as a general fix. Add receipt provenance only.',
         'entry_count':22,'current_acquisition_entries':16,'historical_early_entries':6,
         'diagnostic_comparisons':len(diagnosis),'numeric_comparisons':len(numeric),'joint_final_comparisons':len(joint),
         'checks':{name:results[name]['checks'] for name in labels},'failures':0,
         'final_table':final_table,'numeric_late_aggregates':aggregates,'numeric_new_policy_losses':regressions,
         'boss_events':boss_events,
         'scope':'Earned same-state combat comparisons, not new full expeditions, new acquisitions, human win rates or an optimal policy. Seed394886/original+43 draw, Rivet/Spike.7 guns are logging/functional fixtures only.'}
(out/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
table=['# 최종전: 같은 입장·원래 드로·반복 루틴','',
       '|실제 획득 구성|현재|선두 제외|제3 제외|숙련 제외|선두+제3 제외|세 요소 제외|구동핵 제외|세 요소+구동핵 제외|',
       '|---|---:|---:|---:|---:|---:|---:|---:|---:|']
for row in final_table:
    table.append('|'+row['name']+'|'+'|'.join(str(row['turns_by_layer'][str(i)]) for i in [0,1,2,4,3,7,8])+'|'+str(row['joint15_turns'])+'|')
table+=['','단위는 적 행동. 모두 해당 최종전 통과. 합동 제외에도 탄 개별 성장·총기 특성·다른 파츠는 남는다. 무성장 덱이나 실제 구매 대조가 아니다.','',
        '# 수치를 낮춘 별도 후보','',
        '|후보|후반 반복 통과|후반 대응 통과|반복 행동 합|대응 행동 합|','|---|---:|---:|---:|---:|']
for variant,label in [(0,'현행'),(1,'순번 배율 완화'),(2,'단타 숙련 +1/단계'),(3,'둘 다')]:
    a=next(x for x in aggregates if x['variant']==variant and x['policy']=='routine')
    b=next(x for x in aggregates if x['variant']==variant and x['policy']=='aware')
    table.append(f"|{label}|{a['phases'].get('reward',0)}/24|{b['phases'].get('reward',0)}/24|{a['turns']}|{b['turns']}|")
(out/'table.md').write_text('\n'.join(table)+'\n',encoding='utf-8')

readme='''# 첫 발·제3 격발기·숙련도 분리 검토

2026-11-23 · 사용자 진행 지시 · **본편 수치는 유지, 피해 로그의 계산 요소만 보강했다.**

## 결론

선두 격발기와 제3 격발기는 같은 탄에 동시에 곱해지지 않는다. 첫 탄과 세 번째 탄에서 각각 탄 기본 피해·개별 성장·숙련·다른 가산과 구동핵 위력을 증폭한다. 같은 탄창에 두 번의 큰 사격 기회를 주는 것이지 첫 발×제3의 단일 중첩은 아니다.

후반의 무대응 통과를 이 세 요소만의 문제로 보고 일괄 낮추는 안은 채택하지 않았다. 원인 분리와 실제 숫자 완화 모두 실행했다. 단순 삭제는 자연 획득이나 새 빌드 제안으로 부르지 않는다.

## 같은 저장에서 확인한 것

- 직전 본편 전달 규칙5를 유지한 실제 획득 16입장(4구성×3구역 초입/4관문/5정예/최종전)과 과거 실제 초반6입장. 22입장×7층 제거×2드로×2운용=616대조. 원래 드로의 현재 입장은 적·탄창·RNG 재구성을 확인했다.
- 해당 최종전에서 선두·제3·숙련을 모두 제외해도 네 구성 모두 반복 사격으로 통과했다. 전체 적 행동17/16/14/16→20/16/19/24. 제외한 파츠/숙련을 제외하고 소유 탄·탄창·다른 장비는 같다.
- 세 요소와 구동핵을 **함께** 제외한 별도32대조에서도 두 드로·두 운용 모두 통과했다. 원래 드로 반복은24/32/26/30행동, 최소거리15/6/15/10m. 탄 개별 성장·총기 특성·다른 파츠가 남아 있으므로 ‘아무 성장 없이도 통과’라는 뜻이 아니다. 제거가 무의미한 것도 아니다. 거리 여유와 행동 수는 크게 줄었다.
- 일부 정원 관문에서는 제3 격발기나 숙련을 제외할 때 기존 반복 정책의 새 패배가 생겼다. 제3·숙련이 모든 곳에서 불필요하다는 결론도 내리지 않는다. 공개 대응 정책은 최적 플레이가 아니고, 고정 정책의 패배는 클리어 불가능의 증거가 아니다.

## 실제 수치 완화 후보도 비교

동일22입장×4수치안×2드로×2운용=352대조. 별도 고정본에서만 다음을 바꿨다.

1. 선두 ×2/★×2.5→×1.5/×2, 제3 ×3/★×3.5→×2/×2.5.
2. 특수 단타 숙련 +2/단계→+1/단계. 일반탄·지원 효과·다회 타격 숙련은 유지.
3. 두 안을 함께 적용.

각 안의 후반 정예·관문24입장 대조에서 반복 통과는24→23/24/23, 대응은 모두24였다. 순번 완화가 리벳 정원 관문 한 상황에서 대응 이득을 만들었지만, 같은 안은 초반 관문에서 기존 통과 정책을 추가로 막았다. **최종전은 모든 안에서도 두 드로·두 운용 모두 통과**했다. 원래 드로의 네 구성 중 세 구성은 최종전 발수·행동이 그대로였고, 합동 완화가 성장품 복제 거절 구성만16→20행동으로 늘렸다. 숙련만 완화한 안도 반복/대응의 후반 통과 구분을 만들지 못했다.

수치가 낮아진 것을 선택 개선으로 인정하지 않았다. 초반의 유효한 처치선을 먼저 훼손하면서 최종전의 운용 차이를 해결하지 못한 세 안은 본편에 반영하지 않는다. 현재 선두·제3·숙련·구동핵·탄 성장·HP·경제·입력·저장을 유지한다.

## 다음에 다룰 문제

최종 지휘관은 첫 전진을4행동에 발동하고, 전진은 이동형 친위대 전체2m, 재집결은 가장 앞선 이동형 호위1기4m다. 보스의 실제 명령 발동/대상 이동을 확인했다. 스파이크 혼합·집중의 원래 반복에서는 지휘관이9행동에 사망했고 첫 전진 한 번 뒤 나머지 정리에 각각7/5행동을 썼다. 명령을 못 켠 버그로만 설명할 수 없으며, 발동한 효과가 바꾸는 접촉 시한이 작다. 다른 드로/구성은 더 많은 명령을 받으므로 이 사례를 전역 규칙으로 일반화하지 않는다.

**다음 시범은6구역 최종전의 명령이 만드는 실제 대응 시간을 먼저 다룬다.** 같은 현재 소유 상태에서 전열 정리 지속, 지휘 방해/우회, 냉각·재장전 타이밍 중 무엇이 생존·탄·행동·접촉 여유를 바꾸는지 비교한다. 특정 탄/구동핵을 필수로 만들거나 강한 조합의 선제 처치를 일괄 금지하지 않는다. 전진의 시점·대상·효과 중 한 축을 선택하고 HP는 그 선택의 처치 예산과 함께 검토한다. 이번에는 적 패턴을 바꾸지 않았다.

## 본편에 반영한 기록 보강과 검증

현재 원정의 새 사격 영수증에 `math.mastery`(타격당 숙련 가산 입력), `math.ordinal_factor`(방어 적용 전 선두/제3 배율 입력)를 추가했다. `math.part_factor`는 다른 파츠까지 포함한 기존 배율이다. 두 값은 방어 후 실피해의 기여도를 분배한 수치나 발동 성공 표시가 아니다. 지원탄의 순번 피해 배율은1, 숙련 피해는0으로 기록한다. 플레이어 HUD의 새 문구/레이아웃은 추가하지 않았다.

순번 기록 변수는 계산에 되먹이지 않는다. 새로운 변수/대입과 영수증 필드를 역으로 제거하면 기존 모델 소스와 정확히 같다. 본편 런타임463파일 중 바뀐 것은 모델1파일뿐이며, 격리 수치 프로브3파일은 본편에 복사하지 않았다.

- 기존44전투를 새 모델로 재생해 두 메타데이터 키를 제외한 피해·적 상태·행동·승패·RNG 관련 영수증/패턴이 모두 같음을 확인했다.
- 7총기/단타·연타·지원/첫·보통·제3의 기록 의미,22기존 저장 보존과 새 영수증의 저장·복원·로그 내보내기를 확인했다. 규칙2120검사 실패0.
- **실제 활성 본편**의 PC1280×800·작은844×390 터치 사격/피격, 기본 리벳·해진 작업복 새 출발·타이틀 재개20검사 실패0. 실제 캡처를 확인했다. S26 실기기·지속 성능 검증은 아니다.
- 첫 QA의 상속 도우미/상수 이름 충돌은 테스트 쪽에서 수정하고 재실행했다. 실패 로그를 보존했다. 최종 표본은 모두 기능 오류0이며, 정책의 패배는 위 관측값으로 별도 기록했다.

[최종전·수치 후보 표](table.md) · [상세 요약/패배·실제 명령](summary.json) · [소스 감사](source_audit.json) · [본편 변경](runtime.diff)

![활성 본편의 작은 화면 사격 후](ledger_844x390_after.png)

단일 원정 시드394886의 실제 획득 구성과 원래/43 입장 드로 중심이다. 새 원정 전체/구매 정책 검증이나 사람 승률/재미 검증이 아니다. 나머지5총기의 자연 후반·여러 새 시드/승천·사람/S26은 남는다. 비교 자료와 격리 저장은 `qa_runtime/ammo_growth_position_layers_20261123`에 보존했다. APK·커밋·푸시 없음.

재실행: `tools/run_position_layers.ps1 -Kind compare -Label 새고유이름`, 수치 실험은`-Kind candidate`(격리 고정본만), 로그 규칙은`-Kind rules`, 본편 화면은`-Kind ui -Live`. 수치 실험의0안은 기록 키 두 개를 제외한 원래 대조를 재현한다. 진행 기록의 원본 정책 스냅샷/소스 해시도 각 실행 폴더에 있다.
'''
(out/'README.md').write_text(readme,encoding='utf-8')
for name in ['ledger_844x390_after.png','ledger_1280x800_after.png']:
    shutil.copy2(study/'live_ui1'/name,out/name)
with zipfile.ZipFile(out/'evidence.zip','w',zipfile.ZIP_DEFLATED) as z:
    for p in out.iterdir():
        if p.name!='evidence.zip':z.write(p,p.name)
    for name in labels:
        for file in ['result.json','source_hashes.json','policy.gd.txt','out.log','err.log']:
            p=study/name/file
            if p.exists():z.write(p,'runs/'+name+'/'+file)
    for name in ['cases.json','numeric_probes.json','ledger_patch.json','promotion.json']:
        z.write(study/name,'study/'+name)
    for p in (study/'numeric_originals').rglob('*.gd'):z.write(p,'probe_originals/'+str(p.relative_to(study/'numeric_originals')).replace('\\','/'))
    for rel in manifest:z.write(live/rel,'production_runtime/'+rel)
print('Position review:',len(diagnosis)+len(numeric)+len(joint),'comparisons;44 exact ledger replays; balance unchanged;1 additive runtime file.')
