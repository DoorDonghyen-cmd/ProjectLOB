"""Reuse earned acquisitions, label controlled opponents, preserve frozen originals."""
from pathlib import Path
import json
import shutil

repo = Path(__file__).resolve().parents[1]
project = next(p for p in repo.iterdir() if p.is_dir() and (p / 'project.godot').is_file())
study = repo / 'qa_runtime/ammo_growth_faction_pressure_20261123'
frozen = study / 'frozen_project'
manifest = json.loads((frozen / 'snapshot_manifest.json').read_text(encoding='utf-8'))
owned = {'redesign/'+name for name in [
    'faction_combat.gd','model.gd','central_guard.gd','central_battle_view.gd',
    'noble_house.gd','enemy_status_icons.gd','enemy_threat.gd','battle_view.gd',
    'campaign_hud/patrol_view.gd','campaign_hud/line_readout.gd','campaign_hud/combat.gd']}
changed = [rel for rel in manifest['files'] if (project / rel).read_bytes() != (frozen / rel).read_bytes()]
unexpected = set(changed) - owned
if unexpected:
    raise SystemExit('Concurrent sources changed; audit before mixing evidence: '+str(sorted(unexpected)))
for rel in changed:
    a, b = project / rel, frozen / rel
    if a.read_bytes() != b.read_bytes():
        original = study / 'original_sources' / rel
        original.parent.mkdir(parents=True, exist_ok=True)
        if not original.exists(): shutil.copy2(b, original)
        shutil.copy2(a, b)
for a in (project / 'tests').glob('faction_pressure*.gd'):
    shutil.copy2(a, frozen / 'tests' / a.name)
cases = []
for run_id in ['single_mixed_394886', 'amplifier_mixed_394886', 'amplifier_focus_394886', 'amplifier_no_copy_394886']:
    folder = repo / 'qa_runtime/ammo_growth_common_rules_20261123/main' / run_id
    result = json.loads((folder / 'result.json').read_text(encoding='utf-8-sig'))
    for region in [3, 5, 6]:
        region_rows = [b for b in result['battles'] if b['display_region'] == region]
        for role in ['normal', 'elite', 'boss']:
            matches = [b for b in region_rows if b['kind'] == role]
            row = matches[0] if matches else region_rows[0]
            before = row['before']
            source = folder / f"entry_{before['raw_region']}_{before['floor']}_{before['node']}.json"
            assert source.is_file(), source
            cases.append(dict(id=f'{run_id}_r{region}_{role}', source=str(source).replace('\\', '/'),
                              gun=run_id.split('_')[0], region=region, role=role, current_acquisition=True,
                              controlled_elite=not matches))
# Historical acquisition gives a second low-rate weapon, without claiming a new current run.
folder = repo / 'qa_runtime/faction_campaign_20261120/deadbolt_17/iron'
for region, raw in [(3,5),(5,3),(6,4)]:
    entries = sorted(folder.glob(f'entry_{raw}_*.json'))
    for role in ['normal', 'elite', 'boss']:
        candidates = []
        for p in entries:
            data = json.loads(p.read_text(encoding='utf-8-sig'))
            encounter = data['combat']['history'][-1]
            # Select using saved campaign node, rather than guessing from the filename.
            species = {e.get('species','') for e in data['combat']['enemies']}
            actual = 'boss' if species & {'gatekeeper','cupronickel_marquis','tower_ruler'} else 'elite' if any(e.get('rank')=='elite' for e in data['combat']['enemies']) else 'normal'
            if actual==role: candidates.append(p)
        if candidates:
            cases.append(dict(id=f'deadbolt_historical_r{region}_{role}', source=str(candidates[0]).replace('\\','/'),
                              gun='deadbolt', region=region, role=role, current_acquisition=False, controlled_elite=False))
(study / 'cases.json').write_text(json.dumps({'cases':cases},ensure_ascii=False,indent=2),encoding='utf-8')
print('Prepared',len(cases),'earned entries with controlled opponents explicitly labeled.')
