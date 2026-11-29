"""Collect native overlap evidence and this turn's two rendering changes."""
from pathlib import Path
import difflib
import hashlib
import json
import shutil
from PIL import Image

repo = Path(__file__).resolve().parents[1]
qa = repo / 'qa_runtime/actor_overlap_20261124'
out = repo / 'docs/qa/reports/actor_overlap_2026-11-24'
load = lambda p: json.loads(p.read_text(encoding='utf-8'))
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
before = load(qa / 'before_1920x1080/results.json')
after = {size: load(qa / f'after_{size}/results.json') for size in ['1920x1080', '1280x800', '844x390']}
assert not before['failures'] and all(not row['failures'] for row in after.values())
assert all(len(row['cases']) == 10 for row in after.values())
depth = {}
for size, row in after.items():
    result = next(c['depth_pixels'] for c in row['cases'] if c['case'] == 'region_5_boss')
    assert result['actual']['pixels'] >= 10 and result['actual']['ratio'] > .95
    assert result['wrong_depth']['visible'] < result['actual']['visible'] - 5
    depth[size] = result
hud_dir = repo / 'qa_runtime/combat_hud_20261031/actor_overlap_20261124/ui'
hud = load(hud_dir / 'ui.json')
patrol = load(repo / 'qa_runtime/patrol_motion_20261120/actor_overlap_20261124/result.json')
assert not hud['failures'] and not patrol['failures']
visual_log = (repo / 'qa_runtime/campaign_magazine_20261101/actor_overlap_final_20261124/visual/stdout.log').read_text(encoding='utf-8')
assert 'CAMPAIGN VISUAL COMPLETE checks=1950 failures=0' in visual_log
assert len(patrol['actors']) == 6
out.mkdir(parents=True, exist_ok=True)
copies = {
    'before_1920x1080/region_5_boss_ready.png': 'patrol_before.png',
    'after_1920x1080/region_5_boss_ready.png': 'patrol_after.png',
    'before_1920x1080/region_5_boss_hover.png': 'patrol_hover_before.png',
    'after_1920x1080/region_5_boss_hover.png': 'patrol_hover_after.png',
    'after_1920x1080/region_5_boss_depth_correct.png': 'depth_pixels_after.png',
    'after_1920x1080/region_5_boss_depth_wrong.png': 'depth_wrong_sample.png',
    'after_1280x800/region_3_boss_hover.png': 'noble_hover.png',
    'after_1920x1080/wreckage_after_fire.png': 'wreckage_after.png',
    'after_844x390/region_5_boss_ready.png': 'small_ready.png',
    'after_1920x1080/earned_final_hover.png': 'earned_final_hover.png',
}
for source, target in copies.items():
    extrema = Image.open(qa / source).convert('RGB').getextrema()
    assert any(high - low > 80 for low, high in extrema), source
    shutil.copy2(qa / source, out / target)
files = ['line_readout.gd', 'patrol_view.gd']
patches, sources = [], []
for name in files:
    old = qa / 'baseline' / name
    new = repo / '새-게임-프로젝트/redesign/campaign_hud' / name
    patches.append(''.join(difflib.unified_diff(old.read_text(encoding='utf-8').splitlines(True),
                                              new.read_text(encoding='utf-8').splitlines(True),
                                              fromfile='turn-start/' + name, tofile='after/' + name)))
    sources.append({'file': new.relative_to(repo).as_posix(), 'before': sha(old), 'after': sha(new)})
(out / 'rendering.diff').write_text('\n'.join(patches), encoding='utf-8')
for name in ['battle_view.gd', 'combat_readout_layer.gd']:
    assert sha(qa / 'baseline' / name) == sha(repo / '새-게임-프로젝트/redesign' / name), name
hero = load(repo / 'docs/qa/reports/weapon_pose_continuity_2026-11-24/audit.json')
assert sha(repo / '새-게임-프로젝트/redesign/weapon_actor.gd') == hero['after_sha256']
prior = load(repo / 'qa_runtime/steam_art_skills_20261124/before.json')['hashes']
monster_assets = [rel for rel in prior if '/assets/art/' in rel and any(t in rel for t in ['patrol_', 'central_', 'foundry_', 'noble_', 'slum_', 'garden_'])]
asset_changes = [rel for rel in monster_assets if sha(repo / rel) != prior[rel]]
assert not asset_changes, asset_changes
baseline_cases = {row['case']: row for row in before['cases']}
number_changes = [{'case': row['case'], 'before': baseline_cases[row['case']]['badges'], 'after': row['badges']}
                  for row in after['1920x1080']['cases'] if row['case'] in baseline_cases]
audit = {'date': '2026-11-24', 'engine': 'Godot 4.7 stable, Compatibility, RTX 4060 Ti',
         'owned_runtime': sources, 'regional_and_special_cases': sum(len(d['cases']) for d in after.values()),
         'ui_checks': {size: row['checks'] for size, row in after.items()},
         'hud_checks': hud['checks'], 'hp_tiers_checks': 1950, 'patrol_motion_checks': patrol['checks'],
         'depth_pixel_probes': depth, 'number_changes': number_changes,
         'existing_monster_assets_unchanged': len(monster_assets), 'failures': [],
         'copies': [{'source': source, 'copy': target, 'sha256': sha(out / target)} for source, target in copies.items()],
         'limits': ['Regional factories and corpse/single-target stress fixtures are not earned-route balance evidence',
                    'earned_final restores an actual previously acquired inventory/save',
                    'Pixel match is for opaque pixels in the tested boss/escort overlap, with HP rectangles excluded; not a UX score',
                    'wrong-depth image is a controlled z-order regression sample, not the original release screenshot',
                    '844x390 and 1280x800 are native Windows tests, not physical mobile/Steam Deck results',
                    'No human usability acceptance or sustained-performance measurement']}
(out / 'audit.json').write_text(json.dumps(audit, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({k: audit[k] for k in ['regional_and_special_cases', 'ui_checks', 'hud_checks', 'hp_tiers_checks', 'patrol_motion_checks', 'failures']}, ensure_ascii=False))
