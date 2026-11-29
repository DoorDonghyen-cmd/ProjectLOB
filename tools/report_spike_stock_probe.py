"""Read actual paid Spike journeys and same-shot Godot interventions; no combat model."""
from pathlib import Path
from collections import defaultdict, Counter
import hashlib
import json
import zipfile
from report_ammo_growth_journey import read, summarize, aggregate

REPO = Path(__file__).resolve().parents[1]
ROOT = REPO / 'qa_runtime/ammo_growth_spike_stock_20261123'
JOURNEYS = REPO / 'qa_runtime/ammo_growth_journey_20261122'
OUT = REPO / 'docs/qa/reports/spike_stock_value_2026-11-23'
FROZEN = ROOT / 'frozen_project'
ARMS = ['keep', 'parts', 'mixed', 'ammo']
ARM_NAMES = dict(keep='유지', parts='파츠 교체', mixed='한 발', ammo='두 발')


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def canonical(d):
    return {k.replace('\\', '/'): v for k, v in d.items()}


def span(xs):
    return f'{min(xs):g}' if min(xs) == max(xs) else f'{min(xs):g}~{max(xs):g}'


def killed(sample):
    return sum(e['hp'] > 0 and sample['after'][i]['hp'] <= 0 for i, e in enumerate(sample['before']))


