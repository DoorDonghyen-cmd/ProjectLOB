extends "res://tests/credit_reward_compare.gd"

const Flow = preload("res://redesign/samples/opening_build/reward_flow_campaign.gd")
const MID_SHOP := "res://../qa_runtime/foundry_system_20261116/final_breach/single_17_ammo/shop_single_17_r2_n10502.json"
const MID_SHOPS := {
	"rivet2": MID_SHOP,
	"reactor2": "res://../qa_runtime/foundry_system_20261116/final_breach/heavy_17_ammo/shop_heavy_17_r2_n10301.json",
	"rivet3": "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/single_17/shop_single_17_r3_n20402.json",
	"ratchet3": "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/burst_17/shop_burst_17_r3_n20402.json",
	"rivet43_3": "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/single_43/shop_single_43_r3_n20402.json",
	"deadbolt3": "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/deadbolt_17/shop_deadbolt_17_r3_n20402.json",
	"rewinder3": "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/rewinder_17/shop_rewinder_17_r3_n20402.json",
}

static func play_resupply_win(c: Flow) -> bool:
	if not c.prepare(true) or not c.enter(int(c.choices()[0].id)): return false
	# Isolate a legal emergency reload against one remaining enemy.
	var s: Dictionary = c.model.s
	s.enemies = s.enemies.slice(0, 1)
	s.enemies[0].hp = 1
	s.enemies[0].def = 0
	s.enemies[0].distance = 40
	s.reinforcements.clear()
	s.encounter_total = 1
	s.deployed = 1
	for zone in ["hand", "draw", "magazine", "plan", "held_front"]:
		s[zone].clear()
	s.discard = s.deck.duplicate()
	if not c.model.emergency_resupply() or not c.model.fire(): return false
	c.sync_combat()
	return c.s.phase == "reward"

func check_efficiency() -> Dictionary:
	var c := Flow.new()
	check(c.prepare(true) and c.enter(int(c.choices()[0].id)), "efficiency fixture enters an ordinary encounter")
	var s: Dictionary = c.model.s
	s.encounter_total = 2
	for row in [[5, 3], [7, 2], [9, 1], [10, 0]]:
		s.discard = s.deck.slice(0, row[0])
		var receipt := c.ammunition_credit()
		check(receipt.target == 9 and receipt.used == row[0] and receipt.efficiency == row[1], "ammo use tier for %d spent" % row[0])
	s.discard = s.deck.slice(0, 7)
	s.deck.append_array(["basic_p2", "basic_p2"])
	check(c.ammunition_credit().efficiency == 2, "extra unused deck rounds do not increase the bonus")
	s.emergency_uses = 3
	var capped := c.ammunition_credit()
	check(capped.efficiency == 0 and capped.deduction == 4, "repeat resupply respects the payout floor")
	var supplied := Flow.new()
	if not check(play_resupply_win(supplied), "a real emergency reload fight reaches settlement"): return {}
	var payout := supplied.combat_credit_receipt()
	check(payout.emergency_count == 1 and payout.deduction == 2 and payout.efficiency == 0 and payout.total == 4, "one resupply pays 4 Cr for this victory")
	check(int(supplied.s.credits) == Flow.START_BUDGET + 4, "deduction applies only to this payout")
	supplied.sync_combat()
	check(int(supplied.s.credits) == Flow.START_BUDGET + 4 and not supplied.reward("credits"), "payout cannot repeat")
	return payout

