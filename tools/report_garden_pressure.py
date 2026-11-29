"""Audit Godot evidence for the garden pressure pilot, without combat formulas."""
from pathlib import Path
from collections import Counter
import hashlib,json,re,shutil,zipfile

root=Path(__file__).resolve().parents[1]
study=root/'qa_runtime/ammo_growth_garden_pressure_20261123'
out=root/'docs/qa/reports/garden_pressure_2026-11-23'
out.mkdir(parents=True,exist_ok=True)
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
errors=[]
def check(ok,label):
    if not ok:errors.append(label)
matrix=read(study/'final/result.json');natural=read(study/'continuation1/result.json');ui=read(study/'ui2/ui.json')
for n,d in [('matrix',matrix),('continuation',natural),('ui',ui)]:check(not d['failures'],n+' assertions')
check(len(matrix['comparisons'])==540,'540 comparisons')
check(len(natural['runs'])==16,'16 continuations')
check(all(r['end']['display_region']==5 and r['end']['phase']=='map' for r in natural['runs']),'all continuations reach region-five entry')
check(all(a['same_baseline_foes_clip_rng'] for a in matrix['entry_audits']),'all rebuilt before entries match source foes/clip/RNG')
hashes=read(study/'final/source_hashes.json');baseline=read(study/'frozen_project/snapshot_manifest.json')['files']
check(all(sha(root/'새-게임-프로젝트'/p)==h for p,h in hashes.items()),'final production equals tested runtime')
changed={p:h for p,h in hashes.items() if baseline[p]!=h}

regressions={}
paths={'new_rules':study/'rules6/out.log','legacy_garden':root/'qa_runtime/garden_live/rules/stdout.log',
 'faction_rules':root/'qa_runtime/faction_counters_20261120/rules/out.log',
 'hud':root/'qa_runtime/combat_hud_20261031/prototype_20261101/ui/stdout.log'}
(study/'regressions').mkdir(exist_ok=True)
for name,p in paths.items():
    raw=p.read_bytes();text=raw.decode('utf-16' if raw.startswith((b'\xff\xfe',b'\xfe\xff')) else 'utf-8-sig')
    matches=re.findall(r'checks=(\d+) failures=(\d+)',text)
    check(bool(matches) and matches[-1][1]=='0',name+' completion')
    regressions[name]={'checks':int(matches[-1][0]) if matches else 0,'failures':int(matches[-1][1]) if matches else 1}
    shutil.copy2(p,study/'regressions'/(name+'.log'))

variants={0:'기존',1:'추격만',2:'도약 시점/거리만',4:'역할 내구만',7:'최종 적용'}
def reduced(x):
    return {k:x[k] for k in ['case','gun','role','variant','shuffle','policy','phase','loss','shots','turns','counts','minimum_distance','current_acquisition','controlled_elite']}
rows=[]
for x in matrix['comparisons']:
    r=reduced(x)
    r['rushes']=sum(y['event']['kind']=='garden_pursuit' and y['event'].get('action')=='rush' for y in x['patterns'])
    r['leaps']=sum(y['event']['kind']=='garden_state' and y['event'].get('action')=='leap' for y in x['patterns'])
    rows.append(r)
journeys=[]
for r in natural['runs']:
    journeys.append({'case':r['case'],'variant':r['variant'],'policy':r['policy'],'end':r['end'],
        'battles':len(r['battles']),'shots':sum(b['shots'] for b in r['battles']),
        'turns':sum(b['turns'] for b in r['battles']),'cool':sum(b['counts']['cool'] for b in r['battles']),
        'eject':sum(b['counts']['eject'] for b in r['battles']),'supply':sum(b['counts']['supply'] for b in r['battles']),
        'minimum_distance':min(b['minimum_distance'] for b in r['battles']),
        'route':r['route'],'draw_seeds':r['draw_seeds']})
for name in {r['case'] for r in journeys}:
    group=[r for r in journeys if r['case']==name]
    check(all(r['route']==group[0]['route'] and r['draw_seeds']==group[0]['draw_seeds'] for r in group),'same route/draw stream '+name)
