extends "res://tests/late_response_journey.gd"
var prepared := false
func shop_step(c) -> bool:
	if c.region_number()<4: return super.shop_step(c)
	check(c.save(output.path_join("shop.json")) == OK,"earned late shop checkpoint")
	prepared = true
	return false
func run() -> void:
	study_root = OS.get_environment("QA_JOURNEY_ROOT")
	output = OS.get_environment("QA_OUTPUT_DIR")
	if OS.get_environment("QA_PREP_ARC")=="1":
		prepare_arc()
		return
	var c := Live.new()
	if not check(c.restore(study_root.path_join("states/mid_single_r3.json")),"same actual middle source"): quit(1); return
	growth_arm = "keep"; growth_case = "mid_single_r3"; gun = c.s.gun; seed_value = int(c.s.seed); arm = "build"
	draw_seed = "17"; draw_mode = "stream"; draw_rng.seed = 17; c.draw_seed_for_replay = _next_draw
	OS.set_environment("QA_POLICY","survival"); OS.set_environment("QA_ASSISTED","0"); OS.set_environment("QA_WORKSHOP_RESERVE","12")
	await journey(c,0)
	check(prepared,"natural route reaches a late terminal")
	print("LATE RESPONSE PREPARE checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)

func prepare_arc() -> void:
	var c := Live.new()
	var source := study_root.path_join("response_release/mid_single_r3_keep_17/exit_3_1_30101.json")
	check(c.restore(source),"actual fifth-region victory source")
	gun=c.s.gun;seed_value=int(c.s.seed);arm="build";growth_arm="keep"
	check(reward_step(c) and c.field_shop_ready() and c.open_field_shop(),"earned fifth-region counter terminal")
	check(c.s.offers.any(func(o):return o.id=="arc_g1"),"electric response is genuinely stocked")
	check(c.save(output.path_join("shop.json"))==OK,"earned electric-response shop snapshot")
	print("LATE RESPONSE PREPARE checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
