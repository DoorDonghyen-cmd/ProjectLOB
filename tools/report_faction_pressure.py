"""Summarize real resolver comparisons without treating them as player win rates."""
from pathlib import Path
import json
from collections import Counter

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_faction_pressure_20261123'
out=repo/'docs/qa/reports/faction_pressure_2026-11-23'
out.mkdir(parents=True,exist_ok=True)
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
matrix=read(study/'matrix1/result.json')
journeys=read(study/'continuations1/result.json')
rows=matrix['comparisons']
summary={'comparison_count':len(rows),'matrix_checks':matrix['checks'],'matrix_failures':matrix['failures'],
         'baseline_audits':matrix['entry_audits'],'continuation_checks':journeys['checks'],'continuation_failures':journeys['failures'],
         'regions':{},'continuations':[]}
for region in [3,5,6]:
    entries=[r for r in rows if r['region']==region]
    stats={}
    for version in sorted({r['variant'] for r in entries}):
        for policy in ['routine','aware']:
            selected=[r for r in entries if r['variant']==version and r['policy']==policy]
            if not selected:continue
            releases=Counter(e['event']['kind'] for r in selected for e in r['patterns'] if e['event'].get('released'))
            arc=[e for r in selected for t in r['timeline'] for shot in t['receipts'] for e in shot.get('secondary',[]) if e['kind']=='arc']
            stats[f'{version}/{policy}']={'count':len(selected),'clear':sum(r['phase'] in ['reward','won'] for r in selected),
                'shots':sum(r['shots'] for r in selected),'turns':sum(r['turns'] for r in selected),'releases':dict(releases),
                'arc_contacts':len(arc),'arc_blocked':sum(int(e.get('blocked_hits',0))>0 for e in arc),
                'arc_damage':sum(e['damage'] for e in arc)}
    summary['regions'][str(region)]=stats
for r in journeys['runs']:
    summary['continuations'].append({'case':r['case'],'variant':r['variant'],'completed':r['completed'],'battles':len(r['battles']),
        'emergency':sum(b.get('emergency',0) for b in r['battles']),'before_final_credits':r['milestones'].get('before_final',{}).get('credits'),
        'route':r['route'],'draw_seeds':r['draw_seeds'],'shots':sum(b['shots'] for b in r['battles']),
        'turns':sum(b['turns'] for b in r['battles'])})
summary['matched_continuations']=[]
for case in sorted({r['case'] for r in journeys['runs']}):
    old,new=[next(r for r in journeys['runs'] if r['case']==case and r['variant']==v) for v in [0,7]]
    summary['matched_continuations'].append({'case':case,'same_route':old['route']==new['route'],'same_draw_stream':old['draw_seeds']==new['draw_seeds']})
(out/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
table=['# 같은 입장 전투 비교','', '전후는 같은 실제 소유 덱·드로. 통제 정예는 적만 해당 구역 정예로 바꾼 입장이며 자연 경로로 세지 않는다. 이 표는 자동 운용 대조이며 사람 승률이 아니다.','',
       '|입장|드로|운용|기존 발/행동/최소m|새 발/행동/최소m|기존→새 결과|','|---|---|---|---|---|---|']
for old in rows:
    if old['variant']!=0:continue
    new=next(r for r in rows if all(r[k]==old[k] for k in ['case','shuffle','policy']) and r['variant']==7)
    metrics=lambda r:f"{r['shots']}/{r['turns']}/{r['minimum_distance']}"
    suffix=' (통제 정예)' if old['controlled_elite'] else ''
    table.append(f"|{old['case']}{suffix}|{old['shuffle']}|{old['policy']}|{metrics(old)}|{metrics(new)}|{old['phase']} → {new['phase']}|")
(out/'table.md').write_text('\n'.join(table)+'\n',encoding='utf-8')
print(json.dumps({'comparisons':len(rows),'checks':matrix['checks'],'failures':len(matrix['failures']),'continuations':len(journeys['runs']),
                  'battles':sum(len(r['battles']) for r in journeys['runs']),'region_summary':summary['regions']},ensure_ascii=False))
