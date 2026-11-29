from pathlib import Path
import json,shutil
repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_final_command_20261123'
p=study/'frozen_project/redesign/central_guard.gd'
proof=study/'window_patches.json'
if proof.exists():raise SystemExit('Preserve existing burst-window probes.')
changes=[
 ('{6:2,7:3,8:4,9:3}', '{6:2,7:3,8:4,9:3,10:3,11:4,12:5}'),
 ('static func march_source(enemies: Array, target: int) -> int:', '''static func march_remaining(enemy: Dictionary) -> int:
	if not final_command(enemy) or enemy.get("command_order","")!="shield":return 0
	return maxi(0,int(enemy.command_left)-3) if final_variant_for_qa in [10,11,12] else int(enemy.command_left)

static func march_source(enemies: Array, target: int) -> int:'''),
 ('and source.get("command_order","")=="shield":return i', 'and march_remaining(source)>0:return i')]
original=p.read_text(encoding='utf-8');candidate=original
for old,new in changes:
 assert candidate.count(old)==1,old
 candidate=candidate.replace(old,new,1)
shutil.copy2(p,study/'central.before_window.gd.txt')
p.write_text(candidate,encoding='utf-8',newline='\n')
proof.write_text(json.dumps({'patches':changes,'scope':'modes10/11/12: +3/+4/+5 for first3 actions after advance, then3 ordinary actions before rally; no first/period, HP, resource or damage changes'},ensure_ascii=False,indent=2),encoding='utf-8')
print('Added three-action march burst and three-action ordinary-movement window.')
