extends RefCounted
## Roster 11. Finite formations and telegraphed orders.
const VERSION := 11
const RUSHER := "guard_rusher"
const HEAVY := "guard_heavy"
const SHIELD := "guard_shield"
const ARTILLERY := "guard_artillery"
const CAPTAIN := "guard_captain"
const RULER := "tower_ruler"
const NAMES := {RUSHER:"친위 돌격병",HEAVY:"친위 중장병",SHIELD:"친위 방패병",ARTILLERY:"친위 포격병",CAPTAIN:"친위대장",RULER:"탑의 지배자"}
const CAPACITY := {RUSHER:1,HEAVY:1,SHIELD:2,ARTILLERY:1,CAPTAIN:2,RULER:3}
const PERIOD := 3
const ADVANCE := 2
const LATE_ELITE_ESCORT_HP_FACTOR := 0.85
const FIRST_PATROL_REARM_ACTIONS := 18
const LEADER_REVISION := 3
const RESPONSE_REVISION := 4
const RALLY_REVISION := 5
const RALLY_ADVANCE := 4
const FINAL_COMMAND_VERSION := 1
# 0 original, 1 advance4, 2 advance8, 3 advance12, 4 rally8, 5 advance8+rally8.
# Production: +3m for three movement ticks after each advance.
static var final_variant_for_qa := 10

static func final_command(enemy: Dictionary) -> bool:
	return int(enemy.get("final_command_version",0))==FINAL_COMMAND_VERSION

static func advance_step(enemy: Dictionary) -> int:
	return int({1:4,2:8,3:12,5:8}.get(final_variant_for_qa,ADVANCE)) if final_command(enemy) else ADVANCE

static func rally_step(enemy: Dictionary) -> int:
	return 8 if final_command(enemy) and final_variant_for_qa in [4,5,9] else RALLY_ADVANCE
const RESPONSE_SHIELD_STACKS := 3
const CAPTAIN_FIRST_ORDER := 2
const CAPTAIN_ORDER_PERIOD := 6
const CAPTAIN_FORWARD_OFFSET := 5
const RULER_FIRST_ORDER := 4
const RULER_ORDER_PERIOD := 6

static func march_step(enemy: Dictionary) -> int:
	return int({6:2,7:3,8:4,9:3,10:3,11:4,12:5}.get(final_variant_for_qa,0)) if final_command(enemy) else 0

static func march_window(enemy: Dictionary) -> int:
	return 3 if final_variant_for_qa in [10,11,12] else period(enemy)

static func march_remaining(enemy: Dictionary, before_movement: bool = false) -> int:
	if not final_command(enemy) or enemy.get("command_order","")!="shield":return 0
	# Orders update before movement; public state is observed after that tick.
	return maxi(0,int(enemy.command_left)-(period(enemy)-march_window(enemy))-(0 if before_movement else 1))

static func march_source(enemies: Array, target: int, before_movement: bool = false) -> int:
	if target<0 or target>=enemies.size() or not active(enemies[target]) or int(enemies[target].hp)<=0 or int(enemies[target].speed)<=0:return -1
	for i in range(enemies.size()):
		var source: Dictionary=enemies[i]
		if source.get("species","")==RULER and march_step(source)>0 and int(source.hp)>0 and int(source.get("jammed",0))==0 and march_remaining(source,before_movement)>0:return i
	return -1

static func march_bonus(enemies: Array, target: int, before_movement: bool = false) -> int:
	var source := march_source(enemies,target,before_movement)
	return march_step(enemies[source]) if source>=0 else 0

static func active(enemy: Dictionary) -> bool:
	return NAMES.has(str(enemy.get("species",""))) and (int(enemy.get("central_version",0)) in [1,2] or uses_personal_shield_order(enemy) or (enemy.get("species","")==SHIELD and int(enemy.get("central_version",0))==RESPONSE_REVISION))

