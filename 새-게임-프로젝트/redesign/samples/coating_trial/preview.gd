extends "res://redesign/screen.gd"
## 탄창 코팅 비교판 (2026-11-27). Explicit entry only (tools/play_coating_trial.ps1); never loaded by
## the production title or project main. The same new-run fight (same deck order, enemies, seed) in
## three ammo modes:
##   현재 탄        — the live starting bag, no coating
##   일반탄 + 코팅  — every special round of the bag becomes a basic round; each fresh magazine
##                    coats its first 3 basic rounds with one of three coatings
##   현재 탄 + 코팅 — the live bag; each fresh magazine coats its first 2 basic rounds
## Nothing is saved; the comparison keeps its own isolated user data.
const TrialModel = preload("res://redesign/samples/coating_trial/model.gd")
const TrialHUD = preload("res://redesign/samples/coating_trial/hud.tscn")
const GUN_IDS := ["single", "amplifier", "deadbolt"]
const MODES := [
	{"id": "current", "name": "현재 탄", "basics": false, "coat": 0},
	{"id": "basic_coat", "name": "일반탄 + 코팅 (3발)", "basics": true, "coat": 3},
	{"id": "hybrid", "name": "현재 탄 + 코팅 (2발)", "basics": false, "coat": 2},
	# 2026-11-27: the bag's specials become a separate pile; each magazine deals 3, up to 2 go into
	# slots the player picks. The bag keeps the same count of basic rounds as 일반탄 + 코팅.
	{"id": "special_hand", "name": "특수탄 손패 · 현재 특수탄", "basics": true, "coat": 0, "hand": true},
	# 이웃 효과 특수탄: the same hand with trial cards that change the round before/after them.
	{"id": "neighbor_hand", "name": "특수탄 손패 · 이웃 효과 특수탄", "basics": true, "coat": 0, "hand": true, "pile": "neighbor"},
]
## 1구역 fights by map name (the route's first matching place); the elite by its flag.
const FIGHTS := [
	{"name": "순찰 구역", "label": "1층 · 순찰 구역 (약탈자 4)"},
	{"name": "흩어진 약탈단", "label": "2층 · 흩어진 약탈단"},
	{"name": "사수 매복", "label": "3층 · 사수 매복 (발사체)"},
	{"name": "교대 방패 진지", "label": "4층 · 교대 방패 진지 (장갑)"},
	{"elite": true, "label": "정예 · 약탈단 두목"},
]
const SEED := 731042
var setup: Control
var gun_picker: OptionButton
var fight_picker: OptionButton
var mode_picker: OptionButton
var selected_gun := "single"
var selected_fight := 0
var selected_mode := 4
var started_msec := 0
var last_outcome := ""
var initialized := false

func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/coating_trial_20261127/"):
		push_error("탄창 코팅 비교판은 전용 실행기로 열어 주세요."); get_tree().quit(2); return
	save_enabled = false
	super._ready()
	preferences.data.first_steps_done = true
	initialized = true
	show_setup()

