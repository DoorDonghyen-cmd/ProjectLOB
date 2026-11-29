extends SceneTree

const Campaign = preload("res://redesign/campaign.gd")
const Equipment = preload("res://redesign/equipment_unlocks.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, name: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL ", name)

func stage_boss(c: Campaign, region: int) -> void:
	c.start("single", 17, 0, "balanced", 4, "work", true)
	c.advance_departure(true)
	c.s.region = region
	var boss: Dictionary = c.current_nodes().filter(func(room): return room.kind == "boss")[0]
	c.s.floor = boss.floor
	c.s.node = boss.id
	c.s.opening_reward_step = 2
	c._begin_combat(boss)
	# Resolve a single real closing shot to isolate the relevant state.
	var state: Dictionary = c.model.s
	state.enemies = state.enemies.slice(0, 1)
	state.enemies[0].hp = 1
	if region == 4:
		state.enemies[0].def = 0
		state.enemies[0].barrier = 0
	state.reinforcements.clear()
	state.encounter_total = 1
	state.deployed = 1
	state.fire_heat_trial.rounds = 1

func finish(c: Campaign) -> void:
	check(c.model.fire(), "the actual shot resolves")
	c.sync_combat()
	check(c.s.phase == "reward", "the boss clear reaches the reward in region %d (%s)" % [c.s.region + 1, c.model.s.enemies])

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	var c := Campaign.new()
	check(Equipment.weapon_owned(c.profile, "single") and not Equipment.weapon_owned(c.profile, "amplifier"), "fresh gun availability")
	check(Equipment.outfit_owned(c.profile, "work") and Equipment.wins_needed(c.profile, "expedition") == 4, "fresh outfit availability")
	stage_boss(c, 0)
	check(not Equipment.weapon_owned(c.profile, "amplifier"), "entering the first boss does not grant Spike")
	finish(c)
	check(Equipment.weapon_owned(c.profile, "amplifier") and c.s.equipment_awards == ["amplifier"] and c.profile.wins == 0, "first gate grants Spike immediately")
	c.sync_combat()
	check(c.s.equipment_awards == ["amplifier"], "resync does not grant again")

	stage_boss(c, 1)
	finish(c)
	check(not Equipment.weapon_owned(c.profile, "heavy"), "beating the overseer through closed armor gives no Reactor")
	stage_boss(c, 1)
	c.model._advance(2, true)
	check(c.model.s.enemies[0].recovering and c.model.s.enemies[0].def == 0, "the overseer is in its real opening")
	finish(c)
	check(Equipment.weapon_owned(c.profile, "heavy") and c.s.equipment_awards == ["heavy"], "hurting the exposed overseer and winning grants Reactor")
	c.settle(false)
	check(Equipment.weapon_owned(c.profile, "heavy") and Equipment.next_outfit(c.profile) == "heatworker", "later loss keeps the gun and gives no outfit")

	stage_boss(c, 4)
	finish(c)
	check(c.reward("skip") and c.restoration_pending(), "final boss result reaches restoration")
	check(Equipment.outfit_owned(c.profile, "heatworker") and not Equipment.weapon_owned(c.profile, "rewinder"), "ending clear grants one outfit before the restoration")
	check(c.restore_supply() and not c.restore_supply(), "supply restoration is a one-time action")
	check(Equipment.weapon_owned(c.profile, "rewinder") and c.s.equipment_awards == ["heatworker", "rewinder"], "restoration grants Rewinder separately")
	for id in Equipment.OUTFIT_ORDER.slice(1):
		c.start("single", 17, 0, "balanced", 4, "work", true)
		c.settle(true)
		c.settle(true)
		check(c.s.equipment_awards == [id], "one new outfit on a repeated base win " + str(id))
	check(Equipment.next_outfit(c.profile).is_empty(), "outfit rewards end after all four")

	var saved := Campaign.new()
	saved.profile = c.profile.duplicate(true)
	saved.start("heavy", 17, 0, "balanced", 4, "expedition", true)
	var path := "user://equipment_unlock_progress.json"
	check(saved.save(path) == OK, "earned equipment saves")
	var copy := Campaign.new()
	check(copy.restore(path) and copy.profile.equipment == saved.profile.equipment, "earned equipment survives restart")
	var broken: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	broken.profile.equipment.weapons.append("amplifier")
	check(not copy.restore_state(broken), "duplicate equipment ids rejected")
	broken.profile.erase("equipment")
	broken.profile.wins = 2
	check(copy.restore_state(broken), "previous save without equipment metadata loads")
	check(Equipment.weapon_owned(copy.profile, "heavy") and Equipment.outfit_owned(copy.profile, "expedition")
		and Equipment.outfit_owned(copy.profile, "hoist"), "legacy uses current equipment and past wins")
	print("EQUIPMENT UNLOCK RULES checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
