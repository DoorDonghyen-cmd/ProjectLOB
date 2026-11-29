"""Promote only the six audited final-march runtime files; preserve concurrent work."""
from pathlib import Path
import hashlib
import json
import shutil

repo = Path(__file__).resolve().parents[1]
study = repo / 'qa_runtime/ammo_growth_final_command_20261123'
frozen = study / 'frozen_project'
live = next(p for p in repo.iterdir() if (p / 'project.godot').is_file())
read = lambda p: json.loads(p.read_text(encoding='utf-8-sig'))
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
manifest = read(frozen / 'snapshot_manifest.json')['files']
owned = sorted(['redesign/central_guard.gd', 'redesign/faction_combat.gd',
                'redesign/model.gd', 'redesign/central_battle_view.gd',
                'redesign/enemy_status_icons.gd', 'redesign/combat_log.gd'])
assert sorted(rel for rel, h in manifest.items() if sha(frozen / rel) != h) == owned
for rel in owned:
    assert sha(live / rel) == manifest[rel], f'Concurrent edit preserved: {rel}; merge explicitly.'
for label in ['selected_rules5', 'selected_compare1', 'selected_routes1', 'selected_ui4', 'decision1']:
    assert not read(study / label / 'result.json')['failures'], label
    assert all(sha(frozen / rel) == h for rel, h in read(study / label / 'source_hashes.json').items()), label
proof = study / 'promotion.json'
assert not proof.exists(), 'Preserve existing promotion evidence.'
rows = []
for rel in owned:
    backup = study / 'before_promotion' / rel
    backup.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(live / rel, backup)
    shutil.copy2(frozen / rel, live / rel)
    rows.append({'file': rel, 'before': manifest[rel], 'after': sha(live / rel)})
proof.write_text(json.dumps({'files': rows, 'runtime_count': len(manifest),
    'default_variant': 10, 'other_runtime_unchanged': all(sha(live / rel) == h for rel, h in manifest.items() if rel not in owned),
    'scope': 'Only new map6 final ruler entries. Existing fights retain saved rules. No HP, damage, economy, input or part changes.'}, indent=2), encoding='utf-8')
print('Promoted six final-march files after same-save, scope, save, forecast and actual UI validation.')
