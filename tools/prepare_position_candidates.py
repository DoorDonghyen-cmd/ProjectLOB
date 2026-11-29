"""Install reversible numeric probes only in the isolated Godot copy."""
from pathlib import Path
import hashlib
import json
import shutil

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_position_layers_20261123'
frozen=study/'frozen_project'
proof=study/'numeric_probes.json'
if proof.exists():raise SystemExit('Preserve existing numeric experiment.')
changes={
 'redesign/part_tuning.gd': [('static func opening_factor(state: Dictionary) -> Variant:\n\treturn 2.5 if star(state, "opening") > 0 else 2',
 '''static func opening_factor(state: Dictionary) -> Variant:
	if preload("res://tests/position_layer_config.gd").mode & 1:return 2.0 if star(state,"opening")>0 else 1.5
	return 2.5 if star(state, "opening") > 0 else 2''')],
 'redesign/samples/opening_build/third_striker_trial.gd': [
 ('static func multiplier(state: Dictionary) -> Variant:\n\treturn 3.5 if upgraded(state) else 3',
 '''static func multiplier(state: Dictionary) -> Variant:
	if preload("res://tests/position_layer_config.gd").mode & 1:return 2.5 if upgraded(state) else 2.0
	return 3.5 if upgraded(state) else 3'''),
 ('static func multiplier_label(state: Dictionary) -> String:\n\treturn "×3.5" if upgraded(state) else "×3"',
 '''static func multiplier_label(state: Dictionary) -> String:
	if preload("res://tests/position_layer_config.gd").mode & 1:return "×"+str(multiplier(state))
	return "×3.5" if upgraded(state) else "×3"''')],
 'redesign/growth_structure.gd': [('\treturn level * (2 if Content.hit_count(id, state) <= 1 else 1)',
 '\tif preload("res://tests/position_layer_config.gd").mode & 2:return level\n\treturn level * (2 if Content.hit_count(id, state) <= 1 else 1)')]
}
for rel,patches in changes.items():
 p=frozen/rel;original=p.read_text(encoding='utf-8');candidate=original
 for old,new in patches:
  assert candidate.count(old)==1,(rel,old)
  candidate=candidate.replace(old,new,1)
 before=study/'numeric_originals'/rel;before.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,before)
 p.write_text(candidate,encoding='utf-8',newline='\n')
proof.write_text(json.dumps({'patches':changes,'scope':'QA numeric probes only: 0 baseline,1 softer opening/third,2 single-hit mastery slope +1,3 both'},ensure_ascii=False,indent=2),encoding='utf-8')
source=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
for p in (source/'tests').glob('position_layer*.gd'):shutil.copy2(p,frozen/'tests'/p.name)
print('Installed three QA-only numeric alternatives; production untouched.')
