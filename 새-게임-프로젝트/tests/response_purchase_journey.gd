extends "res://tests/late_response_selective.gd"
## Public inventory policy: compare one/two actual singles with part swaps/keep.
## The cap belongs to the observation policy, not the game's purchase rules.
## Shared QA decisions: safe cooling before forced overheat; spend actual late funds.
## CounterDecisions=original remains available for historical replay.
const DECISION_POLICY_VERSION := 1
var response_stats: Dictionary = {}
var cooling_changes: Array = []

func decision_mode() -> String:
	var requested := OS.get_environment("QA_COUNTER_DECISIONS")
	return requested if requested in ["original", "heat", "budget", "both"] else "both"

func reserve(c) -> int:
	if decision_mode() in ["budget", "both"] and c.region_number() >= 5:
		return 0
	return super.reserve(c)

func pick_action(m: Model) -> Dictionary:
	var chosen: Dictionary = super.pick_action(m)
	if decision_mode() not in ["heat", "both"] or m != battle_model or chosen.kind != "fire" or int(m.s.heat) <= 0:
		return chosen
	var before := m.serialized_state()
	var shot := Model.new()
	shot.s = Model.simulation_state(m.s)
	var accepted := act(shot, chosen)
	check(m.serialized_state() == before, "public fire preview preserves actual state and RNG")
	# Preserve finishing shots; only replace a surviving, visibly forced overheat.
	if not accepted or shot.s.phase in ["reward", "won"]:
		return chosen
	if shot.s.history.back().detail.get("forced_cooling", {}).is_empty():
		return chosen
	var cool := Model.new()
	cool.s = Model.simulation_state(m.s)
	var safe: bool = cool.cool_magazine() and cool.s.phase != "lost"
	check(m.serialized_state() == before, "public cooling preview preserves actual state and RNG")
	if not safe:
		return chosen
	cooling_changes.append({"region": active_campaign.region_number(), "floor": active_campaign.s.floor,
		"turn": int(m.s.turns) - battle_start_turn, "heat": m.s.heat, "rounds": chosen.rounds,
		"fire_turns": int(shot.s.turns) - int(m.s.turns), "cool_turns": int(cool.s.turns) - int(m.s.turns)})
	return {"kind": "cool", "reason": "visible forced cooling avoided; current manual cool survives"}

func response_limit(c, desired: String) -> int:
	var cap := 1 if growth_arm=="mixed" or OS.get_environment("QA_RESPONSE_ONE")=="1" else 2
	var count: int=transactions.filter(func(tx):return tx.action=="counter_ammo").size()
	return 0 if count>=cap else super.response_limit(c,desired)
func shop_step(c) -> bool:
	var requested:=growth_arm
	if requested=="mixed":OS.set_environment("QA_RESPONSE_ONE","1");growth_arm="ammo"
	var accepted: bool=super.shop_step(c)
	growth_arm=requested;OS.set_environment("QA_RESPONSE_ONE","0")
	return accepted
func act(m: Model, action: Dictionary) -> bool:
	var accepted: bool=super.act(m,action)
	if accepted and m==battle_model and action.kind=="fire":
		for shot in m.s.history.back().detail.get("results",[]):
			var id: String=shot.id
			if not transactions.any(func(tx):return tx.action=="counter_ammo" and tx.detail.id==id):continue
			if not response_stats.has(id):response_stats[id]={"fired":0,"primary":0,"secondary":0,"heat":0,"blocked":0,"interrupted":0,"armor_removed":0,"slowed":0}
			var stats: Dictionary=response_stats[id]
			stats.fired+=1;stats.primary+=int(shot.get("damage",0));stats.heat+=int(shot.get("heat_added",0));stats.blocked+=int(shot.get("blocked_hits",0))
			for event in shot.get("secondary",[]):stats.secondary+=int(event.get("damage",0))
			for key in ["interrupted","armor_removed","slowed"]:stats[key]+=int(shot.get(key,0))
	return accepted
func run() -> void:
	await super.run()
	var path:=OS.get_environment("QA_OUTPUT_DIR").path_join("result.json")
	var result: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	result.response_stats=response_stats
	result.decision_policy_version=DECISION_POLICY_VERSION
	result.decision_mode=decision_mode()
	result.cooling_changes=cooling_changes
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
