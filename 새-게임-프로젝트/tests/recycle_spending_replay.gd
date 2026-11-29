extends SceneTree
## Replay recorded public inputs, cold-loading the campaign after each tool.
## This verifies paid inventory consumption/continuation without finding a sequence.
const Live = preload("res://redesign/live_campaign.gd")
var checks := 0
var failures: Array = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); printerr(label)
	return ok

func _initialize() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/recycle_economy_20261119/"): quit(2); return
	var output := OS.get_environment("QA_OUTPUT_DIR")
	var results: Array = []
	for name in ["amplifier_buy_tools_urgent_shop5", "deadbolt_owned_tools", "amplifier_workshop_base_1"]:
		var folder: String = "res://../qa_runtime/recycle_economy_20261119/spending/" + str(name)
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("audit.json")))
		check(not data.assisted and data.battles.all(func(b): return not b.used_search), name + " uses no sequence search")
		var battle: Dictionary = data.battles.filter(func(b): return int(b.before.region) == 5 and int(b.before.floor) == 6)[0]
		var c := Live.new()
		if not check(c.restore(folder.path_join("entry_r5_f6_n40602.json")), name + " earned target restores"): continue
		var shots: int = c.model.s.shots
		var turns: int = c.model.s.turns
		var uses := 0
		for action in battle.actions:
			var ok := false
			match str(action.kind):
				"fire":
					c.model.s.fire_heat_trial.rounds = int(action.rounds)
					ok = c.model.fire()
				"cool": ok = c.model.cool_magazine()
				"reload": ok = c.model.reload_magazine()
				"eject": ok = c.model.eject_magazine_rounds([0])
				"tool":
					var prior: int = c.model.s.turns
					var size: int = c.model.s.tools.size()
					ok = c.model.use_tool(int(action.slot), action.get("picks", []))
					check(int(c.model.s.turns) == prior and c.model.s.tools.size() == size - 1, name + " tool consumed once without an enemy action")
					uses += 1
			if not check(ok, name + " recorded input remains legal"): break
			c.sync_combat()
			if action.kind == "tool":
				var path := output.path_join("%s_tool%d.json" % [name, uses])
				check(c.save(path) == OK, name + " save after consumption")
				var copy := Live.new()
				if not check(copy.restore(path), name + " reload after consumption"): break
				check(copy.s.tools == c.s.tools and copy.model.s.tools == c.model.s.tools, name + " no consumed tool returns")
				c = copy
		check(c.s.phase == "reward" and int(c.model.s.shots) - shots == int(battle.shots) and int(c.model.s.turns) - turns == int(battle.turns), name + " same target win and costs after reload")
		results.append({"name": name, "phase": c.s.phase, "shots": int(c.model.s.shots) - shots,
			"turns": int(c.model.s.turns) - turns, "tool_uses": uses})
	FileAccess.open(output.path_join("audit.json"), FileAccess.WRITE).store_string(JSON.stringify({"results": results, "checks": checks, "failures": failures}, "  "))
	print("SPENDING REPLAY checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
