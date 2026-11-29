extends SceneTree
const Fixture = preload("res://tests/ammo_growth_fixture.gd")
const Live = preload("res://redesign/live_campaign.gd")
const Ammo = preload("res://redesign/content.gd")
const Upgrade = preload("res://redesign/ammo_upgrade.gd")
var checks := 0
var failures: Array = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
func snap(c) -> String: return JSON.stringify([c.s,c.model.s,c.profile])
func setup():
	var c = Fixture.make("single")
	c.s.parts = ["lens", "coil", "siege_drive"]
	c.s.equipped_parts = c.s.parts.duplicate()
	c._sync_equipped_parts()
	return c
func _initialize() -> void:
	if not OS.get_environment("QA_OUTPUT_DIR").replace("\\","/").contains("/qa_runtime/"): quit(2); return
	var c = setup()
	check(c.workshop_part_price("lens") == 15 and c.ammo_growth_price("pierce_p1") == 10, "first regular star and round compete at actual prices")
	check(c.workshop_part_price("siege_drive") == 30, "first epic star price")
	c.s.credits = 14
	var before := snap(c)
	check(not c.resolve("part_tune", "lens") and snap(c) == before, "unaffordable star is atomic and uses no visit allowance")
	c.s.credits = 120
	check(c.resolve("part_tune", "lens") and c.s.credits == 105, "regular star pays full actual quote")
	check(c.workshop_part_used() and c.workshop_part_options().is_empty(), "other owned stars wait for next workshop")
	before = snap(c)
	check(not c.resolve("part_tune", "coil") and snap(c) == before, "second star denied without cash or progress changes")
	var path := OS.get_environment("QA_OUTPUT_DIR").path_join("part_job.json")
	check(c.save(path) == OK, "actual mid-visit save")
	var restored := Live.new()
	check(restored.restore(path) and restored.workshop_part_used(), "reload cannot reset allowance")
	check(restored.s.credits == 105 and Ammo.PartsV3.stars(restored.model.s,"lens") == 1, "restore retains earned star and wallet")
	check(restored.ammo_growth_price("pierce_p1") == 30, "extra work fee included in round total")
	check(Upgrade.execute(restored,"pierce_p1") and restored.s.credits == 75, "round still grows after one part job")
	check(restored.ammo_growth_price("pierce_p1_g1") == 55, "third work tier two quote includes fee35")
	check(Upgrade.execute(restored,"pierce_p1_g1") and restored.s.credits == 20, "third work pays once")
	before = snap(restored)
	check(not Upgrade.execute(restored,"basic_p2") and snap(restored) == before, "three-work total remains enforced")
	c = setup()
	check(c.resolve("grow_ammo","pierce_p1") and c.s.credits == 110, "round-first legal")
	check(c.workshop_part_price("lens") == 35 and c.resolve("part_tune","lens") and c.s.credits == 75, "part after round includes same extra work fee")
	check(c.workshop_part_used(), "part quota follows command, not work index")
	c = setup()
	check(c.resolve("part_tune","siege_drive") and c.s.credits == 90, "epic first star pays30")
	check(c.workshop_part_price("siege_drive") == 65, "second epic star base45 plus this visit fee20")
	# Another visit: the earlier log entry must not block a different floor/region.
	var next = setup()
	next.model.s.engine.levels.siege_drive = Ammo.PartsV3.DRIVE_STAR_LEVELS
	next.s.log.append({"action":"resolve","region":next.s.region,"floor":int(next.s.floor)-1,"detail":{"choice":"part_tune","ammo":"siege_drive"}})
	check(not next.workshop_part_used() and next.workshop_part_options().has("siege_drive"), "earlier workshop does not spend current allowance")
	check(next.workshop_part_price("siege_drive") == 45 and next.resolve("part_tune","siege_drive") and next.s.credits == 75, "second epic star in later workshop pays45")
	# Existing v1 saves could legally buy several stars in this same visit.
	c = setup()
	for id in ["lens","coil"]:
		Ammo.PartsV3.apply_star(c.model.s,id)
		c._log("resolve",{"choice":"part_tune","ammo":id})
	c.s.workshop_works = 2; c.s.resolved = true; c.s.credits = 65
	check(c.save(path) == OK and restored.restore(path), "old multi-star mid-visit state remains loadable")
	check(Ammo.PartsV3.stars(restored.model.s,"lens") == 1 and Ammo.PartsV3.stars(restored.model.s,"coil") == 1 and restored.s.credits == 65, "old earned progress preserved without retroactive fee")
	check(restored.workshop_part_used() and restored.ammo_growth_price("pierce_p1") == 45, "old work count retained; only round work remains")
	# Historical pair-compression rules and free legacy part jobs remain compatible.
	c = setup(); c.model.s.erase("ammo_growth_version"); c.s.erase("ammo_growth_version")
	check(c.workshop_part_price("lens") == 0 and c.resolve("part_tune","lens"), "legacy first star retains old free price")
	check(not c.workshop_part_used() and c.workshop_part_options().has("coil") and c.workshop_part_price("coil") == 20, "legacy extra part jobs retained")
	print("WORKSHOP INVESTMENT checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
