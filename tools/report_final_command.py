"""Preserve final-march decisions, same-save outcomes and runtime provenance."""
from pathlib import Path
from collections import Counter
import difflib
import hashlib
import json
import shutil
import zipfile

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_final_command_20261123'
frozen=study/'frozen_project'
live=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
out=repo/'docs/qa/reports/final_command_2026-11-23'
out.mkdir(parents=True,exist_ok=True)
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
labels=['movement1','march1','owned_routes1','visible_routes1','burst1','burst_owned1',
        'selected_rules5','selected_compare1','selected_routes1','selected_ui4','decision1',
        'live_rules1','live_ui1','live_faction1']
results={name:read(study/name/'result.json') for name in labels}
for name,r in results.items():
    assert not r['failures'],name
    assert not (study/name/'err.log').read_text(encoding='utf-8').strip(),name
hud=read(study/'live_hud2/ui.json')
assert not hud['failures'] and hud['checks']==11564
assert not (study/'live_hud2/err.log').read_text(encoding='utf-8').strip()
manifest=read(frozen/'snapshot_manifest.json')['files']
promotion=read(study/'promotion.json')
owned=[row['file'] for row in promotion['files']]
assert sorted(rel for rel,h in manifest.items() if sha(live/rel)!=h)==sorted(owned)
assert all(sha(live/rel)==sha(frozen/rel) for rel in manifest)
selected=['selected_rules5','selected_compare1','selected_routes1','selected_ui4','decision1',
          'live_rules1','live_ui1','live_faction1','live_hud2']
for label in selected:
    assert all(sha(live/rel)==h for rel,h in read(study/label/'source_hashes.json').items()),label

# Public clock/UI/logging corrections must not change the measured trajectories.
compare_keys=['case','variant','shuffle','policy']
metric_keys=['phase','shots','turns','counts','minimum_distance']
old={tuple(r[k] for k in compare_keys):r for r in results['burst1']['comparisons']}
for row in results['selected_compare1']['comparisons']:
    before=old[tuple(row[k] for k in compare_keys)]
    assert all(row[k]==before[k] for k in metric_keys)
journey_keys=['case','variant','shuffle','loadout']
old={tuple(r[k] for k in journey_keys):r for r in results['burst_owned1']['runs']}
for row in results['selected_routes1']['runs']:
    before=old[tuple(row[k] for k in journey_keys)]
    assert row['route']==before['route'] and row['end']==before['end']
    for a,b in zip(row['battles'],before['battles'],strict=True):
        assert all(a[k]==b[k] for k in metric_keys)

names={'single_mixed':'리벳 혼합','amplifier_mixed':'스파이크 혼합',
       'amplifier_focus':'스파이크 전격 집중','amplifier_no_copy':'스파이크 성장품 복제 거절'}
name_of=lambda r:next(v for k,v in names.items() if r['case'].startswith(k+'_'))
rows=results['selected_routes1']['runs']
baseline={tuple(r[k] for k in ['case','shuffle','loadout']):r for r in rows if r['variant']==0}
table=[]
for r in rows:
    if r['variant']!=10:continue
    a=baseline[tuple(r[k] for k in ['case','shuffle','loadout'])];b0=a['battles'][-1];b=r['battles'][-1]
    assert a['route']==r['route'] and a['start']==r['start']
    assert a['transactions']==r['transactions'] and a['workshops']==r['workshops']
    assert all(not x['used_search'] and x['counts']['supply']==0 and x['counts']['tool']==0 for x in r['battles'])
    table.append({'case':r['case'],'name':name_of(r),'shuffle':r['shuffle'],'loadout':r['loadout'],'incoming':r['incoming'],
                  'before':{k:b0[k] for k in metric_keys},'after':{k:b[k] for k in metric_keys},
                  'phase':r['end']['phase'],'credits':r['end']['credits']})
