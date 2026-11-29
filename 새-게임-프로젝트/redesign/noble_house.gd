extends RefCounted
## Roster 10: countable shield hits, followed by a public exposure window.
## Shields never limit HP damage after opening. Old rosters retain old behavior.
const VERSION := 10
const NOBLE := "shield_noble"
const DOOR := "double_door_servant"
const LABOR := "house_effigy"
const PRESSURE := "house_pressure"
const ELITE := "chief_servant"
const BOSS := "cupronickel_marquis"
const NAMES := {NOBLE:"차폐 귀족",DOOR:"겹문 시종",LABOR:"가문 시종",PRESSURE:"사설 경호기",ELITE:"수석 시종",BOSS:"백동 후작"}
const SHIELDS := {NOBLE:2,DOOR:2,ELITE:3,BOSS:4}
const PIERCE_WEAK := "weak"
const PIERCE_ONLY := "strict"
const SHIELD_OPEN_DELAY := 2
const TUNED_VERSION := 2
const RESPONSE_VERSION := 3
const RESPONSE_SHIELD_STACKS := 2
const PATROL_SHIELD_STACKS := 1
const ELITE_EXPOSURE_ACTIONS := 5
const ESCORT_EXPOSURE_ACTIONS := 8
const PRESSURE_REARM_ACTIONS := 15
const MARQUIS_FIRST_OPEN_ACTIONS := 3
const MARQUIS_REOPEN_ACTIONS := 4
const MARQUIS_EXPOSURE_ACTIONS := 9
const MARQUIS_PRESSURE_OPENING := 9
const MARQUIS_GUARD_OFFSET := 5
const PATROL_SERVANT_HP_REDUCTION := 2

static func active(enemy: Dictionary) -> bool:
	return int(enemy.get("noble_version",0)) in [1, TUNED_VERSION, RESPONSE_VERSION] and NAMES.has(str(enemy.get("species","")))

static func tune_shields(node: Dictionary, enemies: Array, response: bool = false) -> void:
	for enemy in enemies:
		if not shielded(enemy): continue
		if enemy.species in [NOBLE, DOOR]:
			enemy.escort_exposure = ESCORT_EXPOSURE_ACTIONS
			if node.kind != "boss" and not node.get("elite", false): _set_escort_shield(enemy,response)
		elif enemy.species == ELITE and node.get("elite", false) and enemy.has("shield_open_left"):
			enemy.noble_version = TUNED_VERSION
	if node.kind == "boss":
		for enemy in enemies:
			if not active(enemy): continue
			match enemy.species:
				BOSS: enemy.shield_open_left = MARQUIS_FIRST_OPEN_ACTIONS
				PRESSURE:
					enemy.distance += MARQUIS_GUARD_OFFSET
					enemy.ranged_left = MARQUIS_PRESSURE_OPENING
					enemy.ranged_rearm = PRESSURE_REARM_ACTIONS

static func _set_escort_shield(enemy: Dictionary, response: bool = false) -> void:
	enemy.noble_version = RESPONSE_VERSION if response else TUNED_VERSION
	enemy.barrier = RESPONSE_SHIELD_STACKS if response else PATROL_SHIELD_STACKS
	enemy.barrier_max = enemy.barrier

static func tune_normal_patrol(node: Dictionary, formation: Array) -> void:
	if node.kind != "combat" or node.get("elite", false): return
	for enemy in formation:
		if not active(enemy): continue
		match str(enemy.species):
			PRESSURE:
				enemy.ranged_rearm = PRESSURE_REARM_ACTIONS
			LABOR:
				var hp := maxi(1, int(enemy.max_hp) - PATROL_SERVANT_HP_REDUCTION)
				enemy.max_hp = hp
				enemy.hp = hp

