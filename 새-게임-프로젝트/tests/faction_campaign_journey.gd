extends "res://tests/faction_combat_compare.gd"
## Naturally earned six-region continuation. No substituted decks or draw search.
var campaign_runs: Array = []
var decisions: Array = []
var paid_regions: Array = []
var active_campaign = null
var battle_start_turn := 0
var tool_uses: Array = []

func pick_action(m: Model) -> Dictionary:
	var chosen: Dictionary = super.pick_action(m)
	if OS.get_environment("QA_OWNED_TOOLS") != "1" or active_campaign == null: return chosen
	var tools: Array = m.s.get("tools", [])
	var close: bool = m.s.enemies.any(func(e): return int(e.hp) > 0 and int(e.distance) <= 2 * maxi(1, int(e.speed)))
	var pressure: bool = Model.Ranged.active(m.s).any(func(p): return Model.Ranged.arrival(p) <= 1)
	if chosen.kind == "cool" and tools.has("cooling_spray") and (close or pressure):
		return {"kind": "tool", "slot": tools.find("cooling_spray"), "reason": "visible urgent cooling"}
	if tools.has("brake_anchor") and (close or pressure):
		return {"kind": "tool", "slot": tools.find("brake_anchor"), "reason": "visible imminent contact"}
	if tools.has("emergency_magazine") and int(m.s.turns) == battle_start_turn and (active_campaign.node().kind == "boss" or active_campaign.node().get("elite", false)):
		var positions: Array = Model.FieldTools.special_positions(m.s, Live.Ammo)
		positions.sort_custom(func(a, b):
			var left := selectable_round_score(str(m.s.draw[a]))
			var right := selectable_round_score(str(m.s.draw[b]))
			return str(m.s.draw[a]) < str(m.s.draw[b]) if left == right else left > right)
		var picks: Array = positions.slice(0, 2)
		var fetched := 0
		for pos in picks: fetched += selectable_round_score(str(m.s.draw[pos]))
		var current := 0
		for id in m.s.magazine.slice(0, 2): current += selectable_round_score(str(id))
		if fetched > current + 2:
			return {"kind": "tool", "slot": tools.find("emergency_magazine"), "picks": picks, "reason": "select stronger public bag identities"}
	return chosen

func selectable_round_score(id: String) -> int:
	if not Live.Ammo.is_attack(id): return -10
	var spec: Dictionary = Live.Ammo.AMMO[id]
	return int(spec.dmg) + 2 * int(spec.get("pen", 0)) + 2 * int(spec.get("burn", 0))

func act(m: Model, action: Dictionary) -> bool:
	if action.kind != "tool": return super.act(m, action)
	var before: int = m.s.turns
	if not m.use_tool(int(action.slot), action.get("picks", [])): return false
	if active_campaign != null and m == active_campaign.model:
		check(int(m.s.turns) == before, "owned tool costs no enemy action")
		tool_uses.append({"display_region": active_campaign.region_number(), "floor": active_campaign.s.floor,
			"reason": action.reason, "detail": m.s.history.back().detail.duplicate(true)})
	return true

func status(c) -> Dictionary:
	var value: Dictionary = super.status(c)
	value.raw_region = int(c.s.region)
	value.display_region = c.region_number()
	value.part_stars = {}
	for id in c.equipped_parts(): value.part_stars[id] = Live.Ammo.PartsV3.stars(c.model.s, str(id))
	value.tools = c.s.get("tools", []).duplicate()
	return value

func receipt(c, action: String, before: int, detail = {}) -> void:
	super.receipt(c, action, before, detail)
	transactions.back().display_region = c.region_number()
	transactions.back().raw_region = int(c.s.region)

func fight_step(c) -> bool:
	active_campaign = c
	battle_start_turn = int(c.model.s.turns)
	var ok: bool = await super.fight_step(c)
	active_campaign = null
	rows.back().display_region = c.region_number()
	rows.back().raw_region = int(c.s.region)
	# Preserve a loss as well as a win, including the unused tools and draw state.
	check(c.save(output.path_join("exit_%d_%d_%d.json" % [int(c.s.region), int(c.s.floor), int(c.s.node)])) == OK, "save actual fight exit")
	return ok

