extends SceneTree
const Model = preload("res://redesign/model.gd")
const Live = preload("res://redesign/live_campaign.gd")
const Data = preload("res://redesign/samples/ranged_sample_data.gd")
const Forecast = preload("res://redesign/forecast.gd")
var checks := 0
var failures: Array = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)

func _initialize() -> void:
	var path := OS.get_environment("QA_SAVE_PROBE")
	if path.is_empty(): quit(1); return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var source := JSON.stringify(data)
	var fixed := data.duplicate(true)
	for p in fixed.combat.projectiles: p.burn = 0
	var model := Model.new()
	var reference := Model.new()
	check(model.restore_state(data.combat), "real earned continuation restores")
	check(reference.restore_state(fixed.combat), "clean reference restores")
	check(model.s == reference.s, "only unsupported burn removed; all other combat state preserved")
	var live := Live.new()
	var clean := Live.new()
	check(live.restore_state(data) and clean.restore_state(fixed), "campaign resumes actual victory")
	check(live.s == clean.s and live.model.s == clean.model.s and live.profile == clean.profile, "wallet deck RNG progression preserved")
	check(JSON.stringify(data) == source, "caller save data remains unchanged")
	for bad in [-1, 7, 1.5, true, "3"]:
		var invalid: Dictionary = data.combat.duplicate(true)
		invalid.projectiles[0].burn = bad
		check(not Model.new().restore_state(invalid), "invalid burn rejected " + str(bad))
	for key in ["kind", "max_hp", "hp"]:
		var invalid: Dictionary = data.combat.duplicate(true)
		invalid.projectiles[0][key] = "unknown" if key == "kind" else 2
		check(not Model.new().restore_state(invalid), "other projectile corruption rejected " + key)
	# A deadbolt's zero-direct-damage incendiary must not ignite a pressure round.
	var m := Model.new()
	check(m.restore_state(fixed.combat), "reproduction uses real deadbolt loadout")
	m.s.phase = "ready"
	m.s.projectiles[0].hp = 1
	var result := m._shot("bore", Model.Ranged.target_id(m.s.projectiles[0]))
	check(not result.is_empty() and m.s.projectiles[0].hp == 1, "incendiary zero-hit reproduction")
	check(m.s.projectiles[0].burn == 0, "pressure never gains burn")
	var restored := Model.new()
	check(restored.restore_state(m.s), "active zero-hit pressure can save and resume")
	var legacy_active: Dictionary = m.s.duplicate(true)
	legacy_active.projectiles[0].burn = 3
	check(restored.restore_state(legacy_active) and restored.s.projectiles[0].burn == 0, "legacy live pressure also migrates")
	check(legacy_active.projectiles[0].burn == 3, "legacy live caller state remains unchanged")
	var before := JSON.stringify(m.s)
	Forecast.analyze(m.s, true, true)
	check(JSON.stringify(m.s) == before, "forecast does not mutate pressure or RNG")
	var normal := Model.new()
	Data.seed_model(normal, 1, "deadbolt")
	normal._shot("bore", 1)
	check(normal.s.enemies[1].burn > 0, "ordinary enemy burn still works")
	print("PROJECTILE BURN SAVE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
