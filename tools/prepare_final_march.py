"""Compare a sustained, interruptible command with the instant-pull probes."""
from pathlib import Path
import json,shutil

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_final_command_20261123'
frozen=study/'frozen_project'
proof=study/'march_patches.json'
if proof.exists():raise SystemExit('Preserve the march experiment.')
patches={
 'redesign/central_guard.gd':[
 ('final_variant_for_qa in [4,5]', 'final_variant_for_qa in [4,5,9]'),
 ('static func active(enemy: Dictionary) -> bool:', '''static func march_step(enemy: Dictionary) -> int:
	return int({6:2,7:3,8:4,9:3}.get(final_variant_for_qa,0)) if final_command(enemy) else 0

static func march_source(enemies: Array, target: int) -> int:
	if target<0 or target>=enemies.size() or not active(enemies[target]) or int(enemies[target].hp)<=0 or int(enemies[target].speed)<=0:return -1
	for i in range(enemies.size()):
		var source: Dictionary=enemies[i]
		if source.get("species","")==RULER and march_step(source)>0 and int(source.hp)>0 and int(source.get("jammed",0))==0 and source.get("command_order","")=="shield":return i
	return -1

static func march_bonus(enemies: Array, target: int) -> int:
	var source := march_source(enemies,target)
	return march_step(enemies[source]) if source>=0 else 0

static func active(enemy: Dictionary) -> bool:''')],
 'redesign/model.gd':[
 ('\t\t\tif Roles.enabled(s):step=Roles.movement(e,step)',
  '\t\t\tvar command_bonus := Central.march_bonus(s.enemies,enemy_index)\n\t\t\tstep += command_bonus\n\t\t\tif Roles.enabled(s):step=Roles.movement(e,step)'),
 ('\t\t\t\tif Roles.enabled(s):events[-1].slow_left=int(e.get("slow_left",0))',
  '\t\t\t\tif Roles.enabled(s):events[-1].slow_left=int(e.get("slow_left",0))\n\t\t\t\tif command_bonus>0:events[-1].command_bonus=command_bonus')]
}
for rel,replacements in patches.items():
 p=frozen/rel;original=p.read_text(encoding='utf-8');candidate=original
 for old,new in replacements:
  assert candidate.count(old)==1,(rel,old)
  candidate=candidate.replace(old,new,1)
 backup=study/'pre_march_sources'/rel;backup.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,backup)
 p.write_text(candidate,encoding='utf-8',newline='\n')
proof.write_text(json.dumps({'patches':patches,'scope':'variants6/7/8 sustain +2/+3/+4 while ruler is alive, unjammed, between advance and next rally;9 +3/rally8. New entrants participate; commander death/jam stops bonus, slow halves augmented movement. Instant advance2, first4/period6 unchanged.'},ensure_ascii=False,indent=2),encoding='utf-8')
print('Installed sustained march probes; production untouched.')
