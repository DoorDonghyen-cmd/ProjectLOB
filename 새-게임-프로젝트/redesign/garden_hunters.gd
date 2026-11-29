extends RefCounted
## Roster 9: visible, finite leap cycles. No real-time timer or airborne immunity.
const VERSION := 9
const ELITE := "longleg_foldrunner"
const BOSS := "waterway_mother"
const PRESSURE_VERSION := 2
const ELITE_LEAP := 8
const BOSS_LEAP := 9
const PURSUIT_EXTRA := 3
static var pressure_variant_for_qa := 7 # Runtime-only matched subtraction; never saved.

static func active(enemy: Dictionary) -> bool:
	return int(enemy.get("garden_version",0)) in [1,PRESSURE_VERSION] and str(enemy.get("species","")) in [ELITE,BOSS]

## Only newly built current six-region encounters opt in. In-progress v1 clocks stay intact.
## Variant bits permit matched QA subtraction; production uses both rules.
static func prepare_pressure(state: Dictionary, node: Dictionary, variant: int = -1) -> void:
	if int(node.get("map_version",0)) < 6 or int(node.get("region",-1)) != 2 or int(state.get("fire_control_version",0)) != 1: return
	if variant < 0: variant = pressure_variant_for_qa
	if variant & 5 and node.kind == "combat" and not node.get("elite",false):
		for enemy in state.enemies + state.get("reinforcements",[]):
			if enemy.get("species","") == "foldrunner":
				if variant & 1:
					enemy.pursuit_version = 1
					enemy.pursuit_left = 2
					enemy.name = "추격 숨접이"
				if variant & 4:
					enemy.hp = ceili(int(enemy.hp) * 1.5)
					enemy.max_hp = enemy.hp
				break # One readable pursuit clock per finite pack.
	if variant & 6:
		for enemy in state.enemies:
			if not active(enemy) or int(enemy.garden_version) == PRESSURE_VERSION: continue
			if variant & 2:
				enemy.garden_version = PRESSURE_VERSION
				enemy.leap_left = 3
				enemy.leap_distance = ELITE_LEAP if enemy.species == ELITE else BOSS_LEAP
			if variant & 4:
				var factor := 1.4 if enemy.species == ELITE else 2.0
				enemy.hp = ceili(int(enemy.hp) * factor)
				enemy.max_hp = enemy.hp

static func pursuer(enemy: Dictionary) -> bool:
	return int(enemy.get("pursuit_version",0)) == 1 and str(enemy.get("species","")) == "foldrunner"

static func pursuit_movement(enemy: Dictionary) -> Dictionary:
	var action := "prepare"
	var step := int(enemy.speed)
	if int(enemy.get("jammed",0)) > 0:
		action = "jammed"
	else:
		enemy.pursuit_left -= 1
		if int(enemy.pursuit_left) == 0:
			enemy.pursuit_left = 2
			step += PURSUIT_EXTRA
			action = "rush"
	return {"action":action,"step":step,"left":int(enemy.pursuit_left)}

static func pursuit_intent(enemy: Dictionary) -> String:
	if int(enemy.get("jammed",0)) > 0: return "질주 차단 · %d행동" % int(enemy.jammed)
	return "질주 준비 · %d행동" % int(enemy.pursuit_left)

static func rule(enemy: Dictionary) -> String:
	if pursuer(enemy): return "매 행동 2m 접근. 두 행동마다 5m 질주합니다. 차단은 질주 준비를 늦추고, 감속은 실제 접근 거리를 줄입니다."
	var first := 3 if int(enemy.get("garden_version",1)) == PRESSURE_VERSION else 2
	return "첫 도약은 %d적 행동 뒤 %dm. 이후 준비·도약·숨고르기를 반복합니다. 준비 중에도 피해를 받으며, 착지 후 직접 피해 +25%%. 차단으로 준비를 늦추거나 감속으로 도약 거리를 줄일 수 있습니다." % [first,int(enemy.leap_distance)]

