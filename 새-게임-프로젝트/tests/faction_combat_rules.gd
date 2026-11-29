extends SceneTree
const Live = preload("res://redesign/live_campaign.gd")
const Model = preload("res://redesign/model.gd")
const Content = preload("res://redesign/content.gd")
const Data = preload("res://redesign/campaign_content.gd")
const Factions = preload("res://redesign/faction_combat.gd")
const Forecast = preload("res://redesign/forecast.gd")
const Surface = preload("res://redesign/surface_feedback.gd")
const Readout = preload("res://redesign/damage_readout.gd")
var checks := 0
var failures: Array = []
var output := ""
var rows: Array = []

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures.append(label);print("FAIL: "+label)

func fresh(gun: String = "single", seed_value: int = 17):
	var c:=Live.new()
	c.draw_seed_for_replay=func():return str(seed_value)
	c.start(gun,seed_value,0,"balanced",6,"work",true)
	c.advance_departure(true)
	return c

func encounter(region: int, floor_value: int = 1, role: String = "normal", gun: String = "single", seed_value: int = 17):
	var c=fresh(gun,seed_value)
	c.s.region=region
	var rooms: Array=c.current_nodes().filter(func(n):
		return n.kind=="boss" if role=="boss" else n.kind=="combat" and bool(n.get("elite",false))==(role=="elite") and int(n.floor)>=floor_value)
	if rooms.is_empty():return null
	var n: Dictionary=rooms.front()
	c.s.node=n.id;c.s.floor=n.floor
	c._begin_combat(n)
	return c

func clone(m):
	var copy:=Model.new();copy.s=m.s.duplicate(true);return copy

func roundtrip(m, label: String) -> void:
	var copy:=Model.new()
	var restored:=copy.restore_state(JSON.parse_string(m.serialized_state()))
	check(restored,"model restore "+label)
	if restored:check(JSON.parse_string(copy.serialized_state())==JSON.parse_string(m.serialized_state()),"exact model roundtrip "+label)

func heavy_unit():
	var c=fresh()
	var m=c.model
	m.s.enemies=[Data._enemy(["wall",18,5,1,30,{"species":"mold_worker","name":"금형공","foundry_version":2}])]
	m.s.reinforcements=[];m.s.encounter_total=1;m.s.deployed=1
	m.assign_opening_lanes()
	m.trial_load_magazine()
	Factions.prepare(m.s,{"map_version":6,"region":1})
	return m

func normalized(m, id: String, pen: int = 0, target: int = -1) -> Dictionary:
	var profile: Dictionary=m.shot_profile(id,m.s)
	profile.damage=20;profile.pen=pen;profile.parts=[]
	return m._shot(id,target,{"profile":profile,"first":true,"last":true,"last_attack":true,"fired_count":0})

func test_armor() -> void:
	var normal=heavy_unit();var iron=clone(normal)
	var a:=normalized(normal,"basic_p2")
	var b:=normalized(iron,"pierce_p2",5)
	check(int(a.math.delivered)==10 and int(b.math.delivered)==20,"same raw20: armor5 halves ordinary hit, penetration5 delivers20")
	check(int(a.hp)==8 and int(b.hp)==0,"ordinary requires another shot, iron kills")
	check(Surface.armor_contact(a)=="resisted" and Surface.armor_contact(b)=="pierce","actual receipts distinguish armor deflection and penetration")
	check(Readout.entry(a).color==Readout.ImpactStyle.resolve(a).color,"armor response preserves the damage-source colour")
	var partial=heavy_unit()
	var p:=normalized(partial,"pierce_p2",2)
	check(int(p.math.delivered)==14 and int(p.math.armor)==3,"partial penetration applies remaining armor, not an all-or-nothing type check")
	var chipped=heavy_unit()
	var shatter: Dictionary=chipped._shot("shatter")
	check(int(chipped.s.enemies[0].def)==2 and int(shatter.armor_removed)==3,"shatter permanently lowers armor")
	check(Surface.armor_contact(shatter)=="shatter","zero-HP-damage shatter still produces actual plate debris")
	var follow:=normalized(chipped,"basic_p2")
	check(int(follow.math.delivered)==16,"ordinary shots exploit the shattered plate")
	var fire=heavy_unit()
	var burn: Dictionary=fire._shot("bore")
	check(int(fire.s.enemies[0].burn)>0,"fire remains an armor-bypass alternative with delayed damage")
	var before: int=fire.s.enemies[0].hp
	fire._advance(1,true)
	check(int(fire.s.enemies[0].hp)<before,"fire ticks on real enemy actions")
	rows.append({"case":"normalized armor","ordinary":a,"iron":b,"shatter_follow":follow,"burn":burn})
	# Normalized private _shot calls isolate math; save coverage uses full public
	# fire/reload commands below, which also maintain magazine/history counters.

