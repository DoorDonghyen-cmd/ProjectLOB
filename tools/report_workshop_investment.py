"""Audit pricing/pacing A/B from the real Godot campaign runner."""
from pathlib import Path
import collections
import hashlib
import json
import zipfile
from report_ammo_growth_journey import ROOT, REPO, read, summarize, aggregate

OUT=REPO/'docs/qa/reports/workshop_investment_2026-11-22'
LABELS=['pacing_v1','pacing_v2']
NAMES={'fresh_single_r1':'리벳 1구역','fresh_amplifier_r1':'스파이크 1구역','fresh_deadbolt_r1':'데드볼트 1구역',
       'mid_single_r3':'리벳 3구역','mid_amplifier_r3':'스파이크 3구역','mid_deadbolt_r3':'데드볼트 3구역'}

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    cohorts={}; hashes={}; errors=[]; policies=set()
    for label in LABELS:
        folders=sorted(p.parent for p in (ROOT/label).glob('*/result.json'))
        recheck=ROOT/label.replace('pacing_', 'pacing_recheck_')
        if len(list(recheck.glob('*/result.json')))!=8:raise SystemExit('Wait for all eight early deadbolt rechecks: '+str(recheck))
        folders=[recheck/f.name if f.name.startswith('fresh_deadbolt_r1_') else f for f in folders]
        rows=[summarize(f) for f in folders]
        if len(rows)!=48:errors.append(f'{label}: expected48 got{len(rows)}')
        cohorts[label]=rows
        for f,r in zip(folders,rows):
            h=read(f/'source_hashes.json')
            if label not in hashes:hashes[label]=h
            elif h!=hashes[label]:errors.append('Within-cohort runtime mismatch '+str(f))
            policies.add(hashlib.sha256((f/'policy.gd.txt').read_bytes()).hexdigest())
            if r['failures'] or r['ledger_residual'] or r['ledger_chain_errors']:errors.append('Functional/wallet error '+r['run'])
            r['evidence_folder']=str(f.relative_to(ROOT)).replace('\\','/')
            if r['run'].startswith('fresh_deadbolt_r1_'):
                original_row=summarize(ROOT/label/r['run'])
                if label=='pacing_v2' or r['arm'] in ['ammo','keep']:
                    for key in ['end','overall','late','final','income','spending']:
                        if r[key]!=original_row[key]:errors.append('Unexpected recheck change '+label+' '+r['run'])
            # Outside the corrected source, the changed free-job guard is never hit.
            if not r['run'].startswith('fresh_deadbolt_r1_') and r['arm'] in ['parts','mixed']:
                if any(w['before']<12 for w in r['workshop_rows']):errors.append('Repair may affect unrerun source '+r['run'])
        for case in NAMES:
            for seed in [17,43]:
                group=[r for r in rows if r['case']==case and int(r['shuffle'])==seed]
                if len(group)!=4:continue
                longest=max(group,key=lambda r:len(r['route']))
                for r in group:
                    if r['start']!=longest['start']:errors.append('Start mismatch '+r['run'])
                    if r['route']!=longest['route'][:len(r['route'])]:errors.append('Route mismatch '+r['run'])
                    if r['draw_seeds']!=longest['draw_seeds'][:len(r['draw_seeds'])]:errors.append('Draw input mismatch '+r['run'])
    # A targeted QA-policy repair: allow truly free work below the cash reserve.
    # Preserve the original logs; rerun all eight arms of the only affected source.
    before=(ROOT/'pacing_v1/fresh_single_r1_parts_17/policy.gd.txt').read_text(encoding='utf-8')
    after=(ROOT/'pacing_recheck_v1/fresh_deadbolt_r1_parts_17/policy.gd.txt').read_text(encoding='utf-8')
    changed='\t\tvar price := _star_price(c,str(id))\n\t\tif options.has(id) and (price == 0 or int(c.s.credits)-price>=reserve(c)):return str(id)'
    original='\t\tif options.has(id) and int(c.s.credits)-_star_price(c,str(id))>=reserve(c):return str(id)'
    if after.replace(changed,original)!=before or len(policies)!=2:errors.append('Unexpected QA policy delta')
    changes={k:{'before':v,'after':hashes['pacing_v2'].get(k)} for k,v in hashes['pacing_v1'].items() if hashes['pacing_v2'].get(k)!=v}
    expected={'redesign/ammo_growth.gd','redesign/campaign.gd','redesign/workbench/screen.gd','redesign/workbench/upgrade_dialog.tscn'}
    if {k.replace('\\','/') for k in changes}!=expected:errors.append('Unexpected treatment runtime delta')
    pairs=[]
    old={r['run']:r for r in cohorts[LABELS[0]]}
    for r in cohorts[LABELS[1]]:
        a=old.get(r['run'])
        if not a:continue
        if r['start']!=a['start']:errors.append('Cross-cohort start mismatch '+r['run'])
        n=min(len(r['route']),len(a['route']))
        if r['route'][:n]!=a['route'][:n]:errors.append('Cross-cohort route mismatch '+r['run'])
        n=min(len(r['draw_seeds']),len(a['draw_seeds']))
        if r['draw_seeds'][:n]!=a['draw_seeds'][:n]:errors.append('Cross-cohort draw mismatch '+r['run'])
        if r['arm']=='keep':
            for k in ['end','overall','late','final','income','spending']:
                if r[k]!=a[k]:errors.append('Untreated keep result changed '+r['run']+' '+k)
        pairs.append({'run':r['run'],'completed_before':a['completed'],'completed_after':r['completed'],
                      'prefinal_before':a['before_final']['credits'] if a['before_final'] else None,
                      'prefinal_after':r['before_final']['credits'] if r['before_final'] else None,
                      'late_turns_before':a['late'].get('turns_mean'),'late_turns_after':r['late'].get('turns_mean'),
                      'late_shots_before':a['late'].get('shots_mean'),'late_shots_after':r['late'].get('shots_mean')})
    supplemental={}
    for label in ['pacing_early_v1','pacing_early_v2']:
        rows=[summarize(p.parent) for p in sorted((ROOT/label).glob('*/result.json'))]
        if len(rows)!=2:errors.append('Incomplete early-mixed sensitivity '+label)
        for r in rows:
            if r['failures'] or r['ledger_residual'] or r['ledger_chain_errors']:errors.append('Sensitivity failure '+r['run'])
        supplemental[label]=rows
    payload=dict(cohorts=cohorts,pairs=pairs,source_changes=changes,policy_sha256=sorted(policies),
                 policy_repair='Free legacy star jobs must not require a 12Cr cash reserve; only the 2Cr early-deadbolt source reaches that condition; all eight arms rerun per cohort. Original logs preserved.',
                 supplemental=supplemental,audit_errors=errors)
    (OUT/'summary.json').write_text(json.dumps(payload,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    lines=['| 실제 저장 | 투자 | 완주 전→후 | 최종전 전 Cr 전→후 | 마지막 ★ 투자 구역 전→후 |', '|---|---|---|---|---|']
    def span(xs):
        return '—' if not xs else str(min(xs)) if min(xs)==max(xs) else f'{min(xs)}~{max(xs)}'
    for case,name in NAMES.items():
        for arm,title in [('ammo','탄'),('parts','★'),('mixed','혼합'),('keep','유지')]:
            gs=[[r for r in cohorts[l] if r['case']==case and r['arm']==arm] for l in LABELS]
            done=[sum(r['completed'] for r in g) for g in gs]
            credits=[span([r['before_final']['credits'] for r in g if r['before_final']]) for g in gs]
            region=[]
            for g in gs:
                last=[]
                for r in g:
                    jobs=[w['region'] for w in r['workshop_rows'] if any(c['kind']=='part_tune' for c in w['choices'])]
                    if jobs:last.append(max(jobs))
                region.append(span(last))
            lines.append(f'| {name} | {title} | {done[0]}/2 → {done[1]}/2 | {credits[0]} → {credits[1]} | {region[0]} → {region[1]} |')
    (OUT/'table.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    with zipfile.ZipFile(OUT/'evidence.zip','w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
        for label in LABELS+['pacing_recheck_v1','pacing_recheck_v2','pacing_early_v1','pacing_early_v2']:
            for f in (ROOT/label).glob('*/*'):
                if f.is_file() and f.name in ['result.json','source_hashes.json','policy.gd.txt','policy_parent.gd.txt','out.log','err.log']:z.write(f,'runs/'+str(f.relative_to(ROOT)).replace('\\','/'))
        for label in LABELS:
            project=REPO/f'qa_runtime/ammo_growth_{label}_20261122/frozen_project'
            for f in (project/'redesign').rglob('*'):
                if f.is_file() and f.suffix in ['.gd','.tscn']:z.write(f,label+'/'+str(f.relative_to(project)).replace('\\','/'))
            z.write(project/'snapshot_manifest.json',label+'/snapshot_manifest.json')
        for f in (ROOT/'states').glob('*.json'):z.write(f,'starting_states/'+f.name)
        for name in ['ammo_growth_journey.gd','ammo_growth_journey_ammo_first.gd','ammo_growth_investment.gd','faction_campaign_journey.gd','faction_combat_compare.gd','workshop_investment_rules.gd','ammo_growth_ui.gd','ammo_growth_rules.gd']:
            z.write(REPO/'새-게임-프로젝트/tests'/name,'tests/'+name)
        for name in ['run_ammo_growth_journey.ps1','run_ammo_growth_journey_batch.ps1','run_workshop_investment.ps1','report_workshop_investment.py','report_ammo_growth_journey.py','freeze_ammo_growth_study.py']:
            z.write(REPO/'tools'/name,'tools/'+name)
        for rel in ['ammo_growth_20261122/pacing/rules/out.log','ammo_growth_20261122/pacing/growth_rules/out.log','ammo_growth_20261122/pacing/ui/out.log','ammo_growth_20261122/pacing/ui/metrics.json','ui_standard_20261104/investment_pacing/stdout.log','combat_hud_20261031/prototype_20261101/ui/stdout.log']:
            z.write(REPO/'qa_runtime'/rel,'regression/'+rel)
        if (OUT/'final_live_manifest.json').exists():z.write(OUT/'final_live_manifest.json','final_live_manifest.json')
        z.write(REPO/'새-게임-프로젝트/redesign/workbench/screen.gd','final_ui/workbench_screen.gd')
    print(json.dumps(dict(runs={l:len(cohorts[l]) for l in LABELS},battles={l:sum(r['overall']['battles'] for r in cohorts[l]) for l in LABELS},
                          checks={l:sum(r['checks'] for r in cohorts[l]) for l in LABELS},audit_errors=errors),ensure_ascii=False))
    print('\n'.join(lines))
    if errors:raise SystemExit(1)

if __name__=='__main__':main()
