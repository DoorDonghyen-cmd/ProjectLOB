extends SceneTree
## Probe (2026-11-29, 사용자 "탄창과 발사 탄수의 성장과 관련되어 확인해 줘"): walk fresh v3 runs and log,
## per region, how big the magazine is and how many rounds one shot fires — slots (capacity), the
## specials one magazine takes (inserts), cards dealt, the 탄띠, the volley (pulse) and its source
## (gate 급탄 기구 확장 = cadence), and the parts that change any of them. Two gate policies: QA_GATE=
## cadence takes 급탄 기구 whenever offered, otherwise the walk takes a 계열 숙련 like v3_flow_probe.
const Content = preload("res://redesign/content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const MagazineTrial = preload("res://redesign/magazine_trial.gd")
const Roles = preload("res://redesign/combat_roles.gd")

var cadence_offers := 0
var gates := 0

func fight(c) -> void:
	var m = c.model
	for e in m.s.enemies: e.hp = 1
	for step in range(400):
		if m.s.phase != "ready": break
		if SpecialHand.pending(m.s):
			SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s); continue
		for e in m.s.enemies: e.hp = mini(int(e.hp), 1)
		m.s.fire_heat_trial.rounds = 64
		if not m.fire():
			if not m.reload_magazine(): m.emergency_resupply()
	c.sync_combat()

func line(c, label: String) -> String:
	var s: Dictionary = c.model.s
	var capacity_parts: Array = Content.equipped_parts(s).filter(func(p): return p in ["supply", "field_press", "overbore"] or int(Content.PARTS[p].get("capacity", 0)) != 0)
	return "%s r%d cap=%d inserts=%d hand=%d belt=%d/%d pulse=%d cadence=%d chain=%s parts=%s" % [label, int(c.s.region) + 1, c.model.capacity(), SpecialHand.inserts(s), SpecialHand.hand_size(s), c.model.special_count(), c.special_capacity(), MagazineTrial.pulse(s), Roles.level(s, "cadence"), str(Content.chains(s)), str(capacity_parts)]

func walk(gun: String, seed_value: int, policy: String) -> void:
	var c = preload("res://redesign/live_campaign.gd").new()
	c.start(gun, seed_value, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
	c.begin_ascension(); c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	print(line(c, "START %s %d %s" % [gun, seed_value, policy]))
	var last_region := 0
	for iteration in range(500):
		if int(c.s.region) != last_region:
			last_region = int(c.s.region)
			print(line(c, "  REGION"))
		match str(c.s.phase):
			"map":
				var choices: Array = c.choices()
				if choices.is_empty(): return
				c.enter(int(choices[(iteration * 7 + seed_value) % choices.size()].id)); c.sync_combat()
			"combat": fight(c)
			"reward":
				var parts: Array = c.part_rewards()
				if not parts.is_empty() and c.reward(str(parts[0])): continue
				if not c.reward("credits") and not c.reward("skip"): return
			"supply":
				var growable: Array = c.growable_ammo_ids().filter(func(id): return not SpecialHand.is_basic(str(id)))
				if not growable.is_empty(): c.resolve("grow_ammo", str(growable[0]))
				else: c.resolve("skip")
				c.leave()
			"shop", "bypass": c.leave()
			"event": c.resolve("skip"); c.leave()
			"gate":
				gates += 1
				var options: Array = c.gate_options()
				if options.has("cadence"): cadence_offers += 1
				var pick := "cadence" if policy == "cadence" and options.has("cadence") else ""
				if pick.is_empty():
					var masteries: Array = options.filter(func(id): return str(id).begins_with("v3m_"))
					pick = str(masteries[0]) if not masteries.is_empty() else str(options[0]) if not options.is_empty() else "skip"
				c.gate(pick)
				print("  GATE r%d options=%s pick=%s" % [int(c.s.region) + 1, str(options), pick])
				if not c.depart_gate():
					c.gate("skip"); c.depart_gate()
			"won", "lost":
				print(line(c, "END %s" % str(c.s.phase)))
				return
			_: return

func _initialize() -> void:
	var policy := OS.get_environment("QA_GATE")
	for gun in ["single", "burst", "amplifier", "deadbolt"]:
		walk(gun, 731042, policy)
	print("GATES %d cadence offered %d" % [gates, cadence_offers])
	quit(0)