func initial_progress() -> Dictionary:
	var c := Flow.new()
	check(c.prepare(true), "starts matching trial")
	check(c.s.credits == 12, "trial starting wallet")
	check(c.enter(int(c.choices()[0].id)), "first reachable patrol")
	var initial_deck: Array = c.model.s.deck.duplicate()
	var first := fight(c)
	check(c.s.phase == "reward" and first.payout.get("summary_only", false), "first legal win shows cash alone")
	check(c.reward_options().is_empty() and c.part_rewards().is_empty() and not c.can_trim_reward(), "cannot claim rounds or a part from ordinary wins")
	check(c.model.s.deck == initial_deck and c.reward("skip"), "first receipt preserves deck and returns to the map")
	check(c.opening_supply_ready() and not c.enter(int(c.choices()[0].id)), "the opening supply comes before the next fight")
	check(c.open_field_shop() and c.opening_supply_active() and c.first_ammo_reward(), "map action opens the separate package screen")
	var balance: int = int(c.s.credits)
	check(c.combat_credit_receipt().is_empty() and not c.reward("skip") and not c.reward("credits"), "supply cannot pay credits twice or skip the starter package")
	var package: String = "bore" if c.reward_options().has("bore") else str(c.reward_options()[0])
	var expected := c.deck_with_opening_package(package)
	check(c.reward(package) and c.s.phase == "map" and not c.opening_supply_ready(), "opening package pays once and returns to the map")
	check(c.model.s.deck == expected and c.model.s.deck.size() == initial_deck.size() and int(c.s.credits) == balance, "first package uses exact trade and no credits")
	check(c.enter(int(c.choices()[0].id)), "second reachable patrol")
	var second_deck: Array = c.model.s.deck.duplicate()
	var second := fight(c)
	check(second.phase == "reward" and c.reward_options().is_empty() and c.model.s.deck == second_deck and c.reward("skip"), "second ordinary victory pays credits only")
	check(c.open_field_shop() and c.early_terminal_open, "two ordinary wins open the optional terminal")
	var index: int = c.s.offers.find_custom(func(offer): return offer.type == "part")
	check(index >= 0 and c.buy(index), "first part affordable after two victories")
	var part: String = str(c.s.offers[index].id)
	check(c.is_equipped(part) and not c.buy(index), "first bought part equips once")
	var terminal := {"part": part, "credits_after": c.s.credits}
	check(c.leave() and not c.field_shop_ready(), "first optional terminal closes after one visit")
	var sector := to_foundry(c)
	return {"first": first, "second": second, "terminal": terminal, "foundry_entry": sector}

func to_foundry(c: Flow) -> Dictionary:
	var fights := []
	for step in range(24):
		if int(c.s.region) > 0 or c.s.phase == "lost": break
		match str(c.s.phase):
			"map":
				var choices := c.choices()
				var room := choose_node(c)
				for candidate in choices:
					if candidate.kind == "shop":
						room = candidate
						break
				if not check(not room.is_empty() and c.enter(int(room.id)), "opening route reaches the next room"): break
			"combat": fights.append(fight(c))
			"reward":
				if not check(c.reward("skip"), "ordinary receipt or boss reward can be closed"): break
			"gate":
				if not check(c.gate("mastery_basic") and c.depart_gate(), "real gate opens region 2"): break
			"shop":
				if int(c.s.credits) >= int(c.s.offers[0].price) and c.can_acquire_ammo(str(c.s.offers[0].id)):
					check(c.buy(0), "saved credits buy ammo at the map shop")
				if not check(c.leave(), "map shop returns to route"): break
			"supply", "event", "bypass":
				if c.s.phase in ["supply", "event"]: c.resolve("skip")
				if not check(c.leave(), "optional room is skippable"): break
	check(int(c.s.region) == 1 and c.s.phase == "map", "fresh trial reaches region 2")
	return {"region": c.s.region, "phase": c.s.phase, "credits": c.s.credits, "fights": fights}

func same_shop(path: String = MID_SHOP) -> Flow:
	var c := Flow.new()
	var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(state is Dictionary and c.restore_state(state), "earned shop state loads"): return null
	c.credit_rewards = true
	c.opening = Flow.Opening.COMPLETE
	c._stock_shop(c.node())
	return c

func next_patrols(c: Flow) -> Array:
	var fights := []
	for step in range(12):
		if c.s.phase == "map":
			var room := choose_node(c)
			if not check(not room.is_empty() and c.enter(int(room.id)), "next shop route is reachable"): break
		elif c.s.phase == "combat":
			fights.append(fight(c))
			if fights.size() == 2 or c.s.phase != "reward": break
		elif c.s.phase == "reward":
			if not check(c.reward("skip"), "continue from the first post-shop fight"): break
		else:
			if c.s.phase in ["event", "supply"]: c.resolve("skip")
			if not check(c.leave(), "optional room can be skipped"): break
	return fights