static func tune_response_shields(formation: Array) -> void:
	for enemy in formation:
		if enemy.get("species","") != SHIELD: continue
		enemy.central_version = RESPONSE_REVISION
		enemy.barrier_max = RESPONSE_SHIELD_STACKS
		enemy.barrier = RESPONSE_SHIELD_STACKS

static func uses_personal_shield_order(enemy: Dictionary) -> bool:
	return enemy.get("species", "") in [CAPTAIN, RULER] and int(enemy.get("central_version", 0)) in [LEADER_REVISION,RALLY_REVISION]

static func rally(enemy: Dictionary) -> bool:
	return uses_personal_shield_order(enemy) and int(enemy.central_version)==RALLY_REVISION

static func period(enemy: Dictionary) -> int:
	if uses_personal_shield_order(enemy):
		return RULER_ORDER_PERIOD if enemy.species == RULER else CAPTAIN_ORDER_PERIOD
	return 2 if int(enemy.get("central_version",1))>=2 else PERIOD

static func revise(rows: Array) -> Array:
	var result := rows.duplicate(true)
	for row in result:
		if row.size()<6 or not row[5].has("central_version"): continue
		row[5].central_version=2
		if str(row[5].species)==HEAVY: row[2]=3;row[1]-=2
		if row[5].has("command_left"): row[5].command_left=2
	return result

static func leader(enemy: Dictionary) -> bool:
	return active(enemy) and str(enemy.species) in [CAPTAIN,RULER]

static func tune_elite_escorts(node: Dictionary, formation: Array) -> void:
	if int(node.floor) < 5 or node.kind == "boss" or not node.get("elite", false): return
	for enemy in formation:
		if enemy.get("species", "") != HEAVY: continue
		var hp := ceili(int(enemy.max_hp) * LATE_ELITE_ESCORT_HP_FACTOR)
		enemy.max_hp = hp
		enemy.hp = hp

static func tune_final_boss(formation: Array) -> void:
	for enemy in formation:
		if enemy.get("species", "") == RULER and int(enemy.get("central_version", 0)) == 2:
			enemy.central_version = LEADER_REVISION
			enemy.command_left = RULER_FIRST_ORDER

static func tune_captain_orders(node: Dictionary, formation: Array) -> void:
	if int(node.floor) not in [2, 8] or node.kind != "combat" or not node.get("elite", false): return
	for enemy in formation:
		if enemy.get("species", "") == CAPTAIN and int(enemy.get("central_version", 0)) == 2:
			enemy.central_version = LEADER_REVISION
			enemy.command_left = CAPTAIN_FIRST_ORDER
			enemy.distance -= CAPTAIN_FORWARD_OFFSET

static func tune_first_patrol(node: Dictionary, formation: Array) -> void:
	if int(node.floor) != 1 or node.kind != "combat" or node.get("elite", false): return
	for enemy in formation:
		if enemy.get("species", "") == ARTILLERY:
			enemy.ranged_rearm = FIRST_PATROL_REARM_ACTIONS

static func unit(id: String, hp: int, distance: int, revision: int = 1) -> Array:
	var kind := "spitter" if id==ARTILLERY else "wall" if id==HEAVY else "absorber" if id in [SHIELD,CAPTAIN,RULER] else "runner"
	var data := {"species":id,"name":NAMES[id],"central_version":revision,"barrier_max":CAPACITY[id],"barrier":CAPACITY[id] if id in [SHIELD,CAPTAIN,RULER] else 0}
	if id in [CAPTAIN,RULER]: data.merge({"rank":"boss" if id==RULER else "elite","command_left":period(data),"command_order":"advance"})
	return [kind,hp,(3 if revision>=2 else 1) if id==HEAVY else 0,0 if id==ARTILLERY else 2 if id==RUSHER else 1,distance,data]

