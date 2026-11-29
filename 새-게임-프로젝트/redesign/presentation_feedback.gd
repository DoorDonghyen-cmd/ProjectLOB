extends Node
## Presentation only: no combat mutation or use of the simulation RNG.
signal cue_played(cue: String)
const CUES := ["click", "load", "confirm", "fire", "fire_power", "hit", "armor", "overheat", "reload", "cool", "ready", "reward",
	# Designed cues (presentation feel F, 2026-11-17): a voice per gun, kills, the finish, parts.
	"fire_single", "fire_burst", "fire_scatter", "fire_heavy", "fire_amplifier", "kill", "finish", "part", "amplify", "equip_rare",
	# 등장 띠 (2026-11-26): the gate boss and the elite open with their own cue (boss_intro.gd).
	"gate", "elite"]
## Rental guns share the voice of the gun they derive from.
const GUN_VOICES := {"rewinder": "burst", "deadbolt": "single"}
const VOICES := 6
const AUDIO_DIR := "res://assets/audio/feedback"
var players: Array[AudioStreamPlayer] = []
var streams: Dictionary = {}
var last_played: Dictionary = {}
var volume := 0.5
var motion := "normal"
var skipped := false
var trace: Array[String] = []
var flow_key := ""
var transition: Tween
var transition_target: Control
var next_voice := 0
## Music (2026-11-24, Steam first): one looping player on its own bus, chosen by the scene the screen
## shows (screen.gd music_key). No tracks yet: a scene without assets/audio/music/<scene>.ogg is
## silent, and the settings show the 음악 row only once a track exists.
const MUSIC_DIR := "res://assets/audio/music"
const MUSIC_SCENES := ["title", "map", "combat", "boss", "ending"]
const MUSIC_FADE_OUT := 0.5
const MUSIC_FADE_IN := 0.8
var music: AudioStreamPlayer
var music_volume := 0.5
var music_key := ""
var music_fade: Tween

## The Music and Effects buses under Master, made once at run time (no bus layout file).
static func ensure_buses() -> void:
	for bus in ["Music", "Effects"]:
		if AudioServer.get_bus_index(bus) != -1: continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, "Master")

static func music_track(scene: String) -> String:
	var path := "%s/%s.ogg" % [MUSIC_DIR, scene]
	return path if ResourceLoader.exists(path) else ""

static func has_music() -> bool:
	return MUSIC_SCENES.any(func(scene): return not music_track(scene).is_empty())

func _ready() -> void:
	ensure_buses()
	music = AudioStreamPlayer.new()
	music.name = "Music"
	music.bus = "Music"
	add_child(music)
	for cue in CUES:
		streams[cue] = load("%s/%s.wav" % [AUDIO_DIR, cue])
	for index in range(VOICES):
		var player := AudioStreamPlayer.new()
		add_child(player)
		player.bus = "Effects"
		players.append(player)

func configure(data: Dictionary) -> void:
	music_volume = clampf(float(data.get("music_volume", 0.5)), 0.0, 1.0)
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus != -1:
		AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(music_volume * 0.6, 0.00001)))
		AudioServer.set_bus_mute(music_bus, music_volume <= 0.0)
	volume = clampf(float(data.get("effects_volume", 0.5)), 0.0, 1.0)
	motion = str(data.get("motion", "normal"))
	for player in players:
		player.volume_db = linear_to_db(maxf(volume * 0.55, 0.00001))
	if volume <= 0: stop_audio()
	if motion == "instant": finish_transition()

func play(cue: String, combat: bool = false, pitch: float = 1.0) -> void:
	if volume <= 0 or not streams.has(cue) or (combat and (skipped or motion == "instant")): return
	var now := Time.get_ticks_msec()
	if now - int(last_played.get(cue, -1000)) < 60: return
	last_played[cue] = now
	var voice: AudioStreamPlayer = players[next_voice]
	for available in players:
		if not available.playing:
			voice = available
			break
	next_voice = (players.find(voice) + 1) % VOICES
	voice.stop()
	voice.stream = streams[cue]
	voice.pitch_scale = pitch
	voice.play()
	trace.append(cue)
	if trace.size() > 64: trace.pop_front()
	cue_played.emit(cue)

