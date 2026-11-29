extends RefCounted
## Hazards are separate from enemies, slots and rewards. IDs survive deployments.
const TARGET_BASE := 10000
const PREPARE_TURNS := 2
const PROJECTILE_SPEED := 6
const BossSkills = preload("res://redesign/boss_skills.gd")
const Noble = preload("res://redesign/noble_house.gd")
const Central = preload("res://redesign/central_guard.gd")
const Foundry = preload("res://redesign/foundry_workers.gd")
const GardenRoster = preload("res://redesign/garden_roster.gd")
const Ascension = preload("res://redesign/ascension.gd")

static func is_gatekeeper(enemy: Dictionary) -> bool:
	return str(enemy.get("species", "")) == "closure_watch"

static func is_projectile(target: int) -> bool:
	return target >= TARGET_BASE

static func normalize_legacy_burn(state: Dictionary) -> void:
	# Old zero-damage incendiary hits could ignite pressure rounds. They never
	# process burn ticks; remove only that unsupported status on the restore copy.
	var projectiles = state.get("projectiles", [])
	if not projectiles is Array: return
	for projectile in projectiles:
		if not projectile is Dictionary or projectile.get("kind", "") != "pressure": continue
		if _integer(projectile.get("hp"), 0, 1) and _integer(projectile.get("burn"), 1, 6):
			projectile.burn = 0

static func target_id(projectile: Dictionary) -> int:
	return TARGET_BASE + int(projectile.uid)

static func entity(state: Dictionary, target: int) -> Dictionary:
	if is_projectile(target):
		for projectile in state.get("projectiles", []):
			if target_id(projectile) == target: return projectile
		return {}
	return state.enemies[target] if target >= 0 and target < state.enemies.size() else {}

static func active(state: Dictionary) -> Array:
	return state.get("projectiles", []).filter(func(p): return int(p.hp) > 0)

static func marquis_pressure_due(enemies: Array, projectiles: Array) -> bool:
	if projectiles.any(func(projectile): return int(projectile.hp) > 0): return true
	return enemies.any(func(enemy):
		return (enemy.get("species", "") == Noble.PRESSURE and int(enemy.hp) > 0
			and int(enemy.get("jammed", 0)) == 0 and enemy.ranged_phase == "prepare" and int(enemy.ranged_left) == 1))

static func arrival(projectile: Dictionary) -> int:
	return ceili(float(projectile.distance) / PROJECTILE_SPEED)

static func intent(enemy: Dictionary) -> String:
	if int(enemy.get("jammed", 0)) > 0: return "차단 %d행동 · 준비 정지" % int(enemy.jammed)
	if is_gatekeeper(enemy):
		match str(enemy.ranged_phase):
			"burst": return "연속 발사 · 다음 탄 1행동"
			"guard": return "개방까지 %d행동" % int(enemy.ranged_left)
			"waiting": return "탄 비행 · 개방"
			"recover": return "개방 유지 %d행동" % int(enemy.ranged_left)
		return ("2연발 준비 %d행동" if BossSkills.salvo(enemy) else "발사 준비 %d행동") % int(enemy.ranged_left)
	match str(enemy.get("ranged_phase", "prepare")):
		"waiting": return "탄 비행 중"
		"recover": return "회복 1행동"
	return "발사까지 %d행동" % int(enemy.get("ranged_left", PREPARE_TURNS))

