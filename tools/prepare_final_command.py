"""Create a scoped final-ruler movement probe in the isolated study."""
from pathlib import Path
import json
import shutil

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_final_command_20261123'
frozen=study/'frozen_project'
proof=study/'candidate_patches.json'
if proof.exists():raise SystemExit('Preserve the existing final-command experiment.')
patches={
 'redesign/central_guard.gd':[
 ('const RALLY_ADVANCE := 4', '''const RALLY_ADVANCE := 4
const FINAL_COMMAND_VERSION := 1
# 0 original, 1 advance4, 2 advance8, 3 advance12, 4 rally8, 5 advance8+rally8.
static var final_variant_for_qa := 0

static func final_command(enemy: Dictionary) -> bool:
	return int(enemy.get("final_command_version",0))==FINAL_COMMAND_VERSION

static func advance_step(enemy: Dictionary) -> int:
	return int({1:4,2:8,3:12,5:8}.get(final_variant_for_qa,ADVANCE)) if final_command(enemy) else ADVANCE

static func rally_step(enemy: Dictionary) -> int:
	return 8 if final_command(enemy) and final_variant_for_qa in [4,5] else RALLY_ADVANCE'''),
 ('\t\t\tif order=="advance":\n\t\t\t\tfor i', '\t\t\tif order=="advance":\n\t\t\t\tvar step := advance_step(source)\n\t\t\t\tfor i'),
 ('ally.distance=maxi(0,before-ADVANCE)', 'ally.distance=maxi(0,before-step)'),
 ('"amount":ADVANCE}', '"amount":step}'),
 ('\t\t\t\t\tally.distance=maxi(0,before-RALLY_ADVANCE)', '\t\t\t\t\tvar step := rally_step(source)\n\t\t\t\t\tally.distance=maxi(0,before-step)'),
 ('"amount":RALLY_ADVANCE,"tactic":"rally"', '"amount":step,"tactic":"rally"'),
 ('\tif not enemy.has("central_version"): return not NAMES.has', '''	var final_version: Variant=enemy.get("final_command_version",0)
	if not ((final_version is int or final_version is float) and is_finite(final_version) and final_version==int(final_version) and final_version>=0 and final_version<=FINAL_COMMAND_VERSION):return false
	if final_version==1 and (enemy.get("species","")!=RULER or not rally(enemy) or int(enemy.get("faction_version",0))!=1 or int(enemy.get("faction_region",-1))!=4):return false
	if not enemy.has("central_version"): return not NAMES.has''')],
 'redesign/faction_combat.gd':[
 ('\t# Automatic targeting: the exposed support', '''		if int(state.get("fire_control_version",0))==1 and int(node.region)==4 and node.kind=="boss" and enemy.get("species","")=="tower_ruler" and int(enemy.get("central_version",0))==5:
			var commands=load("res://redesign/central_guard.gd")
			if commands.final_variant_for_qa!=0:enemy.final_command_version=commands.FINAL_COMMAND_VERSION
	# Automatic targeting: the exposed support''')]
}
for rel,replacements in patches.items():
    p=frozen/rel;original=p.read_text(encoding='utf-8');candidate=original
    for old,new in replacements:
        assert candidate.count(old)==1,(rel,old,candidate.count(old))
        candidate=candidate.replace(old,new,1)
    reverse=candidate
    for old,new in reversed(replacements):reverse=reverse.replace(new,old,1)
    assert reverse==original
    backup=study/'original_sources'/rel;backup.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,backup)
    p.write_text(candidate,encoding='utf-8',newline='\n')
proof.write_text(json.dumps({'patches':patches,'scope':'new map6 final ruler only; first4/period6, HP, shields, speed, resources, acquisition and input unchanged'},ensure_ascii=False,indent=2),encoding='utf-8')
previous=json.loads((repo/'qa_runtime/ammo_growth_position_layers_20261123/cases.json').read_text(encoding='utf-8'))
cases=[r for r in previous['cases'] if r['region']==6]
(study/'cases.json').write_text(json.dumps({'cases':cases},ensure_ascii=False,indent=2),encoding='utf-8')
source=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
for p in (source/'tests').glob('final_command*.gd'):shutil.copy2(p,frozen/'tests'/p.name)
print('Installed final-command movement probes for',len(cases),'actual earned final entries.')
