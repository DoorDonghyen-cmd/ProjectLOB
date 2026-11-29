"""Build native service/impact review artifacts; never edits runtime art."""
from pathlib import Path
import json
import shutil
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps

ROOT=Path(__file__).resolve().parents[1]
RUN=ROOT/'qa_runtime/weapon_service_20261124'
REPORT=ROOT/'docs/qa/reports/weapon_service_2026-11-24'
REPORT.mkdir(parents=True,exist_ok=True)
FONT=ImageFont.truetype(str(ROOT/'새-게임-프로젝트/assets/fonts/NeoDunggeunmoPro-Regular.ttf'),18)
summary={}
for name in ('before_ui','after_ui','after_rules'):
    data=json.loads((RUN/name/'results.json').read_text(encoding='utf-8-sig'))
    assert not data['failures'],(name,data['failures'])
    summary[name]={'checks':data['checks'],'failures':0}
box=(150,350,570,660)
w,h=box[2]-box[0],box[3]-box[1]
for gun,title in (('single','리벳'),('rewinder','리와인더'),('deadbolt','데드볼트')):
    sheet=Image.new('RGB',(w*2,(h+32)*2),'#111817')
    draw=ImageDraw.Draw(sheet)
    for row,(pose,caption) in enumerate((('cooling_40','냉각'),('reload_40','탄창 교체'))):
        for col,stage in enumerate(('before','after')):
            path=RUN/(stage+'_ui')/f'{gun}_1920x1080_{pose}.png'
            with Image.open(path) as image:
                assert image.size==(1920,1080),(path,image.size)
                sheet.paste(image.crop(box),(col*w,row*(h+32)+30))
            draw.text((col*w+8,row*(h+32)+7),f'{title} · {caption} · {"이전" if stage=="before" else "현재"}',font=FONT,fill='#e8ddc1')
    sheet.save(REPORT/f'{gun}_comparison.png')
    with Image.open(RUN/'before_ui'/f'{gun}_1920x1080_aim_0.png') as a, Image.open(RUN/'after_ui'/f'{gun}_1920x1080_aim_0.png') as b:
        equal=ImageChops.difference(a.crop(box).convert('RGB'),b.crop(box).convert('RGB')).getbbox() is None
        summary.setdefault('neutral_pixels_unchanged',{})[gun]=equal
        assert equal,f'cold aiming appearance changed: {gun}'

for gun,title in (('deadbolt','데드볼트'),('rewinder','리와인더')):
    for command,caption in (('Cool','냉각'),('Reload','탄창 교체')):
        source=RUN/'after_ui'/f'{gun}_1920x1080_normal_{command}'
        frames=[]
        for path in sorted(source.glob('*.png')):
            with Image.open(path) as image:
                frame=Image.new('RGB',(w,h+30),'#111817')
                frame.paste(image.convert('RGB').crop(box),(0,30))
                ImageDraw.Draw(frame).text((8,7),f'{title} · {caption}',font=FONT,fill='#e8ddc1')
                frames.append(frame)
        assert frames,source
        frames[0].save(REPORT/f'{gun}_{command.lower()}.webp',save_all=True,append_images=frames[1:],duration=50,loop=0,lossless=True,method=4)
        summary.setdefault('native_clips',{})[gun+'_'+command]={'frames':len(frames),'sample_ms':50,'scale':1.0,'audio':False}

surface_root=ROOT/'qa_runtime/surface_fx_20261106/ui'
surface=json.loads((surface_root/'frames.json').read_text(encoding='utf-8-sig'))
assert not surface['failures'],surface['failures']
summary['surface_ui']={'checks':surface['checks'],'frames':len(surface['frames']),'failures':0}
for key,label in (('plain','몸체'),('metal','장갑'),('shield','차폐')):
    rows=[r for r in surface['frames'] if r['case']==key+'_1280x800' and r['profile']['kind']=='shot']
    chosen=min(rows,key=lambda row:abs(row['pulse']-0.20))
    x,y=(float(v.strip()) for v in chosen['point'].strip('()').split(','))
    with Image.open(surface_root/chosen['image']) as image:
        crop=image.crop((round(x)-110,round(y)-80,round(x)+110,round(y)+90)).convert('RGB')
        crop.save(REPORT/f'impact_{key}.png')
        ImageOps.grayscale(crop).save(REPORT/f'impact_{key}_gray.png')
    summary.setdefault('impact_samples',{})[key]={'image':chosen['image'],'pulse':chosen['pulse'],'profile':chosen['profile']}
shutil.copyfile(RUN/'after_ui/deadbolt_1920x1080_cooling_40.png',REPORT/'cooling_full.png')
shutil.copyfile(RUN/'after_ui/deadbolt_1920x1080_reload_40.png',REPORT/'reload_full.png')
(REPORT/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({k:v for k,v in summary.items() if k!='impact_samples'},ensure_ascii=False))
