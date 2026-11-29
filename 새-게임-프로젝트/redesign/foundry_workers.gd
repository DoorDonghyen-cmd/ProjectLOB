extends RefCounted
## Roster 8: durable labor machines. Winding advances the source, never escorts.
const VERSION := 8
const ELITE := "mold_warden"
const BOSS := "foundry_overseer"
const SPECIES := ["labor_effigy","mold_worker","pressure_worker","ash_catcher",ELITE,BOSS]
const PRESSURE := "pressure_worker"
const PATROL_HP_FACTORS := [
	{"labor_effigy": 0.65, "mold_worker": 0.60, PRESSURE: 0.85, "ash_catcher": 0.65},
	{"labor_effigy": 0.60, "mold_worker": 0.525, PRESSURE: 0.75, "ash_catcher": 0.65},
	{"labor_effigy": 0.50, "mold_worker": 0.47, PRESSURE: 0.73, "ash_catcher": 0.65},
]
# The lead mold worker is the patrol's durability check. Reinforcements keep
# their own HP budget as the later patrols already add enemies.
const LEAD_MOLD_HP_BONUS := 2
const REDUCED_MOLD_ARMOR := 2
const PATROL_MOLD_HP := [22, 24, 26]
const PATROL_RESERVE_HP := [6, 12, 16]
## Actions the pressure worker prepares after its shell is intercepted (the first shell keeps
## the usual 2-action preparation). The same rule as the noble and central shooters, so the
## first shell asks a question and the follow-ups stop draining every magazine (2026-11-15).
const PRESSURE_REARM_ACTIONS := 10
## QA only: compare other intervals on the same entries. -1 keeps the constant.
static var rearm_override := -1

## QA only (2026-11-21, 2구역 보스 밸런스): the boss fight's pressure worker distance and the
## overseer's HP. -1 keeps the authored rows.
static var boss_shooter_distance_override := -1
## 2구역 보스전의 압력공 거리 (2026-11-21, history/design/growth-grades-v3-process-2026-11-19.md §17): 46 → 58m. Without an early 에픽 the
## fight was lost to its first shell (5 of 21 runs); 58m cut that to 3 (64m added nothing; overseer HP 56 → 44 changed nothing).
const BOSS_SHOOTER_DISTANCE := 58
## The 금형 파수꾼 elite uses the same distance (11 → 12/21; its HP 32 → 26 changed nothing).
static var boss_hp_override := -1
static var elite_shooter_distance_override := -1
static var elite_hp_override := -1

static func rearm_actions() -> int:
	return rearm_override if rearm_override >= 0 else PRESSURE_REARM_ACTIONS

static func tune_pressure(formation: Array) -> void:
	for enemy in formation:
		if enemy.get("species", "") == PRESSURE and str(enemy.get("kind", "")) == "spitter":
			enemy.ranged_rearm = rearm_actions()

static func active(enemy: Dictionary) -> bool:
	return int(enemy.get("foundry_version",0)) in [1,2,3] and str(enemy.get("species","")) in SPECIES

static func revise(rows: Array) -> Array:
	var result := rows.duplicate(true)
	for row in result:
		if row.size()<6 or not row[5].has("foundry_version"): continue
		row[5].foundry_version=2
		var id := str(row[5].species)
		if id=="mold_worker": row[2]=3
		if id in [ELITE,BOSS]:
			row[1]=28 if id==ELITE else 48
			row[2]=3
			row[5].windup_max=2
	return result

static func winding(enemy: Dictionary) -> bool:
	return active(enemy) and str(enemy.species) in [ELITE,BOSS]

static func _patrol_stage(floor: int) -> int:
	return clampi((floor - 1) / 3, 0, 2)

static func tune_normal_health(node: Dictionary, formation: Array) -> void:
	if node.kind != "combat" or node.get("elite", false): return
	# Match the three reinforcement tiers in rows(), including alternate routes.
	var stage := _patrol_stage(int(node.floor))
	_tune_patrol(formation, PATROL_HP_FACTORS[stage], stage == 1)
	if stage == 0: return
	var lead := formation.find_custom(func(enemy): return enemy.get("species", "") == "mold_worker")
	if lead >= 0:
		formation[lead].max_hp += LEAD_MOLD_HP_BONUS
		formation[lead].hp = formation[lead].max_hp

