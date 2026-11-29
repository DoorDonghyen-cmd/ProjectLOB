extends SceneTree
const Clock=preload("res://redesign/samples/magazine_pressure/clock.gd")
const Trial=preload("res://redesign/samples/magazine_pressure/model.gd")
const Cases=preload("res://tests/faction_combat_cases.gd")
const Base=preload("res://redesign/model.gd")
var checks:=0
var failures:Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:failures.append(label);print("FAIL: "+label)
func canonical(value):return JSON.parse_string(JSON.stringify(value))
func run() -> void:
	var c=Clock.new()
	check(not c.advance(100.0,false) and c.remaining==3.0,"planning is safe before committing")
	c.fired();check(not c.advance(1.2,false),"partial active decision time")
	var left:float=c.remaining;c.fired()
	check(is_equal_approx(c.remaining,left),"repeated firing cannot reset the deadline")
	check(not c.advance(500.0,true) and is_equal_approx(c.remaining,left),"animation/modal/focus block adds no pressure")
	check(c.advance(2.0,false),"remaining active time causes one tick")
	check(not c.advance(0.0,false),"no catch-up burst")
	check(c.advance(30.0,false) and c.remaining==3.0,"large stall is one tick, never a lethal catch-up burst")
	c.reloaded(false);check(c.stage=="active","empty/failed replacement cannot pause")
	c.reloaded(true);check(c.stage=="planning" and c.remaining==3.0,"paid full replacement restores planning")
	c.fired();c.advance(0.8,false)
	var restored=Clock.new();check(restored.restore(c.snapshot()) and restored.snapshot()==c.snapshot(),"fractional deadline/stage exact restore")
	var invalid:Dictionary=c.snapshot();invalid.remaining=-1.0;check(not restored.restore(invalid),"invalid clock rejected")
	c.enabled=false;check(not c.advance(100.0,false),"baseline adds no idle enemy action")
	c.stop();check(not c.advance(100.0,false),"terminal clock stays stopped")
	for region in range(6):
		var campaign=Cases.make(region,1,"normal","single",17)
		var m=Trial.new();m.s=campaign.model.s.duplicate(true)
		var expected=Base.new();expected.s=m.s.duplicate(true)
		var old_heat:int=m.s.heat
		var events:Array=expected._advance(1,true)
		# The fixture keeps living enemies; the extra tick must equal the native
		# resolver, not a second implementation of movement or damage.
		check(m.pressure_tick(),"extra tick legal region "+str(region))
		check(canonical(m.last_pressure_detail.advance_events)==canonical(events),"native event order/damage/patterns region "+str(region))
		check(canonical(m.s.enemies)==canonical(expected.s.enemies) and canonical(m.s.projectiles)==canonical(expected.s.projectiles),"native actors/projectiles region "+str(region))
		check(m.s.heat==old_heat,"waiting does not grant free cooling region "+str(region))
		var copy=Trial.new();check(copy.restore_state(m.s) and canonical(copy.s)==canonical(m.s),"extra tick history/RNG restores region "+str(region))
	var out:=OS.get_environment("QA_OUTPUT_DIR")
	FileAccess.open(out.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures},"\t"))
	print("MAGAZINE PRESSURE RULES COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
