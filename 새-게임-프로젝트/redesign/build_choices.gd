extends RefCounted
## Acquisition follows owned ammunition as well as the equipped core. No set bonus.
const Ammo=preload("res://redesign/content.gd")
const Focus=preload("res://redesign/focus_build.gd")
const Ember = preload("res://redesign/conditional_parts.gd")
const Tags = preload("res://redesign/tag_build.gd")
const MODULES:={
	"bore":["coil","igniter","rammer","compression_sink","radiator"],
	"arc":["capacitor","reclaimer","rammer","chain_sink"],
	"precise":["duplex","sequencer","third_striker","breaker","reclaimer","resonator","tally"],
	"pierce":["lens","third_striker","afterburner","opening","sequencer"],
	"vent":["chain_sink","afterburner","ember_core","compression_sink"],
	"push":["rammer","coil","igniter","radiator"]}
const SIGNATURE:={"bore":"coil","arc":"capacitor","precise":"third_striker","pierce":"third_striker","vent":"chain_sink","push":"rammer"}
const BOSS_FITS := {
	"bore": [Ember.PART, "igniter"],
	"precise": ["duplex", "tally", "third_striker"],
	"pierce": ["opening", "third_striker"],
	"bypass": ["opening", "third_striker"],
	"chase": ["reclaimer", "opening"],
	"vent": ["chain_sink", "opening"],
	"arc": ["reclaimer", "chain_sink"],
	"push": ["opening", "third_striker"],
}

static func first_boss_part(pool: Array, state: Dictionary, match_equipped: bool = false) -> String:
	var high_grade := pool.filter(func(id): return Ammo.part_grade(id, state) == 1)
	var main := family(state)
	var matching := modules(high_grade, state)
	if match_equipped and main == "bore" and Ammo.has_part(state, "coil") and high_grade.has("igniter"):
		return "igniter"
	for id in BOSS_FITS.get(main, []) + matching + ["reclaimer", "supply", "opening", "chain_sink"]:
		if high_grade.has(id): return id
	return str(high_grade[0]) if not high_grade.is_empty() else ""

static func final_elite_part(pool: Array, state: Dictionary, owned: Array) -> String:
	var main := family(state)
	var preferred: Array = BOSS_FITS.get(main, []).duplicate()
	# Keep the third-shot payoff usable with a hot deck that already owns the multiplier.
	var hot_main: Array = state.deck.filter(func(id): return Ammo.source_id(str(id)) == main and Ammo.heat_cost(str(id)) >= 3)
	if owned.has("third_striker") and hot_main.size() >= 3:
		preferred.push_front("chain_sink")
	preferred.append_array(["reclaimer", "supply"])
	for id in preferred:
		if pool.has(id) and Ammo.part_grade(id, state) == 1: return id
	return ""

static func opening_part(pool: Array, state: Dictionary) -> String:
	var main := family(state)
	var preferred := str({"bore": "coil", "arc": "capacitor", "pierce": "lens", "bypass": "lens", "push": "rammer"}.get(main, ""))
	var support: bool = state.deck.any(func(id): return not Ammo.is_attack(str(id)))
	for id in [preferred, "support_link" if support else "reload_vent", "magazine_tail"]:
		if pool.has(id): return id
	return ""

static func field_common_part(pool: Array, state: Dictionary) -> String:
	var common := opening_part(pool, state)
	if not common.is_empty() and not Ammo.STARTER_PARTS.has(common): return common
	var deck: Array = state.deck
	var support_count := deck.filter(func(id): return not Ammo.is_attack(str(id))).size()
	# An affordable heat-limit option matters when a deck repeatedly draws hot attacks.
	# Keep the Reactor's existing choice, since its overheat opens an extra shot.
	if pool.has("radiator") and support_count < 3 and not Ammo.reactor_enabled(state):
		var main := family(state)
		var hot_main := deck.filter(func(id): return Ammo.source_id(str(id)) == main and Ammo.heat_cost(str(id)) >= 3)
		if hot_main.size() >= 3 and not Ammo.active_parts(state).any(func(id): return id in [Ember.HEAT, "ember_core", "thermal_drive"]):
			return "radiator"
	return common

