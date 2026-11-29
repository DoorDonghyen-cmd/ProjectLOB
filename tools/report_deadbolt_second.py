"""Audit Godot receipts for card, progression and cooling causes; no Python combat model."""
from pathlib import Path
import hashlib
import json
import zipfile
from report_ammo_growth_journey import read, summarize, aggregate

REPO = Path(__file__).resolve().parents[1]
ROOT = REPO / 'qa_runtime/ammo_growth_journey_20261122'
STUDY = REPO / 'qa_runtime/ammo_growth_deadbolt_decision_20261123'
FROZEN = STUDY / 'frozen_project'
OUT = REPO / 'docs/qa/reports/deadbolt_second_counter_2026-11-23'
MODES = ['control', 'heat', 'budget', 'both']
ARMS = ['mixed', 'ammo']
SEEDS = [17, 43]


def hashes(d):
    return {k.replace('\\', '/'): v for k, v in d.items()}


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    errors, rows, folders, baselines = [], [], [], []
    manifest = read(FROZEN / 'snapshot_manifest.json')['files']
    policy_hashes = {}
    for mode in MODES:
        for arm in ARMS:
            for seed in SEEDS:
                folder = ROOT / f'deadbolt_{mode}/mid_deadbolt_r3_{arm}_{seed}'
                folders.append(folder)
                d = read(folder / 'result.json')
                r = summarize(folder)
                r.update(mode=mode, cooling_changes=d['cooling_changes'],
                         regions={str(n): aggregate([b for b in d['battles'] if b['display_region'] == n]) for n in [4, 5, 6]},
                         purchases=[t for t in d['transactions'] if t['action'] == 'counter_ammo'],
                         workshop_timeline=[dict(region=a['region'], floor=a['floor'], before=a['before']['credits'],
                                                  choices=[dict(id=c['id'], price=c['price'], stars=c['after']['part_stars']) for c in a['choices']],
                                                  after=a['after']['credits']) for a in d['audits'] if a['kind'] == 'workshop'])
                rows.append(r)
                if not r['completed'] or r['failures'] or r['ledger_residual'] or r['ledger_chain_errors']:
                    errors.append(f'Completion/validation/ledger: {folder}')
                if len(r['purchases']) != (1 if arm == 'mixed' else 2):
                    errors.append('Purchase count: ' + str(folder))
                if hashes(read(folder / 'source_hashes.json')) != manifest:
                    errors.append('Runtime source differs: ' + str(folder))
                for p in folder.glob('*policy*.txt'):
                    policy_hashes.setdefault(p.name, set()).add(sha(p))
                if mode == 'control':
                    old = ROOT / f'counter_release/mid_deadbolt_r3_{arm}_{seed}'
                    old_d = read(old / 'result.json')
                    # Entire trace/transactions and state, not only final shots.
                    exact = {k: d[k] == old_d[k] for k in old_d}
                    baselines.append(dict(run=folder.name, exact_fields=exact))
                    if not all(exact.values()):
                        errors.append('Historical replay differs: ' + str(folder))
    if any(len(v) != 1 for v in policy_hashes.values()):
        errors.append('Unexpected policy drift')
    for seed in SEEDS:
        matched = [r for r in rows if int(r['shuffle']) == seed]
        for key in ['start', 'route', 'draw_seeds']:
            if any(r[key] != matched[0][key] for r in matched):
                errors.append(f'Matched {key} differs for draw {seed}')
    diagnostic = read(STUDY / 'diagnostic/main/diagnostic.json')
    if diagnostic['failures'] or len(diagnostic['findings']) != 48:
        errors.append('Factorial diagnostic incomplete or failed')
    if hashes(read(STUDY / 'diagnostic/main/source_hashes.json')) != manifest:
        errors.append('Diagnostic runtime differs')
    old_manifest = read(REPO / 'qa_runtime/ammo_growth_counter_candidate_20261122/frozen_project/snapshot_manifest.json')['files']
    source_diff = [k for k, v in manifest.items() if old_manifest.get(k) != v]
    expected_diff = ['redesign/campaign.gd', 'redesign/part_grades_v3.gd', 'redesign/shop_terminal_live.gd']
    if sorted(source_diff) != sorted(expected_diff):
        errors.append('Unreviewed source difference: ' + str(source_diff))
    live = REPO / '새-게임-프로젝트'
    live_overlay = {k: dict(frozen=v, live=sha(live / k)) for k, v in manifest.items() if sha(live / k) != v}
    controls = []
    for seed in SEEDS:
        for site in [[4, 7], [5, 2], [6, 8]]:
            group = [f for f in diagnostic['findings'] if f['seed'] == seed and f['site'] == site]
            controls.append(dict(seed=seed, site=site, masks={str(f['mask']): dict(shots=f['battle']['shots'], turns=f['battle']['turns'],
                                                                                 counts=f['battle']['counts'], cooling_changes=f['cooling_changes']) for f in group}))
    result = dict(audit_errors=errors, runs=len(rows), battles=sum(r['overall']['battles'] for r in rows),
                  functional_checks=sum(r['checks'] for r in rows), rows=rows, historical_replays=baselines,
                  controlled_battles=len(diagnostic['findings']), diagnostic_checks=diagnostic['checks'],
                  diagnostic_failures=diagnostic['failures'], controlled=controls,
                  card_profile=diagnostic['findings'][0]['profile'],
                  runtime_files=len(manifest), historical_source_differences=source_diff, live_overlay=live_overlay,
                  policy_hashes={k: sorted(v) for k, v in policy_hashes.items()},
                  scope='One actual mid-Deadbolt save, two paired encounter draw streams, four public decision profiles. Controlled masks are counterfactual, not paid acquisitions. No new gameplay balance.')
    (OUT / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    # Human report uses Korean; compact table kept alongside full audit.
    names = dict(control='기존 판단', heat='과열 전 냉각', budget='5구역 투자 앞당김', both='냉각＋투자')
    lines = ['| 판단 | 드로 | 한 발: 발수/행동/강제냉각 | 두 발: 발수/행동/강제냉각 | 최종전 직전 Cr: 한 발/두 발 |',
             '|---|---:|---:|---:|---:|']
    for mode in MODES:
        for seed in SEEDS:
            one, two = [next(r for r in rows if r['mode'] == mode and r['arm'] == arm and int(r['shuffle']) == seed) for arm in ARMS]
            def stats(r):
                return '/'.join(f'{r["late"][k]:g}' for k in ['shots', 'turns', 'forced'])
            lines.append(f'| {names[mode]} | {seed} | {stats(one)} | {stats(two)} | {one["before_final"]["credits"]:g}/{two["before_final"]["credits"]:g} |')
    (OUT / 'table.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    with zipfile.ZipFile(OUT / 'evidence.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for folder in folders:
            for p in folder.iterdir():
                if p.is_file() and p.suffix in ['.json', '.txt', '.log']:
                    z.write(p, 'runs/' + p.relative_to(ROOT).as_posix())
        for seed in SEEDS:
            for arm in ARMS:
                folder = ROOT / f'counter_release/mid_deadbolt_r3_{arm}_{seed}'
                for p in folder.iterdir():
                    if p.is_file() and p.suffix in ['.json', '.txt', '.log']:
                        z.write(p, 'historical_reference/' + p.relative_to(ROOT).as_posix())
        z.write(ROOT / 'states/mid_deadbolt_r3.json', 'starts/mid_deadbolt_r3.json')
        diag = STUDY / 'diagnostic/main'
        for p in diag.rglob('*'):
            if p.is_file() and p.suffix in ['.json', '.txt', '.log']:
                z.write(p, 'controlled/' + p.relative_to(diag).as_posix())
        for rel in manifest:
            z.write(FROZEN / rel, 'source/' + rel)
        z.write(FROZEN / 'snapshot_manifest.json', 'source/snapshot_manifest.json')
        for p in (FROZEN / 'tests').glob('*.gd'):
            z.write(p, 'source/tests/' + p.name)
        z.write(FROZEN / 'project.godot', 'source/project.godot')
        for name in ['run_deadbolt_second.ps1', 'run_ammo_growth_journey.ps1', 'run_ammo_growth_journey_batch.ps1',
                     'freeze_ammo_growth_study.py', 'report_deadbolt_second.py', 'report_ammo_growth_journey.py']:
            z.write(REPO / 'tools' / name, 'tools/' + name)
    print(json.dumps({k: result[k] for k in ['audit_errors', 'runs', 'battles', 'functional_checks', 'controlled_battles', 'diagnostic_checks', 'historical_source_differences']}, ensure_ascii=False))
    print('\n'.join(lines))
    print('LIVE OVERLAY', list(live_overlay))
    if errors:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