static func rows(node: Dictionary, random: RandomNumberGenerator, fallback: Array) -> Array:
	if int(node.region)!=4: return fallback
	if node.kind=="boss":
		# Command + shields + closing guards form the final exam. A second ranged
		# interception clock made low-draw builds spend too many finite rounds.
		return [unit(RULER,80,56),unit(RUSHER,8,46),unit(SHIELD,12,48),unit(HEAVY,18,60),unit(HEAVY,20,48),unit(RUSHER,9,52),unit(SHIELD,12,52),unit(RUSHER,9,54)]
	if node.get("elite",false):
		return [unit(CAPTAIN,38,54),unit(RUSHER,8,44),unit(HEAVY,18,48),unit(SHIELD,12,50),unit(RUSHER,8,50),unit(HEAVY,18,52),unit(RUSHER,9,54)]
	var stage := mini(2,maxi(0,(int(node.floor)-1)/3))
	var result: Array
	if random.randi_range(0,1)==0:
		result=[unit(RUSHER,8+stage,44),unit(HEAVY,18+2*stage,44),unit(RUSHER,8+stage,50),unit(HEAVY,18+stage,50),unit(RUSHER,8+stage,50),unit(HEAVY,18+stage,52)]
	else:
		result=[unit(RUSHER,7+stage,44),unit(SHIELD,11+stage,44),unit(ARTILLERY,11+stage,58),unit(SHIELD,11+stage,50),unit(RUSHER,8+stage,50),unit(SHIELD,11+stage,52)]
	if stage==2: result.append(unit(RUSHER,9,54))
	return result

static func advance(state: Dictionary, tick: int, record: bool = true) -> Array:
	var events: Array=[]
	for source_index in range(state.enemies.size()):
		var source: Dictionary=state.enemies[source_index]
		if not leader(source) or int(source.hp)<=0 or int(source.get("jammed",0))>0: continue
		source.command_left-=1
		var released := int(source.command_left)==0
		var order := str(source.command_order)
		if released:
			if order=="advance":
				var step := advance_step(source)
				for i in range(state.enemies.size()):
					var ally: Dictionary=state.enemies[i]
					if not active(ally) or int(ally.hp)<=0 or int(ally.speed)==0: continue
					var before := int(ally.distance)
					ally.distance=maxi(0,before-step)
					if record: events.append({"kind":"pull","turn":tick,"source":source_index,"target":i,"from":before,"to":ally.distance,"amount":step})
					if int(ally.distance)==0: state.phase="lost"
			elif uses_personal_shield_order(source):
				if int(source.barrier) > 0 and int(source.barrier) < int(source.barrier_max):
					source.barrier += 1
					if record: events.append({"kind":"central_shield","turn":tick,"source":source_index,"target":source_index,"barrier":int(source.barrier)})
				if rally(source):
					var selected := source_index
					for i in range(state.enemies.size()):
						var ally: Dictionary=state.enemies[i]
						if i==source_index or not active(ally) or int(ally.hp)<=0 or int(ally.speed)==0: continue
						if selected==source_index or int(ally.distance)<int(state.enemies[selected].distance): selected=i
					var ally: Dictionary=state.enemies[selected]
					var before := int(ally.distance)
					var step := rally_step(source)
					ally.distance=maxi(0,before-step)
					if record: events.append({"kind":"pull","turn":tick,"source":source_index,"target":selected,"from":before,"to":ally.distance,"amount":step,"tactic":"rally"})
					if int(ally.distance)==0: state.phase="lost"
			else:
				var selected := -1
				for i in range(state.enemies.size()):
					var ally: Dictionary=state.enemies[i]
					if i==source_index or not active(ally) or int(ally.hp)<=0 or int(ally.barrier)>=int(ally.barrier_max): continue
					if selected<0 or int(ally.distance)<int(state.enemies[selected].distance): selected=i
				var targets: Array=[source_index]
				if selected>=0: targets.append(selected)
				for i in targets:
					var ally: Dictionary=state.enemies[i]
					ally.barrier=mini(int(ally.barrier_max),int(ally.barrier)+1) if int(source.central_version)>=2 else int(ally.barrier_max)
					if record: events.append({"kind":"central_shield","turn":tick,"source":source_index,"target":i,"barrier":int(ally.barrier)})
			source.command_order = "shield" if order == "advance" else "advance"
			source.command_left=period(source)
		if record: events.append({"kind":"central_command","turn":tick,"target":source_index,"order":order,"tactic":"rally" if order=="shield" and rally(source) else order,"released":released,"next_order":source.command_order,"left":source.command_left})
	return events