## Apply after normal-fight vitality to size these patrols for the ammo budget.
static func _tune_patrol(formation: Array, factors: Dictionary, round_down: bool = false) -> void:
	for enemy in formation:
		var species := str(enemy.get("species", ""))
		if not factors.has(species): continue
		var scaled_hp := int(enemy.max_hp) * float(factors[species])
		var hp := maxi(1, floori(scaled_hp) if round_down else roundi(scaled_hp))
		enemy.max_hp = hp
		enemy.hp = hp
		if species == "mold_worker":
			enemy.def = mini(int(enemy.def), REDUCED_MOLD_ARMOR)

## Concentrate the existing HP budget into three opening units and one reserve.
static func reshape_patrol(state: Dictionary, floor: int, distance_penalty: int) -> bool:
	var hp_budget := 0
	var mold: Dictionary = {}
	var labor: Dictionary = {}
	var shooter: Dictionary = {}
	for enemy in state.enemies + state.reinforcements:
		hp_budget += int(enemy.max_hp)
		var species := str(enemy.get("species", ""))
		if species == "mold_worker" and mold.is_empty(): mold = enemy
		elif species == "labor_effigy" and labor.is_empty(): labor = enemy
		elif species == PRESSURE and shooter.is_empty(): shooter = enemy
	if mold.is_empty() or labor.is_empty() or shooter.is_empty(): return false
	var stage := _patrol_stage(floor)
	var mold_hp: int = PATROL_MOLD_HP[stage]
	var reserve_hp: int = PATROL_RESERVE_HP[stage]
	var labor_hp := hp_budget - mold_hp - reserve_hp - int(shooter.max_hp)
	var reserve := labor.duplicate()
	mold.hp = mold_hp
	mold.max_hp = mold_hp
	mold.distance = 23 - distance_penalty
	labor.hp = labor_hp
	labor.max_hp = labor_hp
	labor.distance = 27 - distance_penalty
	reserve.hp = reserve_hp
	reserve.max_hp = reserve_hp
	reserve.distance = 39 - distance_penalty
	state.enemies = [labor, mold, shooter]
	state.reinforcements = [reserve]
	return true

static func worker(id: String, hp: int, distance: int) -> Array:
	var kind := "spitter" if id=="pressure_worker" else "wall" if id=="mold_worker" else "runner"
	var armor := 1 if id=="mold_worker" else 0
	var speed := 0 if id=="pressure_worker" else 2 if id=="ash_catcher" else 1
	var names := {"labor_effigy":"노역 인형","mold_worker":"금형공","pressure_worker":"압력공","ash_catcher":"재받이"}
	return [kind,hp,armor,speed,distance,{"species":id,"name":names[id],"foundry_version":1}]

static func leader(id: String, hp: int, distance: int) -> Array:
	return ["wall",hp,2 if id==ELITE else 1,1,distance,{
		"species":id,"name":"금형 파수꾼" if id==ELITE else "주조 감독","rank":"elite" if id==ELITE else "boss",
		"foundry_version":1,"windup":0,"windup_max":3,"surge":3 if id==ELITE else 4,"recovering":false}]

static func rows(node: Dictionary, random: RandomNumberGenerator, fallback: Array) -> Array:
	if int(node.region)!=1: return fallback
	if str(node.kind)=="boss":
		return [leader(BOSS,boss_hp_override if boss_hp_override > 0 else 56,40),worker("ash_catcher",4,34),worker("labor_effigy",8,38),worker("pressure_worker",10,boss_shooter_distance_override if boss_shooter_distance_override > 0 else BOSS_SHOOTER_DISTANCE),
			worker("ash_catcher",4,36),worker("mold_worker",12,40),worker("labor_effigy",7,40),worker("ash_catcher",4,42)]
	if bool(node.get("elite",false)):
		return [leader(ELITE,elite_hp_override if elite_hp_override > 0 else 32,36),worker("ash_catcher",4,34),worker("labor_effigy",8,38),worker("pressure_worker",10,elite_shooter_distance_override if elite_shooter_distance_override > 0 else BOSS_SHOOTER_DISTANCE),
			worker("labor_effigy",7,36),worker("mold_worker",12,40),worker("ash_catcher",4,42)]
	var stage := _patrol_stage(int(node.floor))
	var variant := random.randi_range(0,2)
	var result := [worker("labor_effigy",7+stage,32),worker("mold_worker",13+stage*2,36),
		worker("ash_catcher",4,38),worker("pressure_worker",9+stage,46)]
	# Two variants give a light chain target; the third trades it for durable labor.
	if variant==1:
		result[0]=worker("ash_catcher",4,32)
		result[2]=worker("labor_effigy",7+stage,38)
	elif variant==2: result[2]=worker("labor_effigy",7+stage,38)
	result.append_array([worker("labor_effigy",7+stage,36),worker("ash_catcher",4,42)])
	if stage>=1: result.append(worker("mold_worker",11,40))
	if stage>=2: result.append(worker("labor_effigy",8,42))
	return result

