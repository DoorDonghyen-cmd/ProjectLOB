"""Audit actual-save late response comparisons; all combat comes from Godot."""
from pathlib import Path
import collections
import hashlib
import json
import shutil
import zipfile
from report_ammo_growth_journey import read, summarize, aggregate

REPO = Path(__file__).resolve().parents[1]
ROOT = REPO / 'qa_runtime/ammo_growth_journey_20261122'
QA = REPO / 'qa_runtime/ammo_growth_response_20261122'
OUT = REPO / 'docs/qa/reports/late_response_2026-11-22'
LIVE = REPO / '새-게임-프로젝트'
ARMS = ['keep', 'parts', 'ammo']
LABELS = ['response_control', 'response_release']
NAMES = {'mid_single_r3': '리벳', 'mid_amplifier_r3': '스파이크', 'mid_deadbolt_r3': '데드볼트'}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def norm(hashes):
    return {k.replace('\\', '/'): v for k, v in hashes.items()}


def ledger(start, transactions, end):
    cursor = start
    errors = []
    for i, tx in enumerate(transactions):
        if tx['before'] != cursor:
            errors.append(i)
        cursor = tx['after']
    if cursor != end:
        errors.append('end')
    return errors


def span(values, digits=1):
    values = [round(v, digits) for v in values]
    lo, hi = min(values), max(values)
    return f'{lo:g}' if lo == hi else f'{lo:g}–{hi:g}'


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    errors, cohorts, manifests, policies, groups, benefits = [], {}, {}, {}, [], []
    folders = {}
    for label in LABELS:
        folders[label] = sorted(p.parent for p in (ROOT / label).glob('*/result.json'))
        rows = [summarize(f) for f in folders[label]]
        cohorts[label] = rows
        if len(rows) != 18:
            errors.append(f'{label}: expected 18 runs')
        hashes = [norm(read(f / 'source_hashes.json')) for f in folders[label]]
        manifests[label] = hashes[0]
        if any(h != hashes[0] for h in hashes):
            errors.append(label + ': runtime mismatch')
        policies[label] = {name: sorted(set(sha(f / name) for f in folders[label]))
                           for name in ['policy.gd.txt', 'response_policy_parent.gd.txt', 'policy_parent.gd.txt']}
        if any(len(h) != 1 for h in policies[label].values()):
            errors.append(label + ': policy mismatch')
        for row, folder in zip(rows, folders[label]):
            d = read(folder / 'result.json')
            row['late_choices'] = [a for a in d['audits'] if a['kind'] == 'late_choice']
            row['regions'] = {str(r): aggregate([b for b in d['battles'] if b['display_region'] == r])
                              for r in [4, 5, 6]}
            if row['failures'] or row['ledger_residual'] or row['ledger_chain_errors'] or not row['completed']:
                errors.append(label + ': result/ledger failure ' + row['run'])
        for case in NAMES:
            for arm in ARMS:
                pair = [r for r in rows if r['case'] == case and r['arm'] == arm]
                groups.append(dict(cohort=label, case=case, arm=arm, completed=sum(r['completed'] for r in pair),
                                   prefinal=[r['before_final']['credits'] for r in pair],
                                   turns=[r['late']['turns'] for r in pair], shots=[r['late']['shots'] for r in pair],
                                   excess=[r['late']['primary_excess_ratio'] for r in pair]))
    if policies[LABELS[0]] != policies[LABELS[1]]:
        errors.append('Policy differs across versions')
    for case in NAMES:
        for seed in [17, 43]:
            group = [r for rows in cohorts.values() for r in rows if r['case'] == case and int(r['shuffle']) == seed]
            if len(group) != 6:
                errors.append(f'Incomplete paired group {case}/{seed}')
            for key in ['start', 'route', 'draw_seeds']:
                if any(r[key] != group[0][key] for r in group):
                    errors.append(f'{case}/{seed}: {key} differs')
            keep = read(ROOT / 'response_release' / f'{case}_keep_{seed}' / 'result.json')
            for arm in ['parts', 'ammo']:
                alt = read(ROOT / 'response_release' / f'{case}_{arm}_{seed}' / 'result.json')
                reference = {int(b['before']['node']): b for b in keep['battles']}
                for battle in alt['battles']:
                    if battle['display_region'] < 4:
                        continue
                    before = reference[int(battle['before']['node'])]
                    benefits.append(dict(case=case, shuffle=seed, arm=arm, region=battle['display_region'],
                                         floor=battle['before']['floor'], kind=battle['kind'],
                                         shots=[before['shots'], battle['shots']], turns=[before['turns'], battle['turns']]))

    forks = read(QA / 'forks/forks.json')
    observations = forks['observations']
    if forks['failures'] or len(observations) != 18:
        errors.append('Single-shop fork failure')
    fork_rows = []
    for o in observations:
        r = o['result']
        issue = ledger(o['start']['credits'], r['transactions'], r['end']['credits'])
        if issue or not r['completed']:
            errors.append(f"Fork ledger/completion {o['gun']}/{o['shuffle']}/{o['choice']}")
        fork_rows.append(dict(gun=o['gun'], shuffle=o['shuffle'], arm=o['choice'], source=o['source'], start=o['start'],
                              prefinal=r['milestones']['before_final']['credits'], end=r['end']['credits'],
                              completed=r['completed'], aggregate=aggregate(r['battles']),
                              battles=[dict(floor=b['before']['floor'], kind=b['kind'], shots=b['shots'], turns=b['turns'],
                                            metrics=b['growth_metrics']) for b in r['battles']],
                              transactions=r['transactions'], ledger_errors=issue))
    for gun in ['single', 'amplifier', 'deadbolt']:
        for seed in [17, 43]:
            trio = [o for o in observations if o['gun'] == gun and o['shuffle'] == seed]
            for key in ['start', 'source', 'draw_seeds']:
                if any(o[key] != trio[0][key] for o in trio):
                    errors.append(f'Fork {gun}/{seed}: {key} differs')

    diffs = sorted(k for k in manifests[LABELS[0]] if manifests[LABELS[0]][k] != manifests[LABELS[1]][k])
    live_manifest = {k: sha(LIVE / k) for k in manifests['response_release']}
    overlay = {k: dict(frozen=v, live=live_manifest[k]) for k, v in manifests['response_release'].items()
               if live_manifest[k] != v}
    result = dict(audit_errors=errors, cohorts=cohorts, groups=groups, battle_comparisons=benefits,
                  checks=sum(r['checks'] for rows in cohorts.values() for r in rows),
                  runs=sum(map(len, cohorts.values())), battles=sum(r['overall']['battles'] for rows in cohorts.values() for r in rows),
                  runtime_files={k: len(v) for k, v in manifests.items()}, runtime_differences=diffs, policies=policies,
                  live_overlay=overlay, forks=dict(checks=forks['checks'], failures=forks['failures'], rows=fork_rows,
                  battles=sum(len(o['result']['battles']) for o in observations)))
    (OUT / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    lines = ['| 총기 | 후반 운용 | 최종전 직전 Cr | 4~6구역 발수 합계 | 행동 합계 | 직접 초과 피해 비율 |',
             '|---|---|---:|---:|---:|---:|']
    for g in groups:
        if g['cohort'] != 'response_release':
            continue
        arm = {'keep': '유지', 'parts': '파츠 교체', 'ammo': '대응탄 구매'}[g['arm']]
        lines.append(f"| {NAMES[g['case']]} | {arm} | {span(g['prefinal'])} | {span(g['shots'])} | {span(g['turns'])} | {span([100*x for x in g['excess']])}% |")
    (OUT / 'table.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    for stage in ['ui', 'ui_arc']:
        target = OUT / 'screens' / stage
        target.mkdir(parents=True, exist_ok=True)
        for image in (QA / stage).glob('*.png'):
            shutil.copy2(image, target / image.name)

    with zipfile.ZipFile(OUT / 'evidence.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for label in LABELS:
            for folder in folders[label]:
                for name in ['result.json', 'source_hashes.json', 'policy.gd.txt', 'policy_parent.gd.txt', 'response_policy_parent.gd.txt', 'out.log', 'err.log']:
                    z.write(folder / name, f'runs/{label}/{folder.name}/{name}')
        for case in NAMES:
            z.write(ROOT / f'states/{case}.json', f'starting_states/{case}.json')
        for version in ['v1', 'v2']:
            root = REPO / f'qa_runtime/ammo_growth_response_{version}_20261122'
            for rel in manifests['response_' + ('control' if version == 'v1' else 'release')]:
                z.write(root / 'frozen_project' / rel, f'study_{version}/{rel}')
            z.write(root / 'frozen_project/snapshot_manifest.json', f'study_{version}/snapshot_manifest.json')
            z.write(root / 'before_interrupt_fix/model.gd', f'before_interrupt_fix/{version}_model.gd')
        for rel in overlay:
            z.write(LIVE / rel, 'live_text_overlay/' + rel)
        z.writestr('live_manifest.json', json.dumps(live_manifest, indent=2))
        for stage in ['prepare_v1', 'prepare_v2', 'prepare_arc', 'rules', 'ui', 'ui_arc', 'forks']:
            for f in (QA / stage).glob('*'):
                if f.is_file() and f.suffix in ['.log', '.json']:
                    z.write(f, f'verification/{stage}/{f.name}')
        failed = ROOT / 'response_final/mid_amplifier_r3_ammo_17/continuation.json'
        z.writestr('interrupt_regression/actual_failed_victory.json', json.dumps(read(failed), ensure_ascii=False, separators=(',', ':')))
        for name in ['late_response_journey', 'late_response_selective', 'late_response_prepare', 'late_response_rules', 'late_response_ui', 'late_response_forks', 'ammo_growth_journey']:
            z.write(LIVE / f'tests/{name}.gd', f'tests/{name}.gd')
        for name in ['run_late_response.ps1', 'run_ammo_growth_journey.ps1', 'run_ammo_growth_journey_batch.ps1', 'report_late_response.py', 'report_ammo_growth_journey.py']:
            z.write(REPO / 'tools' / name, 'tools/' + name)
        hud = REPO / 'qa_runtime/combat_hud_20261031/prototype_20261101/ui'
        for f in hud.glob('*.log'):
            z.write(f, 'verification/existing_hud/' + f.name)
        for root in [REPO / 'qa_runtime/ammo_growth_20261122/pacing/growth_rules', REPO / 'qa_runtime/ammo_growth_20261122/pacing/ui']:
            for f in root.glob('*.log'):
                z.write(f, 'verification/workshop_' + root.name + '/' + f.name)
    print(json.dumps({k: result[k] for k in ['runs', 'battles', 'checks', 'runtime_files', 'runtime_differences', 'live_overlay', 'audit_errors']}, ensure_ascii=False))
    print('\n'.join(lines))
    if errors:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