# Place the chief between the first attendant and the ranged escort after distance scaling.
static func arrange_elite(node: Dictionary, opening: Array, reserve: Array) -> void:
	if not node.get("elite", false) or node.kind == "boss": return
	if not opening.any(func(enemy): return enemy.get("species", "") == ELITE): return
	for enemy in opening:
		match enemy.get("species", ""):
			ELITE: enemy.distance += 4
			NOBLE: enemy.distance += 12
			PRESSURE:
				enemy.distance += 12
				enemy.ranged_rearm = PRESSURE_REARM_ACTIONS
	for enemy in reserve:
		enemy.distance += 3
	for enemy in opening + reserve:
		if enemy.get("species", "") in [NOBLE, DOOR]: _set_escort_shield(enemy)

static func shielded(enemy: Dictionary) -> bool:
	return active(enemy) and SHIELDS.has(str(enemy.species))

static func leader(enemy: Dictionary) -> bool:
	return active(enemy) and str(enemy.species) in [ELITE,BOSS]

static func timed_marquis(enemy: Dictionary) -> bool:
	return enemy.get("species", "") == BOSS and enemy.has("shield_open_left")

static func shield_rule(enemy: Dictionary) -> String:
	if enemy.get("species", "") == ELITE and enemy.has("shield_open_left"): return PIERCE_ONLY
	return str(enemy.get("shield_trial", ""))

static func exposure(enemy: Dictionary) -> int:
	if timed_marquis(enemy): return MARQUIS_EXPOSURE_ACTIONS
	if enemy.has("escort_exposure"): return int(enemy.escort_exposure)
	if int(enemy.get("noble_version", 0)) >= TUNED_VERSION and enemy.get("species", "") == ELITE: return ELITE_EXPOSURE_ACTIONS
	if not shield_rule(enemy).is_empty(): return 3
	return 5 if leader(enemy) else 3

static func surge(enemy: Dictionary) -> int:
	return 3 if str(enemy.species)==BOSS else 2 if str(enemy.species)==ELITE else 0

static func unit(id: String, hp: int, distance: int) -> Array:
	var kind := "absorber" if SHIELDS.has(id) else "spitter" if id==PRESSURE else "runner"
	var data := {"species":id,"name":NAMES[id],"noble_version":1}
	if SHIELDS.has(id): data.merge({"barrier":SHIELDS[id],"barrier_max":SHIELDS[id],"exposure_left":0})
	if id in [ELITE,BOSS]: data.rank="elite" if id==ELITE else "boss"
	return [kind,hp,0,0 if id==PRESSURE else 1,distance,data]

static func rows(node: Dictionary, random: RandomNumberGenerator, fallback: Array) -> Array:
	if int(node.region)!=3: return fallback
	if str(node.kind)=="boss":
		return [unit(BOSS,64,46),unit(LABOR,6,34),unit(DOOR,10,40),unit(PRESSURE,10,50),
			unit(LABOR,7,38),unit(NOBLE,11,44),unit(LABOR,7,42)]
	if bool(node.get("elite",false)):
		var elite := unit(ELITE,36,42)
		elite[5].shield_open_left = SHIELD_OPEN_DELAY
		return [elite,unit(LABOR,6,34),unit(NOBLE,10,40),unit(PRESSURE,9,48),unit(LABOR,7,40),unit(DOOR,10,44)]
	var stage := mini(2,maxi(0,(int(node.floor)-1)/3))
	var variant := random.randi_range(0,2)
	var front := NOBLE if variant==0 else DOOR
	var result := [unit(LABOR,5+stage,32),unit(front,10+stage,37),unit(PRESSURE,9+stage,48),unit(LABOR,6+stage,42)]
	if variant==2: result[0]=unit(DOOR,10,32);result[1]=unit(LABOR,6+stage,37)
	result.append(unit(DOOR if front==NOBLE else NOBLE,10+stage,40))
	result.append(unit(LABOR,6+stage,44))
	# The pressure system permits one source per encounter, including reserves.
	if stage==2: result.append(unit(LABOR,9,46))
	return result

static func strip(enemy: Dictionary, amount: int, source: String = "") -> int:
	match shield_rule(enemy):
		PIERCE_WEAK: amount = 2 if source == "pierce" else 1
		PIERCE_ONLY: amount = 2 if source == "pierce" else 0
	var removed := mini(int(enemy.get("barrier",0)),amount)
	enemy.barrier=int(enemy.get("barrier",0))-removed
	if removed>0 and int(enemy.barrier)==0 and shielded(enemy): _open(enemy)
	return removed

