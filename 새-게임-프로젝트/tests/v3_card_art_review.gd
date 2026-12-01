extends "res://tests/hand_rack_placement_review.gd"
## 탄환 v3 카드 원화 (2026-11-30, 아트 마감 3번, 사용자 "1번부터 진행해 줘"): the drawn 장약 bags and
## 희귀 cards (tools/draw_v3_card_art.py) in the real loading rack, at 1920×1080 and 1280×800 — a hand
## of 탄두 and 장약, one with the 희귀 장약, one with the 희귀 탄두. Checks every v3 card resolves to its
## own drawing, not a borrowed round's.
const AmmoArt = preload("res://redesign/ammo_art.gd")
const HANDS := {
	"mixed": ["pierce", "charge", "twin", "brake"],
	"rare_charge": ["arc", "jam", "v3_echo", "v3_mark"],
	"rare_warhead": ["bore", "push", "v3_detonate", "v3_chase"],
}
const DRAWN := {"charge": "v3_amp", "twin": "v3_twin", "brake": "v3_brake", "jam": "v3_jam",
	"v3_echo": "v3_echo", "v3_mark": "v3_mark", "v3_detonate": "v3_detonate", "v3_chase": "v3_chase"}

func hands(label: String) -> void:
	var panel = host.find_child("HandLoading", true, false)
	check(panel != null, label + " opens the loading")
	if panel == null: return
	var s: Dictionary = panel.s()
	for name in HANDS:
		s.special_hand = HANDS[name].duplicate()
		panel._relayout()
		await photo("%s_%s" % [label, name])

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/art_finish_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	for id in DRAWN:
		var art: Texture2D = AmmoArt.texture(id)
		check(art != null and art.resource_path.ends_with(DRAWN[id] + "_card.png"), id + " uses its own drawing")
		var small: Texture2D = AmmoArt.texture(id, true)
		check(small != null and small.resource_path.ends_with(DRAWN[id] + "_small.png"), id + " small uses its own drawing")
	check(AmmoArt.texture("charge_c") == AmmoArt.texture("charge"), "a compressed 증폭 follows the 증폭 drawing")
	var prefs=preload("res://redesign/preferences.gd").new();prefs.data.first_steps_done=true;prefs.save_preferences()
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=extent
		if is_instance_valid(host):host.free()
		if FileAccess.file_exists(Campaign.SAVE):DirAccess.remove_absolute(Campaign.SAVE)
		host=load("res://redesign/main.tscn").instantiate();host.save_enabled=false;root.add_child(host);await settle()
		await remount(third_region_run())
		await hands("cards")
	if is_instance_valid(host):host.queue_free();host=null
	await settle()
	print("ART FINISH REVIEW COMPLETE captures=%d checks=%d failures=%d"%[screens.size(),checks,failures.size()]);quit(0 if failures.is_empty() else 1)
