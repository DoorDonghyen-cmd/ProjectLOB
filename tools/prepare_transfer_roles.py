"""Install three independently subtractable transfer rules in the QA copy first."""
from pathlib import Path
import json,hashlib
repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_transfer_roles_20261123'
frozen=study/'frozen_project'
manifest=study/'candidate_patches.json'
if manifest.exists():raise SystemExit('Preserve the installed candidate and evidence.')
patches={
'damage_engines.gd':[
 ('const SIEGE_STAR_PERCENT := 30','''const SIEGE_STAR_PERCENT := 30
const TRANSFER_VERSION := 1
static var transfer_variant_for_qa := 7

static func transfer_enabled(state: Dictionary) -> bool:
	return int(state.get("engine_transfer_version",0))==TRANSFER_VERSION

static func transfer_valid(state: Dictionary) -> bool:
	var version: Variant=state.get("engine_transfer_version",0)
	if not (version is int or version is float) or not is_finite(version) or version!=int(version) or version<0 or version>TRANSFER_VERSION:return false
	return version==0 or (Content.PartsV3.enabled(state) and int(state.get("weapon_magazine_version",0))==1 and int(state.get("focus_build_version",0))==1)

static func permits_overflow(state: Dictionary, boosted: bool, projectile: bool) -> bool:
	if not transfer_enabled(state):return true
	if transfer_variant_for_qa & 1 and projectile:return false
	return not (transfer_variant_for_qa & 2) or boosted''')],
'live_campaign.gd':[
 ('\t_enable_ammo_supply()\n', '\t_enable_ammo_supply()\n\t_enable_engine_transfer()\n'),
 ('func _enable_ammo_supply() -> void:', '''func _enable_engine_transfer() -> void:
	if int(s.get("map_version",0))>=6 and _supports_flow() and Ammo.PartsV3.enabled(model.s) and Model.Engines.transfer_variant_for_qa!=0:
		model.s.engine_transfer_version=Model.Engines.TRANSFER_VERSION

func _enable_ammo_supply() -> void:''')],
'model.gd':[
 ('\tif not Content.Supply.valid(source): return false','\tif not Content.Supply.valid(source): return false\n\tif not Engines.transfer_valid(source): return false'),
 ('\t\tvar remainder := Engines.siege_overflow(s, maxi(0, first_hit - hp_before)) if requested_hits == 1 and blocked_hits == 0 and active_parts.has("siege_drive") else 0',
  '\t\tvar carry_ready := Engines.permits_overflow(s,dmg_buff>0 or factor>1,Ranged.is_projectile(index))\n\t\tvar remainder := Engines.siege_overflow(s, maxi(0, first_hit - hp_before)) if requested_hits == 1 and blocked_hits == 0 and active_parts.has("siege_drive") and carry_ready else 0'),
 ('engine_percent,pen,active_parts,gate_percent,overdrive_percent)\n\t\tsecondary = relay.events', 'engine_percent,pen,active_parts,gate_percent,overdrive_percent,int(e.distance))\n\t\tsecondary = relay.events'),
 ('func _engine_relay(id: String, remaining: int, overflow: int, base: int, factor: float, percent: int, pen: int, parts: Array, gate_percent: int = 100, overdrive_percent: int = 100) -> Dictionary:',
  '''func _overflow_target(impact_distance: int) -> int:
	var selected := -1
	var distance := 2147483647
	for candidate in active_targets():
		if Engines.transfer_variant_for_qa & 1 and Ranged.is_projectile(candidate):continue
		var value := int(target_entity(candidate).distance)
		# Same-depth formations remain hittable; never bounce toward the player.
		if Engines.transfer_variant_for_qa & 4 and value<impact_distance:continue
		if value<distance or (value==distance and Ranged.is_projectile(candidate)):
			selected=candidate;distance=value
	return selected

func _engine_relay(id: String, remaining: int, overflow: int, base: int, factor: float, percent: int, pen: int, parts: Array, gate_percent: int = 100, overdrive_percent: int = 100, impact_distance: int = -1) -> Dictionary:'''),
 ('\twhile remaining>0 or overflow>0:\n\t\tvar next := target_index()', '\twhile remaining>0 or overflow>0:\n\t\tvar next := _overflow_target(impact_distance) if overflow>0 and Engines.transfer_enabled(s) else target_index()'),
 ('events.append({"kind":"overflow" if is_overflow else "relay","target":next,"damage":dealt,', 'events.append({"kind":"overflow" if is_overflow else "relay","target":next,"impact_distance":impact_distance,"target_distance":int(other.distance),"damage":dealt,')]
}
saved={}
for name,changes in patches.items():
    path=frozen/'redesign'/name
    original=path.read_text(encoding='utf-8');candidate=original
    for a,b in changes:
        expected=2 if name=='live_campaign.gd' and a=='\t_enable_ammo_supply()\n' else 1
        assert candidate.count(a)==expected,(name,a,candidate.count(a))
        candidate=candidate.replace(a,b)
    reverse=candidate
    for a,b in reversed(changes):reverse=reverse.replace(b,a)
    assert reverse==original,name
    out=study/'original_sources/redesign'/name;out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(path.read_bytes())
    path.write_text(candidate,encoding='utf-8')
    saved[name]=changes
manifest.write_text(json.dumps({'patches':saved,'variants':{'0':'legacy','1':'no overflow from/to projectiles','2':'boost-card preparation required','4':'no frontward transfer','7':'combined'},'scope':'candidate in independent project first; direct damage/volley remainder unchanged'},ensure_ascii=False,indent=2),encoding='utf-8')
source=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
for p in (source/'tests').glob('transfer_roles*.gd'):(frozen/'tests'/p.name).write_bytes(p.read_bytes())
cases=[]
for mode,name in [('legacy_supply','points.json'),('factory_supply','factory_points.json')]:
    for item in json.loads((repo/'qa_runtime/ammo_growth_supply_identity_20261123'/name).read_text())['points']:
        cases.append(dict(id=mode+'_'+item['id'],source=item['point']['entry'],gun=item['gun'],region=item['point']['region'],role=item['point']['role'],current_acquisition=True,controlled_elite=False))
for run_id in ['single_mixed_394886','amplifier_mixed_394886','amplifier_focus_394886']:
    folder=repo/'qa_runtime/ammo_growth_common_rules_20261123/main'/run_id
    result=json.loads((folder/'result.json').read_text())
    row=next(b for b in result['battles'] if b['display_region']==2 and b['kind']=='boss')['before']
    path=folder/f"entry_{row['raw_region']}_{row['floor']}_{row['node']}.json"
    cases.append(dict(id='early_'+run_id,source=str(path).replace('\\','/'),gun=run_id.split('_')[0],region=2,role='boss',current_acquisition=True,controlled_elite=False))
old=json.loads((repo/'qa_runtime/ammo_growth_faction_pressure_20261123/cases.json').read_text())['cases']
cases += [dict(c,id='historical_'+c['id']) for c in old if not c['current_acquisition'] and c['region']==6 and c['role'] in ['elite','boss']]
(study/'cases.json').write_text(json.dumps({'cases':cases},ensure_ascii=False,indent=2),encoding='utf-8')
print('Prepared independent candidate:',len(cases),'earned/historical entries, five rule masks.')
