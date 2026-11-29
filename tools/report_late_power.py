"""Audit factorial diagnoses and same-save Godot continuations, no Python combat model."""
from pathlib import Path
import difflib
import hashlib
import json
import shutil
import zipfile
from report_ammo_growth_journey import read, summarize, aggregate

REPO = Path(__file__).resolve().parents[1]
JOURNEYS = REPO / 'qa_runtime/ammo_growth_journey_20261122'
QA = REPO / 'qa_runtime/ammo_growth_power_20261122'
OUT = REPO / 'docs/qa/reports/late_power_2026-11-22'
LABELS = ['response_release', 'power_candidate']
CASES = ['mid_single_r3', 'mid_amplifier_r3', 'mid_deadbolt_r3']
NAMES = dict(zip(CASES, ['리벳', '스파이크', '데드볼트']))


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def normalized(h):
    return {k.replace('\\', '/'): v for k, v in h.items()}


def span(values):
    lo, hi = round(min(values), 1), round(max(values), 1)
    return f'{lo:g}' if lo == hi else f'{lo:g}~{hi:g}'


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    errors, cohorts, files, hashes, policy, groups = [], {}, {}, {}, {}, []
    for label in LABELS:
        files[label] = sorted(p.parent for p in (JOURNEYS / label).glob('*/result.json'))
        rows = [summarize(p) for p in files[label]]
        cohorts[label] = rows
        if len(rows) != 18:
            errors.append(f'{label}: expected18')
        manifests = [normalized(read(p / 'source_hashes.json')) for p in files[label]]
        hashes[label] = manifests[0]
        if any(m != manifests[0] for m in manifests):
            errors.append(label + ': runtime drift')
        policy[label] = {n: sorted({sha(p / n) for p in files[label]}) for n in
                         ['policy.gd.txt', 'response_policy_parent.gd.txt', 'policy_parent.gd.txt']}
        if any(len(v) != 1 for v in policy[label].values()):
            errors.append(label + ': policy drift')
        for r in rows:
            if not r['completed'] or r['failures'] or r['ledger_residual'] or r['ledger_chain_errors']:
                errors.append(label + ': result/ledger ' + r['run'])
        for case in CASES:
            for arm in ['keep', 'parts', 'ammo']:
                pair = [r for r in rows if r['case'] == case and r['arm'] == arm]
                groups.append(dict(cohort=label, case=case, arm=arm,
                                   prefinal=[r['before_final']['credits'] for r in pair],
                                   turns=[r['late']['turns'] for r in pair], shots=[r['late']['shots'] for r in pair],
                                   excess=sum(r['late']['primary_excess'] for r in pair),
                                   delivered=sum(r['late']['delivered'] for r in pair),
                                   relay=sum(r['late']['relay_damage'] for r in pair),
                                   excess_ratio=[r['late']['primary_excess_ratio'] for r in pair]))
    if policy[LABELS[0]] != policy[LABELS[1]]:
        errors.append('Policy differs across before/after')
    for case in CASES:
        for seed in [17, 43]:
            paired = [r for rs in cohorts.values() for r in rs if r['case'] == case and int(r['shuffle']) == seed]
            if len(paired) != 6:
                errors.append(f'Incomplete {case}/{seed}')
            for key in ['start', 'route', 'draw_seeds']:
                if any(r[key] != paired[0][key] for r in paired):
                    errors.append(f'{case}/{seed} {key} differs')
    diagnostic = read(QA / 'diagnostic/baseline/diagnostic.json')
    if diagnostic['failures'] or len(diagnostic['outcomes']) != 144:
        errors.append('Factorial diagnosis failure/incomplete')
    diagnoses = []
    for gun in ['single', 'amplifier', 'deadbolt']:
        for mask in range(8):
            observed = [o for o in diagnostic['outcomes'] if o['gun'] == gun and o['mask'] == mask]
            diagnoses.append(dict(gun=gun, mask=mask, observed=len(observed), won=sum(o['won'] for o in observed),
                                  metrics=aggregate([o['battle'] for o in observed])))
    forks = {}
    for label, source in [('before', REPO / 'qa_runtime/ammo_growth_response_20261122/forks/forks.json'),
                          ('after', QA / 'forks/live/forks.json')]:
        d = read(source)
        if d['failures'] or len(d['observations']) != 18:
            errors.append('Final shop forks ' + label)
        forks[label] = []
        for o in d['observations']:
            r = o['result']
            cursor = o['start']['credits']
            for tx in r['transactions']:
                if cursor != tx['before']:
                    errors.append('Final fork ledger ' + label)
                cursor = tx['after']
            if cursor != r['end']['credits'] or not r['completed']:
                errors.append('Final fork completion/balance ' + label)
            forks[label].append(dict(gun=o['gun'], shuffle=o['shuffle'], arm=o['choice'], start=o['start'],
                                      completed=r['completed'], prefinal=r['milestones']['before_final']['credits'],
                                      metrics=aggregate(r['battles']), draw_seeds=o['draw_seeds'],
                                      battles=[dict(floor=b['before']['floor'], shots=b['shots'], turns=b['turns']) for b in r['battles']]))
    for o in forks['before']:
        other = next(r for r in forks['after'] if (r['gun'], r['shuffle'], r['arm']) == (o['gun'], o['shuffle'], o['arm']))
        if o['start'] != other['start'] or o['draw_seeds'] != other['draw_seeds']:
            errors.append('Final fork starting state/draw mismatch')
    before = QA / 'frozen_project'
    after = REPO / 'qa_runtime/ammo_growth_power_candidate_20261122/frozen_project'
    before_hashes = read(before / 'snapshot_manifest.json')['files']
    after_hashes = read(after / 'snapshot_manifest.json')['files']
    if hashes['power_candidate'] != after_hashes:
        errors.append('Candidate snapshot differs from actual runs')
    if normalized(read(QA / 'diagnostic/baseline/source_hashes.json')) != before_hashes:
        errors.append('Diagnostic snapshot drift')
    diff = {}
    for k in before_hashes:
        if before_hashes[k] != after_hashes[k]:
            diff[k] = '\n'.join(difflib.unified_diff((before / k).read_text(encoding='utf-8-sig').splitlines(),
                                                    (after / k).read_text(encoding='utf-8-sig').splitlines(),
                                                    fromfile='before/' + k, tofile='after/' + k, n=2))
    # Every changed balance rule is isolated to damage_engines; the other five
    # inspected diffs are concurrent player-copy changes, archived verbatim.
    live = REPO / '새-게임-프로젝트'
    live_manifest = {k: sha(live / k) for k in after_hashes}
    overlay = {k: dict(frozen=v, live=live_manifest[k]) for k, v in after_hashes.items() if live_manifest[k] != v}
    if live_manifest['redesign/damage_engines.gd'] != after_hashes['redesign/damage_engines.gd']:
        errors.append('Live engine differs from verified candidate')
    result = dict(audit_errors=errors, cohorts=cohorts, groups=groups, diagnostic=diagnoses, forks=forks,
                  runs=sum(map(len, cohorts.values())), battles=sum(r['overall']['battles'] for rs in cohorts.values() for r in rs),
                  functional_checks=sum(r['checks'] for rs in cohorts.values() for r in rs),
                  diagnostic_checks=diagnostic['checks'], diagnosis_battles=len(diagnostic['outcomes']),
                  runtime_diff=diff, live_overlay=overlay, policies=policy)
    (OUT / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    lines = ['| 총기 | 운용 | 변경 전 Cr | 변경 후 Cr | 전→후 행동 | 전→후 초과 피해 비율 |',
             '|---|---|---:|---:|---:|---:|']
    for case in CASES:
        for arm in ['keep', 'parts', 'ammo']:
            pair = [next(g for g in groups if g['case'] == case and g['arm'] == arm and g['cohort'] == l) for l in LABELS]
            a, b = pair
            line = f"| {NAMES[case]} | {dict(keep='유지',parts='파츠 교체',ammo='대응탄 구매')[arm]} | {span(a['prefinal'])} | {span(b['prefinal'])} | {span(a['turns'])} → {span(b['turns'])} | {span([100*x for x in a['excess_ratio']])}% → {span([100*x for x in b['excess_ratio']])}% |"
            lines.append(line)
    (OUT / 'table.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    screen_dir = OUT / 'screens'
    screen_dir.mkdir(exist_ok=True)
    for p in (QA / 'ui/live_v4').glob('*.png'):
        shutil.copy2(p, screen_dir / p.name)
    with zipfile.ZipFile(OUT / 'evidence.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for label in LABELS:
            for folder in files[label]:
                for name in ['result.json', 'source_hashes.json', 'policy.gd.txt', 'policy_parent.gd.txt', 'response_policy_parent.gd.txt', 'out.log', 'err.log']:
                    z.write(folder / name, f'runs/{label}/{folder.name}/{name}')
        for case in CASES:
            z.write(JOURNEYS / f'states/{case}.json', f'starts/{case}.json')
        for root, label in [(before, 'before'), (after, 'after')]:
            for rel in before_hashes:
                z.write(root / rel, f'source/{label}/{rel}')
            z.write(root / 'snapshot_manifest.json', f'source/{label}/manifest.json')
        z.writestr('live_manifest.json', json.dumps(live_manifest, indent=2))
        for rel in overlay:
            z.write(live / rel, 'live_overlay/' + rel)
        for folder in [QA / 'diagnostic/baseline', QA / 'rules/candidate', QA / 'rules/candidate_v2', QA / 'rules/live', QA / 'ui/live', QA / 'ui/live_v2', QA / 'ui/live_v3', QA / 'ui/live_v4']:
            for f in folder.glob('*'):
                if f.is_file() and f.suffix in ['.json', '.log', '.txt']:
                    z.write(f, 'verification/' + str(f.relative_to(QA)).replace('\\', '/'))
        for label, folder in [('before', REPO / 'qa_runtime/ammo_growth_response_20261122/forks'), ('after', QA / 'forks/live')]:
            for f in folder.glob('*'):
                if f.is_file() and f.suffix in ['.json', '.log', '.txt']:
                    z.write(f, 'final_shop/' + label + '/' + f.name)
        unique_sources = sorted({o['source'] for o in diagnostic['outcomes']})
        for rel in unique_sources:
            path = Path(rel)
            z.write(path, 'diagnostic_inputs/' + str(path.relative_to(JOURNEYS)).replace('\\', '/'))
        for p in (REPO / 'qa_runtime/ammo_growth_20261122/pacing').glob('*/out.log'):
            if p.parent.name in ['ui', 'growth_rules']:
                z.write(p, 'verification/workshop/' + p.parent.name + '/out.log')
        hud = REPO / 'qa_runtime/combat_hud_20261031/prototype_20261101/ui'
        for f in hud.glob('*.log'):
            z.write(f, 'verification/existing_hud/' + f.name)
        for name in ['run_late_power.ps1', 'report_late_power.py', 'run_ammo_growth_journey.ps1', 'run_ammo_growth_journey_batch.ps1', 'report_ammo_growth_journey.py']:
            z.write(REPO / 'tools' / name, 'tools/' + name)
        for name in ['late_power_diagnostic', 'late_power_rules', 'late_power_ui', 'late_response_forks', 'late_response_selective', 'late_response_journey', 'ammo_growth_journey']:
            z.write(live / f'tests/{name}.gd', f'tests/{name}.gd')
    print(json.dumps({k: result[k] for k in ['audit_errors', 'runs', 'battles', 'diagnosis_battles', 'functional_checks', 'diagnostic_checks']}, ensure_ascii=False))
    print('\n'.join(lines))
    print('LIVE OVERLAY', list(overlay))
    if errors:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
