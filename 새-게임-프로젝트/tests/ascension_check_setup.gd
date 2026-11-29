extends SceneTree
## 승천 reading check (2026-11-16, docs/qa/protocols/ascension-reading-check.md). Writes one
## isolated save for a person to play; tools/open_ascension_check.ps1 then opens the game on it.
## QA_CHECK_SCENE=first_win: a real measured run (래칫, seed 43, 기본 원정) wins its final fight from
##   the recorded inputs, so the game opens on 복구 → 귀환 → the gloves scene → results → 승천 1.
## QA_CHECK_SCENE=ladder7: an account that has climbed (리벳 승천 7 open, others lower), with a
##   resumable plain run so the title opens normally; 새 원정 shows the 승천 screens.
const Campaign = preload("res://redesign/campaign.gd")

func _initialize() -> void: run.call_deferred()

func fail(message: String) -> void:
	print("ASCENSION CHECK SETUP FAILED: " + message)
	quit(1)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/ascension_check_20261116/"): fail("not an isolated save"); return
	var scene := OS.get_environment("QA_CHECK_SCENE")
	var c = Campaign.new()
	if scene == "first_win":
		var source := OS.get_environment("QA_CHECK_SOURCE")
		var data = JSON.parse_string(FileAccess.get_file_as_string(source.path_join("combat_burst_43_r5_n41002.json")))
		var report = JSON.parse_string(FileAccess.get_file_as_string(source.path_join("balance.json")))
		if not data is Dictionary or not report is Dictionary: fail("measured run missing: " + source); return
		if not c.restore_state(data): fail("final fight entry does not restore"); return
		var path: Array = []
		for battle in report.battles:
			if int(battle.node) == 41002: path = battle.path
		if path.is_empty(): fail("no recorded path"); return
		for item in path:
			match str(item.action):
				"fire":
					c.model.s.fire_heat_trial.rounds = int(item.get("rounds", 0)); c.model.fire()
				"reload": c.model.reload_magazine()
				"cool": c.model.cool_magazine()
				"eject": c.model.eject_magazine_rounds(item.indices)
				"emergency": c.model.emergency_resupply()
			c.sync_combat()
		# The final fight ends on its reward; take credits (or skip) the way the measured run did.
		if str(c.s.phase) == "reward" and not c.reward("credits"): c.reward("skip")
		if str(c.s.phase) != "won" or not c.restoration_pending(): fail("final fight not won (phase %s)" % c.s.phase); return
		if int(c.profile.get("wins", 0)) != 1: fail("not the account's first win"); return
	elif scene == "ladder7":
		c.profile.runs = 40; c.profile.wins = 31
		c.profile.ascension_open = {"single": 7, "burst": 3, "heavy": 1, "amplifier": 21}
		c.profile.ascension_clear = {"single": 6, "burst": 2, "heavy": 0, "amplifier": 20}
		c.profile.ascension_best = {"single:7": [3, 2]}
		c.profile.ascension_notes = [5, 10, 15, 20]
		c.profile.ascension = 21
		c.start("single", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
		c.begin_ascension()
	else:
		fail("QA_CHECK_SCENE must be first_win or ladder7"); return
	if c.save() != OK or not Campaign.new().restore(): fail("save does not restore"); return
	print("ASCENSION CHECK SETUP COMPLETE scene=%s phase=%s" % [scene, c.s.phase])
	quit(0)
