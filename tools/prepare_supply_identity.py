"""Freeze only this change and add reversible resolver instrumentation for QA."""
from pathlib import Path
import hashlib,json,shutil

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_supply_identity_20261123'
project=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
frozen=study/'frozen_project'
owned=['ammo_supply.gd','focus_build.gd','content.gd','live_campaign.gd','campaign.gd','build_choices.gd','model.gd','combat_log.gd']
manifest=json.loads((frozen/'snapshot_manifest.json').read_text())
overlay=study/'qa_overlay.json'
if overlay.exists(): raise SystemExit('Preserve the installed QA overlay; sync audited edits explicitly.')
for rel in manifest['files']:
    if (project/rel).read_bytes()!=(frozen/rel).read_bytes() and rel not in {'redesign/'+f for f in owned}:
        raise SystemExit('Concurrent runtime changed: '+rel)
for name in owned:
    rel='redesign/'+name;old=frozen/rel
    if old.exists():
        target=study/'original_sources'/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(old,target)
    shutil.copy2(project/rel,old)
for f in (project/'tests').glob('supply_identity*.gd'):shutil.copy2(f,frozen/'tests'/f.name)
original=(frozen/'redesign/model.gd').read_text(encoding='utf-8')
patches=[('var s: Dictionary = {}','static var qa_flags: int = 0\nvar qa_arc_protected: int = 0\nvar s: Dictionary = {}'),
 ('func _engine_relay(id: String, remaining: int, overflow: int, base: int, factor: float, percent: int, pen: int, parts: Array, gate_percent: int = 100, overdrive_percent: int = 100) -> Dictionary:\n',
  'func _engine_relay(id: String, remaining: int, overflow: int, base: int, factor: float, percent: int, pen: int, parts: Array, gate_percent: int = 100, overdrive_percent: int = 100) -> Dictionary:\n\tif qa_flags & 2: return {"events": [], "damage": 0, "hits": 0}\n')]
patched=original
for a,b in patches:
    assert patched.count(a)==1,a
    patched=patched.replace(a,b,1)
reverse=patched
for a,b in reversed(patches):reverse=reverse.replace(b,a,1)
assert reverse==original
(study/'model.production.gd.txt').write_text(original,encoding='utf-8')
(frozen/'redesign/model.gd').write_text(patched,encoding='utf-8')
overlay.write_text(json.dumps({'patches':patches,'note':'QA-only flags0 identical resolver; 2 removes engine transfer. Other masks subtract parts/mastery/grown IDs from entry copies.'},indent=2),encoding='utf-8')
source_cases=json.loads((repo/'qa_runtime/ammo_growth_faction_pressure_20261123/cases.json').read_text())['cases']
cases=[dict(c,start='middle') for c in source_cases if c['current_acquisition'] and c['region']==3 and c['role']=='normal']
for plan in ['mixed','focus']:
    folder=repo/'qa_runtime/ammo_growth_common_rules_20261123/main'/f'amplifier_{plan}_394886'
    result=json.loads((folder/'result.json').read_text(encoding='utf-8-sig'))
    row=result['battles'][0]['before']
    source=folder/f"entry_{row['raw_region']}_{row['floor']}_{row['node']}.json"
    initial=json.loads(source.read_text())
    first_draw=[h['detail']['draw_seed'] for h in initial['combat']['history'] if h['action']=='encounter' and 'draw_seed' in h['detail']][-1]
    skip=result['draw_seeds'].index(first_draw)+1
    cases.append(dict(id=f'amplifier_{plan}_394886_fresh',source=str(source).replace('\\','/'),gun='amplifier',start='fresh',draw_resume_skip=skip,current_acquisition=True,controlled_elite=False))
(study/'cases.json').write_text(json.dumps({'cases':cases},ensure_ascii=False,indent=2),encoding='utf-8')
points=[]
for case in cases:
    if case['start']!='middle':continue
    path=repo/'qa_runtime/ammo_growth_faction_pressure_20261123/continuations1'/(case['id']+'_7_timed')
    result=json.loads((path/'result.json').read_text())
    for region,kind in [(4,'boss'),(5,'elite'),(6,'boss')]:
        matches=[b for b in result['battles'] if b['display_region']==region and b['kind']==kind]
        if not matches:continue
        before=matches[0]['before'];entry=path/f"entry_{before['raw_region']}_{before['floor']}_{before['node']}.json"
        assert entry.exists(),entry
        points.append(dict(id=f'{case["id"]}_{region}_{kind}',gun=case['gun'],point={'entry':str(entry).replace('\\','/'),'region':region,'role':kind}))
(study/'points.json').write_text(json.dumps({'points':points},ensure_ascii=False,indent=2),encoding='utf-8')
print('Prepared',len(cases),'acquisition starts and',len(points),'post-faction actual points; reversible QA-only overlay.')
