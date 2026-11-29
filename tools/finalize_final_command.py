"""Select burst+3/three actions and make the public remaining clock exact."""
from pathlib import Path
import json,shutil
repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_final_command_20261123'
frozen=study/'frozen_project'
proof=study/'selected_patches.json'
if proof.exists():raise SystemExit('Preserve the selected candidate.')
patches={
 'redesign/central_guard.gd':[
 ('static var final_variant_for_qa := 0', '# Production: +3m for three movement ticks after each advance.\nstatic var final_variant_for_qa := 10'),
 ('static func march_remaining(enemy: Dictionary) -> int:', 'static func march_remaining(enemy: Dictionary, before_movement: bool = false) -> int:'),
 ('\treturn maxi(0,int(enemy.command_left)-3) if final_variant_for_qa in [10,11,12] else int(enemy.command_left)',
  '\t# Orders update before movement; public state is observed after that tick.\n\treturn maxi(0,int(enemy.command_left)-(period(enemy)-march_window(enemy))-(0 if before_movement else 1))'),
 ('static func march_source(enemies: Array, target: int) -> int:', 'static func march_source(enemies: Array, target: int, before_movement: bool = false) -> int:'),
 ('and march_remaining(source)>0:return i', 'and march_remaining(source,before_movement)>0:return i'),
 ('static func march_bonus(enemies: Array, target: int) -> int:\n\tvar source := march_source(enemies,target)',
  'static func march_bonus(enemies: Array, target: int, before_movement: bool = false) -> int:\n\tvar source := march_source(enemies,target,before_movement)')],
 'redesign/model.gd':[
 ('var command_bonus := Central.march_bonus(s.enemies,enemy_index)', 'var command_bonus := Central.march_bonus(s.enemies,enemy_index,true)')],
 'redesign/enemy_status_icons.gd':[
 ('{"icon":"march","value":"진군",', '{"icon":"march","value":"",'),
 ('"value":"%d행동" % int(enemy.command_left),"text":preload("res://redesign/central_guard.gd").intent(enemy)',
  '"value":"%d행동" % (preload("res://redesign/central_guard.gd").march_remaining(enemy) if preload("res://redesign/central_guard.gd").march_step(enemy)>0 and preload("res://redesign/central_guard.gd").march_remaining(enemy)>0 else int(enemy.command_left)),"text":preload("res://redesign/central_guard.gd").intent(enemy)')],
 'redesign/combat_log.gd':[
 ('static func add_encounter_details(node: Dictionary, state: Dictionary) -> void:', '''static func final_command_details(state: Dictionary) -> Dictionary:
	for enemy in state.get("enemies",[])+state.get("reinforcements",[]):
		if int(enemy.get("final_command_version",0))!=1:continue
		var commands=load("res://redesign/central_guard.gd")
		return {"version":1,"first":commands.RULER_FIRST_ORDER,"period":commands.period(enemy),"advance":commands.advance_step(enemy),"march":commands.march_step(enemy),"window":commands.march_window(enemy),"rally":commands.rally_step(enemy)}
	return {}

static func rule_set(run: Dictionary, state: Dictionary) -> Dictionary:
	var rules: Dictionary={"map": run.get("map_version",1), "region_id": run.region, "roster": run.get("roster_version", 0), "combat": state.get("combat_revision", 0), "recycle": state.get("recycle_version", 0), "ammo_supply": state.get("ammo_supply_version",0), "engine_transfer": state.get("engine_transfer_version",0)}
	var command: Dictionary=final_command_details(state)
	if not command.is_empty():rules.final_command=command
	return rules

static func add_encounter_details(node: Dictionary, state: Dictionary) -> void:'''),
 ('\tif state.has("engine_transfer_version"): entry.engine_transfer_version=int(state.engine_transfer_version)',
  '\tif state.has("engine_transfer_version"): entry.engine_transfer_version=int(state.engine_transfer_version)\n\tvar command: Dictionary=final_command_details(state)\n\tif not command.is_empty():entry.final_command=command'),
 ('"rules": {"map": run.get("map_version",1), "region_id": run.region, "roster": run.get("roster_version", 0), "combat": state.get("combat_revision", 0), "recycle": state.get("recycle_version", 0), "ammo_supply": state.get("ammo_supply_version",0), "engine_transfer": state.get("engine_transfer_version",0)},',
  '"rules": rule_set(run,state),')]
}
for rel,replacements in patches.items():
 p=frozen/rel;original=p.read_text(encoding='utf-8');candidate=original
 for old,new in replacements:
  assert candidate.count(old)==1,(rel,old,candidate.count(old))
  candidate=candidate.replace(old,new,1)
 backup=study/'pre_selected_sources'/rel;backup.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,backup)
 p.write_text(candidate,encoding='utf-8',newline='\n')
proof.write_text(json.dumps({'patches':patches,'scope':'selected mode10; public remaining clock excludes already-consumed movement tick; actual trajectories unchanged. Small derived march glyph and per-encounter/export provenance.'},ensure_ascii=False,indent=2),encoding='utf-8')
print('Selected three-action +3 march; fixed remaining-clock semantics and recorded rule provenance.')
