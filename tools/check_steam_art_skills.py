"""Offline skill/tool smoke tests. No media generation, Steam login or game-file edits."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess
import sys

from PIL import Image

REPO=Path(__file__).resolve().parents[1]
SKILLS=REPO/'.agents/skills'
parser=argparse.ArgumentParser()
parser.add_argument('--label',default='smoke1')
args=parser.parse_args()
if not args.label.replace('_','').isalnum():raise SystemExit('Use an alphanumeric QA label.')
OUT=REPO/'qa_runtime/steam_art_skills_20261124'/args.label
if OUT.exists():raise SystemExit('Preserve existing smoke evidence; choose another label.')
OUT.mkdir(parents=True)
report={'scope':'Offline tools and a native Godot resource load, not generated-art quality or game feel.', 'checks':[], 'failures':[]}
flags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0

def run(label, command, *, env=None, cwd=REPO, allowed=(0,)):
    result=subprocess.run([str(x) for x in command],cwd=cwd,env=env,capture_output=True,
                          encoding='utf-8',errors='replace',timeout=120,creationflags=flags)
    (OUT/(label+'.stdout.txt')).write_text(result.stdout,encoding='utf-8')
    (OUT/(label+'.stderr.txt')).write_text(result.stderr,encoding='utf-8')
    if result.returncode not in allowed:raise RuntimeError(f'{label}: exit {result.returncode}: {result.stderr[-1000:]} {result.stdout[-1000:]}')
    report['checks'].append({'name':label,'exit':result.returncode})
    return result

try:
    upstream=json.loads((OUT.parent/'upstream_skill_hashes.json').read_text(encoding='utf-8'))
    validator=Path('C:/Users/mdyt7/.codex/skills/.system/skill-creator/scripts/quick_validate.py')
    for name in upstream:
        run('skill_'+name,[sys.executable,'-X','utf8',validator,SKILLS/name])
    contrast=run('contrast',[sys.executable,SKILLS/'ui-craft/scripts/contrast.py','#000000','#ffffff'])
    if '21.00' not in contrast.stdout and '21.0' not in contrast.stdout:raise RuntimeError('Black/white contrast should be 21:1.')
    for name,path in [('fx_cli','fx-craft/scripts/capture.py'),('video_cli','video2dsprite/scripts/video2dsprite.py')]:
        run(name,[sys.executable,'-X','utf8',SKILLS/path,'--help'])

    # Synthetic technical frames: fixed canvas/anchor, deliberately unequal timing.
    fixture=OUT/'sprite_input';fixture.mkdir()
    frames=[]
    for i in range(3):
        picture=Image.new('RGBA',(16,16),(0,0,0,0))
        for y in range(4,13):
            for x in range(5+i,10+i):picture.putpixel((x,y),(205,169,109,255))
        file=fixture/f'frame_{i}.png';picture.save(file)
        frames.append({'index':i,'file':file.name,'rgba_pixel_sha256':hashlib.sha256(picture.tobytes()).hexdigest()})
    manifest={'schema':'generate2dsprite.animation_clips.v2','frame_size':[16,16],'anchor_px':[8,15],
              'frames':frames,'clips':{'idle':{'frames':[0,1,2],'duration_ms':[50,100,150],'loop':True}},
              'states':{'idle':'idle'},'sampling':'nearest','pixel_art':True,'art_source':'existing'}
    (fixture/'animation-clips.json').write_text(json.dumps(manifest),encoding='utf-8')
    project=OUT/'godot_project';project.mkdir()
    run('sprite_export',[sys.executable,'-X','utf8',SKILLS/'generate2dsprite/scripts/export_engine.py',
                       '--clips',fixture/'animation-clips.json','--target','godot-spriteframes',
                       '--name','fixture','--output-dir',project/'exported'])
    resource=next((project/'exported').rglob('*.tres')).relative_to(project).as_posix()
    scene=next((project/'exported').rglob('*.tscn')).relative_to(project).as_posix()
    (project/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Orvask Offline Tool Smoke"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n',encoding='utf-8')
    script='''extends SceneTree
func _initialize() -> void:
 var frames: SpriteFrames=load("res://RESOURCE")
 assert(frames!=null and frames.has_animation("idle"))
 assert(frames.get_frame_count("idle")==3 and frames.get_animation_loop("idle"))
 for i in range(3):
  assert(is_equal_approx(1000.0*frames.get_frame_duration("idle",i)/frames.get_animation_speed("idle"),[50.0,100.0,150.0][i]))
  assert(frames.get_frame_texture("idle",i).get_width()==16)
 var sprite=load("res://SCENE").instantiate()
 assert(sprite is AnimatedSprite2D and sprite.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST)
 assert(sprite.offset==Vector2(-8,-15))
 sprite.free()
 print("NATIVE_SPRITE_EXPORT_OK frames=3 timing_ms=50,100,150 anchor=8,15 nearest=true")
 quit(0)
'''.replace('RESOURCE',resource).replace('SCENE',scene)
    (project/'verify.gd').write_text(script,encoding='utf-8')
    env=os.environ.copy();env['APPDATA']=str(OUT/'Roaming');env['LOCALAPPDATA']=str(OUT/'Local')
    engine=Path('D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe')
    for label,command in [('godot_import',[engine,'--headless','--path',project,'--editor','--import','--quit']),
                          ('godot_load',[engine,'--headless','--path',project,'--script','res://verify.gd'])]:
        result=run(label,command,env=env)
        if any(marker in result.stderr for marker in ['SCRIPT ERROR','ERROR:']):raise RuntimeError(label+': '+result.stderr)
        if label=='godot_load' and 'NATIVE_SPRITE_EXPORT_OK' not in result.stdout:raise RuntimeError('Native Godot verification did not finish.')

    steam=OUT/'steam_fixture';(steam/'content').mkdir(parents=True)
    (steam/'content/fixture.txt').write_text('Offline parser fixture; not a distributable game.',encoding='utf-8')
    vdf='''"AppBuild" { "AppID" "1000" "Desc" "Offline fixture" "Preview" "1" "ContentRoot" "content" "BuildOutput" "output" "Depots" { "1001" { "FileMapping" { "LocalPath" "*" "DepotPath" "." "recursive" "1" } } } }'''
    (steam/'app_build_1000.vdf').write_text(vdf,encoding='utf-8')
    run('steam_vdf',[sys.executable,'-X','utf8',SKILLS/'steam-publish/scripts/check_steam_build.py',steam/'app_build_1000.vdf','--strict','--json'])
except Exception as error:
    report['failures'].append(str(error))
finally:
    (OUT/'result.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'checks':len(report['checks']),'failures':report['failures'],'output':str(OUT)},ensure_ascii=False))
raise SystemExit(1 if report['failures'] else 0)
