"""Summarize actual Godot results; do not implement combat formulas here."""
from pathlib import Path
from collections import Counter
import hashlib
import json
import zipfile

ROOT = Path(__file__).resolve().parents[1]
STUDY = ROOT / 'qa_runtime/ammo_growth_common_rules_20261123'
OUT = ROOT / 'docs/qa/reports/common_rules_2026-11-23'
NAMES = {'single':'리벳','burst':'래칫','scatter':'스플린터','heavy':'리액터',
         'amplifier':'스파이크','rewinder':'리와인더','deadbolt':'데드볼트'}
MASKS = {0:'현재',1:'순번 파츠 제외',2:'구동핵 피해 전달 제외',4:'전격의 차폐 우회 제외',
         3:'순번·피해 전달 제외',5:'순번·차폐 우회 제외',6:'피해 전달·차폐 우회 제외',
         7:'위 세 가지 제외',8:'구동핵 장착 제외',16:'숙련 제외',32:'탄 성장 제외',63:'전체 제외'}
def read(p): return json.loads(p.read_text(encoding='utf-8-sig'))
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def write(name, data): (OUT/name).write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
def grown(x): return '_g' in x and x.rsplit('_g',1)[-1].isdigit()
def tier(x): return int(x.rsplit('_g',1)[-1]) if grown(x) else 0

OUT.mkdir(parents=True,exist_ok=True)
runs = {p.parent.name:read(p) for p in sorted((STUDY/'main').glob('*/result.json'))}
follow = read(STUDY/'followup_v2/result.json')
original = read(STUDY/'frozen_project/snapshot_manifest.json')['files']
overlay = read(STUDY/'qa_overlay.json')
expected = original | {overlay['file']:overlay['overlay_sha256']}
errors=[]
def audit(ok, why):
    if not ok: errors.append(why)
audit(len(runs)==42,'42 unique natural acquisition runs')
for name,d in runs.items():
    audit(not d['failures'],name+' functional assertions')
    audit(read(STUDY/'main'/name/'source_hashes.json')==expected,name+' runtime hashes')
    audit(not any(b['used_search'] for b in d['battles']),name+' hidden draw search')
    audit(not (STUDY/'main'/name/'err.log').read_text(encoding='utf-8-sig').strip(),name+' engine stderr')
audit(not follow['failures'],'followup functional/replay assertions')
audit(len(follow['reproduced'])==78,'all 78 previous points reproduced')
audit(sha(STUDY/'frozen_project/redesign/model.gd')==overlay['overlay_sha256'],'QA resolver unchanged after probes')
current_changes=[r for r,h in original.items() if sha(ROOT/'새-게임-프로젝트'/r)!=h]
audit(not current_changes,'production changed since freeze; do not call this current without review')

natural=[];purchases=[];rewards=[];paid_growth=[];prefix_matches=[];points=[]
for name,d in runs.items():
    gun=name.split('_')[0]
    for t in d['transactions']:
        if t['action']=='purchase' and grown(str(t['detail']['offer']['id'])):
            purchases.append({'run':name,**t})
        if t['action']=='free_reward' and grown(str(t['detail'].get('id',''))):
            rewards.append({'run':name,**t})
        if t['action']=='growth_grow_ammo': paid_growth.append({'run':name,**t})
    for x in d['point_results']:
        points.append({'run':name,'gun':gun,**x})
        if x['mask']!=0 or x['policy']!='aware':continue
        b=next(b for b in d['battles'] if b['display_region']==x['point']['region'] and b['before']['floor']==x['point']['floor'] and b['kind']==x['point']['role'])
        if b['counts']['tool']!=0:continue
        match=(b['phase'],b['shots'],b['turns'])==(x['phase'],x['shots'],x['turns'])
        # Every accepted policy input and fired physical identity also matches.
        match=match and [a['kind'] for a in b['actions']]==[a['action']['kind'] for a in x['trace']]
        match=match and [a.get('fired',[]) for a in b['actions']]==[a['fired'] for a in x['trace']]
        audit(match,name+' no-tool aware reproduces actual earned encounter')
        prefix_matches.append({'run':name,'point':x['point']['key'],'matched':match})
    end=d['milestones'].get('before_final',d['end'])
    natural.append({'run':name,'gun':gun,'acquisition':d['acquisition'],'seed':d['seed'],
        'completed':d['completed'],'end_region':d['end']['display_region'],'end_floor':d['end']['floor'],
        'battles':len(d['battles']),'before_final':end if d['completed'] else None,
        'spent_ammo_growth':sum(t['before']-t['after'] for t in d['transactions'] if t['action']=='growth_grow_ammo'),
        'paid_growth_steps':sum(t['action']=='growth_grow_ammo' for t in d['transactions']),
        'reacquired_grown_shop':sum(t['action']=='purchase' and grown(str(t['detail']['offer']['id'])) for t in d['transactions']),
        'reacquired_grown_reward':sum(t['action']=='free_reward' and grown(str(t['detail'].get('id',''))) for t in d['transactions']),
        'loss':d['battles'][-1]['loss'] if not d['completed'] else ''})