static func _open(enemy: Dictionary) -> void:
	enemy.barrier = 0
	enemy.exposure_left = exposure(enemy)
	if enemy.has("shield_open_left"): enemy.shield_open_left = 0

static func movement(enemy: Dictionary, pressure_due := false) -> Dictionary:
	var action := "guard"
	var step := int(enemy.speed)
	if int(enemy.barrier)==0:
		if int(enemy.get("jammed",0))>0: action="jammed"
		elif pressure_due and timed_marquis(enemy) and enemy.exposure_left == 1: action="pressure_hold"
		else:
			enemy.exposure_left-=1
			action="exposed"
			if int(enemy.exposure_left)==0:
				step+=surge(enemy)
				enemy.barrier=int(enemy.barrier_max)
				if enemy.has("shield_open_left"):
					enemy.shield_open_left = MARQUIS_REOPEN_ACTIONS if timed_marquis(enemy) else SHIELD_OPEN_DELAY
				action="rearm"
	elif enemy.has("shield_open_left") and int(enemy.get("jammed", 0)) == 0:
		enemy.shield_open_left = int(enemy.shield_open_left) - 1
		if int(enemy.shield_open_left) == 0:
			_open(enemy)
			action = "timed_open"
	var result := {"action":action,"step":step,"barrier":int(enemy.barrier),"exposure_left":int(enemy.exposure_left)}
	if enemy.has("shield_open_left"): result.shield_open_left = int(enemy.shield_open_left)
	return result

static func intent(enemy: Dictionary, show_distance: bool = true, pressure_due := false) -> String:
	if not shielded(enemy): return ""
	if int(enemy.barrier)>0:
		if timed_marquis(enemy): return "차폐 개방 %d행동" % int(enemy.shield_open_left)
		match shield_rule(enemy):
			PIERCE_WEAK: return "차폐 %d · 철갑 약점" % int(enemy.barrier)
			PIERCE_ONLY: return "철갑 전용 · %d행동 뒤 노출" % int(enemy.shield_open_left)
		return "차폐 %d회" % int(enemy.barrier)
	var left := int(enemy.exposure_left)
	if int(enemy.get("jammed",0))>0: return "노출 · 복구 정지 %d행동" % int(enemy.jammed)
	if left == 1 and pressure_due and timed_marquis(enemy): return "요격 후 재차폐"
	if left==1 and surge(enemy)>0: return "재차폐 1행동 · %dm 돌진" % (int(enemy.speed)+surge(enemy)) if show_distance else "재차폐 1행동 · 돌진"
	return "노출 · 재차폐 %d행동" % left

static func detail(enemy: Dictionary) -> String:
	if not active(enemy): return ""
	if not shielded(enemy):
		return "차폐 없는 가문 시종. 낮은 체력의 전열을 처치해 연쇄 화력의 출발점으로 삼을 수 있습니다." if str(enemy.species)==LABOR else "시종 뒤에서 발사체를 발사합니다. 전열을 돌파하거나 날아오는 탄을 요격하세요."
	var rule_id := shield_rule(enemy)
	var arc_note := "\n차폐는 전이 피해도 막습니다. 전이 한 번에 차폐 1회를 소모합니다." if enemy.has("arc_shield_version") else ""
	if not rule_id.is_empty():
		var rule := "관통은 차폐 2칸, 그 외 타격은 1칸을 깎습니다. 차폐가 깨질 때까지 타격을 막습니다."
		if rule_id == PIERCE_ONLY:
			rule = "관통만 차폐를 2칸씩 깎습니다. 차폐가 닫힌 채로 적이 %d행동하면 본체가 열립니다." % SHIELD_OPEN_DELAY
			arc_note = "\n차폐 중 전이도 막습니다. 관통과 시간차 개방으로 노출시킬 수 있습니다." if enemy.has("arc_shield_version") else ""
		return "%s\n본체는 적 행동 %d회 동안 노출됩니다. 차폐를 복구할 때 추가로 전진합니다.\n%s" % [rule, exposure(enemy), intent(enemy, false)] + arc_note
	var text := "차폐는 일반 타격당 1회, 전기 주 타격당 2회 소모됩니다. 파쇄 파츠는 타격당 1회를 더 제거합니다. 마지막 차폐를 깨는 타격까지 직접 피해를 막습니다.\n차폐가 깨지면 %d 적 행동 동안 노출됩니다. 연타의 남은 타격은 즉시 HP에 들어갑니다. 소이의 화상은 차폐를 무시합니다." % exposure(enemy)
	text += arc_note
	if timed_marquis(enemy):
		text += "\n첫 차폐는 %d행동, 이후 차폐는 %d행동 뒤 스스로 열립니다. 노출이 1행동 남았을 때 발사체가 곧 발사되거나 날아오면 재차폐를 미룹니다." % [MARQUIS_FIRST_OPEN_ACTIONS, MARQUIS_REOPEN_ACTIONS]
		return text + " 차폐를 복구할 때 기본 이동에 %dm를 더합니다." % surge(enemy)
	text+="\n%s" % intent(enemy)
	if surge(enemy)>0: text+=" · 복구할 때 본체만 추가 %dm 전진합니다." % surge(enemy)
	return text

