extends "res://tests/launch_tour.gd"
## Presentation audit (2026-11-16, user: "연출 … 특히 탄환 효과와 플로팅이 중요"). Restores real measured
## combat entries (qa_runtime/zone_pressure_20261115) into the live game, presses the real 사격 key and
## records the viewport every 50ms, so the motion can be judged frame by frame. Captures only;
## nothing is scored. QA_AUDIT_SCENES=s1,s2,... QA_TOUR_SIZE as launch_tour.
const SOURCE := "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/"
const SCENES := {
	"s1": {"dir": "single_17", "file": "combat_single_17_r1_n101.json", "note": "리벳 1구역 첫 사격, 파츠 없음"},
	"s2": {"dir": "burst_43", "file": "combat_burst_43_r3_n20101.json", "note": "래칫 3구역, 연쇄 구동핵+파츠"},
	"s3": {"dir": "amplifier_43", "file": "combat_amplifier_43_r5_n40101.json", "note": "스파이크 5구역, 돌파 구동핵+후미 점화기"},
	"s4": {"dir": "heavy_17", "file": "combat_heavy_17_r5_n40101.json", "note": "리액터 5구역, 화염 파츠"},
	"s5": {"dir": "burst_43", "file": "combat_burst_43_r5_n41002.json", "note": "래칫 최종 보스 마지막 일격", "node": 41002},
}
var recording := false
## QA_AUDIT_STEP_MS (default 50): 16 catches the 50ms hit flash (2026-11-17).
var step_ms := 50
var started := 0
var next_sample := 0
var frames: Array = []
var stamps: Array = []
## Sound cues heard during the recording, with their time (presentation feel F, 2026-11-17).
var cues: Array = []

func post_draw() -> void:
	if not recording: return
	var now := Time.get_ticks_msec() - started
	if now < next_sample: return
	next_sample = now + step_ms
	frames.append(root.get_texture().get_image())
	stamps.append(now)

func record(seconds: float) -> void:
	frames.clear(); stamps.clear(); cues.clear(); next_sample = 0
	started = Time.get_ticks_msec(); recording = true
	await create_timer(seconds).timeout
	recording = false

func _heard(cue: String) -> void:
	if recording: cues.append([Time.get_ticks_msec() - started, cue])

func find_file(path: String) -> String:
	return ProjectSettings.globalize_path(path)