baseline=[p for p in points if p['mask']==0]
paired=[]
for r in [p for p in baseline if p['policy']=='routine']:
    a=next(p for p in baseline if p['run']==r['run'] and p['point']['key']==r['point']['key'] and p['policy']=='aware')
    c=next(p for p in baseline if p['run']==r['run'] and p['point']['key']==r['point']['key'] and p['policy']=='cycle3')
    paired.append({'run':r['run'],'gun':r['gun'],'point':r['point']['key'],
        'routine':{'phase':r['phase'],'shots':r['shots'],'turns':r['turns'],'minimum_distance':r['minimum_distance']},
        'aware':{'phase':a['phase'],'shots':a['shots'],'turns':a['turns'],'minimum_distance':a['minimum_distance']},
        'cycle3':{'phase':c['phase'],'shots':c['shots'],'turns':c['turns'],'minimum_distance':c['minimum_distance']}})
all_points=points+[{'run':x['case'],**x} for x in follow['additional']]
finals=[p for p in all_points if p['point']['key']=='6/boss' and not p['run'].endswith('_early')]
gun_table=[]
for gun in NAMES:
    ds=[r for r in natural if r['gun']==gun]
    gun_table.append({'gun':gun,'name':NAMES[gun],'attempts':len(ds),
        'completed':sum(r['completed'] for r in ds),
        'stops':[{'region':r,'floor':f,'runs':n} for (r,f),n in Counter((d['end_region'],d['end_floor']) for d in ds if not d['completed']).items()],
        'natural_late_points':sum(p['gun']==gun for p in paired)})

summary={'audit_errors':errors,'scope':'map6/ascension1/carrier; actual current acquisitions; no hidden draw search; matched combat-only mechanism subtractions; no production changes',
 'counts':{'unique_natural_runs':len(runs),'natural_battles':sum(r['battles'] for r in natural),
    'natural_completed':sum(r['completed'] for r in natural),'first_stage_points':len(points),
    'followup_additional':len(follow['additional']),'replayed_not_new_points':len(follow['reproduced']),
    'new_combat_comparisons':len(points)+len(follow['additional']),
    'checks':sum(d['checks'] for d in runs.values())+follow['checks'],'prefix_baseline_matches':len(prefix_matches)},
 'guns':gun_table,'natural':natural,'paired_baselines':paired,'finals':finals,
 'early_probes':[x for x in follow['additional'] if x['case'].endswith('_early')],
 'grown_purchases':purchases,'grown_rewards':rewards,'paid_growth':paid_growth,
 'prefix_matches':prefix_matches,'current_production_hash_changes':current_changes,
 'masks':MASKS,'original_source_hashes':original,'qa_overlay':overlay,
 'limits':['Two seeds and fixed acquisition/route policies are not human completion rates.',
    'Late-state evidence exists for Rivet and Spike; five other guns did not naturally reach late game.',
    'Aware is a public-state heuristic, not optimal human play; Deadbolt early routine wins where aware loses.',
    'Masks are unpaid combat-copy interventions, not natural purchases or proposed final stats.',
    'Focus/no_copy whole runs can diverge in decks, parts, mastery and RNG; not a single-variable damage experiment.',
    'No actual mobile, UI, performance or new APK check.']}
write('summary.json',summary)

lines=['# 현재 규칙의 7총기 비교표','',
 '승천1·운반용 외투·시드394886/43. 각 총기 3획득 정책 ×2시드. 아래 완주는 이 자동 정책의 결과이며 사람의 승률이 아니다.','',
 '| 총기 | 시도 | 완주 | 미통과 지점 | 자연 획득 후반 비교 입장 |','|---|---:|---:|---|---:|']
for g in gun_table:
    stops=', '.join(f"{s['region']}구역 {s['floor']}층 {s['runs']}경로" for s in g['stops']) or '없음'
    lines.append(f"| {g['name']} | {g['attempts']} | {g['completed']} | {stops} | {g['natural_late_points']} |")
lines+=['','## 동일 입장의 전투 운용','',
 '| 획득 구성 | 입장 | 반복 루틴 행동 / 최소거리 | 대응 판단 행동 / 최소거리 | 3발 교체 루틴 행동 / 최소거리 |',
 '|---|---|---:|---:|---:|']