func midgame(name: String, path: String) -> Array:
	var rows := []
	for arm in ["skip", "upgrade", "bundle"]:
		var c := same_shop(path)
		if c == null: return rows
		var offers: Array = c.s.offers.duplicate(true)
		var balance: int = int(c.s.credits)
		var original: Array = c.model.s.deck.duplicate()
		var equipped := c.equipped_parts()
		var owned: Array = c.s.parts.duplicate()
		var upgrade: Dictionary = offers[1]
		var bundle: Dictionary = offers[2]
		var replacements := c.shop_bundle_sources(bundle)
		check(bundle.replace_basics == 2 and replacements.size() == 2 and balance >= int(bundle.price), "can afford an eligible bundle")
		check(upgrade.upgrade and equipped.has(upgrade.id) and balance >= int(upgrade.price), "can afford an equipped part's upgrade")
		if arm == "upgrade":
			var part: String = str(upgrade.id)
			check(c.buy(1) and not c.buy(1), "part upgrade applies once")
			check(Flow.PartTuning.shop_upgraded(c.model.s, part) and c.equipped_parts() == equipped and c.s.parts == owned, "upgrade enhances the owned slot")
			check(balance - int(c.s.credits) == int(upgrade.price), "upgrade price charged once")
		elif arm == "bundle":
			check(not c.buy(2, str(replacements[0])), "bundle cannot be made into a one-round exchange")
			check(c.buy(2) and not c.buy(2), "two-round purchase applies once")
			for id in bundle.rounds:
				check(c.model.s.deck.count(id) == original.count(id) + bundle.rounds.count(id), "actual bundle round arrives " + str(id))
			check(c.model.s.deck.size() == original.size() and balance - int(c.s.credits) == int(bundle.price), "size stays fixed and price is charged once")
			var repeat := same_shop(path)
			if repeat != null:
				repeat.s.credits = int(bundle.price) - 1
				check(not repeat.buy(2), "reject an underfunded purchase")
		var active := c.equipped_parts()
		var closing_balance: int = int(c.s.credits)
		check(c.leave(), "shop returns to the map")
		rows.append({"case": name, "arm": arm, "outgoing": replacements, "credits": closing_balance, "parts": active, "stock": offers, "fights": next_patrols(c)})
	return rows

static func late_shop_fixture(region: int, shop_id: int) -> Flow:
	var c := Flow.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MID_SHOPS.rivet43_3))
	if not data is Dictionary or not c.restore_state(data): return null
	c.credit_rewards = true
	c.opening = Flow.Opening.COMPLETE
	c.s.region = region
	c.s.node = shop_id
	c.s.shop_revision = 0
	c.s.credits = 100
	var room := c.node()
	if room.get("kind", "") != "shop": return null
	c.s.floor = room.floor
	c._stock_shop(room)
	return c

func check_late_shop() -> void:
	var noble := late_shop_fixture(3, 30502)
	var central := late_shop_fixture(4, 40502)
	if not check(noble != null and central != null, "late shops have a reachable fight"): return
	check(noble.s.offers[2].rounds == ["pierce_p2_power_c", "bypass"] and noble.s.offers[2].intel == "6층 관통 차폐",
		"Noble elite recommends direct pierce")
	var part: Dictionary = central.s.offers[1]
	var packet: Dictionary = central.s.offers[2]
	check(part.id == "breaker" and packet.intel == "6층 다중 차폐", "Central sells the barrier part against a shield line")
	var original := central.equipped_parts()
	var outgoing: String = str(original.back())
	check(central.buy(1) and not central.is_equipped(part.id), "full mount stores the purchased part")
	check(central.replace_part(outgoing, part.id) and central.equipped_parts().size() == original.size()
		and not central.is_equipped(outgoing) and central.s.parts.has(outgoing), "player replaces one slot and keeps the outgoing part")
	var size: int = central.model.s.deck.size()
	check(central.buy(2) and not central.buy(2) and central.model.s.deck.size() == size
		and central.s.credits == 100 - int(part.price) - int(packet.price), "bundle consumes the posted price once and preserves deck count")
	check(central.reroll() and not central.s.offers.any(func(item): return item.has("replace_basics")), "reroll cannot sell the response bundle twice")
	noble.model.s.deck = noble.model.s.deck.filter(func(id): return Flow.Ammo.source_id(id) != "basic")
	noble._stock_shop(noble.node())
	var single: Dictionary = noble.s.offers.filter(func(item): return item.type == "ammo" and item.has("intel")).front()
	check(not single.has("rounds") and single.id == "pierce_p2_power_c", "a deck without basics can still buy a response round")

