"""Audit observed faction events; no new combat simulation or balancing here."""
from pathlib import Path
from collections import Counter
import hashlib,json
from analyze_player_combat_log import analyze,events

root=Path(__file__).resolve().parents[1]
source=root/'docs/qa/reports/player_spike_2026-11-23/source.json'
out=root/'docs/qa/reports/faction_identity_2026-11-23'
out.mkdir(parents=True,exist_ok=True)
raw=json.loads(source.read_text(encoding='utf-8-sig'))
data=analyze(raw)
assert not data['audit_errors'],data['audit_errors']
rows=[];hunters=[]
for b in data['battles']:
    meta=b['meta']
    if meta['region']<3:continue
    es=[e for a in b['actions'] for e in events(a['detail'])]
    row={'region':meta['region'],'floor':meta['floor'],'rank':meta['rank'],
        'shots':b['shots'],'turns':b['turns'],'minimum_distance':b['min_distance'],
        'event_kinds':dict(Counter(e['kind'] for e in es)),
        'noble_actions':dict(Counter(e.get('action') for e in es if e['kind']=='noble_state')),
        'command_releases':dict(Counter(e['order'] for e in es if e['kind']=='central_command' and e['released'])),
        'shield_grants':sum(e['kind']=='central_shield' for e in es),
        'garden_leaps':sum(e['kind']=='garden_state' and e.get('action')=='leap' for e in es),
        'brood_release':sum(e['kind']=='brood_call' and e.get('released',False) for e in es),
        'launches':b['launches'],'intercepts':b['intercepts']}
    rows.append(row)
    for i,e in enumerate(meta['opening']):
        if e['species'] not in ['longleg_foldrunner','waterway_mother']:continue
        timeline=[]
        for a in b['actions']:
            detail=a['detail']
            states=detail.get('firing_enemies',[])
            if a['action']!='fire' or len(states)<=i:continue
            target=states[i]
            timeline.append({'turn_offset':a['turn']-b['start_turn'],'action':'fire',
                'hp_after_action':target['hp'],'distance_after_action':target['distance'],
                'recovering':target.get('recovering'),'summon_left':target.get('summon_left'),
                'actual_input_shots':[s['id'] for s in detail.get('results',[])]})
        hunters.append({'region':4,'floor':meta['floor'],'species':e['species'],'name':e['name'],
            'initial':e,'timeline':timeline,
            'finishing_shots':[{'turn_offset':a['turn']-b['start_turn'],'id':s['id'],'math':s.get('math',{}),'combo':s.get('combo',[])}
                for a in b['actions'] for s in a['detail'].get('results',[]) if s['target']==i and s.get('hp')==0],
            'garden_events':[{'turn_offset':a['turn']-b['start_turn'],**x} for a in b['actions'] for x in events(a['detail']) if x['kind']=='garden_state' and x['target']==i],
            'first_dead_snapshot':next(t for t in timeline if t['hp_after_action']==0)})

# Separate reuse of actual natural-run states; no newly played encounters.
natural=[]
for name in ['single_mixed_394886','amplifier_mixed_394886','amplifier_focus_394886']:
    folder=root/'qa_runtime/ammo_growth_common_rules_20261123/main'/name
    d=json.loads((folder/'result.json').read_text(encoding='utf-8-sig'))
    pt=next(p for p in d['point_candidates'] if p['key']=='4/boss')
    entry=Path(pt['entry']);entry_data=json.loads(entry.read_text(encoding='utf-8-sig'))
    state_path=entry.with_name(f"exit_2_{pt['floor']}_{entry_data['campaign']['node']}.json")
    state=json.loads(state_path.read_text(encoding='utf-8-sig'))['combat']
    history=state['history'];start=max(i for i,a in enumerate(history) if a['action']=='encounter')
    history=history[start:];es=[e for a in history for e in events(a['detail'])]
    natural.append({'run':name,'entry':str(entry),'exit':str(state_path),
        'entry_sha256':hashlib.sha256(entry.read_bytes()).hexdigest(),
        'exit_sha256':hashlib.sha256(state_path.read_bytes()).hexdigest(),
        'leaps':sum(e['kind']=='garden_state' and e.get('action')=='leap' for e in es),
        'brood_release':sum(e['kind']=='brood_call' and e.get('released',False) for e in es)})

runtime=['garden_hunters.gd','garden_roster.gd','patrol_roster.gd','faction_combat.gd','boss_skills.gd','central_guard.gd','noble_house.gd','model.gd','garden_battle_view.gd']
result={'scope':'Existing human export and 3 existing natural-run states re-audited; no new combat, rule changes, or visual playback',
    'source':{'path':str(source),'sha256':hashlib.sha256(source.read_bytes()).hexdigest()},
    'audit_errors':data['audit_errors'],'battles':rows,'garden_leaders':hunters,
    'shield_bypass_by_region':dict(Counter(x['region'] for x in data['arc_through_shield'])),
    'reused_natural_garden_bosses':natural,
    'runtime_sha256':{n:hashlib.sha256((root/'새-게임-프로젝트/redesign'/n).read_bytes()).hexdigest() for n in runtime},
    'limits':['Observed Spike build, not every build/gun/seed.',
        'Command countdown events are not completed commands.',
        'No visual/animation readability or mobile test.',
        'Movement cycle averages assume survival and no interruption; not actual contact forecasts.']}
(out/'summary.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
print('Re-audited',len(rows),'observed late fights;',len(hunters),'garden leaders;',len(natural),'existing natural boss states; audit_errors=0')
for h in hunters:print(h['name'],'initial',h['initial']['distance'],'dead',h['first_dead_snapshot'])
print('Final commands:',next(r for r in rows if r['region']==6 and r['rank']=='boss')['command_releases'])