summary={'audit_errors':errors,'counts':{'comparisons':len(rows),'continuation_runs':len(journeys),
    'continuation_battles':sum(r['battles'] for r in journeys),'matrix_checks':matrix['checks'],
    'continuation_checks':natural['checks'],'ui_checks':ui['checks'],
    'final_checks':matrix['checks']+natural['checks']+ui['checks']+sum(d['checks'] for d in regressions.values())},
 'variants':variants,'regressions':regressions,'rows':rows,'journeys':journeys,
 'entry_audits':matrix['entry_audits'],'changed_sources':changed,'runtime_hashes':hashes,
 'scope':'region4 pilot; actual inputs/renderer; same earned states and 4 controlled elite encounters; no physical phone or all-weapon balance claim',
 'limits':['Two draw samples, not human win rates.',
    'Current natural continuations are Rivet/Spike on one map seed; Deadbolt inputs were earned under earlier acquisition rules.',
    'Four elite cases use real owned loadouts with controlled opponent entry, not earned route traversal.',
    'Strong preemptive kills are allowed; do not judge the pilot by forcing every leap.',
    'Regions3/5/6 and shared ammo/part growth/supply are unchanged.',
    'Mobile is a rendered 844x390 viewport, not a physical S26 or performance test.']}
(out/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
lines=['# 4구역 시범 비교표','',
 '| 획득/구성 | 대조 | 드로 | 운용 | 결과 | 발수 | 적 행동 | 최소거리 | 질주 | 도약 |','|---|---|---|---|---|---:|---:|---:|---:|---:|']
for r in rows:
    lines.append(f"| {r['case']} | {variants[r['variant']]} | {r['shuffle']} | {r['policy']} | {r['phase']} | {r['shots']} | {r['turns']} | {r['minimum_distance']}m | {r['rushes']} | {r['leaps']} |")
lines+=['','## 실제 4구역 연속 진행','',
 '| 출발 구성 | 대조 | 운용 | 전투 | 발수 | 적 행동 | 냉각 | 최소거리 | 다음 구역 |','|---|---|---|---:|---:|---:|---:|---:|---:|']
for r in journeys:lines.append(f"| {r['case']} | {variants[r['variant']]} | {r['policy']} | {r['battles']} | {r['shots']} | {r['turns']} | {r['cool']} | {r['minimum_distance']}m | {r['end']['display_region']} |")
(out/'table.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
for src,dst in [('normal_844x390_details.png','pursuer_mobile.png'),('boss_844x390_after_fire.png','landing_mobile.png'),('boss_1280x800_after_reload.png','boss_pc.png')]:
    shutil.copy2(study/'ui2'/src,out/dst)

index=read(study/'cases.json')
with zipfile.ZipFile(out/'evidence.zip','w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for folder in ['final','continuation1','ui2','rules6','regressions','smoke','smoke2','rules2','rules4','ui1']:
        for p in (study/folder).rglob('*'):
            if p.is_file() and not any(n in p.parts for n in ['Roaming','Local']):
                z.write(p,folder+'/'+p.relative_to(study/folder).as_posix())
    for name in ['cases.json','final_sources.json']:
        z.write(study/name,name)
    seen=set()
    for item in index['cases']:
        p=Path(item['source']);h=sha(p)
        if h not in seen:z.write(p,'inputs/'+h+'.json');seen.add(h)
    for p in (study/'original_sources').rglob('*'):
        if p.is_file():z.write(p,'original_sources/'+p.relative_to(study/'original_sources').as_posix())
    for rel in hashes:z.write(study/'frozen_project'/rel,'runtime/'+rel)
    for p in (study/'frozen_project/tests').glob('*.gd'):z.write(p,'runtime/tests/'+p.name)
    for p in (root/'새-게임-프로젝트/tests').glob('garden_pressure*.gd'):z.write(p,'final_tests/'+p.name)
    for name in ['report_garden_pressure.py','run_garden_pressure.ps1','run_garden_pressure_check.ps1']:
        z.write(root/'tools'/name,'tools/'+name)
    for p in out.iterdir():
        if p.is_file() and p.name not in ['evidence.zip','manifest.json']:z.write(p,'report/'+p.name)
(out/'manifest.json').write_text(json.dumps({'files':{p.name:{'sha256':sha(p),'bytes':p.stat().st_size} for p in out.iterdir() if p.is_file() and p.name!='manifest.json'}},indent=2),encoding='utf-8')
print(json.dumps({'counts':summary['counts'],'audit_errors':errors,'archive_mb':round((out/'evidence.zip').stat().st_size/1048576,2)},ensure_ascii=False))
if errors:raise SystemExit(1)