static func intent(enemy: Dictionary, show_distance: bool = true) -> String:
	if not leader(enemy): return ""
	if int(enemy.get("jammed",0))>0: return "지휘 정지 %d행동" % int(enemy.jammed)
	if march_step(enemy)>0 and march_remaining(enemy)>0:
		return ("진군 +%dm" % march_step(enemy) if show_distance else "진군")+" · %d행동" % march_remaining(enemy)
	if rally(enemy) and enemy.command_order=="shield": return ("재집결 · 전열 +4m" if show_distance else "재집결")+" · %d행동" % int(enemy.command_left)
	if uses_personal_shield_order(enemy) and enemy.command_order == "shield":
		if int(enemy.barrier) == 0: return "차폐 보충 불가 · %d행동" % int(enemy.command_left)
		if int(enemy.barrier) == int(enemy.barrier_max): return "차폐 보충 · %d행동" % int(enemy.command_left)
		return "차폐 +1회 · %d행동" % int(enemy.command_left)
	return (("전진 +2m" if show_distance else "전진 지시") if enemy.command_order=="advance" else "차폐 +1회" if period(enemy)==2 else "차폐 재지급")+" · %d행동" % int(enemy.command_left)

static func detail(enemy: Dictionary) -> String:
	if not active(enemy): return ""
	if march_step(enemy)>0:
		return "첫 전진 %d행동 뒤 · 이동형 전체 %dm 추가 접근.\n진군 %d행동: 행동당 접근 +%dm. 이후 %d행동은 기본 속도.\n지휘관 차단 중 진군이 멎고, 처치하면 끝납니다.\n재집결: 전열 1기 %dm 추가 접근 · 남은 본체 차폐 +1회. 파괴된 차폐는 복구하지 않습니다.\n두 명령은 %d행동마다 교대합니다.\n%s" % [RULER_FIRST_ORDER,advance_step(enemy),march_window(enemy),march_step(enemy),period(enemy)-march_window(enemy),rally_step(enemy),period(enemy),intent(enemy)]
	if rally(enemy): return "전진과 재집결을 %d행동마다 번갈아 지시합니다. 전진은 이동형 친위대 전체 +2m. 재집결은 가장 앞선 이동형 호위 한 기 +4m(호위가 없으면 본체). 남은 본체 차폐도 1회 보충하며, 파괴된 차폐는 복구하지 않습니다. 차단으로 지휘를 늦출 수 있습니다.\n%s\n차폐는 전이 피해도 막으며, 전이 한 번에 차폐 1회를 소모합니다. 화상은 차폐를 우회합니다." % [period(enemy),intent(enemy)]
	if uses_personal_shield_order(enemy):
		var first_order := RULER_FIRST_ORDER if enemy.species == RULER else CAPTAIN_FIRST_ORDER
		return "첫 전진 지시는 %d행동 뒤에 내립니다. 이후 %d행동마다 차폐 보충과 전진을 번갈아 지시합니다. 전진 지시는 본체와 전열의 이동형 호위를 2m 더 접근시킵니다. 본체 차폐가 남아 있으면 최대치를 넘지 않게 한 칸 보충합니다. 완전히 파괴된 차폐는 복구되지 않습니다. 차단탄은 지휘를 늦춥니다.\n%s" % [first_order, period(enemy), intent(enemy)]
	var text: String={RUSHER:"매 적 행동에 2m 접근합니다. 중장병과 섞인 빠른 표적을 먼저 처리하세요.",HEAVY:"높은 체력과 장갑 1을 지닌 전열입니다. 관통·단타·화상을 사용할 수 있습니다.",SHIELD:"차폐 2회를 소모하면 본체가 드러납니다. 스스로 복구하지 않습니다.",ARTILLERY:"제자리에서 요격 가능한 발사체를 발사합니다. 포격병을 처치해도 이미 발사된 탄은 남습니다.",CAPTAIN:"3행동마다 전진과 차폐 지시를 번갈아 수행합니다.",RULER:"3행동마다 전진과 차폐 지시를 번갈아 수행합니다. 유한 호위만 동반하며 체력 제한이나 강제 무적 국면은 없습니다."}[str(enemy.species)]
	if enemy.species == ARTILLERY and enemy.has("ranged_rearm"):
		text += " 요격 뒤 다음 발사까지 %d행동을 준비합니다." % int(enemy.ranged_rearm)
	if leader(enemy): text+="\n전진: 본체와 살아 있는 이동형 친위대가 각 2m 추가 접근합니다. 차폐: 본체와 차폐가 부족한 가장 가까운 친위대 1기의 차폐를 최대로 채웁니다. 후속 대기 적과 발사체에는 지시가 닿지 않습니다. 차단탄으로 지휘 시계를 늦출 수 있습니다.\n"+intent(enemy)
	if int(enemy.get("central_version",1))>=2:
		text=text.replace("장갑 1","장갑 %d"%int(enemy.def)).replace("3행동마다","2행동마다").replace("차폐를 최대로 채웁니다","차폐를 최대치를 넘지 않게 1회씩 보충합니다")
	if enemy.has("arc_shield_version"): text+="\n차폐는 전이 피해도 막습니다. 전이 한 번에 차폐 1회를 소모합니다."
	return text+"\n차폐는 일반 타격 1회, 전기 주 타격 2회씩 소모됩니다. 파쇄 파츠는 1회를 더 제거합니다. 마지막 차폐까지 직접 피해를 막고, 남은 연타는 HP에 들어갑니다. 화상은 차폐를 우회합니다."