summary=[]
for label in ['movement1','march1','owned_routes1','visible_routes1','burst1','burst_owned1','selected_compare1','selected_routes1']:
    items=results[label].get('comparisons',results[label].get('runs',[]))
    for variant in sorted({r['variant'] for r in items}):
        group=[r for r in items if r['variant']==variant]
        journeys='end' in group[0]
        summary.append({'run':label,'variant':variant,'count':len(group),
                        'passed':sum(r['end']['phase']=='won' if journeys else r['phase']=='reward' for r in group),
                        'loadouts':dict(Counter(r.get('loadout',r.get('policy','')) for r in group))})
audit={'runtime_count':len(manifest),'changed_runtime':owned,'all_other_runtime_unchanged':True,
       'live_equals_selected_frozen_project':True,'checked_run_hashes':selected,
       'selected_trajectories_equal_pre_clock_ui_logging_fix':True,
       'same_route_start_transactions_workshops_for_22_pairs':True,
       'production_hashes':{rel:sha(live/rel) for rel in manifest},
       'scope':'Final ruler version1 at new map6 encounter only. Old fights retain old state. No HP/damage/economy/input/part changes.'}
(out/'source_audit.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2),encoding='utf-8')
(out/'outcomes.json').write_text(json.dumps({'trials':summary,'same_save_pairs':table,
    'decision_points':results['decision1']['decision_points'],
    'decisions':[{k:r[k] for k in ['variant','mode','phase','shots','turns','minimum_distance','counts']} for r in results['decision1']['comparisons']],
    'checks':{label:r['checks'] for label,r in results.items()}|{'live_hud2':hud['checks']}},ensure_ascii=False,indent=2),encoding='utf-8')
(out/'runtime.diff').write_text(''.join(''.join(difflib.unified_diff((study/'before_promotion'/rel).read_text(encoding='utf-8').splitlines(True),(live/rel).read_text(encoding='utf-8').splitlines(True),fromfile='before/'+rel,tofile='after/'+rel)) for rel in owned),encoding='utf-8')
screens=out/'screens';screens.mkdir(exist_ok=True)
for name in ['telegraph_1280x800','march_1280x800','march_844x390','detail_844x390','resumed_844x390','ordinary_844x390']:
    shutil.copy2(study/'live_ui1'/(name+'.png'),screens/(name+'.png'))
with zipfile.ZipFile(out/'evidence.zip','w',zipfile.ZIP_DEFLATED) as z:
    for folder in [frozen/'redesign',live/'tests']:
        for p in folder.rglob('*'):
            if p.is_file() and p.suffix in ['.gd','.tscn','.gdshader']:
                z.write(p,('runtime/' if folder==frozen/'redesign' else 'tests/')+p.relative_to(folder).as_posix())
    for label in labels+['live_hud2']:
        for name in ['result.json','ui.json','source_hashes.json','policy.gd.txt','policy_helper.gd.txt','parameters.json','out.log','err.log']:
            p=study/label/name
            if p.is_file():z.write(p,'runs/'+label+'/'+name)
    for name in ['cases.json','candidate_patches.json','march_patches.json','window_patches.json','ui_patches.json','selected_patches.json','promotion.json']:
        z.write(study/name,'proof/'+name)
    for p in (study/'before_promotion').rglob('*.gd'):z.write(p,'before/'+p.relative_to(study/'before_promotion').as_posix())
    for p in (repo/'tools').glob('*final*command*'):
        if p.suffix in ['.py','.ps1']:z.write(p,'tools/'+p.name)
    # Earned entry/prelude and the exact public decision point, without player saves.
    cases=read(study/'cases.json')['cases']
    for i,item in enumerate(cases):
        for key in ['source','prelude']:
            z.write(item[key],f'isolated_saves/{i}_{key}.json')
    for p in (study/'decision1').glob('choice_*.json'):z.write(p,'isolated_saves/'+p.name)
print('Final-command evidence:',len(table),'same-save pairs;',len(manifest),'runtime files;',len(owned),'owned changes. All selected checks passed.')
