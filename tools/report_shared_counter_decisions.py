"""Audit shared public cooling/investment policies using actual Godot journey receipts."""
from pathlib import Path
import hashlib
import json
import zipfile
from report_ammo_growth_journey import read, summarize, aggregate

REPO = Path(__file__).resolve().parents[1]
ROOT = REPO / 'qa_runtime/ammo_growth_journey_20261122'
STUDY = REPO / 'qa_runtime/ammo_growth_shared_decisions_20261123'
FROZEN = STUDY / 'frozen_project'
OUT = REPO / 'docs/qa/reports/shared_counter_decisions_2026-11-23'
CASES = ['mid_single_r3', 'mid_amplifier_r3']
ARMS = ['keep', 'parts', 'mixed', 'ammo']
SEEDS = [17, 43]
LABELS = dict(original='shared_control_validated', both='shared_validated')
NAMES = dict(mid_single_r3='리벳', mid_amplifier_r3='스파이크')
ARM_NAMES = dict(keep='유지', parts='파츠 교체', mixed='한 발', ammo='두 발')


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def normalized(d):
    return {k.replace('\\', '/'): v for k, v in d.items()}


def span(values):
    return f'{min(values):g}' if min(values) == max(values) else f'{min(values):g}~{max(values):g}'


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    errors, rows, inputs, historical, bridge, battle_comparisons = [], [], [], [], [], []
    runtime = read(FROZEN / 'snapshot_manifest.json')['files']
    previous_runtime = read(REPO / 'qa_runtime/ammo_growth_deadbolt_decision_20261123/frozen_project/snapshot_manifest.json')['files']
    if runtime != previous_runtime:
        errors.append('Production runtime changed since previous diagnosis')
    expected_policy_hashes = {p.name: sha(p) for p in (FROZEN / 'tests').glob('*.gd')}

    def load(folder, mode):
        inputs.append(folder)
        d = read(folder / 'result.json')
        r = summarize(folder)
        r.update(mode=mode, decision_policy_version=d.get('decision_policy_version'),
                 cooling_changes=d.get('cooling_changes', []), response_stats=d.get('response_stats', {}),
                 counter_transactions=[t for t in d['transactions'] if t['action'].startswith('counter_')],
                 regions={str(n): aggregate([b for b in d['battles'] if b['display_region'] == n]) for n in [4, 5, 6]},
                 investment=[dict(region=a['region'], floor=a['floor'], reserve=a['reserve'], before=a['before'],
                                  after=a['after'], choices=a['choices']) for a in d['audits'] if a['kind'] == 'workshop'])
        if r['failures'] or r['ledger_residual'] or r['ledger_chain_errors']:
            errors.append('Functional/ledger failure: ' + str(folder))
        if normalized(read(folder / 'source_hashes.json')) != runtime:
            errors.append('Runtime drift: ' + str(folder))
        if d.get('decision_mode') != mode or d.get('decision_policy_version') != 1:
            errors.append('Decision mode/version: ' + str(folder))
        for name, source in [('policy.gd.txt', 'response_purchase_journey.gd'), ('policy_parent.gd.txt', 'ammo_growth_journey.gd'),
                             ('response_policy_parent.gd.txt', 'late_response_journey.gd'), ('selective_policy_parent.gd.txt', 'late_response_selective.gd')]:
            if sha(folder / name) != expected_policy_hashes[source]:
                errors.append('Policy drift: ' + str(folder / name))
        for a in r['investment']:
            expected = 0 if a['region'] >= (5 if mode == 'both' else 6) else 12
            if a['reserve'] != expected:
                errors.append('Investment reserve differs: ' + str(folder))
        return d, r

    for mode, label in LABELS.items():
        for case in CASES:
            for arm in ARMS:
                for seed in SEEDS:
                    folder = ROOT / label / f'{case}_{arm}_{seed}'
                    d, r = load(folder, mode)
                    rows.append(r)
                    purchases = [t for t in r['counter_transactions'] if t['action'] == 'counter_ammo']
                    expected = 1 if arm == 'mixed' else 2 if arm == 'ammo' else 0
                    if len(purchases) != expected:
                        errors.append('Response purchase count: ' + str(folder))
                    if mode == 'original':
                        old = read(ROOT / f'counter_release/{case}_{arm}_{seed}/result.json')
                        exact = {k: old[k] == d[k] for k in old}
                        historical.append(dict(run=folder.name, exact_fields=exact))
                        if not all(exact.values()):
                            errors.append('Historical replay changed: ' + str(folder))
    for case in CASES:
        for seed in SEEDS:
            matched = [r for r in rows if r['case'] == case and int(r['shuffle']) == seed]
            for key in ['start', 'route', 'draw_seeds']:
                if any(r[key] != matched[0][key] for r in matched):
                    errors.append(f'Matched {key}: {case}/{seed}')
            for arm in ARMS:
                old, new = [read(ROOT / label / f'{case}_{arm}_{seed}/result.json') for label in LABELS.values()]
                if len(old['battles']) != len(new['battles']):
                    # Legal losses are reported as outcomes, not silently coerced into matching runs.
                    continue
                for a, b in zip(old['battles'], new['battles']):
                    battle_comparisons.append(dict(case=case, arm=arm, seed=seed, region=b['display_region'], floor=b['before']['floor'],
                                                   old={k: a[k] for k in ['shots', 'turns', 'counts']}, new={k: b[k] for k in ['shots', 'turns', 'counts']},
                                                   old_stars=a['growth_start']['part_stars'], new_stars=b['growth_start']['part_stars']))
    for arm in ['mixed', 'ammo']:
        for seed in SEEDS:
            folder = ROOT / f'shared_deadbolt_validated/mid_deadbolt_r3_{arm}_{seed}'
            d, r = load(folder, 'both')
            old = read(ROOT / f'deadbolt_both/mid_deadbolt_r3_{arm}_{seed}/result.json')
            # Preview-purity assertions increased; game inputs/results/transactions must match.
            exact = {k: d[k] == old[k] for k in old if k != 'checks'}
            bridge.append(dict(row=r, exact_fields=exact))
            if not all(exact.values()):
                errors.append('Deadbolt shared-policy bridge: ' + str(folder))
    groups = []
    for case in CASES:
        for arm in ARMS:
            old, new = [[r for r in rows if r['mode'] == mode and r['case'] == case and r['arm'] == arm] for mode in LABELS]
            groups.append(dict(case=case, arm=arm, completed=sum(r['completed'] for r in new),
                               old_turns=[r['late']['turns'] for r in old], turns=[r['late']['turns'] for r in new],
                               shots=[r['late']['shots'] for r in new], prefinal=[r['before_final']['credits'] for r in new if r['before_final']],
                               forced=[r['late']['forced'] for r in new]))
    live = REPO / '새-게임-프로젝트'
    live_overlay = {k: dict(frozen=v, live=sha(live / k)) for k, v in runtime.items() if sha(live / k) != v}
    rejected_labels = ['shared_decisions_control', 'shared_decisions', 'shared_deadbolt']
    rejected_launches = sum(len(read(ROOT / label / 'batch_summary.json')) for label in rejected_labels)
    result = dict(audit_errors=errors, runs=len(rows), battles=sum(r['overall']['battles'] for r in rows),
                  completed=sum(r['completed'] for r in rows), functional_checks=sum(r['checks'] for r in rows),
                  bridge_runs=len(bridge), bridge_battles=sum(b['row']['overall']['battles'] for b in bridge),
                  bridge_checks=sum(b['row']['checks'] for b in bridge), bridge=bridge, historical_replays=historical,
                  rows=rows, groups=groups, battle_comparisons=battle_comparisons,
                  runtime_files=len(runtime), runtime_changes=[], live_overlay=live_overlay,
                  rejected_launches=rejected_launches,
                  scope='Two actual mid-run saves; paired draw streams17/43, four paid strategies, original/shared public decisions. Four Deadbolt continuations validate the common default.')
    (OUT / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    lines = ['| 총기 | 선택 | 기존 행동 | 공통 기준 행동 | 발수 | 최종전 직전 Cr |', '|---|---|---:|---:|---:|---:|']
    for g in groups:
        lines.append(f'| {NAMES[g["case"]]} | {ARM_NAMES[g["arm"]]} | {span(g["old_turns"])} | {span(g["turns"])} | {span(g["shots"])} | {span(g["prefinal"])} |')
    (OUT / 'table.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    # Full Godot result traces, transactions and replay starts; selected checkpoints avoid duplicating cumulative history at every floor.
    with zipfile.ZipFile(OUT / 'evidence.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for folder in inputs:
            for p in folder.iterdir():
                if not p.is_file():
                    continue
                if p.name in ['result.json', 'source_hashes.json', 'out.log', 'err.log', 'continuation.json'] or p.name.endswith('.gd.txt'):
                    z.write(p, 'runs/' + p.relative_to(ROOT).as_posix())
            # Preserve every region's actual boss entry/exit for growth/tool timing.
            d = read(folder / 'result.json')
            for b in d['battles']:
                if b['kind'] != 'boss':
                    continue
                for prefix in ['entry', 'exit']:
                    p = folder / f'{prefix}_{int(b["raw_region"])}_{int(b["before"]["floor"])}_{int(b["before"]["node"])}.json'
                    if p.exists():
                        z.write(p, 'runs/' + p.relative_to(ROOT).as_posix())
        for case in CASES + ['mid_deadbolt_r3']:
            z.write(ROOT / f'states/{case}.json', f'starts/{case}.json')
        for rel in runtime:
            z.write(FROZEN / rel, 'source/' + rel)
        for p in (FROZEN / 'tests').glob('*.gd'):
            z.write(p, 'source/tests/' + p.name)
        for name in ['snapshot_manifest.json', 'project.godot']:
            z.write(FROZEN / name, 'source/' + name)
        for p in STUDY.glob('*'):
            if p.is_file():
                z.write(p, 'qa_source_correction/' + p.name)
        for label in ['shared_decisions_control', 'shared_decisions', 'shared_deadbolt']:
            for p in (ROOT / label).rglob('*'):
                if p.is_file() and p.suffix in ['.log', '.txt', '.json']:
                    z.write(p, 'rejected_before_combat/' + p.relative_to(ROOT).as_posix())
        for name in ['run_ammo_growth_journey.ps1', 'run_ammo_growth_journey_batch.ps1', 'freeze_ammo_growth_study.py',
                     'report_ammo_growth_journey.py', 'report_shared_counter_decisions.py']:
            z.write(REPO / 'tools' / name, 'tools/' + name)
    print(json.dumps({k: result[k] for k in ['audit_errors', 'runs', 'battles', 'completed', 'functional_checks', 'bridge_runs', 'bridge_battles', 'bridge_checks']}, ensure_ascii=False))
    print('\n'.join(lines))
    if errors:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