func check_boss_supply() -> void:
	var early := same_shop()
	if not check(early != null and early.boss_supply_options().is_empty() and not early.buy_boss_supply("shield"), "early shop has no boss reservation"): return
	for region in [3, 4]:
		var c := late_shop_fixture(region, 30502 if region == 3 else 40502)
		if not check(c != null and c.boss_supply_options().size() == 2, "two choices at the late map shop"): return
		var price := c.boss_supply_price()
		c.s.credits = price - 1
		check(not c.buy_boss_supply("shield"), "a reservation needs the full posted price")
		c.s.credits = price + 1
		var original: Array = c.model.s.deck.duplicate()
		check(not c.buy_boss_supply("unknown") and c.buy_boss_supply("shield") and not c.buy_boss_supply("heat")
			and c.s.credits == 1 and c.model.s.deck == original, "charge only once and leave the deck intact on purchase")
		if not check(c.leave() and c.enter(30602 if region == 3 else 40602), "take the next fight on the map"): return
		check(c.node().kind == "combat" and c.model.s.deck == original and not c.boss_supply_reserved().is_empty(), "an ordinary or elite fight leaves the kit reserved")
		var boss: Dictionary = c.current_nodes().filter(func(room): return room.kind == "boss").front()
		c.s.node = boss.id
		c.s.floor = boss.floor
		c._begin_combat(boss)
		var supplied: String = "pierce_p2_power_c" if region == 3 else "arc_c"
		check(c.boss_supply_reserved().is_empty() and c.model.s.deck.size() == original.size()
			and c.model.s.deck.count(supplied) == original.count(supplied) + 1
			and c.model.s.deck.count("bypass") == original.count("bypass") + 1, "boss uses the correct kit without adding rounds")
		c.model.s.phase = "reward" if region == 3 else "lost"
		c.sync_combat()
		check(c.model.s.deck == original and not c.s.has("boss_supply_deck"), "boss result returns the original carried deck")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/reward_flow_20261117/"): quit(2); return
	var resupply := check_efficiency()
	var start := initial_progress()
	var mid := []
	for name in MID_SHOPS:
		mid.append_array(midgame(name, MID_SHOPS[name]))
	var rich := same_shop(MID_SHOPS.rivet3)
	if rich != null:
		check(rich.buy(1) and rich.buy(2), "a stocked map shop allows both payments when the player saved enough")
	var terminal := same_shop()
	if terminal != null and check(terminal.leave(), "fixture returns to the route"):
		terminal.s.shopless_wins = Flow.Economy.FIELD_SHOP_WINS
		if check(terminal.open_field_shop(), "regional supply terminal opens"):
			check(terminal.s.offers[0].upgrade and terminal.s.offers[1].rounds.size() == 2, "supply terminal displays both ways to spend")
			check(terminal.buy(1) and not terminal.buy(0), "one purchase at the regional supply terminal")
	check_late_shop()
	check_boss_supply()
	var output := OS.get_environment("QA_OUTPUT_DIR")
	FileAccess.open(output.path_join("branches.json"), FileAccess.WRITE).store_string(JSON.stringify({"start":start, "mid":mid, "resupply": resupply}, "  "))
	for row in mid:
		for result in row.fights:
			print(JSON.stringify({"case": row.case, "arm": row.arm, "credits": row.credits, "room": result.room, "phase": result.phase, "shots": result.shots, "turns": result.turns, "counts": result.counts}))
	print("REWARD FLOW RULES checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
