extends SceneTree
## 원정 여정 probe (2026-11-25): the per-region peaks must add up to the run's own record — the
## biggest region bar equals the 가장 큰 한 발 on the summary, and every fire belongs to a region.

const Campaign = preload("res://redesign/campaign.gd")
const Journey = preload("res://redesign/results/journey.gd")
const Results = preload("res://redesign/results/screen.gd")

func _init() -> void:
	var failures := 0
	for name in ["won_heavy_17"]:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://../qa_runtime/core_choice_20261103/climb_fresh17/" + name + ".json"))
		var run = Campaign.new()
		if not (data is Dictionary and run.restore_state(data)):
			print("FAIL restore ", name); failures += 1; continue
		var rows: Array = Journey.rows(run)
		var top := 0
		for row in rows: top = maxi(top, int(row.peak))
		var peak: Dictionary = Results.recorded_peak(run.model.s)
		var encounters := 0
		var noded := 0
		for e in run.model.s.history:
			if str(e.action) == "encounter":
				encounters += 1
				if e.has("node"): noded += 1
		var enters: int = run.s.log.filter(func(e): return str(e.action) == "enter").size()
		print("PROBE ", name, " rows=", rows.map(func(r): return [r.number, r.clears, r.peak]), " top=", top, " record=", peak.damage, " encounters=", encounters, " with node=", noded, " enters=", enters, " map_version=", run.s.get("map_version", 1))
		if top != int(peak.damage):
			print("FAIL biggest region bar differs from the run record"); failures += 1
	print("JOURNEY PROBE failures=", failures)
	quit(1 if failures > 0 else 0)