static func valid(enemy: Dictionary) -> bool:
	var numbers=preload("res://redesign/foundry_workers.gd")
	var timed := enemy.has("shield_open_left")
	var marquis := timed_marquis(enemy)
	if enemy.has("escort_exposure"):
		if not active(enemy) or enemy.get("species", "") not in [NOBLE, DOOR]: return false
		if not numbers.number(enemy.escort_exposure, ESCORT_EXPOSURE_ACTIONS, ESCORT_EXPOSURE_ACTIONS): return false
	if enemy.has("shield_trial"):
		if not active(enemy) or str(enemy.species) != ELITE: return false
		if enemy.shield_trial != (PIERCE_ONLY if timed else PIERCE_WEAK): return false
	if timed:
		if not active(enemy) or (not marquis and str(enemy.species) != ELITE): return false
		var closed := int(enemy.get("barrier", 0)) > 0
		var max_delay := MARQUIS_REOPEN_ACTIONS if marquis else SHIELD_OPEN_DELAY
		if not numbers.number(enemy.shield_open_left, 1 if closed else 0, max_delay if closed else 0): return false
	if not enemy.has("noble_version"): return not NAMES.has(str(enemy.get("species","")))
	if not numbers.number(enemy.noble_version,1,RESPONSE_VERSION) or not active(enemy): return false
	if enemy.has("garden_version") or enemy.has("foundry_version") or enemy.get("stance",false) or int(enemy.get("charge_max",0))>0: return false
	var id:=str(enemy.species)
	if shielded(enemy):
		if str(enemy.kind)!="absorber" or int(enemy.speed)!=1 or int(enemy.def)!=0: return false
		var stacks: int = SHIELDS[id]
		if int(enemy.noble_version) >= TUNED_VERSION:
			if id in [NOBLE, DOOR]: stacks = RESPONSE_SHIELD_STACKS if int(enemy.noble_version)==RESPONSE_VERSION else PATROL_SHIELD_STACKS
			elif id != ELITE or not timed: return false
		if not numbers.number(enemy.get("barrier_max",-1),stacks,stacks): return false
		if not numbers.number(enemy.get("barrier",-1),0,stacks): return false
		if not numbers.number(enemy.get("exposure_left",-1),0,exposure(enemy)): return false
		if (int(enemy.get("barrier",0))>0)!=(int(enemy.exposure_left)==0): return false
		if leader(enemy) and str(enemy.get("rank",""))!=("boss" if id==BOSS else "elite"): return false
	else:
		if int(enemy.noble_version) != 1: return false
		if int(enemy.get("barrier_max",0))!=0 or enemy.has("exposure_left"): return false
		if str(enemy.kind)!=("spitter" if id==PRESSURE else "runner"): return false
		if int(enemy.speed)!=(0 if id==PRESSURE else 1): return false
	return true
