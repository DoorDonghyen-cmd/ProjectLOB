"""Audit selected skills, discovery copies, live guidance links and unchanged game assets."""
from pathlib import Path
import difflib
import hashlib
import json
import re
import zipfile

repo=Path(__file__).resolve().parents[1]
qa=repo/'qa_runtime/steam_art_skills_20261124'
out=repo/'docs/qa/reports/steam_art_skills_2026-11-24'
read=lambda p:json.loads(p.read_text(encoding='utf-8'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
before=read(qa/'before.json')
upstream=read(qa/'upstream_skill_hashes.json')
installed=read(qa/'skill_installation.json')
lock=read(repo/'tools/art_tooling.lock.json')
assert not read(qa/'smoke2/result.json')['failures']
assert not read(qa/'final_metadata.json')['failures']
runtime_changes=[rel for rel,h in before['hashes'].items() if not (repo/rel).is_file() or sha(repo/rel)!=h]
assert not runtime_changes, 'Concurrent runtime/assets changes preserved: '+str(runtime_changes)
checks=[]
for name,record in installed.items():
    source=repo/'.agents/skills'/name
    mirror=Path('D:/ProjectLoB/.agents/skills')/name
    for rel,h in upstream[name]['upstream_files'].items():
        if rel!='SKILL.md':assert sha(source/rel)==h,(name,rel,'unexpected upstream code change')
    text=(source/'SKILL.md').read_text(encoding='utf-8')
    front_end=text.index('\n---',4)+4
    body_start=text.index('\n# ',text.index('## ORVASK 적용 경로'))+1
    restored=text[:front_end]+'\n\n'+text[body_start:]
    assert hashlib.sha256(restored.encode('utf-8')).hexdigest()==record['upstream_skill_sha256'],name+' adapter inverse differs'
    for rel,h in record['local_files'].items():
        assert sha(source/rel)==h and sha(mirror/rel)==h,(name,rel,'source/mirror mismatch')
    assert lock['skill_sha256'][name]==sha(source/'SKILL.md')
    assert (source/'LICENSE.upstream').stat().st_size>500
    checks.append({'skill':name,'upstream_code_unchanged':True,'adapter_inverse_exact':True,'mirror_exact':True})
for name,h in lock['project_role_sha256'].items():
    assert sha(repo/'.agents/skills'/name/'SKILL.md')==h
    assert sha(Path('D:/ProjectLoB/.agents/skills')/name/'SKILL.md')==h

docs=[repo/'docs/direction/skill-integration.md',repo/'docs/direction/steam-art-quality.md',
      repo/'docs/direction/release-roadmap-2027-02.md',repo/'docs/history/research/steam-art-skills-2026-11-24.md',out/'README.md']
audit={'date':'2026-11-24','installed_skills':checks,'game_file_count':len(before['hashes']),
       'game_runtime_and_assets_unchanged':not runtime_changes,'runtime_changes':runtime_changes,
       'metadata_final':read(qa/'final_metadata.json'),'offline_checks':len(read(qa/'smoke2/result.json')['checks']),
       'scope':'Skills, documentation and offline synthetic fixture only. No game art/rules replaced, no paid generation, no Steam upload.',
       'doctor_limits':[{'id':c['id'],'status':c['status']} for c in read(qa/'doctor.json')['checks'] if c['status'] not in ['OK','AGENT']]}
out.mkdir(parents=True,exist_ok=True)
(out/'audit.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2),encoding='utf-8')
links=[]
for doc in docs:
    for raw in re.findall(r'\]\(([^)]+)\)',doc.read_text(encoding='utf-8')):
        if raw.startswith(('http:','https:','mailto:','#')):continue
        target=doc.parent/raw.split('#')[0]
        assert target.exists(),(str(doc),raw)
        links.append({'source':doc.relative_to(repo).as_posix(),'target':raw})
audit['checked_local_links']=links
screens={
 'qa_runtime/steam_quality_20261124/feel_1920_x2/contact.png':'existing_contact_20261124.png',
 'qa_runtime/steam_quality_20261124/cmp_064_combat_r6_boss.png':'existing_pc_comparison_20261124.png',
 'docs/qa/reports/parts_weapon_style_2026-11-21/workbench_after_1280x800.png':'existing_workbench_20261121.png'}
audit['existing_visual_evidence']=[{'source':rel,'sha256':sha(repo/rel),'copy':name,'new_capture_this_task':False} for rel,name in screens.items()]
assert all(sha(repo/rel)==sha(out/'screens'/name) for rel,name in screens.items())
(out/'audit.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2),encoding='utf-8')
diffs=[]
for baseline in (qa/'before_docs').rglob('*'):
    if not baseline.is_file():continue
    relative=baseline.relative_to(qa/'before_docs');current=repo/relative
    if current.is_file() and baseline.suffix in ['.md','.json']:
        diffs.extend(difflib.unified_diff(baseline.read_text(encoding='utf-8').splitlines(True),current.read_text(encoding='utf-8').splitlines(True),fromfile='before/'+relative.as_posix(),tofile='after/'+relative.as_posix()))
(out/'guidance.diff').write_text(''.join(diffs),encoding='utf-8')
with zipfile.ZipFile(out/'evidence.zip','w',zipfile.ZIP_DEFLATED) as archive:
    for name in installed:
        source=repo/'.agents/skills'/name
        for p in source.rglob('*'):
            if p.is_file() and '__pycache__' not in p.parts and p.suffix!='.pyc':archive.write(p,'skills/'+name+'/'+p.relative_to(source).as_posix())
    for file in ['source_review.json','upstream_skill_hashes.json','skill_installation.json','final_metadata.json','doctor.json','before.json']:
        archive.write(qa/file,'proof/'+file)
    for label in ['smoke1','smoke2']:
        for p in (qa/label).rglob('*'):
            if p.is_file() and '.godot' not in p.parts and p.suffix in ['.json','.txt','.gd','.godot','.tres','.tscn','.png','.vdf']:
                archive.write(p,'runs/'+label+'/'+p.relative_to(qa/label).as_posix())
    for name in ['check_steam_art_skills.py','configure_steam_art_skills.py','audit_steam_art_skills.py']:archive.write(repo/'tools'/name,'tools/'+name)
    for doc in docs+[repo/'tools/art_tooling.lock.json']:archive.write(doc,'guidance/'+doc.relative_to(repo).as_posix())
print(json.dumps({'installed':len(checks),'native_offline_checks':audit['offline_checks'],'local_links':len(links),
 'game_files_unchanged':len(before['hashes']),'failures':0},ensure_ascii=False))
