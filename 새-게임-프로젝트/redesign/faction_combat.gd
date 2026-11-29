extends RefCounted
## Map-six encounters only. Existing in-progress combats keep their saved rules.
const VERSION := 1
const World = preload("res://redesign/world_regions.gd")
const HEAVY_ARMOR := 5
const SUPPORT_ARMOR := 2
const RECOVERY_PERCENT := 125
const SUPPORT_PERIOD := 3
const SUPPORT_ADVANCE := 3
static var disabled_for_qa := false
# Subtraction controls for isolated QA; production always uses all three rules.
static var pressure_variant_for_qa := 7

static func active(enemy: Dictionary) -> bool:
	return int(enemy.get("faction_version",0)) == VERSION

static func heavy(enemy: Dictionary) -> bool:
	return active(enemy) and str(enemy.get("species","")) in ["mold_worker","mold_warden","foundry_overseer","guard_heavy"]

static func supporter(enemy: Dictionary) -> bool:
	return active(enemy) and str(enemy.get("species","")) == "patrol_watcher"

static func prepare(state: Dictionary, node: Dictionary) -> void:
	if disabled_for_qa or int(node.get("map_version",1)) < World.VERSION: return
	for enemy in state.enemies + state.get("reinforcements",[]):
		enemy.faction_version = VERSION
		enemy.faction_region = int(node.region)
		if heavy(enemy):
			if enemy.has("shell_armor"):
				enemy.shell_armor = HEAVY_ARMOR
				enemy.def = 0 if enemy.get("recovering",false) else HEAVY_ARMOR
			else: enemy.def = HEAVY_ARMOR
		if enemy.get("species","") == "patrol_guard": enemy.def = 3
		if supporter(enemy):
			# The former pull commander now exposes itself to protect one ally.
			enemy.def = 0
			enemy.weakness = "electric"
			enemy.charge = 0
			enemy.charge_max = 0
			enemy.charge_pull = 0
			if int(state.get("fire_control_version",0))==1 and pressure_variant_for_qa & 1:
				enemy.support_command_version = 1
				enemy.support_left = SUPPORT_PERIOD
		if int(state.get("fire_control_version",0))==1:
			if int(node.region) in [3,4] and enemy.has("barrier_max") and pressure_variant_for_qa & 2:
				enemy.arc_shield_version = 1
			# Revision 2 commanders on other floors keep their already effective orders.
			if int(node.region)==4 and int(enemy.get("central_version",0))==3 and pressure_variant_for_qa & 4:
				enemy.central_version = 5
		if int(state.get("fire_control_version",0))==1 and int(node.region)==4 and node.kind=="boss" and enemy.get("species","")=="tower_ruler" and int(enemy.get("central_version",0))==5:
			var commands=load("res://redesign/central_guard.gd")
			if commands.final_variant_for_qa!=0:enemy.final_command_version=commands.FINAL_COMMAND_VERSION
	# Automatic targeting: the exposed support must actually be reachable by
	# bypass, rather than sitting fourth in line behind three unskippable bodies.
	for source in range(state.enemies.size()):
		if not supporter(state.enemies[source]): continue
		var lead := -1
		for i in range(state.enemies.size()):
			if i==source or not str(state.enemies[i].get("species","")).begins_with("patrol_"): continue
			if lead<0 or int(state.enemies[i].distance)<int(state.enemies[lead].distance): lead=i
		if lead<0: continue
		var distance := int(state.enemies[lead].distance)
		state.enemies[source].distance = distance+1
		for i in range(state.enemies.size()):
			if i!=source and i!=lead: state.enemies[i].distance=maxi(int(state.enemies[i].distance),distance+3)

static func link_target(enemies: Array, source: int) -> int:
	if source < 0 or source >= enemies.size(): return -1
	var watcher: Dictionary = enemies[source]
	if not supporter(watcher) or int(watcher.hp)<=0 or int(watcher.get("jammed",0))>0: return -1
	var target := -1
	for i in range(enemies.size()):
		var enemy: Dictionary = enemies[i]
		if i==source or int(enemy.hp)<=0 or int(enemy.get("jammed",0))>0 or not str(enemy.get("species","")).begins_with("patrol_"): continue
		if int(enemy.distance)>=int(watcher.distance): continue
		if target<0 or int(enemy.distance)<int(enemies[target].distance): target=i
	return target