static func movement(enemy: Dictionary) -> Dictionary:
	# Called once per surviving enemy turn, also in the real-model forecast copy.
	if bool(enemy.recovering):
		enemy.recovering=false
		if int(enemy.foundry_version) == 3: enemy.def = int(enemy.shell_armor)
		var result := {"step":0,"action":"recover","windup":0,"recovering":false}
		if int(enemy.foundry_version) == 3: result.armor = int(enemy.def)
		return result
	if int(enemy.get("jammed",0))>0:
		return {"step":int(enemy.speed),"action":"jammed","windup":int(enemy.windup),"recovering":false}
	var charged := int(enemy.windup)+1
	var release := charged>=int(enemy.windup_max)
	enemy.windup=0 if release else charged
	enemy.recovering=release
	if release and int(enemy.foundry_version) == 3: enemy.def = 0
	var result := {"step":int(enemy.speed)+(int(enemy.surge) if release else 0),"action":"surge" if release else "windup","windup":int(enemy.windup),"recovering":release}
	if int(enemy.foundry_version) == 3: result.armor = int(enemy.def)
	return result

static func intent(enemy: Dictionary, show_distance: bool = true) -> String:
	if int(enemy.get("foundry_version", 0)) == 3 and bool(enemy.get("recovering", false)):
		return "반격 기회 · 장갑 개방"
	if not show_distance:
		if bool(enemy.get("recovering", false)): return "정지 · 다음 행동 접근 없음"
		if int(enemy.get("jammed", 0)) > 0: return "축압 정지 %d행동 · 일반 접근" % int(enemy.jammed)
		return "축압 %d행동 → 돌진" % (int(enemy.windup_max) - int(enemy.windup))
	if bool(enemy.get("recovering",false)): return "정지 · 다음 행동 전진 0m"
	if int(enemy.get("jammed",0))>0: return "축압 정지 %d행동 · 전진 %dm" % [int(enemy.jammed),int(enemy.speed)]
	return "축압 %d행동 → 본체 %dm 전진" % [int(enemy.windup_max)-int(enemy.windup),int(enemy.speed)+int(enemy.surge)]

static func valid(enemy: Dictionary) -> bool:
	if not enemy.has("foundry_version"): return true
	if not number(enemy.foundry_version,1,3) or not active(enemy): return false
	if int(enemy.foundry_version) == 3:
		if not winding(enemy) or not number(enemy.get("shell_armor", -1), 0, 5 if preload("res://redesign/faction_combat.gd").heavy(enemy) else 3): return false
		if int(enemy.get("def", -1)) != (0 if enemy.get("recovering", false) else int(enemy.shell_armor)): return false
		if not number(enemy.get("surge", -1), 5 if str(enemy.species) == ELITE else 6, 5 if str(enemy.species) == ELITE else 6): return false
	elif enemy.has("shell_armor"): return false
	if not winding(enemy): return true
	var period := 2 if int(enemy.foundry_version)>=2 else 3
	if not number(enemy.get("windup",-1),0,period-1) or not number(enemy.get("windup_max",-1),period,period): return false
	if not number(enemy.get("surge",-1),1,9) or not enemy.get("recovering") is bool: return false
	if bool(enemy.recovering) and int(enemy.windup)!=0: return false
	return int(enemy.get("charge_max",0))==0 and not bool(enemy.get("stance",false))

static func number(value: Variant, lo: int, hi: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and value>=lo and value<=hi