static func valid(enemy: Dictionary) -> bool:
	var final_version: Variant=enemy.get("final_command_version",0)
	if not ((final_version is int or final_version is float) and is_finite(final_version) and final_version==int(final_version) and final_version>=0 and final_version<=FINAL_COMMAND_VERSION):return false
	if final_version==1 and (enemy.get("species","")!=RULER or not rally(enemy) or int(enemy.get("faction_version",0))!=1 or int(enemy.get("faction_region",-1))!=4):return false
	if not enemy.has("central_version"): return not NAMES.has(str(enemy.get("species","")))
	var number=preload("res://redesign/foundry_workers.gd")
	if not number.number(enemy.central_version,1,RALLY_REVISION) or not active(enemy): return false
	if rally(enemy) and (int(enemy.get("faction_version",0))!=1 or int(enemy.get("faction_region",-1))!=4): return false
	for key in ["noble_version","garden_version","foundry_version","exposure_left","stance","charge_max"]:
		if enemy.has(key): return false
	var id := str(enemy.species)
	var capacity: int = RESPONSE_SHIELD_STACKS if id==SHIELD and int(enemy.central_version)==RESPONSE_REVISION else CAPACITY[id]
	if not number.number(enemy.get("barrier_max",-1),capacity,capacity) or not number.number(enemy.get("barrier",-1),0,capacity): return false
	var expected := unit(id,1,1,int(enemy.central_version))
	var armor_max := 5 if preload("res://redesign/faction_combat.gd").heavy(enemy) else int(expected[2])
	if str(enemy.get("kind",""))!=expected[0] or not number.number(enemy.get("def",-1),0,armor_max) or int(enemy.get("speed",-1))!=expected[3]: return false
	if leader(enemy):
		if not number.number(enemy.get("command_left",-1),1,period(enemy)) or not enemy.get("command_order","") in ["advance","shield"]: return false
		if enemy.get("rank","")!=("boss" if id==RULER else "elite"): return false
	elif enemy.has("command_left") or enemy.has("command_order"): return false
	return true