static func support_source(enemies: Array, target: int) -> int:
	for i in range(enemies.size()):
		if link_target(enemies,i)==target and target>=0: return i
	return -1

static func support_armor(enemies: Array, target: int) -> int:
	return SUPPORT_ARMOR if support_source(enemies,target)>=0 else 0

static func advance(state: Dictionary, tick: int, record: bool = true) -> Array:
	var events: Array=[]
	for source in range(state.enemies.size()):
		var watcher: Dictionary=state.enemies[source]
		if int(watcher.get("support_command_version",0))!=1: continue
		var target := link_target(state.enemies,source)
		if target<0: continue
		watcher.support_left-=1
		var released := int(watcher.support_left)==0
		if released:
			var ally: Dictionary=state.enemies[target]
			var before := int(ally.distance)
			ally.distance=maxi(0,before-SUPPORT_ADVANCE)
			watcher.support_left=SUPPORT_PERIOD
			if record: events.append({"kind":"pull","turn":tick,"source":source,"target":target,"from":before,"to":ally.distance,"amount":SUPPORT_ADVANCE,"tactic":"support"})
			if int(ally.distance)==0: state.phase="lost"
		if record: events.append({"kind":"support_command","turn":tick,"target":source,"ally":target,"released":released,"left":watcher.support_left})
	return events

static func armor(state: Dictionary, target: int) -> int:
	if target<0 or target>=state.enemies.size(): return 0
	return int(state.enemies[target].def)+support_armor(state.enemies,target)

static func direct_percent(enemy: Dictionary) -> int:
	return RECOVERY_PERCENT if active(enemy) and int(enemy.get("garden_version",0)) in [1,2] and enemy.get("recovering",false) else 100

static func view_enemy(enemies: Array, target: int) -> Dictionary:
	var enemy: Dictionary = enemies[target]
	var bonus := support_armor(enemies,target)
	var haste: int=int(load("res://redesign/central_guard.gd").march_bonus(enemies,target))
	if bonus==0 and haste==0: return enemy
	var shown := enemy.duplicate()
	if bonus>0:
		shown.def = int(enemy.def)+bonus
		shown.faction_support_bonus = bonus
	if haste>0:shown.command_haste=haste
	return shown

static func detail(enemy: Dictionary) -> String:
	if supporter(enemy):
		var text := "앞선 순찰 기계 한 기의 장갑 +2. 감시기 처치나 방호 중인 적의 차단으로 연결을 끊으세요. 감시기는 전기에 약합니다."
		if enemy.has("support_left"): text += "\n지원 연결 중 3행동마다 그 기계를 3m 더 접근시킵니다. 지원까지 %d행동." % int(enemy.support_left)
		return text
	if heavy(enemy): return "중장갑. 철갑으로 관통하거나 파쇄로 장갑을 낮추세요. 화상과 충분한 직접 화력도 유효합니다."
	if direct_percent(enemy)>100: return "숨고르기 중 직접 피해 +25%."
	return ""

static func valid(enemy: Dictionary) -> bool:
	var number=preload("res://redesign/foundry_workers.gd")
	if enemy.has("support_command_version") or enemy.has("support_left"):
		if not supporter(enemy) or int(enemy.get("faction_region",-1))!=5 or not number.number(enemy.get("support_command_version",0),1,1) or not number.number(enemy.get("support_left",0),1,SUPPORT_PERIOD): return false
	if enemy.has("arc_shield_version"):
		if not active(enemy) or int(enemy.get("faction_region",-1)) not in [3,4] or not enemy.has("barrier_max") or not number.number(enemy.arc_shield_version,1,1): return false
	if not enemy.has("faction_version"): return not enemy.has("faction_region")
	var version: Variant = enemy.faction_version
	var region: Variant = enemy.get("faction_region",-1)
	return (version is int or version is float) and version==VERSION and (region is int or region is float) and region==floorf(region) and region>=0 and region<=5
