"""Index earned entry saves; do not manufacture a late-game deck."""
from pathlib import Path
import json
import shutil

repo = Path(__file__).resolve().parents[1]
study = repo / 'qa_runtime/ammo_growth_position_layers_20261123'
frozen = study / 'frozen_project'
target = study / 'cases.json'
if target.exists():
    raise SystemExit('Preserve the existing case index.')
read = lambda p: json.loads(p.read_text(encoding='utf-8-sig'))
previous = repo / 'qa_runtime/ammo_growth_transfer_roles_20261123/integrated_journey1'
cases = []
for run in read(previous / 'result.json')['runs']:
    if run['variant'] != 5: continue
    folder = previous / (run['case'] + '_5_false')
    for region, role in [(3,'normal'),(4,'boss'),(5,'elite'),(6,'boss')]:
        battle = next(b for b in run['battles'] if b['display_region']==region and b['kind']==role)
        before = battle['before']
        source = folder / f"entry_{before['raw_region']}_{before['floor']}_{before['node']}.json"
        assert source.exists(), source
        cases.append(dict(id=f"{run['case']}_{region}_{role}",source=str(source).replace('\\','/'),
                          gun='single' if run['case'].startswith('single_') else 'amplifier',
                          region=region,role=role,current_acquisition=True,controlled_elite=False,
                          provenance='actual post-transfer continuous journey, earned stock/workshop/parts'))
for identity in ['single_mixed_394886','amplifier_mixed_394886','amplifier_focus_394886']:
    folder = repo / 'qa_runtime/ammo_growth_common_rules_20261123/main' / identity
    record = read(folder / 'result.json')
    for battle in [record['battles'][0],next(b for b in record['battles'] if b['display_region']==2 and b['kind']=='boss')]:
        before = battle['before']
        source = folder / f"entry_{before['raw_region']}_{before['floor']}_{before['node']}.json"
        cases.append(dict(id=f"early_{identity}_{battle['display_region']}_{battle['kind']}",source=str(source).replace('\\','/'),
                          gun='single' if identity.startswith('single_') else 'amplifier',
                          region=battle['display_region'],role=battle['kind'],current_acquisition=False,controlled_elite=False,
                          provenance='historical earned early build; rebuilt with current encounter rules, not current fresh-acquisition claim'))
target.write_text(json.dumps({'cases':cases},ensure_ascii=False,indent=2),encoding='utf-8')
source = next(p for p in repo.iterdir() if (p/'project.godot').is_file())
for p in (source/'tests').glob('position_layers*.gd'):
    shutil.copy2(p,frozen/'tests'/p.name)
print('Indexed',len(cases),'earned entries; no cards, credits or growth granted.')
