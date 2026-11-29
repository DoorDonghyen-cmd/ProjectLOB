"""Summarize real acquisition journeys and matched public-action replays."""
import json
from pathlib import Path

REPO=Path(__file__).resolve().parents[1]
ROOT=REPO/'qa_runtime/build_identity_20261125'
OUT=REPO/'docs/qa/reports/build_identity_2026-11-25'
OUT.mkdir(parents=True,exist_ok=True)

def read(path):return json.loads(path.read_text(encoding='utf-8-sig'))
def family_count(deck,family):
    # These nine base IDs have unambiguous current profile prefixes.
    return sum(i==family or i.startswith(family+'_') for i in deck)

follow=read(ROOT/'followup/result.json')
cases=[]
all_checks=follow['checks'];battles=0;points=0
for intent in ['direct','chain','control']:
    for seed in [17,43]:
        data=read(ROOT/f'verified/{intent}_{seed}/result.json')
        all_checks+=data['checks'];battles+=len(data['battles']);points+=len(data['comparisons'])
        final=[r for r in follow['results'] if r['intent']==intent and r['seed']==seed and r['entry']['kind']=='boss']
        normal=[r for r in follow['results'] if r['intent']==intent and r['seed']==seed and r['entry']['kind']=='normal']
        visits={}
        for d in data['decisions']:
            if d['kind']!='shop':continue
            signature=(d['region'],d['floor'],json.dumps([(o['id'],o.get('rounds',[])) for o in d['offers']]))
            visits.setdefault(signature,d)
        offerings={f:sum(any(o['type']=='ammo' and any(i==f or i.startswith(f+'_') for i in o.get('rounds',[o['id']])) for o in d['offers']) for d in visits.values()) for f in ['pierce','precise','arc','bore','disrupt','push','cool','vent']}
        end=data['end']
        row={'intent':intent,'seed':seed,'natural_completed':data['completed'],
             'legal_final_completion':any(r['campaign_replay']['completed'] for r in final),
             'before_final_credits':data['milestones']['before_final']['credits'],
             'end_parts':end['parts'],'part_stars':end['part_stars'],
             'composition':{f:family_count(end['deck'],f) for f in ['basic','pierce','precise','arc','bore','disrupt','push','cool','vent']},
             'deck_size':len(end['deck']),'distinct_shop_offer_snapshots':len(visits),'shop_family_exposure':offerings,
             'normal_payouts':[{'region':r['entry']['region'],'policy':r['requested_policy'],'shots':r['shots'],'turns':r['turns'],'payout':r['campaign_replay']['payout']} for r in normal],
             'final':[{'policy':r['requested_policy'],'phase':r['phase'],'shots':r['shots'],'turns':r['turns'],'counts':r['counts'],'completed':r['campaign_replay']['completed'],'declined':r['declined_edit']} for r in final],
             'zero_search':not any(b['used_search'] for b in data['battles']),
             'emergency_uses':sum(b['counts']['supply'] for b in data['battles']),
             'route':data['route']}
        cases.append(row)

route_checks=[]
start_checks=[]
for seed in [17,43]:
    route_checks.append({'seed':seed,'same':all(c['route']==next(c2['route'] for c2 in cases if c2['seed']==seed) for c in cases if c['seed']==seed)})
    starts=[read(ROOT/f'verified/{i}_{seed}/result.json')['start'] for i in ['direct','chain','control']]
    keys=['credits','deck','parts','mastery','part_stars']
    start_checks.append({'seed':seed,'same':all(all(s.get(k)==starts[0].get(k) for k in keys) for s in starts)})

runner=read(ROOT/'verified/runner.json')
result={'cases':cases,'checks':all_checks,'natural_battles':battles,'matched_comparisons':points,
        'additional_comparisons':len(follow['results']),'failures':follow['failures'],
        'source_changes':runner['source_changes'],'same_routes':route_checks,'same_starts':start_checks,
        'scope':'same gun/outfit/difficulty and shared draw seed stream; actual purchases/rewards. Policy outcomes, not human win rates; shop exposure depends on chosen route and prior purchases.'}
assert not result['failures'] and not result['source_changes']
assert all(c['legal_final_completion'] and c['zero_search'] for c in cases)
assert all(c['same'] for c in start_checks+route_checks)
(OUT/'summary.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')

labels={'direct':'단타·관통','chain':'연타·전이','control':'지속·제어 목표'}
rows=['| 방향 | 시드 | 연속 대응 정책 | 같은 최종 저장의 합법 완주 | 최종전 직전 Cr |',
      '| --- | ---: | --- | --- | ---: |']
for c in cases:
    rows.append(f"| {labels[c['intent']]} | {c['seed']} | {'완주' if c['natural_completed'] else '최종전 패배'} | 확인 | {c['before_final_credits']} |")
rows+=['','| 방향/시드 | 반복: 발수/적 행동 | 대응: 발수/적 행동 | 첫 빼내기 거절 후 대응 |',
       '| --- | --- | --- | --- |']
for c in cases:
    cols=[]
    for mode in ['routine','aware','decline_first_edit']:
        r=next(r for r in c['final'] if r['policy']==mode)
        cols.append(f"{r['shots']}/{r['turns']} {'통과' if r['completed'] else '패배'}")
    rows.append(f"| {labels[c['intent']]}/{c['seed']} | "+' | '.join(cols)+' |')
(OUT/'tables.md').write_text('\n'.join(rows)+'\n',encoding='utf-8')
print(json.dumps({'natural_battles':battles,'matched':points,'followup':len(follow['results']),'checks':all_checks,'completed_saved_traces':sum(r['campaign_replay']['completed'] for r in follow['results']),'same_routes':route_checks,'same_starts':start_checks},ensure_ascii=False))
