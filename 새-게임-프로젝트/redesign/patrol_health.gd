extends RefCounted
## Ordinary patrols use a different frontline in each region.

const Foundry = preload("res://redesign/foundry_workers.gd")
const OPENING_HP := [6, 7, 7, 8]
const EXTRA_HP := {2: 2, 3: 3, 4: 4}
const FRONT_KINDS := {2: ["wall"], 3: ["absorber"], 4: ["wall", "absorber"]}

static func early_patrol(node: Dictionary) -> bool:
	if node.kind != "combat" or node.get("elite", false) or not str(node.get("event", "")).is_empty(): return false
	return int(node.region) == 1 or (int(node.region) == 0 and int(node.floor) == 1)

static func reshape_early(state: Dictionary, node: Dictionary, distance_penalty: int) -> void:
	if int(node.region) == 0:
		var light: Dictionary = state.enemies.front()
		state.enemies = []
		for i in range(OPENING_HP.size()):
			var enemy := light.duplicate()
			enemy.hp = OPENING_HP[i]
			enemy.max_hp = enemy.hp
			enemy.distance = 20 + i * 4 - distance_penalty
			state.enemies.append(enemy)
	else:
		if not Foundry.reshape_patrol(state, int(node.floor), distance_penalty): return
	for i in range(state.enemies.size()):
		state.enemies[i].lane = i
	for enemy in state.reinforcements:
		enemy.lane = -1
	state.deployed = state.enemies.size()
	state.encounter_total = state.deployed + state.reinforcements.size()

static func frontline(node: Dictionary, opening: Array) -> Dictionary:
	if node.get("kind") != "combat" or node.get("elite", false): return {}
	var kinds: Array = FRONT_KINDS.get(int(node.region), [])
	for enemy in opening:
		if enemy.get("kind") in kinds: return enemy
	return {}

static func apply(node: Dictionary, opening: Array) -> void:
	var enemy := frontline(node, opening)
	if enemy.is_empty(): return
	enemy.max_hp += EXTRA_HP[int(node.region)]
	enemy.hp = enemy.max_hp
