"""Collect existing native renders and scoped actor changes; do not change game artwork."""
from pathlib import Path
import difflib
import hashlib
import json
import shutil
from PIL import Image

repo = Path(__file__).resolve().parents[1]
qa = repo / 'qa_runtime/weapon_pose_continuity_20261124'
out = repo / 'docs/qa/reports/weapon_pose_continuity_2026-11-24'
load = lambda p: json.loads(p.read_text(encoding='utf-8'))
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
before = load(qa / 'before_poses_1920x1080/poses.json')
after = load(qa / 'after_poses_1920x1080/poses.json')
registration = load(qa / 'after_registration_1920x1080/registration.json')
live = {size: load(qa / f'after_live_{size}_verified/results.json') for size in ['1920x1080', '1280x800']}
assert len(before['rows']) == len(after['rows']) == 294
assert not registration['failures'] and all(not d['failures'] for d in live.values())
assert len(registration['corrected']) == 84
assert all(r['after'] < .01 < r['before'] for r in registration['corrected'])
old = {(r['outfit'], r['gun'], r['action']): r for r in before['rows']}
changed = [r for r in after['rows'] if r != old[(r['outfit'], r['gun'], r['action'])]]
assert len(changed) == 84 and {r['action'] for r in changed} == {'idle', 'cooling'}
images = []
for p in sorted((qa / 'before_poses_1920x1080').glob('*.png')):
    if p.name.startswith('poses_'): continue
    new = qa / 'after_poses_1920x1080' / p.name
    same = p.read_bytes() == new.read_bytes()
    expected = any(p.stem == f"{r['outfit']}_{r['gun']}_{r['action']}" for r in changed)
    assert same != expected, p.name
    a, b = Image.open(p).convert('RGBA'), Image.open(new).convert('RGBA')
    assert a.crop((0, 0, 768, 115)).tobytes() == b.crop((0, 0, 768, 115)).tobytes(), (p.name, 'head')
    assert a.crop((0, 420, 768, 512)).tobytes() == b.crop((0, 420, 768, 512)).tobytes(), (p.name, 'boots')
    images.append({'file': p.name, 'same': same, 'before': sha(p), 'after': sha(new)})
out.mkdir(parents=True, exist_ok=True)
copies = {
    'after_comparison_1920x1080/comparison.png': 'comparison.png',
    'after_poses_1920x1080/poses_carrier.png': 'all_guns_carrier.png',
    'after_poses_1920x1080/poses_work.png': 'all_guns_work.png',
    'after_poses_1920x1080/poses_expedition.png': 'all_guns_expedition.png',
    'after_live_1920x1080_verified/deadbolt_carrier_reload_open_4_full.png': 'deadbolt_reload_1920.png',
    'after_live_1920x1080_verified/single_carrier_cooling_4_full.png': 'rivet_cooling_1920.png',
    'after_live_1280x800_verified/single_carrier_cooling_4.png': 'rivet_cooling_1280_crop.png',
}
for source, target in copies.items():
    extrema = Image.open(qa / source).convert('RGB').getextrema()
    assert any(high - low > 80 for low, high in extrema), (source, 'blank render')
    shutil.copy2(qa / source, out / target)
old_actor = qa / 'baseline/weapon_actor.gd'
new_actor = repo / '새-게임-프로젝트/redesign/weapon_actor.gd'
patch = ''.join(difflib.unified_diff(old_actor.read_text(encoding='utf-8').splitlines(True),
                                  new_actor.read_text(encoding='utf-8').splitlines(True),
                                  fromfile='turn-start/weapon_actor.gd', tofile='after/weapon_actor.gd'))
(out / 'registration.diff').write_text(patch, encoding='utf-8')
for name, rel in [('weapon_art.gd', '새-게임-프로젝트/redesign/weapon_art.gd'),
                  ('tower_battle_view.gd', '새-게임-프로젝트/redesign/samples/tower_battle_view.gd')]:
    assert sha(qa / 'baseline' / name) == sha(repo / rel), rel
prior = load(repo / 'qa_runtime/steam_art_skills_20261124/before.json')['hashes']
assets = [rel for rel in prior if '/assets/' in rel or '/art_source/' in rel]
assert all(sha(repo / rel) == prior[rel] for rel in assets)
for rel in ['새-게임-프로젝트/redesign/model.gd', '새-게임-프로젝트/redesign/content.gd',
            '새-게임-프로젝트/redesign/live_campaign.gd', '새-게임-프로젝트/redesign/outfit_art.gd']:
    assert sha(repo / rel) == prior[rel], rel
recoil = load(repo / 'qa_runtime/recoil_20261120/pose_continuity_20261124/result.json')
assert not recoil['failures']
heat_log = (repo / 'qa_runtime/muzzle_followup/pose_continuity_20261124/stdout.log').read_text(encoding='utf-8')
assert 'WEAPON HEAT UI COMPLETE checks=136 failures=0' in heat_log
audit = {'date': '2026-11-24', 'scope': 'Held-weapon registration only, no new artwork or combat rules',
         'pose_combinations': len(after['rows']), 'corrected_combat_holds': len(changed),
         'registration_checks': registration['checks'],
         'live_checks': {size: d['checks'] for size, d in live.items()},
         'live_art_fixtures': sum(len(d['runs']) for d in live.values()),
         'recoil_checks': recoil['checks'], 'heat_checks': 136,
         'native_unchanged_images': sum(row['same'] for row in images),
         'native_changed_images': sum(not row['same'] for row in images),
         'art_source_files_unchanged_against_previous_skill_baseline': len(assets),
         'before_sha256': sha(old_actor), 'after_sha256': sha(new_actor),
         'registration': registration['corrected'], 'native_image_pairs': images,
         'copies': [{'source': source, 'file': target, 'sha256': sha(out / target)} for source, target in copies.items()],
         'failures': [], 'limits': ['Art fixtures modify ammo and enemy HP/distance/speed; not earned builds or balance evidence',
             'No new costume animation frames or texture regeneration', 'No human feel acceptance or Deck/mobile device measurement',
             'Front support points are diagnostics; the hand can rest along an enlarged fore-end rather than one fixed source point']}
(out / 'audit.json').write_text(json.dumps(audit, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({k: audit[k] for k in ['pose_combinations', 'corrected_combat_holds', 'registration_checks', 'live_checks', 'recoil_checks', 'heat_checks', 'native_unchanged_images', 'native_changed_images', 'failures']}, ensure_ascii=False))
