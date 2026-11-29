from pathlib import Path
import json,shutil
repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_final_command_20261123'
path=study/'cases.json'
original=json.loads(path.read_text(encoding='utf-8'))
if any('prelude' in r for r in original['cases']):raise SystemExit('Prelude index already exists.')
shutil.copy2(path,study/'cases.initial.json')
for item in original['cases']:
    source=Path(item['source'])
    prelude=list(source.parent.glob('exit_4_8_*.json'))
    assert len(prelude)==1,(item['id'],prelude)
    item['prelude']=str(prelude[0]).replace('\\','/')
    data=json.loads(source.read_text(encoding='utf-8'))
    item['final_draw']=next(h['detail']['draw_seed'] for h in reversed(data['combat']['history']) if h['action']=='encounter')
path.write_text(json.dumps(original,ensure_ascii=False,indent=2),encoding='utf-8')
print('Indexed real floor8 reward saves and original final draw for all four loadouts.')