static func advance(state: Dictionary, tick: int, record_events: bool = true) -> Array:
	var events: Array = []
	# Existing projectiles move before launches: no movement on the birth tick.
	for projectile in active(state):
		var from := int(projectile.distance)
		projectile.distance = maxi(0, from - PROJECTILE_SPEED)
		if record_events: events.append({"kind": "projectile_move", "turn": tick, "target": target_id(projectile), "from": from, "to": projectile.distance})
		if int(projectile.distance) == 0:
			state.phase = "lost"
			state.loss_reason = "projectile"
	if state.phase == "lost": return events
	for i in range(state.enemies.size()):
		var enemy: Dictionary = state.enemies[i]
		if int(enemy.hp) <= 0 or str(enemy.kind) != "spitter": continue
		if int(enemy.get("jammed", 0)) > 0: continue
		if is_gatekeeper(enemy):
			events.append_array(_advance_gatekeeper(state, i, tick, record_events))
			continue
		var phase := str(enemy.ranged_phase)
		if phase == "waiting":
			if not active(state).is_empty(): continue
			phase = "recover"
			enemy.ranged_left = 1
		if phase == "recover":
			enemy.ranged_phase = "prepare"
			enemy.ranged_left = int(enemy.get("ranged_rearm", PREPARE_TURNS))
			if record_events: events.append({"kind": "ranged_recover", "turn": tick, "target": i, "phase": "prepare", "left": int(enemy.ranged_left)})
			continue
		if not active(state).is_empty(): continue
		enemy.ranged_left = maxi(0, int(enemy.ranged_left) - 1)
		if int(enemy.ranged_left) > 0:
			if record_events: events.append({"kind": "ranged_prepare", "turn": tick, "target": i, "phase": "prepare", "left": enemy.ranged_left})
			continue
		var launch := _launch(state, i, tick)
		if record_events: events.append(launch)
	return events

static func _launch(state: Dictionary, index: int, tick: int) -> Dictionary:
	var enemy: Dictionary = state.enemies[index]
	state.projectile_serial = int(state.get("projectile_serial", 0)) + 1
	var projectile := {"uid": state.projectile_serial, "source": index, "kind": "pressure", "name": "압력탄", "hp": 1, "max_hp": 1, "def": 0, "speed": PROJECTILE_SPEED, "distance": int(enemy.distance), "burn": 0}
	if BossSkills.salvo(enemy):
		state.projectiles = active(state)
		state.projectiles.append(projectile)
	else: state.projectiles = [projectile]
	enemy.ranged_phase = "waiting"
	enemy.ranged_left = 0
	var event := {"kind":"projectile_launch","turn":tick,"target":target_id(projectile),"source":index,"projectile":projectile.duplicate(true)}
	if BossSkills.salvo(enemy): event.projectiles = state.projectiles.duplicate(true)
	return event

static func _advance_gatekeeper(state: Dictionary, index: int, tick: int, record_events: bool) -> Array:
	var enemy: Dictionary = state.enemies[index]
	var events: Array = []
	var phase := str(enemy.ranged_phase)
	if phase == "burst" and BossSkills.salvo(enemy):
		enemy.salvo_left = 0
		var launch := _launch(state,index,tick)
		if record_events: events.append(launch)
	elif phase == "waiting":
		if not active(state).is_empty(): return events
		enemy.ranged_phase = "recover"
		enemy.ranged_left = 2
	else:
		enemy.ranged_left = maxi(0, int(enemy.ranged_left) - 1)
		if int(enemy.ranged_left) == 0:
			match phase:
				"guard":
					enemy.ranged_phase = "prepare"
					enemy.ranged_left = 2
					enemy.def = 0
				"recover":
					enemy.ranged_phase = "guard"
					enemy.ranged_left = 2
					enemy.def = int(enemy.guard_armor)
					if BossSkills.salvo(enemy): enemy.salvo_left = 2
				"prepare":
					if active(state).is_empty():
						var launch := _launch(state,index,tick)
						if BossSkills.salvo(enemy):
							enemy.salvo_left = 1; enemy.ranged_phase = "burst"; enemy.ranged_left = 1
						if record_events: events.append(launch)
					else: enemy.ranged_left = 1
	if record_events:
		events.append({"kind":"gatekeeper_state","turn":tick,"target":index,"phase":enemy.ranged_phase,"left":enemy.ranged_left,"def":enemy.def})
		if BossSkills.salvo(enemy): events[-1].salvo_left = int(enemy.salvo_left)
	return events

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= low and float(value) <= high