func stop_audio() -> void:
	for player in players: player.stop()

func begin_action() -> void:
	skipped = false

func skip_action() -> void:
	skipped = true
	stop_audio()

func shot(result: Dictionary, gun: String = "") -> void:
	var powerful: bool = int(result.get("math", {}).get("boost", 0)) > 0 or int(result.get("detonation", 0)) > 0
	powerful = powerful or int(result.get("engine_percent",100))>100 or int(preload("res://redesign/combat_payoff.gd").describe(result).tier)>0
	var voice := "fire_" + str(GUN_VOICES.get(gun, gun))
	if streams.has(voice):
		# The gun's own voice; a powered shot adds the low body underneath it.
		play(voice, true)
		if powerful: play("fire_power", true)
	else:
		play("fire_power" if powerful else "fire", true)

## A kill (main target or a chained one) replaces the hit sound; the finishing kill has its own.
## A shot whose number grows gets the rising cue that lands at the number's 0.11s swap; otherwise a
## part that fired gets its latch.
func impact(result: Dictionary, finishing: bool = false, amplified: bool = false) -> void:
	var killed: bool = int(result.get("damage", 0)) > 0 and int(result.get("hp", 1)) <= 0
	for secondary in result.get("secondary", []):
		if int(secondary.get("damage", 0)) > 0 and int(secondary.get("hp", 1)) <= 0: killed = true
	if killed: play("finish" if finishing else "kill", true)
	elif int(result.get("armor_removed", 0)) > 0: play("armor", true,0.8)
	elif preload("res://redesign/surface_feedback.gd").armor_contact(result)=="resisted": play("armor", true,1.25)
	elif int(result.get("damage", 0)) > 0: play("hit", true,0.85 if preload("res://redesign/surface_feedback.gd").armor_contact(result)=="pierce" else 1.0)
	if amplified: play("amplify", true)
	elif not result.get("part_effects", []).is_empty() and int(result.get("damage", 0)) > 0: play("part", true)
	# A kill already carries the weight; the payoff thump would stack a fourth sound on it.
	if int(preload("res://redesign/combat_payoff.gd").describe(result).tier)==2 and not killed: play("fire_power",true)

func heat_event(event: Dictionary) -> void:
	match str(event.get("kind", "")):
		"overheat_lock": play("overheat", true)
		"reload_turn", "cooling_turn":
			if int(event.get("turn", 0)) == 0: play("reload", true)
		"heat_removed", "kill_cooling": play("cool", true)
		"reload_complete": play("ready", true)

func enter(key: String, target: Control, reward: bool = false) -> void:
	if key == flow_key: return
	var initial := flow_key.is_empty()
	flow_key = key
	finish_transition()
	if initial: return
	if reward: play("reward")
	if motion == "instant": return
	transition_target = target
	target.modulate.a = 0.72
	transition = create_tween()
	transition.tween_property(target, "modulate:a", 1.0, 0.09 if motion == "fast" else 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func finish_transition() -> void:
	if transition != null and transition.is_valid(): transition.kill()
	if is_instance_valid(transition_target): transition_target.modulate.a = 1.0

## Plays the scene's track, fading out the previous one. The same scene again changes nothing.
func scene_music(scene: String) -> void:
	if scene == music_key or music == null: return
	music_key = scene
	var path := music_track(scene)
	if music_fade != null and music_fade.is_valid(): music_fade.kill()
	music_fade = create_tween()
	if music.playing: music_fade.tween_property(music, "volume_db", -40.0, MUSIC_FADE_OUT)
	music_fade.tween_callback(func():
		music.stop()
		if path.is_empty(): return
		var stream = load(path)
		if stream != null and "loop" in stream: stream.loop = true
		music.stream = stream
		music.volume_db = -40.0
		music.play())
	if not path.is_empty(): music_fade.tween_property(music, "volume_db", 0.0, MUSIC_FADE_IN)