def damage(sample):
    # Initial enemy indices only: new deployments are not counted as negative damage.
    return sum(max(0, e['hp'] - sample['after'][i]['hp']) for i, e in enumerate(sample['before']))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    errors, rows, inputs, replays = [], [], [], []
    runtime = read(FROZEN / 'snapshot_manifest.json')['files']
    previous = read(REPO / 'qa_runtime/ammo_growth_shared_decisions_20261123/frozen_project/snapshot_manifest.json')['files']
    if runtime != previous:
        errors.append('Runtime changed since the shared-policy comparison')
    prefix_folder = ROOT / 'prefix_earned'
    prefix = read(prefix_folder / 'result.json')
    prefix_ledger = summarize(prefix_folder)
    if not prefix.get('prefix_reached') or prefix['failures'] or prefix_ledger['ledger_residual'] or prefix_ledger['ledger_chain_errors']:
        errors.append('Natural alternate prefix failed validation/ledger')
    alt = read(ROOT / 'alternate.json')
    if prefix['end']['deck'] != alt['combat']['deck'] or prefix['end']['credits'] != alt['campaign']['credits']:
        errors.append('Alternate checkpoint differs from earned prefix')
    probes = defaultdict(Counter)
    probe_shots = 0
    for case in ['main', 'alternate']:
        for arm in ARMS:
            for seed in [17, 43]:
                reused = case == 'main' and arm in ['keep', 'parts']
                folder = JOURNEYS / f'shared_validated/mid_amplifier_r3_{arm}_{seed}' if reused else ROOT / f'diagnosis_v2/{case}_{arm}_{seed}'
                inputs.append((folder, reused))
                d = read(folder / 'result.json')
                r = summarize(folder)
                r.update(case=case, reused=reused, counter_transactions=[t for t in d['transactions'] if t['action'].startswith('counter_')],
                         regions={str(k): aggregate([b for b in d['battles'] if b['display_region'] == k]) for k in [4, 5, 6]})
                rows.append(r)
                if r['failures'] or r['ledger_residual'] or r['ledger_chain_errors']:
                    errors.append('Functional/ledger failure ' + str(folder))
                if canonical(read(folder / 'source_hashes.json')) != runtime:
                    errors.append('Source drift ' + str(folder))
                if d.get('decision_mode') != 'both':
                    errors.append('Shared decisions not selected ' + str(folder))
                count = sum(t['action'] == 'counter_ammo' for t in d['transactions'])
                if count != (1 if arm == 'mixed' else 2 if arm == 'ammo' else 0):
                    errors.append('Purchase count ' + str(folder))
                if case == 'main' and not reused:
                    old = read(JOURNEYS / f'shared_validated/mid_amplifier_r3_{arm}_{seed}/result.json')
                    exact = {k: d[k] == old[k] for k in ['start', 'end', 'battles', 'transactions', 'audits', 'route', 'draw_seeds', 'milestones', 'cooling_changes', 'response_stats']}
                    replays.append(dict(run=folder.name, exact=exact))
                    if not all(exact.values()): errors.append('Instrumented main replay changed actual inputs/results ' + str(folder))
                for p in d.get('shot_probes', []):
                    probe_shots += 1
                    if len(p['samples']) != 8: errors.append('Incomplete single-shot factorial ' + str(folder))
                    for a, b in [(0, 1), (2, 3), (4, 5), (6, 7)]:
                        x, y = [next(s for s in p['samples'] if s['mask'] == mask) for mask in [a, b]]
                        stats = probes[(case, p['id'], a)]
                        stats['shots'] += 1
                        stats['more_damage'] += damage(y) > damage(x)
                        stats['more_kills'] += killed(y) > killed(x)
                        stats['extra_damage'] += damage(y) - damage(x)
                        if p['id'] == 'arc_g1':
                            stats['no_arc_target'] += not any(e['kind'] == 'arc' for s in y['results'] for e in s.get('secondary', []))
    for case in ['main', 'alternate']:
        for seed in [17, 43]:
            pair = [r for r in rows if r['case'] == case and int(r['shuffle']) == seed]
            for key in ['start', 'route', 'draw_seeds']:
                if any(r[key] != pair[0][key] for r in pair): errors.append(f'Matched {key} differs {case}/{seed}')
    groups = []
    for case in ['main', 'alternate']:
        for arm in ARMS:
            matched = [r for r in rows if r['case'] == case and r['arm'] == arm]
            groups.append(dict(case=case, arm=arm, completed=sum(r['completed'] for r in matched),
                               turns=[r['late']['turns'] for r in matched], shots=[r['late']['shots'] for r in matched],
                               prefinal=[r['before_final']['credits'] for r in matched if r['before_final']]))
    fresh = [r for r in rows if not r['reused']]
    result = dict(audit_errors=errors, rows=rows, groups=groups, replays=replays,
                  matched_runs=len(rows), matched_battles=sum(r['overall']['battles'] for r in rows),
                  fresh_runs=len(fresh), fresh_battles=sum(r['overall']['battles'] for r in fresh),
                  fresh_checks=sum(r['checks'] for r in fresh), reused_runs=len(rows)-len(fresh),
                  prefix_battles=len(prefix['battles']), prefix_checks=prefix['checks'], prefix=prefix_ledger,
                  single_shot_moments=probe_shots, single_shot_commands=probe_shots*8,
                  growth_probes=[dict(case=k[0], id=k[1], removed_parts_mask=k[2], **v) for k, v in probes.items()],
                  runtime_changes=[], runtime_files=len(runtime),
                  scope='Two acquired Spike decks, each matched internally. Growth-base/part masks isolate marginal growth at recorded states; they do not represent complete shop exchanges or natural builds.')
    (OUT / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    lines = ['| 저장 | 선택 | 후반 발수 | 후반 적 행동 | 최종전 직전 Cr |', '|---|---|---:|---:|---:|']
    for g in groups:
        lines.append(f'| {"기존 완성 덱" if g["case"] == "main" else "새 획득 덱"} | {ARM_NAMES[g["arm"]]} | {span(g["shots"])} | {span(g["turns"])} | {span(g["prefinal"])} |')
    (OUT / 'table.md').write_text('\n'.join(lines)+'\n', encoding='utf-8')
    with zipfile.ZipFile(OUT / 'evidence.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for folder, reused in inputs + [(prefix_folder, False)]:
            tag = ('reused/' if reused else 'fresh/') + folder.name
            for p in folder.iterdir():
                if p.is_file() and (p.name in ['result.json', 'source_hashes.json', 'out.log', 'err.log', 'continuation.json'] or p.name.endswith('.gd.txt')):
                    z.write(p, tag + '/' + p.name)
            d = read(folder / 'result.json')
            for b in d['battles']:
                if b['kind'] != 'boss': continue
                for side in ['entry', 'exit']:
                    p = folder / f'{side}_{int(b["raw_region"])}_{int(b["before"]["floor"])}_{int(b["before"]["node"])}.json'
                    if p.exists(): z.write(p, tag + '/' + p.name)
        for p in (ROOT / 'diagnosis').rglob('*'):
            if p.is_file() and p.suffix in ['.txt', '.log', '.json']: z.write(p, 'rejected_assertion/' + p.relative_to(ROOT / 'diagnosis').as_posix())
        for rel in runtime: z.write(FROZEN / rel, 'source/' + rel)
        for p in (FROZEN / 'tests').glob('*.gd'): z.write(p, 'source/tests/' + p.name)
        for rel in ['snapshot_manifest.json', 'project.godot']: z.write(FROZEN / rel, 'source/' + rel)
        for case in ['fresh_amplifier_r1', 'mid_amplifier_r3']: z.write(JOURNEYS / f'states/{case}.json', f'starts/{case}.json')
        z.write(ROOT / 'alternate.json', 'starts/alternate.json')
        for p in (ROOT / 'parse').glob('*.log'): z.write(p, 'verification/' + p.name)
        for name in ['run_spike_response_probe.ps1', 'report_spike_stock_probe.py', 'report_ammo_growth_journey.py', 'freeze_ammo_growth_study.py']:
            z.write(REPO / 'tools' / name, 'tools/' + name)
    print(json.dumps({k: result[k] for k in ['audit_errors', 'matched_runs', 'matched_battles', 'fresh_runs', 'fresh_battles', 'fresh_checks', 'prefix_battles', 'prefix_checks', 'single_shot_moments', 'single_shot_commands']}, ensure_ascii=False))
    print('\n'.join(lines))
    if errors: raise SystemExit(1)


if __name__ == '__main__':
    main()
