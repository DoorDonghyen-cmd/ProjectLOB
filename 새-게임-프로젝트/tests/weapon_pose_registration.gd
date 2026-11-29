extends SceneTree
## Execute the turn-start actor and the current actor; do not mirror their transform math.
const Actor = preload("res://redesign/weapon_actor.gd")
const Content = preload("res://redesign/content.gd")
const Screen = preload("res://redesign/screen.gd")
var checks := 0
var failures: Array = []
var measured: Array = []

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)

func run() -> void:
	var output := OS.get_environment("QA_OUTPUT_DIR")
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/weapon_pose_continuity_20261124/"): quit(2); return
	var baseline = load(ProjectSettings.globalize_path("res://../qa_runtime/weapon_pose_continuity_20261124/baseline/weapon_actor.gd"))
	if baseline == null: quit(2); return
	var before = baseline.new()
	var after = Actor.new()
	for combat in [false, true]:
		before.combat_pose = combat; after.combat_pose = combat
		before.weapon_size_multiplier = Screen.COMBAT_WEAPON_SCALE if combat else 1.0
		after.weapon_size_multiplier = before.weapon_size_multiplier
		for outfit in Content.OUTFITS:
			before.set_outfit(outfit); after.set_outfit(outfit)
			for gun in Content.GUNS:
				for action in Actor.GRID_POSES:
					before.configure(gun, action, 0.6 if action == "recoil" else 0.0, 0.4, 0.8)
					after.configure(gun, action, before.recoil_amount, 0.4, 0.8)
					var label: String = outfit + "/" + gun + "/" + action + "/" + str(combat)
					var old: Transform2D = before.registered_transform()
					var now: Transform2D = after.registered_transform()
					var servicing:bool=combat and action in ["reload_open","reload_seat"]
					check(now.get_scale().is_equal_approx(old.get_scale()), "weapon size preserved " + label)
					check(absf(angle_difference(now.get_rotation(),old.get_rotation()))<=deg_to_rad(2.001) if servicing else is_equal_approx(now.get_rotation(), old.get_rotation()), "service tilt bounded / other angles preserved " + label)
					check(before.body_texture() == after.body_texture() and before.outfit_grid_region() == after.outfit_grid_region(), "outfit/body source preserved " + label)
					var intended: bool = combat and Actor.family(gun) == "long" and action in ["idle", "cooling"]
					if servicing:
						var service_frame:Dictionary=Actor.frame_for(outfit,gun,after._art_action())
						var service_wrist:Vector2=Actor.FOOT+(service_frame.grip-service_frame.foot)*float(service_frame.scale)
						check(service_wrist.distance_to(now*Actor.WEAPONS[gun].grip)<0.01,"service tilt stays on the actual wrist "+label)
					elif not intended:
						check(now.is_equal_approx(old), "equipment and unaffected combat transforms stay exact " + label)
					else:
						var frame: Dictionary = Actor.frame_for(outfit, gun, after._art_action())
						var wrist: Vector2 = Actor.FOOT + (frame.grip - frame.foot) * float(frame.scale)
						var grip: Vector2 = Actor.WEAPONS[gun].grip
						check(wrist.distance_to(now * grip) < 0.01, "held grip lands on the actual wrist " + label)
						check(wrist.distance_to(old * grip) > 1.0, "baseline detects the enlarged weapon's drifting grip " + label)
						measured.append({"outfit": outfit, "gun": gun, "action": action, "before": wrist.distance_to(old * grip), "after": wrist.distance_to(now * grip)})
	before.free(); after.free()
	FileAccess.open(output.path_join("registration.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures, "corrected": measured}, "  "))
	print("WEAPON POSE REGISTRATION COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