for p in paired:
    def metric(k):return f"{p[k]['turns']} / {p[k]['minimum_distance']}m"
    lines.append(f"| {p['run']} | {p['point']} | {metric('routine')} | {metric('aware')} | {metric('cycle3')} |")
lines+=['','## 최종전 원인 분리 — 반복 루틴','',
 '| 실제 획득 구성 | 대조 | 결과 | 발수 | 적 행동 | 최소거리 |','|---|---|---|---:|---:|---:|']
for x in finals:
    if x['policy']=='routine':lines.append(f"| {x['run']} | {MASKS[x['mask']]} | {x['phase']} | {x['shots']} | {x['turns']} | {x['minimum_distance']}m |")
(OUT/'table.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')

# Standalone scientific comparison, using results already computed by Godot.
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties
font=FontProperties(fname='C:/Windows/Fonts/malgun.ttf')
plt.rcParams.update({'font.family':font.get_name(),'font.size':10})
cases=['single_mixed_394886','amplifier_mixed_394886','amplifier_focus_394886','amplifier_no_copy_394886']
labels=['리벳 · 혼합','스파이크 · 혼합','스파이크 · 전격 집중','스파이크 · 성장품 재획득 거절']
fig,axes=plt.subplots(1,2,figsize=(12,5),layout='constrained')
for ax,key,title in [(axes[0],'turns','최종전 적 행동 수'),(axes[1],'minimum_distance','최종전 최소 적 거리 (m)')]:
    for j,(mask,color) in enumerate([(0,'#b19458'),(8,'#737e89'),(32,'#8c6252'),(63,'#575448')]):
        vals=[next(p[key] for p in finals if p['run']==c and p['policy']=='routine' and p['mask']==mask) for c in cases]
        xs=[i+(j-1.5)*.18 for i in range(4)];bars=ax.bar(xs,vals,.17,label=MASKS[mask],color=color)
        ax.bar_label(bars,padding=3,fontsize=9)
    ax.set_xticks(range(4),labels,rotation=17,ha='right');ax.set_title(title);ax.spines[['top','right']].set_visible(False)
    ax.set_ylim(0, max(ax.get_ylim()[1],42 if key=='turns' else 31))
handles,legend_labels=axes[0].get_legend_handles_labels()
fig.legend(handles,legend_labels,loc='outside lower center',ncol=4,frameon=False,fontsize=10)
fig.suptitle('같은 최종전 입장 · 고정 반복 사격 루틴\n전체 제외 = 순번 파츠·구동핵·숙련·탄 성장·차폐 우회 제외 (원인 분리용, 본편 미적용)',fontsize=12)
fig.savefig(OUT/'final_comparison.png',dpi=140)
plt.close(fig)

# Raw earned states + frozen code/declared overlay. Art/cache/user saves are excluded.
with zipfile.ZipFile(OUT/'evidence.zip','w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for p in (STUDY/'main').glob('*/*'):
        if p.is_file() and p.suffix in ['.json','.log','.txt']:z.write(p,'natural/'+p.relative_to(STUDY/'main').as_posix())
    for folder in ['followup','followup_v2']:
        for p in (STUDY/folder).glob('*'):
            if p.is_file():z.write(p,folder+'/'+p.name)
    for name in ['qa_overlay.json','qa_overlay.initial.json','model.original.gd.txt','followup_cases.json']:
        z.write(STUDY/name,name)
    for p in (STUDY/'parse').glob('*.log'):z.write(p,'parse/'+p.name)
    for p in (STUDY/'frozen_project').rglob('*'):
        if p.is_file() and not any(k in p.parts for k in ['.godot','assets','art_source','export_templates','Zip']) and p.suffix in ['.gd','.tscn','.tres','.json','.godot','.cfg']:
            z.write(p,'frozen_project/'+p.relative_to(STUDY/'frozen_project').as_posix())
    for name in ['run_common_rules_audit.ps1','run_common_rules_batch.ps1','prepare_common_rules_audit.py','analyze_common_rules_audit.py']:
        z.write(ROOT/'tools'/name,'tools/'+name)
    for p in OUT.glob('*'):
        if p.name not in ['evidence.zip','artifact_manifest.json']:z.write(p,'report/'+p.name)
write('artifact_manifest.json',{'files':{p.name:{'sha256':sha(p),'bytes':p.stat().st_size} for p in OUT.iterdir() if p.is_file() and p.name!='artifact_manifest.json'}})
print(json.dumps({'counts':summary['counts'],'audit_errors':errors,'archive_mb':round((OUT/'evidence.zip').stat().st_size/1048576,2)},ensure_ascii=False))
if errors:raise SystemExit(1)