static func family(state: Dictionary)->String:return Ammo.source_id(Focus.main_round(state)) if not Focus.main_round(state).is_empty() else ""
static func modules(pool: Array,state: Dictionary)->Array:
	var wanted: Array=MODULES.get(family(state),[]).duplicate()
	# Tag build: tag parts fit any main round through its tags.
	if Tags.enabled(state): wanted.append_array(tag_modules(state))
	if Tags.shared_offerable(state): wanted.append(Tags.SHARED_SINGLE)
	if Tags.shared_offerable(state, Tags.SHARED_FIRE): wanted.append(Tags.SHARED_FIRE)
	if Ember.enabled(state) and Ammo.has_incendiary_round(state): wanted.append(Ember.PART)
	if Ember.expanded(state):
		wanted.append(Ember.HEAT)
		if state.get("deck", []).any(func(id): return Ammo.source_id(str(id)) == "disrupt"): wanted.append(Ember.CONTROL)
	if state.get("deck",[]).any(func(id):return Ammo.source_id(str(id))=="disrupt") and not wanted.has("rammer"):wanted.append("rammer")
	if Ammo.equipped_parts(state).any(func(id):return id in ["volley_drive","siege_drive"]) and not wanted.has("capacitor"):wanted.append("capacitor")
	return pool.filter(func(id):return (wanted.has(id) or (Ammo.collectible_drives(state) and Ammo.STARTER_PARTS.has(id))) and not Ammo.is_core_part(id, state) and not Ammo.DRIVE_PARTS.has(id))
## Tag parts that read a tag the main round carries, plus the tag-free ones
## (conditional multipliers, magazine variety, copy).
static func tag_modules(state: Dictionary)->Array:
	var Tags=preload("res://redesign/tag_build.gd")
	var main:=Focus.main_round(state)
	var carried: Array=Tags.tags(state,main) if not main.is_empty() else []
	return Tags.PARTS.keys().filter(func(id):return not Tags.PARTS[id].has("tag") or carried.has(str(Tags.PARTS[id].tag)))
static func signature(state: Dictionary)->String:return str(SIGNATURE.get(family(state),""))
static func role(id: String, state: Dictionary = {})->String:
	if id in ["coil","inferno","igniter",Ember.PART]:return "불길"
	if id in ["momentum","rammer",Ember.CONTROL]:return "제어"
	if id in ["arc_splitter","capacitor","reclaimer"]:return "전이"
	if id in ["third_striker","opening","afterburner","sequencer","duplex","lens","resonator"]:return "직접 화력"
	if id in ["support_link","magazine_tail"]:return "발사 순서"
	if id=="reload_vent":return "발열"
	if Ammo.collectible_drives(state) and Ammo.DRIVE_PARTS.has(id):return "구동"
	if id=="tally":return "성장"
	return "운용"
static func shop_ammo(state: Dictionary,node: Dictionary,revision: int)->String:
	var main:=Focus.supply_round(state)
	if main.is_empty():return ""
	var supports: Array=Focus.supports_for(state,Ammo.source_id(main))
	var slot:=posmod(int(node.id)+int(state.seed)+revision,3)
	if slot==1:
		var upgraded:=Focus.upgrade(main)
		if not upgraded.is_empty():return upgraded
	if slot==2:
		var fewest:=1000000;var candidates: Array=[]
		for id in supports:
			var count: int=state.deck.filter(func(held):return Ammo.source_id(str(held))==Ammo.source_id(id)).size()
			if count<fewest:fewest=count;candidates=[id]
			elif count==fewest:candidates.append(id)
		if not candidates.is_empty():return candidates[posmod(int(node.id)+revision,candidates.size())]
	return main
