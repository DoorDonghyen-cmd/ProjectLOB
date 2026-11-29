"""Promote only this task's five runtime files, with concurrent-edit protection."""
from pathlib import Path
import hashlib
import json
import shutil

repo = Path(__file__).resolve().parents[1]
study = repo / 'qa_runtime/ammo_growth_transfer_roles_20261123'
frozen = study / 'frozen_project'
live = next(p for p in repo.iterdir() if (p / 'project.godot').is_file())
baseline = json.loads((frozen / 'snapshot_manifest.json').read_text(encoding='utf-8'))['files']
names = ['damage_engines.gd', 'model.gd', 'live_campaign.gd', 'content.gd', 'combat_log.gd']
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
for name in names:
    path = live / 'redesign' / name
    if name != 'content.gd' and sha(path) != baseline['redesign/' + name]:
        raise SystemExit(f'Concurrent edit preserved; merge required: {path}')
content = live / 'redesign/content.gd'
body = content.read_text(encoding='utf-8')
anchor = '\tif id == "third_striker" and preload("res://redesign/samples/opening_build/third_striker_trial.gd").upgraded(state):'
candidate = (frozen / 'redesign/content.gd').read_text(encoding='utf-8')
start = candidate.index('\tif id == "siege_drive" and int(state.get("engine_transfer_version",0)) == 1:')
addition = candidate[start:candidate.index(anchor, start)]
if body.count(anchor) != 1 or 'engine_transfer_version' in body:
    raise SystemExit('Content merge anchor changed; preserve other edits.')
merged_content = body.replace(anchor, addition + anchor, 1)
rows = []
for name in names:
    relative = 'redesign/' + name
    old, new = live / relative, frozen / relative
    backup = study / 'promotion_backups' / relative
    backup.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(old, backup)
    before = sha(old)
    if name == 'content.gd':
        old.write_text(merged_content, encoding='utf-8', newline='\n')
    else:
        shutil.copy2(new, old)
    rows.append({'file': relative, 'before': before, 'after': sha(old),
                 'merge': 'Insert own transfer paragraph only; preserve concurrent Epic text and burn cap.' if name=='content.gd' else 'exact candidate'})
(study / 'promotion.json').write_text(json.dumps(rows, indent=2), encoding='utf-8')
print('Promoted five owned files; direct damage, growth, costs and inputs preserved.')
