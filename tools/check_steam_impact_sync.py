"""Collect native frame evidence without rewriting game assets or previous QA reports."""
from pathlib import Path
import difflib
import hashlib
import json
import shutil

repo = Path(__file__).resolve().parents[1]
qa = repo / 'qa_runtime/steam_impact_sync_20261124'
out = repo / 'docs/qa/reports/steam_impact_sync_2026-11-24'
load = lambda p: json.loads(p.read_text(encoding='utf-8'))
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
before = load(qa / 'before_1920x1080/results.json')
after = {size: load(qa / f'after_{size}/results.json') for size in ['1920x1080', '1280x800']}
live = load(qa / 'after_live_1920x1080/results.json')
hud = load(repo / 'qa_runtime/combat_hud_20261031/steam_sync_20261124/ui/ui.json')
assert not hud['failures'] and not live['failures']
summary = []
for size, result in after.items():
    assert not result['failures'] and result['new_clock']
    for run in result['runs']:
        rows = run['frames']
        held = [row['age'] for row in rows if row['hold']]
        if held:
            assert max(held) - min(held) < 0.00001, run['case']
        if run['case'] in ['plain', 'arc', 'multiply']:
            assert rows[0]['flash'], (size, run['case'], 'missing contact flash')
        if run['case'] == 'finish':
            assert sum(row['flash'] for row in rows) <= 3 and not held
        summary.append({'size': size, 'case': run['case'], 'frames': len(rows),
                        'flash_frames': sum(row['flash'] for row in rows),
                        'held_contact_ages': held, 'first_contact_age': rows[0]['age']})
baseline_runs = {run['case']: run for run in before['runs']}
assert not baseline_runs['arc']['frames'][0]['flash']
reaction_log = (repo / 'qa_runtime/enemy_hit_feedback_20261108/steam_sync_20261124/stdout.log').read_text(encoding='utf-8')
assert 'SURFACE FX REACTIONS COMPLETE checks=76 failures=0' in reaction_log
out.mkdir(parents=True, exist_ok=True)
sources = {
    'before_1920x1080/arc_contact.png': 'arc_before_1920.png',
    'after_1920x1080/arc_contact.png': 'arc_after_1920.png',
    'after_1920x1080/multiply_hold.png': 'multiply_hold_1920.png',
    'after_1920x1080/multiply_settle.png': 'multiply_after_1920.png',
    'after_live_1920x1080/live_contact.png': 'live_contact_1920.png',
    'after_1280x800/arc_contact.png': 'arc_after_1280.png',
}
captures = []
for source, dest in sources.items():
    shutil.copy2(qa / source, out / dest)
    captures.append({'source': source, 'copy': dest, 'sha256': sha(out / dest)})
old_path = qa / 'baseline/battle_view.gd'
new_path = repo / '새-게임-프로젝트/redesign/battle_view.gd'
patch = ''.join(difflib.unified_diff(old_path.read_text(encoding='utf-8').splitlines(True),
                                  new_path.read_text(encoding='utf-8').splitlines(True),
                                  fromfile='turn-start/battle_view.gd', tofile='after/battle_view.gd'))
(out / 'presentation.diff').write_text(patch, encoding='utf-8')
old_manifest = load(repo / 'qa_runtime/steam_art_skills_20261124/before.json')['hashes']
changed_since_skills = [rel for rel, digest in old_manifest.items()
                       if not (repo / rel).is_file() or sha(repo / rel) != digest]
assert all(sha(repo / rel) == old_manifest[rel] for rel in [
    '새-게임-프로젝트/redesign/model.gd', '새-게임-프로젝트/redesign/content.gd',
    '새-게임-프로젝트/redesign/live_campaign.gd', '새-게임-프로젝트/redesign/faction_combat.gd'])
audit = {'date': '2026-11-24', 'engine': 'Godot 4.7 stable', 'renderer': 'Compatibility, RTX 4060 Ti',
         'capture': 'Native Godot, fixed-fps 60 offline presentation capture; not real-time frame-cost evidence',
         'baseline_failures_preserved': before['failures'], 'comparison_checks': sum(d['checks'] for d in after.values()),
         'live_entry_checks': live['checks'], 'hud_checks': hud['checks'], 'reaction_checks': 76,
         'failures': [], 'observations': summary, 'captures': captures,
         'owned_runtime_files': ['새-게임-프로젝트/redesign/battle_view.gd'],
         'before_sha256': sha(old_path), 'after_sha256': sha(new_path),
         'changes_since_previous_skills_baseline_including_other_session': changed_since_skills,
         'limits': ['Controlled visual fixtures are not balance evidence', 'No new art assets, audio or paid generation',
                    'No human feel test or Deck/mobile performance measurement', 'Other session ending work preserved']}
(out / 'audit.json').write_text(json.dumps(audit, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({k: audit[k] for k in ['comparison_checks', 'live_entry_checks', 'hud_checks', 'reaction_checks', 'failures']}, ensure_ascii=False))
