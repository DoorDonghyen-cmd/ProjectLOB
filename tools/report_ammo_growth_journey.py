"""Audit matched actual-save campaign continuations; no game simulation in Python."""
from pathlib import Path
import argparse
import collections
import hashlib
import json
import statistics
import zipfile

REPO = Path(__file__).resolve().parents[1]
ROOT = REPO / 'qa_runtime/ammo_growth_journey_20261122'

def read(p):
    return json.loads(p.read_text(encoding='utf-8-sig'))

def aggregate(battles):
    if not battles:
        return {}
    sums = {k: sum(b.get(k, 0) for b in battles) for k in ['shots', 'turns', 'recycles']}
    sums.update({k: sum(b.get('counts', {}).get(k, 0) for b in battles)
                 for k in ['cool', 'reload', 'supply', 'tool', 'forced']})
    sums.update({k: sum(b.get('growth_metrics', {}).get(k, 0) for b in battles)
                 for k in ['delivered', 'primary_excess', 'relay_damage', 'grown_fired', 'direct_samples']})
    return dict(sums, battles=len(battles), first_magazine=sum(b['first_magazine'] for b in battles),
                fast_clear=sum(b['fast_clear'] for b in battles),
                shots_mean=sums['shots']/len(battles), turns_mean=sums['turns']/len(battles),
                primary_excess_ratio=sums['primary_excess']/sums['delivered'] if sums['delivered'] else 0)