## The fight's campaign and model for a gun, fight and mode; null when the route has no such place.
static func build_fight(gun: String, fight_index: int, mode_index: int):
	var c = preload("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, SEED, 0, "balanced", c.Content.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	var mode: Dictionary = MODES[mode_index]
	var specials: Array = c.model.s.deck.filter(func(id): return not TrialModel.is_plain_basic(str(id)))
	if bool(mode.basics):
		# Every special round of the starting bag becomes a basic round of the bag's common tier.
		for i in range(c.model.s.deck.size()):
			if not TrialModel.is_plain_basic(str(c.model.s.deck[i])): c.model.s.deck[i] = "basic_p2"
	var fight: Dictionary = FIGHTS[fight_index]
	var nodes: Array = c.current_nodes()
	var targets: Array = nodes.filter(func(n): return bool(n.get("elite", false)) if fight.get("elite", false) else (str(n.kind) == "combat" and not bool(n.get("elite", false)) and str(n.name) == str(fight.name)))
	if targets.is_empty(): return null
	var target: Dictionary = targets[0]
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	if not c.enter(int(target.id)): return null
	var trial = TrialModel.new()
	trial.s = c.model.s.duplicate(true)
	trial.s.coat_count = int(mode.coat)
	if bool(mode.get("hand", false)):
		# The run's special rounds, shuffled with the fight's seed, as the special pile.
		var pile: Array = TrialModel.NEIGHBOR_PILE.duplicate() if str(mode.get("pile", "")) == "neighbor" else specials.duplicate()
		var random := RandomNumberGenerator.new()
		random.seed = hash("special_pile:%d" % SEED)
		for i in range(pile.size() - 1, 0, -1):
			var j := random.randi_range(0, i)
			var t = pile[i]; pile[i] = pile[j]; pile[j] = t
		trial.s.special_hand_mode = true
		trial.s.special_draw = pile
		trial.s.special_discard = []
		# The opening magazine was loaded from the converted bag: basic rounds only.
		trial._refill_after_strip()
	c.model = trial
	return c

func start_trial() -> void:
	if busy: return
	var c = build_fight(selected_gun, selected_fight, selected_mode)
	if c == null: push_error("비교 전투를 시작할 수 없습니다."); return
	if is_instance_valid(setup): setup.free(); setup = null
	if is_instance_valid(campaign_hud): campaign_hud.free(); campaign_hud = null
	campaign = c; model = c.model; page = "run"; save_error = ""
	started_msec = Time.get_ticks_msec()
	last_outcome = ""
	redraw()

func redraw() -> void:
	if not initialized: return
	if campaign == null or page != "run" or model.s.get("phase", "") != "ready":
		_note_outcome(); show_setup(); return
	if is_instance_valid(campaign_hud) and campaign_hud.model == model: return
	if is_instance_valid(setup): setup.free(); setup = null
	if is_instance_valid(campaign_hud): campaign_hud.free(); campaign_hud = null
	_sync_ui_scale()
	main_scroll.hide(); forecast_worker.cancel_request(); _close_workspace()
	for child in body.get_children(): body.remove_child(child); child.queue_free()
	campaign_hud = TrialHUD.instantiate(); campaign_hud.host = self; campaign_hud.model = model; add_child(campaign_hud)

func _note_outcome() -> void:
	if campaign == null or not model.s.get("phase", "") in ["reward", "won", "lost"] or not last_outcome.is_empty(): return
	var seconds := (Time.get_ticks_msec() - started_msec) / 1000.0
	var log: Array = model.s.get("coat_log", [])
	var hand_log: Array = model.s.get("hand_log", [])
	last_outcome = "%s · %s · %s\n%s · 사격 %d발 · 탄창 교체 %d회 · 적 행동 %d회 · %.0f초%s%s" % [
		"승리" if model.s.phase != "lost" else "패배", MODES[selected_mode].name, str(FIGHTS[selected_fight].label),
		Content.GUNS[selected_gun].name, int(model.s.shots), int(model.s.reloads), int(model.s.turns), seconds,
		("\n코팅: " + " → ".join(log)) if not log.is_empty() else "",
		("\n손패: " + ", ".join(hand_log)) if not hand_log.is_empty() else ""]

func _persist() -> void:
	# Comparison only: keep the campaign phase in step with the fight, never write a save.
	if campaign != null: campaign.sync_combat()

func _to_menu() -> void:
	if busy: return
	page = "menu"; show_setup()

func show_setup() -> void:
	if not initialized: return
	if is_instance_valid(campaign_hud): campaign_hud.free(); campaign_hud = null
	_restore_ui_scale(); main_scroll.hide(); _close_workspace()
	if is_instance_valid(setup): setup.free()
	setup = MarginContainer.new(); setup.name = "CoatingSetup"; setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: setup.add_theme_constant_override("margin_" + side, 36)
	add_child(setup)
	var center := CenterContainer.new(); setup.add_child(center)
	var panel := PanelContainer.new(); panel.theme = preload("res://redesign/ui/dark_primary.tres"); panel.custom_minimum_size = Vector2(640, 0); center.add_child(panel)
	var margin := MarginContainer.new(); panel.add_child(margin)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 24)
	var stack := VBoxContainer.new(); stack.add_theme_constant_override("separation", 14); margin.add_child(stack)
	var title := Label.new(); title.text = "탄창 코팅 비교"; title.add_theme_font_size_override("font_size", 32); stack.add_child(title)
	var note := Label.new()
	note.text = "같은 전투·같은 탄 순서로 방식을 비교합니다.\n코팅: 새 탄창마다 3가지 중 하나를 앞쪽 일반탄에 바릅니다.\n손패: 새 탄창마다 특수탄 3장 중 2장까지 빈 칸에 넣고\n완료하면 나머지 칸이 일반탄으로 채워집니다."
	note.add_theme_font_size_override("font_size", 16); stack.add_child(note)
	if campaign != null and page == "menu" and model.s.get("phase", "") == "ready":
		var keep := Button.new(); keep.name = "TrialContinue"; keep.text = "이어서 플레이"; keep.custom_minimum_size.y = 48; stack.add_child(keep)
		keep.pressed.connect(func(): page = "run"; redraw())
	if not last_outcome.is_empty():
		var outcome := Label.new(); outcome.name = "TrialOutcome"; outcome.text = last_outcome; outcome.add_theme_font_size_override("font_size", 16); stack.add_child(outcome)
	gun_picker = OptionButton.new(); gun_picker.name = "TrialGun"; gun_picker.custom_minimum_size.y = 44
	for gun in GUN_IDS: gun_picker.add_item(str(Content.GUNS[gun].name))
	gun_picker.select(GUN_IDS.find(selected_gun)); stack.add_child(gun_picker)
	gun_picker.item_selected.connect(func(i): selected_gun = GUN_IDS[i])
	fight_picker = OptionButton.new(); fight_picker.name = "TrialFight"; fight_picker.custom_minimum_size.y = 44
	for fight in FIGHTS: fight_picker.add_item(str(fight.label))
	fight_picker.select(selected_fight); stack.add_child(fight_picker)
	fight_picker.item_selected.connect(func(i): selected_fight = i)
	mode_picker = OptionButton.new(); mode_picker.name = "TrialMode"; mode_picker.custom_minimum_size.y = 44
	for mode in MODES: mode_picker.add_item(str(mode.name))
	mode_picker.select(selected_mode); stack.add_child(mode_picker)
	mode_picker.item_selected.connect(func(i): selected_mode = i)
	var start := Button.new(); start.name = "TrialStart"; start.text = "같은 전투 시작"; start.custom_minimum_size.y = 54; stack.add_child(start)
	start.pressed.connect(start_trial)
	var close := Button.new(); close.name = "TrialQuit"; close.text = "닫기"; close.custom_minimum_size.y = 44; stack.add_child(close)
	close.pressed.connect(func(): get_tree().quit())
	start.grab_focus.call_deferred()