func family_count(c, family: String) -> int:
	return c.model.s.deck.filter(func(id): return Live.Ammo.source_id(str(id)) == family).size()

func ammo_score(c, offer: Dictionary) -> int:
	var ids: Array = offer.get("rounds", [offer.id])
	var priorities: Array = ["pierce"] if arm == "iron" else {
		2: ["disrupt", "push", "detonate", "bore", "vent"],
		3: ["arc", "precise", "bypass", "disrupt", "bore", "vent"],
		4: ["shatter", "bypass", "arc", "disrupt", "vent"]
	}.get(int(c.s.region), ["bypass", "disrupt", "arc", "vent"])
	var score := -100
	for id in ids:
		var family: String = Live.Ammo.source_id(str(id))
		if not priorities.has(family): continue
		var cap := 6 if arm == "iron" else 3
		# Starter copies do not satisfy a request for a compressed late-game
		# counter. Count only equivalent compressed copies for that offer.
		var count: int = c.model.s.deck.filter(func(owned):
			return Live.Ammo.source_id(str(owned)) == family and (not Live.Ammo.is_compressed(str(id)) or Live.Ammo.is_compressed(str(owned)))).size()
		if count >= cap: continue
		score = maxi(score, 100 - 10 * priorities.find(family) - 5 * count)
	return score

func shop_step(c) -> bool:
	if arm == "build": return super.shop_step(c)
	var offered: Array = c.s.offers.duplicate(true)
	var desired := -1
	var reason := "no desired family or target stock already sufficient"
	if c.equipped_parts().size() < 5:
		var id := part_choice(c, offered.filter(func(o): return o.type == "part" and not o.sold).map(func(o): return o.id))
		if not id.is_empty(): desired = offered.find_custom(func(o): return o.type == "part" and o.id == id)
	if desired < 0 and arm != "keep":
		var best := -100
		for i in range(offered.size()):
			var offer: Dictionary = offered[i]
			if offer.type != "ammo" or offer.sold: continue
			var score := ammo_score(c, offer)
			if score <= best: continue
			var legal: bool = not c.shop_bundle_sources(offer).is_empty() if offer.has("rounds") else c.can_acquire_ammo(str(offer.id), spare(c, str(offer.id)))
			if not legal: reason = "deck replacement unavailable"; continue
			if int(c.s.credits) < int(offer.price): reason = "insufficient credits"; continue
			best = score; desired = i
	if desired >= 0:
		if int(c.s.credits) >= int(offered[desired].price):
			if not purchase(c, desired): return false
			reason = "bought offered stock"
		else: reason = "insufficient credits"
	elif arm == "keep": reason = "preserve main build; paid growth at workshop"
	decisions.append({"display_region": c.region_number(), "floor": c.s.floor, "credits": c.s.credits,
		"arm": arm, "reason": reason, "index": desired, "offers": offered,
		"ammo_scores": offered.map(func(o): return ammo_score(c, o) if o.type == "ammo" else -100)})
	receipt(c, "shop_close", int(c.s.credits), {"reason": reason, "offers": offered})
	return check(c.leave(), "leave real shop")

func workshop_step(c) -> bool:
	if arm == "build": return super.workshop_step(c)
	# All arms get the same free part-growth priority. Keep may pay for one
	# extra existing-part improvement per region instead of buying response ammo.
	var parts: Array = c.workshop_part_options()
	var choice := "skip"
	var id := ""
	for candidate in ["lens", "magazine_tail", "third_striker", "support_link", "coil"] + parts:
		if parts.has(candidate): choice = "part_tune"; id = str(candidate); break
	if choice == "skip" and not c.compressible_ids().is_empty():
		choice = "compress"; id = str(c.compressible_ids()[0])
	var before: int = c.s.credits
	if not check(c.resolve(choice, id), "legal shared free work"): return false
	works.append({"display_region": c.region_number(), "choice": choice, "id": id, "paid": before - int(c.s.credits)})
	receipt(c, "workshop", before, works.back().duplicate(true))
	parts = c.workshop_part_options()
	if arm == "keep" and not paid_regions.has(int(c.s.region)) and c.workshop_extra_open() and not parts.is_empty() and int(c.s.credits) >= c.workshop_work_price():
		id = str(parts[0]); before = int(c.s.credits)
		var price: int = c.workshop_work_price()
		if not check(c.resolve("part_tune", id), "legal paid main-part work"): return false
		check(before - int(c.s.credits) == price, "actual extra-work price")
		paid_regions.append(int(c.s.region))
		works.append({"display_region": c.region_number(), "choice": "part_tune", "id": id, "paid": price})
		receipt(c, "extra_workshop", before, works.back().duplicate(true))
	return check(c.leave(), "leave workshop")

