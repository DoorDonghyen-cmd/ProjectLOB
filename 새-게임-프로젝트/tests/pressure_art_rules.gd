extends SceneTree
const Live = preload("res://redesign/live_campaign.gd")
const Forecast = preload("res://redesign/forecast.gd")
const FILES := ["r1_n301", "r2_n10101", "r3_n20101", "r4_n30101", "r5_n40101"]
var checks := 0
var failures: Array = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); printerr(label)
	return ok

func _initialize() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/pressure_art_20261119/"): quit(2); return
	var output := OS.get_environment("QA_OUTPUT_DIR")
	for file in FILES:
		var c := Live.new()
		if not check(c.restore("res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/burst_17/combat_burst_17_%s.json" % file), "earned ranged state " + file): continue
		for step in range(3):
			if not c.model.Ranged.active(c.model.s).is_empty(): break
			check(c.model.reload_magazine(), "real reload can launch a projectile")
			c.sync_combat()
		var m = c.model
		var active: Array = m.Ranged.active(m.s)
		if not check(not active.is_empty(), "live pressure shot exists"): continue
		var projectile: Dictionary = active.back()
		check(int(projectile.distance) == int(m.s.enemies[int(projectile.source)].distance), "logical launch remains at source distance")
		check(m.Ranged.arrival(projectile) == ceili(float(projectile.distance) / m.Ranged.PROJECTILE_SPEED), "arrival uses unchanged logical distance")
		var path := output.path_join(str(file) + ".json")
		check(c.save(path) == OK, "live projectile saves")
		var restored := Live.new()
		var loaded := restored.restore(path)
		check(loaded, "projectile campaign restores")
		if loaded:
			check(JSON.parse_string(JSON.stringify(restored.model.s.projectiles)) == JSON.parse_string(JSON.stringify(m.s.projectiles)), "source/UID/distance survive restore")
		# Controlled near-impact fixture; retain the actual earned gun/deck/parts.
		projectile.distance = 6
		check(not m.s.magazine.is_empty() and Live.Ammo.is_attack(str(m.s.magazine[0])), "earned first round can intercept")
		m.s.fire_heat_trial.rounds = 1
		var before: String = m.serialized_state()
		var prediction := Forecast.analyze(m.s, true)
		check(m.serialized_state() == before, "forecast does not consume actual state")
		check(not prediction.shots.is_empty() and prediction.shots[0].get("intercept", false), "near projectile is the predicted target")
		var uid: int = projectile.uid
		check(m.fire() and not m.Ranged.active(m.s).any(func(p): return int(p.uid) == uid), "actual shot intercepts stable projectile UID")
	FileAccess.open(output.path_join("audit.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures}, "  "))
	print("PRESSURE ART RULES checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