func apply(c, item: Dictionary) -> void:
	match str(item.action):
		"fire":
			c.model.s.fire_heat_trial.rounds = int(item.get("rounds", 0)); c.model.fire()
		"reload": c.model.reload_magazine()
		"cool": c.model.cool_magazine()
		"eject": c.model.eject_magazine_rounds(item.indices)
		"emergency": c.model.emergency_resupply()
	c.sync_combat()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/presentation_audit_20261116/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not OS.get_environment("QA_AUDIT_STEP_MS").is_empty(): step_ms = maxi(8, int(OS.get_environment("QA_AUDIT_STEP_MS")))
	var size_text := OS.get_environment("QA_TOUR_SIZE")
	if size_text.is_empty(): size_text = "1170x540"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	host.preferences.data.motion = "normal"
	host.feedback.configure(host.preferences.data)
	RenderingServer.frame_post_draw.connect(post_draw)
	var wanted := OS.get_environment("QA_AUDIT_SCENES")
	var notes := {}
	for key in SCENES:
		if not wanted.is_empty() and not wanted.split(",").has(key): continue
		var scene: Dictionary = SCENES[key]
		var dir: String = find_file(SOURCE + str(scene.dir))
		var data = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(str(scene.file))))
		var c = Campaign.new()
		if not data is Dictionary or not c.restore_state(data): check(false, key + " entry restores"); continue
		if scene.has("node"):
			# Replay the recorded fight up to its last command, then fire the last volley on screen.
			var report = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("balance.json")))
			var path: Array = []
			for battle in report.battles:
				if int(battle.node) == int(scene.node): path = battle.path
			for i in range(path.size() - 1): apply(c, path[i])
		host.campaign = c; host.model = c.model; host.page = "run"
		host._changed(); await settle(); await settle()
		# QA_AUDIT_MOTION=fast|instant replays the scene at that combat speed (2026-11-17).
		var motion := OS.get_environment("QA_AUDIT_MOTION")
		if not motion.is_empty() and is_instance_valid(host.campaign_hud) and host.campaign_hud.hud != null and host.campaign_hud.hud.feedback != null:
			host.campaign_hud.hud.feedback.preferences.data.motion = motion
			host.campaign_hud.hud.feedback.configure()
		var fire: Button = host.campaign_hud.node("Fire") if is_instance_valid(host.campaign_hud) else null
		check(fire != null and not fire.disabled, key + " fire key ready")
		if fire == null or fire.disabled: continue
		var sound = host.campaign_hud.hud.feedback.sound if host.campaign_hud.hud.feedback.get("sound") != null else null
		if sound != null and not sound.cue_played.is_connected(_heard): sound.cue_played.connect(_heard)
		var before := int(c.model.s.history.size())
		fire.pressed.emit()
		await record(float(OS.get_environment("QA_AUDIT_SECONDS")) if not OS.get_environment("QA_AUDIT_SECONDS").is_empty() else 2.6)
		var shots: Array = []
		for event in c.model.s.history.slice(before):
			if str(event.get("action", "")) != "fire": continue
			for shot in event.get("detail", {}).get("results", []):
				shots.append({"id": shot.get("id"), "damage": shot.get("damage"), "hits": shot.get("hits", 1), "hp": shot.get("hp"), "factor": shot.get("math", {}).get("factor", 1), "boost": shot.get("math", {}).get("boost", 0), "effects": shot.get("part_effects", []), "secondary": shot.get("secondary", []).size()})
		notes[key] = {"note": scene.note, "frames": frames.size(), "stamps": stamps.duplicate(), "shots": shots, "cues": cues.duplicate()}
		DirAccess.make_dir_recursive_absolute(output.path_join(key))
		for i in range(frames.size()): frames[i].save_png(output.path_join(key).path_join("%03d.png" % i))
		check(frames.size() >= 30, key + " recorded")
	# e1 · 파츠 장착: the build window on the map, unequip a slot, then equip it again on screen.
	if wanted.is_empty() or wanted.split(",").has("e1"):
		var source_dir := ProjectSettings.globalize_path("res://../qa_runtime/ammo_upgrade_single_20261106/balance_final")
		var c = Campaign.new()
		if check(c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(source_dir.path_join("entry_single_17_r5.json")))), "e1 map entry restores"):
			await mount(c)
			await tap("city_deck")
			var part: String = str(c.equipped_parts()[0])
			await tap("Slot1"); await tap("Apply")
			await tap("Stored_" + part)
			var apply := host.find_child("Apply", true, false) as Button
			if not host.feedback.cue_played.is_connected(_heard): host.feedback.cue_played.connect(_heard)
			recording = true; started = Time.get_ticks_msec()
			apply.pressed.emit()
			await record(1.6)
			check(c.is_equipped(part), "e1 equipped " + part)
			notes["e1"] = {"note": "빌드 창 파츠 장착 " + part, "frames": frames.size(), "stamps": stamps.duplicate(), "shots": [], "cues": cues.duplicate()}
			DirAccess.make_dir_recursive_absolute(output.path_join("e1"))
			for i in range(frames.size()): frames[i].save_png(output.path_join("e1").path_join("%03d.png" % i))
	RenderingServer.frame_post_draw.disconnect(post_draw)
	FileAccess.open(output.path_join("audit.json"), FileAccess.WRITE).store_string(JSON.stringify(notes, "  "))
	print("PRESENTATION AUDIT COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