func test_support() -> void:
	var c=encounter(5)
	check(c!=null,"authored patrol exists")
	var m=c.model
	var source: int=m.s.enemies.find_custom(func(e):return Factions.supporter(e))
	var target:=Factions.link_target(m.s.enemies,source)
	check(source>=0 and target>=0,"support protects an active foreground machine")
	check(Factions.armor(m.s,target)==int(m.s.enemies[target].def)+2,"support contributes exactly two armor")
	check(int(m.shot_targets("bypass")[0])==source,"bypass actually reaches the exposed support in authored opening")
	check(m.s.enemies[source].weakness=="electric" and int(m.s.enemies[source].def)==0,"support exposes an electric weak point")
	var stopped=clone(m)
	var receipt: Dictionary=stopped._shot("disrupt")
	check(int(receipt.target)==target and int(receipt.interrupted)==2,"ordinary auto-targeted disruption interrupts the protected front")
	check(Factions.support_armor(stopped.s.enemies,target)==0,"disrupted receiver loses its link")
	stopped._advance(1,true)
	check(Factions.support_armor(stopped.s.enemies,target)==0,"link stays interrupted for the next player decision")
	stopped._advance(1,true)
	check(int(stopped.s.enemies[target].jammed)==0,"link interruption expires without permanent debuff")
	var killed=clone(m)
	killed.s.enemies[source].hp=0
	check(Factions.support_armor(killed.s.enemies,target)==0,"source death drops protection immediately")
	check(Factions.support_armor(m.s.reinforcements,0)==0,"queued reinforcements cannot project support")
	var shown:=Factions.view_enemy(m.s.enemies,target)
	check(int(shown.def)==Factions.armor(m.s,target) and int(m.s.enemies[target].def)!=int(shown.def),"HUD derives effective armor without accumulating into saved armor")
	roundtrip(m,"active support")
	roundtrip(stopped,"expired disruption")
	rows.append({"case":"support","source":source,"target":target,"base_armor":m.s.enemies[target].def,"shown_armor":shown.def})
	var burned=clone(m)
	burned.s.enemies[source].burn=1;burned.s.enemies[source].hp=1
	burned._advance(1,true)
	check(int(burned.s.enemies[source].hp)==0 and Factions.support_source(burned.s.enemies,target)<0,"burn killing support drops the link before survivors move")

func test_recovery_damage() -> void:
	var c=encounter(2,1,"boss")
	var closed=clone(c.model)
	var opened=clone(c.model)
	closed.s.enemies[0].recovering=false
	opened.s.enemies[0].recovering=true
	var a:=normalized(closed,"basic_p2",0,0)
	var b:=normalized(opened,"basic_p2",0,0)
	check(int(a.math.raw)==20 and int(b.math.raw)==25,"real damage calculation rewards the garden recovery window")
	check(int(b.math.faction_percent)==125,"receipt identifies enemy vulnerability independently of parts")
	var bad=clone(c.model)
	bad.s.enemies[0].faction_version=1.5
	check(not Model.new().restore_state(JSON.parse_string(bad.serialized_state())),"unknown fractional faction revision is rejected")
	rows.append({"case":"garden recovery","prepared":a,"recovering":b})

func test_regions() -> void:
	for region in [0,1,5,2,3,4]:
		for role in ["normal","elite","boss"]:
			var c=encounter(region,1,role)
			if c==null:continue
			var m=c.model
			check(m.s.enemies.all(func(e):return Factions.active(e)),"new encounter carries faction revision "+str(region)+role)
			roundtrip(m,str(region)+role)
			var before: String=m.serialized_state()
			var preview: Dictionary=Forecast.analyze(m.s,true)
			check(m.serialized_state()==before,"forecast leaves live model/RNG unchanged "+str(region)+role)
			if m.s.gun!="scatter" and not m.s.magazine.is_empty():
				var actual=clone(m)
				check(actual.fire(),"public fire succeeds "+str(region)+role)
				var results: Array=actual.s.history.back().detail.get("results",[])
				var predicted: Array=preview.get("shots",[]).duplicate(true)
				for shot in predicted:shot.erase("action")
				check(results==predicted,"forecast exact receipts match real fire "+str(region)+role)
				roundtrip(actual,"after public fire "+str(region)+role)
			var saved: Dictionary=m.s.duplicate(true)
			var restored:=Model.new()
			check(restored.restore_state(JSON.parse_string(m.serialized_state())),"regional combat restores "+str(region)+role)
			var pack: Dictionary=c.preview_encounter_formation(c.node(),0)
			check(pack.active==saved.enemies and pack.reserve==saved.reinforcements,"map preview equals complete regional preparation "+str(region)+role)
			if region==2 and role in ["elite","boss"]:
				var actor: Dictionary=m.s.enemies[0]
				actor.recovering=true
				check(Factions.direct_percent(actor)==125,"garden recovery opens a direct-damage opportunity")
				actor.recovering=false
				check(Factions.direct_percent(actor)==100,"no permanent vulnerability between leaps")
	# Existing encounter data is not silently upgraded during restore.
	var old=heavy_unit()
	for enemy in old.s.enemies:enemy.erase("faction_version");enemy.erase("faction_region");enemy.def=2
	var bytes: String=old.serialized_state()
	var restored:=Model.new()
	check(restored.restore_state(JSON.parse_string(bytes)) and JSON.parse_string(restored.serialized_state())==JSON.parse_string(bytes),"unmarked in-progress combat remains unchanged")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/faction_counters_20261120/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	test_armor();test_support();test_recovery_damage();test_regions()
	FileAccess.open(output.path_join("rules.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":rows},"  "))
	print("FACTION COMBAT RULES checks=%d failures=%d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
