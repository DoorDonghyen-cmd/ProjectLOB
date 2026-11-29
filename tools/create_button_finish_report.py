"""Package actual Godot captures; no painted or generated game UI."""
import json
import shutil
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[1]
RUNTIME = REPO / 'qa_runtime/button_finish_20261125'
REPORT = REPO / 'docs/qa/reports/button_finish_2026-11-25'
REPORT.mkdir(parents=True, exist_ok=True)
FONT = ImageFont.truetype('C:/Windows/Fonts/arial.ttf', 24)
SCREENS = ['forge_selected', 'shop_selected', 'build_comparison', 'settings', 'combat_parts_detail', 'homecoming']

def run_dir(phase):
    return RUNTIME / phase / 'qa_runtime/art_finish_20261125'

for screen in SCREENS:
    result = Image.new('RGB', (1920, 580), '#111516')
    draw = ImageDraw.Draw(result)
    for i, phase in enumerate(['before', 'after']):
        name = f'{screen}_1920x1080.png'
        source = run_dir(phase) / name
        shutil.copyfile(source, REPORT / f'{phase}_{name}')
        with Image.open(source) as im:
            # Native x2 becomes x1: integer downsample, no filtering of pixel edges.
            result.paste(im.convert('RGB').resize((960, 540), Image.Resampling.NEAREST), (960*i, 40))
        draw.text((960*i+16, 8), phase.upper(), font=FONT, fill='#e4ddca')
    result.save(REPORT / f'{screen}_comparison.png')

states = json.loads((run_dir('states_final')/'buttons.json').read_text('utf-8'))
plate = Image.new('RGB', (440*5, 170), '#111516')
draw = ImageDraw.Draw(plate)
for i, state in enumerate(['normal','hover','pressed','focus','disabled']):
    row = next(row for row in states if row['screen']==f'action_{state}')
    b = next(b for b in row['buttons'] if b['name']=='Apply')
    x,y,w,h = b['rect']
    name = f'action_{state}_1920x1080.png'
    shutil.copyfile(run_dir('states_final')/name, REPORT/name)
    with Image.open(run_dir('states_final')/name) as im:
        crop = im.convert('RGB').crop((int(x)-12,int(y)-12,int(x+w)+12,int(y+h)+12))
        plate.paste(crop,(440*i+12,48))
    draw.text((440*i+12,10),state.upper(),font=FONT,fill='#e4ddca')
plate.save(REPORT/'action_states.png')
shutil.copyfile(run_dir('states_final')/'boss_reward_1280x800.png',REPORT/'boss_reward_1280x800.png')
shutil.copyfile(RUNTIME/'geometry.json', REPORT/'geometry.json')

cards = []
names = ['공방 실행','단말기 구매','파츠 장착','설정 선택','전투 상세 닫기','귀환 결과 보기']
for screen, title in zip(SCREENS, names):
    links = ' · '.join(f'<a href="{phase}_{screen}_1920x1080.png">{label} 원본</a>' for phase,label in [('before','수정 전'),('after','수정 후')])
    cards.append(f'<section><h2>{title}</h2><p>{links}</p><img src="{screen}_comparison.png" alt="{title} 전후 실제 Godot 화면"></section>')
html='''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>ORVASK 버튼 개편</title>
<style>body{background:#101415;color:#e4ddca;font:16px/1.6 sans-serif;margin:24px auto;max-width:1920px;padding:0 20px}a{color:#d9ccaa}h1{font-size:26px}h2{font-size:20px}section{border-top:1px solid #424a47;margin-top:28px}img{width:100%;height:auto}p{max-width:1000px}</style>
<h1>버튼 재질·폭 개편 — 실제 Godot 화면</h1><p>왼쪽 수정 전 / 오른쪽 수정 후. 동일한 1920×1080 창을 정수 절반 크기로 나열했습니다. 링크에서 원본을 볼 수 있습니다. 화면 구도와 선택 카드는 유지하고, 실행 버튼의 황동 채움과 과도한 늘어남을 정리했습니다.</p>
'''+''.join(cards)+'''<section><h2>실제 입력 상태</h2><p>일반 · 마우스 호버 · 누름 유지 · 키보드 포커스 · 비활성. 마우스 누름은 밖에서 취소했으며, 비활성 클릭과 함께 지출이 발생하지 않았습니다.</p><img src="action_states.png" alt="다섯 버튼 상태"></section><section><h2>보스 보상</h2><img src="boss_reward_1280x800.png" alt="현재 보스 보상 버튼"></section></html>'''
(REPORT/'index.html').write_text(html,encoding='utf-8')
print(REPORT)
