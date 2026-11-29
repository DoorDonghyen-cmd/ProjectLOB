extends RefCounted
const Live = preload("res://redesign/live_campaign.gd")
const Factions = preload("res://redesign/faction_combat.gd")

static func make(region: int, floor_value: int = 1, role: String = "normal", gun: String = "single", seed_value: int = 17, baseline: bool = false):
	var c:=Live.new()
	c.draw_seed_for_replay=func():return str(seed_value)
	c.start(gun,seed_value,0,"balanced",6,"work",true)
	c.advance_departure(true)
	c.s.region=region
	var rooms: Array=c.current_nodes().filter(func(n):
		return n.kind=="boss" if role=="boss" else n.kind=="combat" and bool(n.get("elite",false))==(role=="elite") and int(n.floor)>=floor_value)
	if rooms.is_empty(): return null
	var n: Dictionary=rooms.front()
	c.s.node=n.id;c.s.floor=n.floor
	Factions.disabled_for_qa=baseline
	c._begin_combat(n)
	Factions.disabled_for_qa=false
	return c

static func load_deck(m, deck: Array, seed_value: int) -> void:
	var preserved: Dictionary={}
	for key in ["enemies","reinforcements","encounter_total","deployed","encounter_id","encounter_name","floor","wave"]:
		preserved[key]=m.s.get(key)
	m.s.deck=deck.duplicate()
	m.begin_encounter(0,str(seed_value))
	for key in preserved:m.s[key]=preserved[key]
	m.assign_opening_lanes()
	m.trial_load_magazine()
	m.s.fire_heat_trial.rounds=1