def summarize(folder):
    d = read(folder/'result.json')
    case = folder.name.rsplit('_', 2)[0]
    tx = d['transactions']
    spend = collections.Counter()
    income = collections.Counter()
    for t in tx:
        delta = t['after'] - t['before']
        (income if delta > 0 else spend)[t['action']] += abs(delta)
    residual = d['start']['credits'] + sum(income.values()) - sum(spend.values()) - d['end']['credits']
    cursor=d['start']['credits']
    chain_errors=[]
    for i,t in enumerate(tx):
        if t['before']!=cursor:chain_errors.append(i)
        cursor=t['after']
    if cursor!=d['end']['credits']:chain_errors.append('end')
    before_final = d['milestones'].get('before_final')
    workshops = [a for a in d['audits'] if a['kind'] == 'workshop']
    shops = [a for a in d['audits'] if a['kind'] == 'shop']
    blocked = collections.Counter(o['reason'] for a in shops for o in a['offers'] if not o['legal_policy'])
    late = [b for b in d['battles'] if b['display_region'] >= 4]
    final = next((b for b in d['battles'] if b['display_region']==6 and b['kind']=='boss'), None)
    return dict(run=folder.name, case=case, arm=d['arm'], shuffle=d['shuffle'], completed=d['completed'],
                failures=d['failures'], checks=d['checks'], start=d['start'], end=d['end'],
                before_final=before_final, spending={k:v for k,v in spend.items() if v}, income=dict(income),
                ledger_residual=residual, ledger_chain_errors=chain_errors, route=d['route'], draw_seeds=d['draw_seeds'],
                overall=aggregate(d['battles']), late=aggregate(late),
                final=({k: final[k] for k in ['shots','turns','counts','growth_metrics','minimum_distance','phase']} if final else None),
                workshop_rows=[dict(region=a['region'], floor=a['floor'], before=a['before']['credits'],
                                    after=a['after']['credits'], choices=a['choices'],
                                    remaining_ammo=len(a['remaining_ammo_options']),
                                    remaining_parts=len(a['remaining_part_options'])) for a in workshops],
                shop_blocked=dict(blocked), source=d['source'])

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--label', default='corrected_stream')
    p.add_argument('--out', default='docs/qa/reports/ammo_growth_journey_2026-11-22')
    p.add_argument('--archive', action='store_true')
    args = p.parse_args()
    cohort = ROOT/args.label
    out = REPO/args.out
    out.mkdir(parents=True, exist_ok=True)
    folders = sorted(p.parent for p in cohort.glob('*/result.json'))
    rows = [summarize(f) for f in folders]
    errors=[]
    hashes = [read(f/'source_hashes.json') for f in folders]
    if hashes and any(h!=hashes[0] for h in hashes): errors.append('Runtime differs across arms')
    policies = [hashlib.sha256((f/'policy.gd.txt').read_bytes()).hexdigest() for f in folders]
    if len(set(policies)) > 1: errors.append('Policy differs across primary arms')
    for r in rows:
        if r['ledger_residual'] != 0: errors.append('Wallet mismatch '+r['run'])
        if r['ledger_chain_errors']: errors.append('Wallet transaction chain mismatch '+r['run'])
        if r['failures']: errors.append('Functional failure '+r['run'])
    for case in sorted(set(r['case'] for r in rows)):
        for seed in [17,43]:
            group=[r for r in rows if r['case']==case and int(r['shuffle'])==seed]
            if len(group)!=4: errors.append(f'Incomplete matched group {case} {seed}'); continue
            if any(r['start']!=group[0]['start'] for r in group): errors.append('Start mismatch '+case)
            longest=max(group,key=lambda r:len(r['route']))
            for r in group:
                if r['route']!=longest['route'][:len(r['route'])]: errors.append('Route mismatch '+r['run'])
                if r['draw_seeds']!=longest['draw_seeds'][:len(r['draw_seeds'])]: errors.append('Draw seed mismatch '+r['run'])
    if len(rows)!=48:errors.append(f'Expected48 runs, got{len(rows)}')
    groups=[]
    for case in sorted(set(r['case'] for r in rows)):
        for arm in ['ammo','parts','mixed','keep']:
            pair=[r for r in rows if r['case']==case and r['arm']==arm]
            group=dict(case=case, arm=arm, completed=sum(r['completed'] for r in pair), observed=len(pair),
                       before_final=[r['before_final']['credits'] for r in pair if r['before_final']],
                       end=[r['end']['credits'] for r in pair],
                       shots=[r['late'].get('shots_mean') for r in pair if r['completed']],
                       turns=[r['late'].get('turns_mean') for r in pair if r['completed']],
                       final=[r['final'] for r in pair],
                       last_workshops=[r['workshop_rows'][-1] for r in pair if r['workshop_rows']])
            groups.append(group)
    payload=dict(label=args.label,runs=len(rows),checks=sum(r['checks'] for r in rows),audit_errors=errors,
                 runtime_files=len(hashes[0]) if hashes else 0,policy_sha256=policies[0] if policies else '',
                 groups=groups,rows=rows)
    (out/'summary.json').write_text(json.dumps(payload,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    lines=['| 실제 시작 저장 | 투자 | 완주 관측 | 최종전 직전 Cr | 후반 평균 발수 | 후반 평균 행동 |',
           '|---|---|---|---|---|---|']
    for g in groups:
        def val(xs):
            xs=[round(x,1) for x in xs]
            return '—' if not xs else f'{min(xs):g}' if min(xs)==max(xs) else f'{min(xs):g}–{max(xs):g}'
        lines.append(f"| {g['case']} | {g['arm']} | {g['completed']}/{g['observed']} | {val(g['before_final'])} | {val(g['shots'])} | {val(g['turns'])} |")
    (out/'table.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    supplemental=[]
    for label in ['coreaware','no_reserve']:
        for f in sorted((ROOT/label).glob('*/result.json')):
            row=summarize(f.parent)
            row['cohort']=label
            if read(f.parent/'source_hashes.json')!=hashes[0]:errors.append('Supplement runtime mismatch '+str(f))
            if row['failures'] or row['ledger_residual']!=0 or row['ledger_chain_errors']:errors.append('Supplement validation failure '+str(f))
            supplemental.append(row)
    diagnostics=[read(f) for f in sorted((ROOT/'diagnostic_rootcause_v2').glob('*/diagnostic.json'))]
    for diag in diagnostics:
        if diag['failures']:errors.append('Diagnostic replay mismatch '+diag['reference'])
    (out/'supplemental.json').write_text(json.dumps(dict(rows=supplemental,diagnostics=diagnostics),ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    payload['supplement_runs']=len(supplemental)
    payload['supplement_checks']=sum(r['checks'] for r in supplemental)
    payload['diagnostic_checks']=sum(d['checks'] for d in diagnostics)
    (out/'summary.json').write_text(json.dumps(payload,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    if args.archive:
        with zipfile.ZipFile(out/'evidence.zip','w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
            for label in [args.label,'coreaware','no_reserve','diagnostic_rootcause_v2']:
                for f in (ROOT/label).glob('*/*'):
                    if f.is_file() and f.name in ['result.json','diagnostic.json','source_hashes.json','policy.gd.txt','policy_parent.gd.txt','out.log','err.log']:
                        z.write(f,'runs/'+str(f.relative_to(ROOT)).replace('\\','/'))
            for f in (ROOT/'states').glob('*.json'):z.write(f,'starting_states/'+f.name)
            for f in (ROOT/'baseline/before_burn_fix').glob('*.gd'):z.write(f,'before_burn_fix/'+f.name)
            for rel in ['cases.json','frozen_project/snapshot_manifest.json','burn_fix/runtime_overlay.json']:
                z.write(ROOT/rel,rel)
            for f in (ROOT/'frozen_project/redesign').rglob('*'):
                if f.is_file() and f.suffix in ['.gd','.tscn']:z.write(f,'study_source/'+str(f.relative_to(ROOT/'frozen_project')).replace('\\','/'))
            for f in (ROOT/'frozen_project/tests').glob('*.gd'):
                if f.name.startswith(('ammo_growth','projectile_burn','faction_','first_reward','shop_economy')):
                    z.write(f,'study_source/tests/'+f.name)
            for rel in ['project.godot','.godot/global_script_class_cache.cfg','.godot/uid_cache.bin']:
                if (ROOT/'frozen_project'/rel).exists():z.write(ROOT/'frozen_project'/rel,'study_source/'+rel)
            for rel in ['tools/run_ammo_growth_journey.ps1','tools/run_ammo_growth_journey_batch.ps1','tools/report_ammo_growth_journey.py','tools/run_projectile_burn_save.ps1']:
                z.write(REPO/rel,rel)
            for f in [ROOT/'burn_fix/live/out.log',ROOT/'burn_fix/frozen/out.log',REPO/'qa_runtime/ammo_growth_20261122/burn_fix_regression/out.log',ROOT/'regression/ember_pursuit_rules/out.log',REPO/'qa_runtime/foundry_pressure_20261115/burn_fix_regression/out.log',REPO/'qa_runtime/ranged/ammo_growth_burn_baseline/out.log',REPO/'qa_runtime/ranged/ammo_growth_burn_baseline/err.log']:
                z.write(f,'regression/'+str(f.relative_to(REPO/'qa_runtime')).replace('\\','/'))
    print(json.dumps({k:payload[k] for k in ['label','runs','checks','runtime_files','audit_errors']},ensure_ascii=False))
    print('\n'.join(lines))
    if errors:raise SystemExit(1)

if __name__=='__main__':main()
