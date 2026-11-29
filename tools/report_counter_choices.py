"""Audit actual late-counter purchases, usage and matched Godot continuations."""
from pathlib import Path
import collections
import hashlib
import json
import shutil
import zipfile
from report_ammo_growth_journey import read, summarize, aggregate

REPO = Path(__file__).resolve().parents[1]
ROOT = REPO / 'qa_runtime/ammo_growth_journey_20261122'
QA = REPO / 'qa_runtime/ammo_growth_counter_20261122'
OUT = REPO / 'docs/qa/reports/counter_choices_2026-11-22'
CASES = ['mid_single_r3', 'mid_amplifier_r3', 'mid_deadbolt_r3']
NAMES = dict(zip(CASES, ['리벳', '스파이크', '데드볼트']))
ARMS = ['keep', 'parts', 'mixed', 'ammo']
ARM_NAMES = dict(keep='유지', parts='파츠 교체', mixed='한 발', ammo='두 발')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def normalized(hashes):
    return {k.replace('\\', '/'): v for k, v in hashes.items()}


def span(xs):
    low, high = min(xs), max(xs)
    return f'{low:g}' if low == high else f'{low:g}~{high:g}'


def original_usage(folder):
    """Read real shot receipts after the last encounter marker, never infer damage."""
    d = read(folder / 'result.json')
    ids = {t['detail']['id'] for t in d['transactions'] if t['action'] == 'counter_ammo'}
    stats = {i: collections.Counter() for i in ids}
    expected = collections.Counter(x for b in d['battles'] for a in b['actions'] for x in a.get('fired', []) if x in ids)
    for b in d['battles']:
        if b['display_region'] < 4:
            continue
        f = folder / f"exit_{int(b['raw_region'])}_{int(b['before']['floor'])}_{int(b['before']['node'])}.json"
        history = read(f)['combat']['history']
        at = max((i for i, h in enumerate(history) if h['action'] == 'encounter'), default=-1)
        for h in history[at + 1:]:
            if h['action'] != 'fire':
                continue
            for shot in h['detail'].get('results', []):
                if shot['id'] not in ids:
                    continue
                s = stats[shot['id']]
                s['fired'] += 1
                for key in ['damage', 'heat_added', 'interrupted', 'slowed', 'armor_removed']:
                    s[key] += shot.get(key, 0)
                s['interrupt_casts'] += int(shot.get('interrupted', 0) > 0)
                s['armor_casts'] += int(shot.get('armor_removed', 0) > 0)
    issues = [i for i in ids if stats[i]['fired'] != expected[i]]
    return dict(stats={k: dict(v) for k, v in stats.items()}, expected=dict(expected), errors=issues)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    errors, cohorts, inputs, groups = [], {}, [], []
    runtime_sets = {}
    policy_sets = {}
    for version in ['before', 'after']:
        rows = []
        for case in CASES:
            for arm in ARMS:
                label = 'counter_release' if version == 'after' else 'counter_control' if arm in ['mixed', 'ammo'] else 'power_candidate'
                for seed in [17, 43]:
                    folder = ROOT / label / f'{case}_{arm}_{seed}'
                    r = summarize(folder)
                    d = read(folder / 'result.json')
                    r.update(version=version, label=label, response_stats=d.get('response_stats', {}),
                             counter_transactions=[t for t in d['transactions'] if t['action'] in ['counter_ammo', 'counter_part']],
                             regions={str(k): aggregate([b for b in d['battles'] if b['display_region'] == k]) for k in [4, 5, 6]})
                    rows.append(r)
                    inputs.append((version, folder))
                    runtime_sets.setdefault(label, []).append(normalized(read(folder / 'source_hashes.json')))
                    for name in ['policy.gd.txt', 'response_policy_parent.gd.txt', 'policy_parent.gd.txt', 'selective_policy_parent.gd.txt']:
                        if (folder / name).exists():
                            policy_sets.setdefault(label + '/' + name, set()).add(sha(folder / name))
                    if not r['completed'] or r['failures'] or r['ledger_residual'] or r['ledger_chain_errors']:
                        errors.append('Result/ledger ' + str(folder))
                    bought = [t for t in d['transactions'] if t['action'] == 'counter_ammo']
                    if arm in ['mixed', 'ammo'] and len(bought) != (1 if arm == 'mixed' else 2):
                        errors.append('Purchase-count mismatch ' + str(folder))
        cohorts[version] = rows
        for case in CASES:
            for arm in ARMS:
                pair = [r for r in rows if r['case'] == case and r['arm'] == arm]
                groups.append(dict(version=version, case=case, arm=arm,
                                   prefinal=[r['before_final']['credits'] for r in pair],
                                   turns=[r['late']['turns'] for r in pair], shots=[r['late']['shots'] for r in pair],
                                   cool=[r['late']['cool'] for r in pair], reload=[r['late']['reload'] for r in pair],
                                   counter_spend=[sum(t['before'] - t['after'] for t in r['counter_transactions']) for r in pair]))
    for label, hashes in runtime_sets.items():
        if any(h != hashes[0] for h in hashes):
            errors.append('Runtime drift ' + label)
    if any(len(v) != 1 for v in policy_sets.values()):
        errors.append('Policy drift within group')
    for key in ['policy.gd.txt', 'response_policy_parent.gd.txt', 'policy_parent.gd.txt', 'selective_policy_parent.gd.txt']:
        if policy_sets['counter_control/' + key] != policy_sets['counter_release/' + key]:
            errors.append('Policy differs before/after ' + key)
    for case in CASES:
        for seed in [17, 43]:
            paired = [r for rows in cohorts.values() for r in rows if r['case'] == case and int(r['shuffle']) == seed]
            for key in ['start', 'route', 'draw_seeds']:
                if any(r[key] != paired[0][key] for r in paired):
                    errors.append(f'{case}/{seed} {key} differs')
            for arm in ['keep', 'parts']:
                before = next(r for r in paired if r['version'] == 'before' and r['arm'] == arm)
                after = next(r for r in paired if r['version'] == 'after' and r['arm'] == arm)
                if before['overall'] != after['overall'] or before['end'] != after['end']:
                    errors.append(f'Unbought stock changed keep/part result {case}/{seed}/{arm}')
    old_three = []
    for case in CASES:
        for seed in [17, 43]:
            folder = ROOT / 'power_candidate' / f'{case}_ammo_{seed}'
            r = summarize(folder)
            usage = original_usage(folder)
            if usage['errors']:
                errors.append('Historical shot count mismatch ' + folder.name)
            r['actual_usage'] = usage
            old_three.append(r)
    control = REPO / 'qa_runtime/ammo_growth_counter_control_20261122/frozen_project'
    candidate = REPO / 'qa_runtime/ammo_growth_counter_candidate_20261122/frozen_project'
    c0 = read(control / 'snapshot_manifest.json')['files']
    c1 = read(candidate / 'snapshot_manifest.json')['files']
    differences = [k for k in c0 if c0[k] != c1[k]]
    if differences != ['redesign/late_response_stock.gd']:
        errors.append('Unexpected runtime treatment ' + str(differences))
    if c1 != runtime_sets['counter_release'][0] or c0 != runtime_sets['counter_control'][0]:
        errors.append('Snapshot differs from actual run source')
    live = REPO / '새-게임-프로젝트'
    live_hashes = {k: sha(live / k) for k in c1}
    overlay = {k: dict(frozen=v, live=live_hashes[k]) for k, v in c1.items() if v != live_hashes[k]}
    if live_hashes['redesign/late_response_stock.gd'] != c1['redesign/late_response_stock.gd']:
        errors.append('Live stock differs from measured stock')
    result = dict(audit_errors=errors, cohorts=cohorts, groups=groups, old_three=old_three,
                  runs=48, battles=sum(r['overall']['battles'] for rows in cohorts.values() for r in rows),
                  fresh_runs=36, reused_runs=12, functional_checks=sum(r['checks'] for rows in cohorts.values() for r in rows),
                  runtime_differences=differences, live_overlay=overlay,
                  policies={k: sorted(v) for k, v in policy_sets.items()})
    (OUT / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    lines = ['| 총기 | 운용 | 변경 전 행동 | 변경 후 행동 | 최종전 직전 Cr(변경 후) |', '|---|---|---:|---:|---:|']
    for case in CASES:
        for arm in ARMS:
            a, b = [next(g for g in groups if g['version'] == v and g['case'] == case and g['arm'] == arm) for v in ['before', 'after']]
            lines.append(f"| {NAMES[case]} | {ARM_NAMES[arm]} | {span(a['turns'])} | {span(b['turns'])} | {span(b['prefinal'])} |")
    (OUT / 'table.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    for stage in ['ui', 'ui_arc']:
        dest = OUT / 'screens' / stage
        dest.mkdir(parents=True, exist_ok=True)
        for p in (QA / 'live' / stage).glob('*.png'):
            shutil.copy2(p, dest / p.name)
    with zipfile.ZipFile(OUT / 'evidence.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        archive_folders = {p for _, p in inputs} | {ROOT / 'power_candidate' / f'{c}_ammo_{s}' for c in CASES for s in [17, 43]}
        for folder in sorted(archive_folders):
            for name in ['result.json', 'source_hashes.json', 'policy.gd.txt', 'policy_parent.gd.txt', 'response_policy_parent.gd.txt', 'selective_policy_parent.gd.txt', 'out.log', 'err.log']:
                if (folder / name).exists():
                    z.write(folder / name, 'runs/' + str((folder / name).relative_to(ROOT)).replace('\\', '/'))
            if folder.parent.name=='power_candidate' and '_ammo_' in folder.name:
                for p in folder.glob('exit_*.json'):
                    z.write(p, 'runs/' + str(p.relative_to(ROOT)).replace('\\', '/'))
        for c in CASES:
            z.write(ROOT / f'states/{c}.json', f'starts/{c}.json')
        for root, version in [(control, 'before'), (candidate, 'after')]:
            for rel in c0:
                z.write(root / rel, f'source/{version}/{rel}')
            z.write(root / 'snapshot_manifest.json', f'source/{version}/manifest.json')
        z.writestr('live_manifest.json', json.dumps(live_hashes, indent=2))
        for rel in overlay:
            z.write(live / rel, 'live_overlay/' + rel)
        for p in QA.glob('*/*/*'):
            if p.is_file() and p.suffix in ['.json', '.log', '.txt']:
                z.write(p, 'verification/' + str(p.relative_to(QA)).replace('\\', '/'))
        # Preserve the first candidate's JSON-version failure separately from combat outcomes.
        for p in (ROOT / 'counter_candidate').glob('*/*'):
            if p.is_file() and p.name in ['result.json', 'source_hashes.json', 'out.log', 'err.log']:
                z.write(p, 'rejected_candidate/' + str(p.relative_to(ROOT / 'counter_candidate')).replace('\\', '/'))
        failed = ROOT / 'counter_candidate/mid_single_r3_keep_17/continuation.json'
        z.writestr('regression/actual_v2_regular_shop.json', json.dumps(read(failed), ensure_ascii=False, separators=(',', ':')))
        for name in ['response_purchase_journey', 'counter_stock_rules', 'late_response_ui', 'late_response_selective', 'late_response_journey', 'ammo_growth_journey']:
            z.write(live / f'tests/{name}.gd', f'tests/{name}.gd')
        for name in ['run_counter_stock.ps1', 'report_counter_choices.py', 'run_ammo_growth_journey.ps1', 'run_ammo_growth_journey_batch.ps1', 'report_ammo_growth_journey.py']:
            z.write(REPO / 'tools' / name, 'tools/' + name)
        regression = REPO / 'qa_runtime/current_ui_checks/20261122_234050/shop_terminal_live_runner/qa_runtime/shop_terminal_live'
        for p in regression.glob('*.log'):
            z.write(p, 'verification/existing_shop/' + p.name)
    print(json.dumps({k: result[k] for k in ['audit_errors', 'runs', 'battles', 'fresh_runs', 'reused_runs', 'functional_checks', 'runtime_differences']}, ensure_ascii=False))
    print('\n'.join(lines))
    print('LIVE OVERLAY', list(overlay))
    if errors:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
