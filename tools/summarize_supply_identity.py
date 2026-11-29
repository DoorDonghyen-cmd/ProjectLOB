from pathlib import Path
import json

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_supply_identity_20261123'
prior=repo/'qa_runtime/ammo_growth_faction_pressure_20261123/continuations1'
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
summary={'replays':[],'journeys':[],'matched':[]}
points=[]
for label in ['middle1','fresh1','fresh_original']:
    data=read(study/label/'result.json')
    summary[label+'_checks']=data['checks']
    assert not data['failures']
    for r in data['runs']:
        if label=='middle1' and r['mode']=='legacy':
            old=read(prior/(r['case']+'_7_timed')/'result.json')
            matches={k:r[k]==old[k] for k in ['completed','end','route','draw_seeds','transactions','battles']}
            summary['replays'].append({'case':r['case'],'matches':matches})
            assert all(matches.values()),matches
        if label=='middle1' and r['mode']=='factory':
            for region,kind in [(4,'boss'),(5,'elite'),(6,'boss')]:
                found=[b for b in r['battles'] if b['display_region']==region and b['kind']==kind]
                if not found:continue
                b=found[0]['before']
                source=study/label/(r['case']+'_factory')/f"entry_{b['raw_region']}_{b['floor']}_{b['node']}.json"
                assert source.exists(),source
                points.append(dict(id=r['case']+f'_factory_{region}_{kind}',gun=r['case'].split('_')[0],masks=[0],point={'entry':str(source).replace('\\','/'),'region':region,'role':kind}))
        summary['journeys'].append({'label':label,'case':r['case'],'mode':r['mode'],'completed':r['completed'],'region':r['end']['display_region'],
            'battles':len(r['battles']),'shots':sum(b['shots'] for b in r['battles']),'turns':sum(b['turns'] for b in r['battles']),
            'emergency':sum(b.get('emergency',0) for b in r['battles']),'before_final_credits':r['milestones'].get('before_final',{}).get('credits'),
            'growth_start':r['supply_start']['growth_total'],'growth_end':r['supply_end']['growth_total'],'grown_end':r['supply_end']['grown_count']})
    for case in sorted({r['case'] for r in data['runs']}):
        a,b=[next(r for r in data['runs'] if r['case']==case and r['mode']==mode) for mode in ['legacy','factory']]
        summary['matched'].append({'label':label,'case':case,'same_route':a['route']==b['route'],'same_draws':a['draw_seeds']==b['draw_seeds']})
(study/'factory_points.json').write_text(json.dumps({'points':points},ensure_ascii=False,indent=2),encoding='utf-8')
(study/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(summary,ensure_ascii=False))