func reset_metrics() -> void:
	rows=[];transactions=[];milestones={};route=[];works=[];decisions=[];paid_regions=[];tool_uses=[]

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/faction_campaign_20261120/"): quit(2); return
	base_output = OS.get_environment("QA_OUTPUT_DIR")
	gun = OS.get_environment("QA_GUN")
	seed_value = int(OS.get_environment("QA_SEED"))
	OS.set_environment("QA_ASSISTED", "0"); OS.set_environment("QA_POLICY", "survival")
	var draw_seed := str(seed_value)
	var c := Live.new()
	var source := "fresh run"
	if not OS.get_environment("QA_SOURCE_FILE").is_empty():
		source = OS.get_environment("QA_SOURCE_FILE")
		if not check(c.restore(source), "restore actual continuation source"): quit(1); return
	elif seed_value == 17:
		source = ProjectSettings.globalize_path("res://../qa_runtime/faction_counters_20261120/compare/prefix_%s_after/continuation.json" % gun)
		if not check(c.restore(source), "restore real first-two-region source"): quit(1); return
	else:
		c.start(gun, seed_value, 0, "balanced", 6, "work", true)
		c.begin_ascension()
		check(c.advance_departure(true), "fresh departure")
	c.draw_seed_for_replay = func(): return draw_seed
	reset_metrics(); arm="build"
	output = base_output.path_join("prefix")
	DirAccess.make_dir_recursive_absolute(output)
	check(c.save(output.path_join("continuation.json")) == OK, "initial continuation checkpoint")
	var prefix_result: Dictionary = await journey(c, 3) # raw ID2 is displayed region4.
	prefix_result.source = source
	prefix_result.tool_uses = tool_uses.duplicate(true)
	var fork := output.path_join("continuation.json")
	var forked := Live.new()
	var reached := forked.restore(fork) and int(forked.s.region)==2 and int(forked.s.floor)==0
	check(not rows.any(func(r): return r.used_search), "prefix uses no hidden-draw search")
	FileAccess.open(output.path_join("result.json"), FileAccess.WRITE).store_string(JSON.stringify(prefix_result, "  "))
	if reached:
		for branch in ["keep", "iron", "response"]:
			reset_metrics(); arm=branch
			output = base_output.path_join(branch)
			DirAccess.make_dir_recursive_absolute(output)
			c = Live.new()
			check(c.restore(fork), "restore identical earned fork")
			c.draw_seed_for_replay = func(): return draw_seed
			var start := status(c)
			var result: Dictionary = await journey(c, 0)
			result.start = start; result.source = fork; result.arm = branch; result.decisions = decisions.duplicate(true)
			result.gun = gun; result.seed = seed_value; result.assisted = false
			result.tool_uses = tool_uses.duplicate(true)
			check(not rows.any(func(r): return r.used_search), "branch uses no hidden-draw search")
			campaign_runs.append(result)
			FileAccess.open(output.path_join("result.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	var report := {"gun": gun, "seed": seed_value, "prefix": prefix_result, "reached_fork": reached,
		"runs": campaign_runs, "checks": checks, "failures": failures, "owned_tools": OS.get_environment("QA_OWNED_TOOLS") == "1",
		"policy": "public next-volley survival; real rewards, stock, prices and save/restore; no future-draw search; optional actual owned tools only"}
	FileAccess.open(base_output.path_join("summary.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("FACTION CAMPAIGN ", gun, "/", seed_value, " reached=", reached, " checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
