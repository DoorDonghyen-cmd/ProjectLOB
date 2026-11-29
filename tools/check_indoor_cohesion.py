"""Native screenshot comparisons and render/source checks; no runtime bitmap editing."""
from pathlib import Path
import hashlib
import json
import re
import shutil
from PIL import Image, ImageDraw, ImageFont

ROOT=Path(__file__).resolve().parent.parent
DATA=ROOT/'qa_runtime/indoor_cohesion_20261125'
OUT=ROOT/'docs/qa/reports/indoor_cohesion_2026-11-25'
OUT.mkdir(parents=True,exist_ok=True)

def read(name):
    return json.loads((DATA/name/'result.json').read_text(encoding='utf-8'))

before,after,masks=[read(name) for name in ['before','after','masks']]
assert not before['failures'] and not after['failures'] and not masks['failures']
old={row['label']:row for row in before['samples']}
for row in after['samples']:
    for field in ['actor','view','room','boots','launch']:
        if field in row: assert row[field]==old[row['label']][field],(row['label'],field)
assert len(masks['samples'])==14 and all(row['alpha_errors']==0 and row['rgb_changed']>0 for row in masks['samples'])

font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',18)
media=[]
for name,crop in [('equipment',(740,230,1120,710)),('workshop',(760,310,1140,940))]:
    label=name+'_carrier_1920x1080'
    width,height=crop[2]-crop[0],crop[3]-crop[1]
    pair=Image.new('RGB',(width*2,height+28),'#151a1b');draw=ImageDraw.Draw(pair)
    for i,stage in enumerate(['before','after']):
        source=DATA/stage/(label+'.png')
        shutil.copyfile(source,OUT/(name+'_'+stage+'.png'))
        pair.paste(Image.open(source).convert('RGB').crop(crop),(i*width,28))
        draw.text((i*width+8,4),stage.capitalize(),font=font,fill='#ddd8c4')
    pair.save(OUT/(name+'_comparison.png'))
    media.append({'scene':name,'native_size':[1920,1080],'crop':crop,'resampled':False})

sources=[]
for row in json.loads((DATA/'baseline/sources.json').read_text(encoding='utf-8')):
    current=hashlib.sha256((ROOT/'새-게임-프로젝트'/row['path']).read_bytes()).hexdigest()
    changed=current!=row['sha256']
    assert changed==(row['path'] in ['redesign/equipment_actor.gd','redesign/workbench/actor.gd']),row['path']
    sources.append({**row,'after_sha256':current,'changed':changed})
shader=ROOT/'새-게임-프로젝트/redesign/indoor_actor_finish.gdshader'
sources.append({'path':'redesign/indoor_actor_finish.gdshader','after_sha256':hashlib.sha256(shader.read_bytes()).hexdigest(),'new':True})

def log_result(path):
    text=path.read_text(encoding='utf-8-sig')
    match=re.search(r'COMPLETE checks=(\d+) failures=(\d+)',text)
    assert match,path
    return {'checks':int(match[1]),'failures':int(match[2]),'failed_labels':[line for line in text.splitlines() if line.startswith('FAIL:')],'stdout':str(path.relative_to(ROOT)).replace('\\','/')}

dialog=log_result(ROOT/'qa_runtime/equipment_dialog_20261106/after/stdout.log')
assert dialog['failures']==0
legacy=log_result(DATA/'legacy_regression/qa_runtime/place_roles_20261119/ui/stdout.log')
# This is the specific regression launched for this change, not whichever suite ran last.
place=log_result(ROOT/'qa_runtime/current_ui_checks/20261125_102947/place_roles_ui/qa_runtime/place_roles_20261119/ui/stdout.log')
assert legacy['failures']==place['failures']==4 and legacy['failed_labels']==place['failed_labels']
summary={'date':'2026-11-25','checks':{'current_screens':after['checks'],'costume_alpha':masks['checks']},'new_failures':[],
         'unchanged_geometry_samples':len(after['samples']),'costume_masks':masks['samples'],'sources':sources,'media':media,
         'regressions':{'equipment_dialog':dialog,'place_roles_current':place,'place_roles_original_actor':legacy},
         'decision':'Keep original source sampling and silhouettes. Reject spatial/value quantization; apply local light/contour and proportionate preparation contact only.',
         'limits':['Windows1920x1080/1280x800, not Deck/mobile hardware','Authored wardrobe/workshop route fixture, not natural acquisition or release validation','Four pre-existing workshop header/price assertions reproduced with original actor rendering','No new raster art, PixelOE/image generation, audio or sustained performance claim']}
(OUT/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'checks':summary['checks'],'geometry_samples':len(after['samples']),'alpha_errors':sum(row['alpha_errors'] for row in masks['samples']),'dialog':dialog['checks'],'existing_place_failures':place['failures']},ensure_ascii=False))