static func valid_state(state: Dictionary) -> bool:
	var salvo_source := -1
	for i in range(state.enemies.size()):
		if BossSkills.enabled(state) and BossSkills.salvo(state.enemies[i]): salvo_source = i
	if not state.get("projectiles", []) is Array or state.get("projectiles", []).size() > (2 if salvo_source >= 0 else 1): return false
	if not _integer(state.get("projectile_serial", 0), 0, 1000000): return false
	if state.has("loss_reason") and state.loss_reason not in ["", "projectile", "ammo"]: return false
	var marquis_pattern: bool = state.enemies.any(Noble.timed_marquis)
	var shooters := 0
	for enemy in state.enemies + state.get("reinforcements", []):
		if enemy.has("ranged_rearm"):
			if str(enemy.kind) != "spitter": return false
			var expected_rearm: int
			match enemy.get("species", ""):
				Noble.PRESSURE: expected_rearm = Noble.PRESSURE_REARM_ACTIONS
				Central.ARTILLERY: expected_rearm = Central.FIRST_PATROL_REARM_ACTIONS
				Foundry.PRESSURE: expected_rearm = Foundry.rearm_actions()
				GardenRoster.PRESSURE:
					if int(state.get("encounter_id", 0)) / 10000 != 2: return false
					expected_rearm = GardenRoster.PATROL_REARM_ACTIONS
				_: return false
			expected_rearm = Ascension.rearm(expected_rearm, Ascension.level_of(state), int(state.get("ascension_region", 0)))
			if not _integer(enemy.ranged_rearm, expected_rearm, expected_rearm): return false
		if str(enemy.kind) != "spitter": continue
		shooters += 1
		if is_gatekeeper(enemy):
			var phases := ["guard","prepare","waiting","recover"]
			if BossSkills.enabled(state) and BossSkills.salvo(enemy): phases.append("burst")
			if enemy.speed != 0 or enemy.get("ranged_phase", "") not in phases: return false
			var gate_phase := str(enemy.ranged_phase)
			if not _integer(enemy.get("guard_armor", -1),0,9): return false
			if not _integer(enemy.get("ranged_left", -1),0 if gate_phase == "waiting" else 1,0 if gate_phase == "waiting" else 1 if gate_phase == "burst" else 2): return false
			if int(enemy.def) != (int(enemy.guard_armor) if gate_phase == "guard" else 0): return false
			continue
		if enemy.speed != 0 or enemy.get("ranged_phase", "") not in ["prepare", "waiting", "recover"]: return false
		var phase := str(enemy.ranged_phase)
		var maximum := 1
		match phase:
			"waiting": maximum = 0
			"prepare":
				maximum = PREPARE_TURNS
				if int(state.get("projectile_serial", 0)) > 0:
					maximum = int(enemy.get("ranged_rearm", PREPARE_TURNS))
				elif marquis_pattern and enemy.get("species", "") == Noble.PRESSURE:
					maximum = Noble.MARQUIS_PRESSURE_OPENING
		if not _integer(enemy.get("ranged_left", -1), 0 if phase == "waiting" else 1, maximum): return false
	if shooters > 1: return false
	var ids: Array = []
	for projectile in state.get("projectiles", []):
		if not projectile is Dictionary: return false
		for key in ["uid", "source", "hp", "max_hp", "def", "speed", "distance", "burn"]:
			if not _integer(projectile.get(key, null), 0, 1000000): return false
		if projectile.uid < 1 or projectile.uid > state.get("projectile_serial", 0) or ids.has(int(projectile.uid)): return false
		ids.append(int(projectile.uid))
		if salvo_source < 0 and projectile.uid != state.get("projectile_serial", 0): return false
		if salvo_source >= 0 and int(projectile.source) != salvo_source: return false
		if projectile.source >= state.enemies.size() or str(state.enemies[int(projectile.source)].kind) != "spitter": return false
		if projectile.hp > 1 or projectile.max_hp != 1 or projectile.def != 0 or projectile.speed != PROJECTILE_SPEED or projectile.burn != 0: return false
		if projectile.get("kind", "") != "pressure" or not projectile.get("name") is String: return false
		if not _integer(projectile.get("focus_hits", 0), 0, 2): return false
		if int(projectile.hp) > 0 and (state.phase in ["reward", "won"] or (int(projectile.distance) == 0 and state.phase != "lost")): return false
	if not ids.is_empty() and int(ids.max()) != int(state.get("projectile_serial",0)): return false
	return true
