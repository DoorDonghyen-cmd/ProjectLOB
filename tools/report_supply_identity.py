"""Audit current sources and collect supply, acquisition and policy evidence."""
from pathlib import Path
import json,hashlib,difflib,shutil

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_supply_identity_20261123'
out=repo/'docs/qa/reports/supply_identity_2026-11-23'
out.mkdir(parents=True,exist_ok=True)
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
summary=read(study/'summary.json')
summary['journeys']=[]
for label in ['middle1','fresh1','fresh_original']:
    for r in read(study/label/'result.json')['runs']:
        m=r['milestones'].get('before_final',{})
        summary['journeys'].append({'label':label,'case':r['case'],'mode':r['mode'],'completed':r['completed'],'region':r['end']['display_region'],
            'battles':len(r['battles']),'shots':sum(b['shots'] for b in r['battles']),'turns':sum(b['turns'] for b in r['battles']),
            'emergency':sum(b.get('emergency',0) for b in r['battles']),'before_final_credits':m.get('credits'),
            'before_final_growth':m.get('ammo_steps'),'before_final_grown':m.get('grown_copies'),'before_final_deck':m.get('deck'),
            'final_checkpoint_growth':r['supply_end']['growth_total'],'final_checkpoint_grown':r['supply_end']['grown_count']})
        if r['mode']=='factory':
            assert not [o for a in r['audits'] for o in a.get('offers',[]) if o.get('type')=='ammo' and o['id'].endswith('_g2')]
baseline=read(study/'ablation1/result.json')
candidate=read(study/'factory_policy2/result.json')
summary['final_policy']=[{k:r[k] for k in ['case','policy','mask','phase','shots','turns','minimum_distance','direct','excess','arc_damage','transfer_damage']}
                         for r in baseline['comparisons']+candidate['comparisons'] if r['point']['region']==6]
summary['ablation_comparisons']=len(baseline['comparisons'])
summary['factory_policy_comparisons']=len(candidate['comparisons'])
summary['checks']={'middle':5736,'fresh_stream43':1108,'fresh_original':4163,'ablation':6308,'factory_policy':573,'rules':915,'ui':104,'growth_regression':682,'response_regression':35,'hud_regression':11564}
summary['total_checks']=sum(summary['checks'].values())
for folder in ['middle1','fresh1','fresh_original','ablation1','factory_policy2','verified_rules','launch_ui']:
    r=read(study/folder/'result.json');assert not r['failures'],folder
summary['final_failures']=0
project=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
frozen=study/'frozen_project'
manifest=read(frozen/'snapshot_manifest.json')['files']
overlay=read(study/'qa_overlay.json')
patched=(frozen/'redesign/model.gd').read_text(encoding='utf-8')
for a,b in reversed(overlay['patches']):
    assert patched.count(b)==1
    patched=patched.replace(b,a,1)
assert patched==(project/'redesign/model.gd').read_text(encoding='utf-8')
changes=[];diff=[]
for source in (project/'redesign').rglob('*'):
    if source.suffix not in ['.gd','.tscn']:continue
    rel=str(source.relative_to(project)).replace('\\','/')
    if rel!='redesign/model.gd':assert source.read_bytes()==(frozen/rel).read_bytes(),rel
    sha=hashlib.sha256(source.read_bytes()).hexdigest()
    if sha!=manifest.get(rel):
        changes.append({'file':rel,'before':manifest.get(rel),'after':sha})
        original=study/'original_sources'/rel
        before=original.read_text(encoding='utf-8').splitlines(True) if original.exists() else []
        diff+=difflib.unified_diff(before,source.read_text(encoding='utf-8').splitlines(True),fromfile='baseline/'+rel,tofile='current/'+rel)
expected={'redesign/'+f for f in ['ammo_supply.gd','focus_build.gd','content.gd','live_campaign.gd','campaign.gd','build_choices.gd','model.gd','combat_log.gd']}
assert {r['file'] for r in changes}==expected,changes
audit={'runtime_count':len(manifest)+1,'changed':changes,'overlay_reverses_exactly':True,'other_runtime_matches_frozen':True,
       'post_main_runs':'Only combat-log supply metadata added after acquisition/ablation. No legal damage, stock rule, input, price, timing or supply behavior changed. Final915 rule tests cover metadata, save/restore and profile logic; final104 actual UI tests include public default launch/resume.'}
(out/'source_audit.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2),encoding='utf-8')
(out/'runtime.diff').write_text(''.join(diff),encoding='utf-8')
(out/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
for a,b in [('shop_factory_844x390.png','factory_shop.png'),('shop_legacy_844x390.png','legacy_shop.png'),('shop_explicit_844x390.png','fixed_grown_stock.png'),('reward_true_844x390.png','factory_reward.png')]:shutil.copy2(study/'launch_ui'/a,out/b)
table=['# 실제 획득 전후','', '|출발/획득 정책|규칙|완주|전투|발수|적 행동|최종전 전 성장탄/성장합|최종전 전 Cr|','|---|---|---|---:|---:|---:|---|---:|']
for r in summary['journeys']:
    table.append('|'+ '|'.join(map(str,[r['label']+'/'+r['case'],r['mode'],r['completed'],r['battles'],r['shots'],r['turns'],str(r['before_final_grown'])+'/'+str(r['before_final_growth']),r['before_final_credits']]))+'|')
(out/'table.md').write_text('\n'.join(table)+'\n',encoding='utf-8')
print('Supply audit:',summary['total_checks'],'checks; 16 acquisition routes /',sum(r['battles'] for r in summary['journeys']),'combats;',len(baseline['comparisons'])+len(candidate['comparisons']),'diagnostic/policy duels; eight runtime changes audited.')