static func leader(id: String) -> Array:
	return ["runner",26 if id==ELITE else 42,0,0,38 if id==ELITE else 44,{
		"species":id,"name":"긴발 숨접이" if id==ELITE else "수로의 어미","rank":"elite" if id==ELITE else "boss",
		"garden_version":1,"leap_left":2,"leap_distance":6 if id==ELITE else 7,"recovering":false}]

static func rows(node: Dictionary, fallback: Array) -> Array:
	if int(node.region)!=2: return fallback
	if str(node.kind)=="boss":
		return [leader(BOSS),["runner",5,0,3,38],["evader",6,0,2,43],["wall",8,2,1,46],
			["runner",5,0,3,40],["spitter",7,0,0,46],["runner",5,0,3,44]]
	if bool(node.get("elite",false)):
		return [leader(ELITE),["runner",5,0,3,36],["evader",6,0,2,42],["wall",8,2,1,45],
			["runner",5,0,3,40],["spitter",7,0,0,46]]
	return fallback

static func movement(enemy: Dictionary) -> Dictionary:
	var action := "prepare"
	var step := 0
	if bool(enemy.recovering):
		enemy.recovering=false
	elif int(enemy.get("jammed",0))>0:
		action="jammed"
	else:
		enemy.leap_left-=1
		if int(enemy.leap_left)==0:
			enemy.leap_left=2
			enemy.recovering=true
			step=int(enemy.leap_distance)
			action="leap"
	if action=="prepare" and int(enemy.leap_left)==2: action="recover"
	return {"step":step,"action":action,"left":int(enemy.leap_left),"recovering":bool(enemy.recovering)}

static func intent(enemy: Dictionary, show_distance: bool = true) -> String:
	if not show_distance:
		if bool(enemy.get("recovering", false)): return "숨고르기 · 다음 행동 접근 없음"
		if int(enemy.get("jammed", 0)) > 0: return "도약 차단 · %d행동" % int(enemy.jammed)
		return "도약 준비 · %d행동" % int(enemy.leap_left)
	if bool(enemy.get("recovering",false)): return "숨고르기 · 다음 행동 0m"
	if int(enemy.get("jammed",0))>0: return "도약 차단 · %d행동" % int(enemy.jammed)
	return "도약 %d행동 → %dm 접근" % [int(enemy.leap_left),int(enemy.leap_distance)]

static func valid(enemy: Dictionary) -> bool:
	var numbers=preload("res://redesign/foundry_workers.gd")
	if enemy.has("pursuit_version") or enemy.has("pursuit_left"):
		if not numbers.number(enemy.get("pursuit_version",0),1,1) or not pursuer(enemy) or not numbers.number(enemy.get("pursuit_left",0),1,2): return false
		if enemy.get("kind","") != "runner" or int(enemy.get("speed",0)) != 2 or enemy.has("garden_version"): return false
	if not enemy.has("garden_version"):
		return str(enemy.get("species","")) not in [ELITE,BOSS]
	if not numbers.number(enemy.garden_version,1,PRESSURE_VERSION) or not active(enemy): return false
	if not numbers.number(enemy.get("leap_left",-1),1,3 if int(enemy.garden_version)==PRESSURE_VERSION else 2): return false
	var distance: int = (ELITE_LEAP if str(enemy.species)==ELITE else BOSS_LEAP) if int(enemy.garden_version)==PRESSURE_VERSION else (6 if str(enemy.species)==ELITE else 7)
	if not numbers.number(enemy.get("leap_distance",-1),distance,distance): return false
	if not enemy.get("recovering") is bool or (enemy.recovering and int(enemy.leap_left)!=2): return false
	return str(enemy.get("kind",""))=="runner" and int(enemy.get("speed",-1))==0 and int(enemy.get("charge_max",0))==0 and not enemy.get("stance",false) and not enemy.has("foundry_version")
