extends SceneTree
## Probe (2026-11-28, 사용자: "철갑이 제일 안 좋은 거 아니야? 그리고 증폭이 유난히 더 사기일 것 같은데"):
## the worth of each main family under 손패 빌드 v2. Bag: the 14 basic rounds plus six copies of one
## family (base, or at its first growth = 확장); "none" is the basic rounds alone. Real fights of the
## 1구역 and 3구역 (region index 0 and 2), three guns, 자동 배치 for every magazine, then the careful
## policy (cool when the full volley would overheat, else fire it, swap when empty).
## Prints: FAM gun|region|fight|family|grown|won|enemy turns|shots|closest distance.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const ModelScript = preload("res://redesign/model.gd")
const Content = preload("res://redesign/content.gd")
const FAMILIES := ["none", "pierce_p1", "precise_p1", "bore", "arc", "charge"]

func fight(gun: String, region: int, pick: int, family: String, grown: bool):
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	var deck: Array = c.model.s.deck.filter(func(id): return SpecialHand.is_basic(str(id)))
	# "a+b": three copies of each (QA_MIX=1, 증폭 with an attack family).
	if family != "none":
		var parts: PackedStringArray = family.split("+")
		for part in parts:
			var id := part
			if grown:
				var next: String = Content.Growth.next_id(part, Content.AMMO)
				if not next.is_empty(): id = next
			for i in range(6 / parts.size()): deck.append(id)
	c.model.s.deck = deck
	while c.departure_pending(): c.advance_departure(false)
	c.s.region = region
	var nodes: Array = c.current_nodes()
	var fights: Array = nodes.filter(func(n): return str(n.kind) == "combat" or bool(n.get("elite", false)))
	if pick >= fights.size(): return null
	var target: Dictionary = fights[pick]
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	if not c.enter(int(target.id)): return null
	c.model.s.equipped_parts = []
	return [c, str(target.get("name", "")) + ("*" if bool(target.get("elite", false)) else "")]

func closest(s: Dictionary) -> int:
	var d := 999
	for e in s.enemies:
		if int(e.hp) > 0: d = mini(d, int(e.get("distance", 999)))
	return d

func act(m) -> void:
	var s: Dictionary = m.s
	s.fire_heat_trial.rounds = 99
	if int(s.get("heat", 0)) > 0:
		var probe = ModelScript.new()
		probe.s = ModelScript.simulation_state(s)
		probe.s.fire_heat_trial.rounds = 99
		if probe.fire() and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty() and m.cool_magazine(): return
	if not m.fire(): m.reload_magazine()

func play(c) -> Dictionary:
	var m = c.model
	var s: Dictionary = m.s
	var margin := closest(s)
	for step in range(400):
		if s.phase != "ready": break
		if SpecialHand.pending(s):
			SpecialHand.deal(s, m.capacity()); SpecialHand.auto_place(s); SpecialHand.complete(s)
			continue
		act(m)
		margin = mini(margin, closest(s))
	return {"won": s.phase in ["reward", "won"], "turns": int(s.turns), "shots": int(s.shots), "margin": margin}

func _initialize() -> void:
	var families: Array = FAMILIES
	if OS.get_environment("QA_MIX") == "1": families = ["none", "precise_p1", "precise_p1+charge", "arc", "arc+charge", "pierce_p1", "pierce_p1+charge", "precise_p1+arc"]
	for gun in ["single", "amplifier", "burst"]:
		for region in [0, 2]:
			for pick in range(5):
				for family in families:
					for grown in ([false] if family == "none" else [false, true]):
						var made = fight(gun, region, pick, family, grown)
						if made == null: continue
						var r := play(made[0])
						print("FAM %s|%d|%s|%s|%s|%s|%d|%d|%d" % [gun, region, made[1], family, "g" if grown else "b", "W" if r.won else "L", r.turns, r.shots, r.margin])
	quit(0)
