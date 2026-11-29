extends "res://redesign/screen.gd"
## 탄환 v3 비교판 (2026-11-28, docs/direction/ammo-v3-design.md; 사용자: "새로 한 번 구성해 봐, 믿고
## 맡길테니"). Explicit entry only (tools/play_ammo_v3_trial.ps1); never loaded by the production title
## or project main. The same 1구역 fight (seed, enemies, bag of basic rounds) with three special piles:
##   v3 기본 8종      — 탄두 관통·전격·소이·충격, 장약 증폭·연타·감속·차단 (10 cards: 관통·증폭 ×2)
##   v3 성장 1단계    — the same cards at growth 1: 탄두 extend to two slots, 장약 last two attacks
##   지금 탄          — the live starting specials under 손패 빌드 v2
## The production combat screen and hand loading run the fight; nothing is saved.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const GUN_IDS := ["single", "amplifier", "burst", "deadbolt"]
const V3_PILE := ["pierce_p1", "pierce_p1", "arc", "bore", "push", "charge", "charge", "twin", "brake", "jam"]
const MODES := [
	{"id": "v3", "name": "v3 기본 8종 (탄두 4 · 장약 4)", "v3": true, "grown": false},
	{"id": "v3_grown", "name": "v3 성장 1단계 (탄두 2칸 · 장약 2발)", "v3": true, "grown": true},
	{"id": "current", "name": "이전 탄 (v3 이전 · 손패 빌드 v2)", "v3": false, "grown": false},
]
const FIGHTS := [
	{"name": "순찰 구역", "label": "1층 · 순찰 구역 (약탈자 4)"},
	{"name": "흩어진 약탈단", "label": "2층 · 흩어진 약탈단"},
	{"name": "사수 매복", "label": "3층 · 사수 매복 (발사체)"},
	{"name": "교대 방패 진지", "label": "4층 · 교대 방패 진지 (장갑)"},
	{"elite": true, "label": "정예 · 약탈단 두목"},
]
const SEED := 731042
var setup: Control
var selected_gun := "single"
var selected_fight := 0
var selected_mode := 0
var started_msec := 0
var last_outcome := ""
var initialized := false

func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/ammo_v3_trial_20261128/"):
		push_error("탄환 v3 비교판은 전용 실행기로 열어 주세요."); get_tree().quit(2); return
	save_enabled = false
	super._ready()
	preferences.data.first_steps_done = true
	initialized = true
	show_setup()

## The pile for a mode: v3 cards (grown to their first growth when asked), or the live specials.
static func pile_for(mode: Dictionary, live: Array) -> Array:
	if not bool(mode.v3): return live
	var pile: Array = []
	for id in V3_PILE:
		var next: String = Content.Growth.next_id(id, Content.AMMO) if bool(mode.grown) else ""
		pile.append(next if not next.is_empty() else id)
	return pile

## The fight's campaign for a gun, fight and mode; null when the route has no such place.
static func build_fight(gun: String, fight_index: int, mode_index: int):
	var c = preload("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, SEED, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	var mode: Dictionary = MODES[mode_index]
	# The live mode compares against the rounds before v3 (탄환 v3 is the game's set since 2026-11-28).
	c.enable_special_hand(bool(mode.v3))
	var basics: Array = c.model.s.deck.filter(func(id): return SpecialHand.is_basic(str(id)))
	var live: Array = c.model.s.deck.filter(func(id): return not SpecialHand.is_basic(str(id)))
	c.model.s.deck = basics + pile_for(mode, live)
	if bool(mode.v3): c.model.s.ammo_v3 = Content.AmmoV3.VERSION
	while c.departure_pending(): c.advance_departure(false)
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
	if bool(mode.v3): c.model.s.ammo_v3 = Content.AmmoV3.VERSION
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
	if is_instance_valid(setup): setup.free(); setup = null
	super.redraw()

func _note_outcome() -> void:
	if campaign == null or not model.s.get("phase", "") in ["reward", "won", "lost"] or not last_outcome.is_empty(): return
	var seconds := (Time.get_ticks_msec() - started_msec) / 1000.0
	var hand_log: Array = model.s.get("hand_log", [])
	last_outcome = "%s · %s · %s\n%s · 사격 %d발 · 탄창 교체 %d회 · 적 행동 %d회 · %.0f초%s" % [
		"승리" if model.s.phase != "lost" else "패배", MODES[selected_mode].name, str(FIGHTS[selected_fight].label),
		Content.GUNS[selected_gun].name, int(model.s.shots), int(model.s.reloads), int(model.s.turns), seconds,
		("\n장전: " + ", ".join(hand_log)) if not hand_log.is_empty() else ""]

func _persist() -> void:
	# Comparison only: keep the campaign phase in step with the fight, never write a save.
	if campaign != null: campaign.sync_combat()

func _continue_trial() -> void:
	page = "run"
	redraw()

func _to_menu() -> void:
	if busy: return
	page = "menu"; show_setup()

func show_setup() -> void:
	if not initialized: return
	if is_instance_valid(campaign_hud): campaign_hud.free(); campaign_hud = null
	_restore_ui_scale(); main_scroll.hide(); _close_workspace()
	if is_instance_valid(setup): setup.free()
	setup = MarginContainer.new(); setup.name = "AmmoV3Setup"; setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: setup.add_theme_constant_override("margin_" + side, 36)
	add_child(setup)
	var center := CenterContainer.new(); setup.add_child(center)
	var panel := PanelContainer.new(); panel.theme = preload("res://redesign/ui/dark_primary.tres"); panel.custom_minimum_size = Vector2(680, 0); center.add_child(panel)
	var margin := MarginContainer.new(); panel.add_child(margin)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 24)
	var stack := VBoxContainer.new(); stack.add_theme_constant_override("separation", 12); margin.add_child(stack)
	var title := Label.new(); title.text = "탄환 v3 비교"; title.add_theme_font_size_override("font_size", 32); stack.add_child(title)
	var note := Label.new()
	note.text = "같은 1구역 전투를 v3 탄 구성과 이전 탄으로 비교합니다.\n탄두(관통·전격·소이·충격)는 직접 쏘고,\n장약(증폭·연타·감속·차단)은 바로 다음 공격탄에 실립니다.\n장약을 연달아 놓으면 모두 같은 공격탄에 실립니다."
	note.add_theme_font_size_override("font_size", 16); stack.add_child(note)
	if campaign != null and page == "menu" and model.s.get("phase", "") == "ready":
		var keep := Button.new(); keep.name = "TrialContinue"; keep.text = "이어서 플레이"; keep.custom_minimum_size.y = 48; stack.add_child(keep)
		keep.pressed.connect(_continue_trial, CONNECT_DEFERRED)
	if not last_outcome.is_empty():
		var outcome := Label.new(); outcome.name = "TrialOutcome"; outcome.text = last_outcome; outcome.add_theme_font_size_override("font_size", 16)
		outcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; stack.add_child(outcome)
	var gun_picker := OptionButton.new(); gun_picker.name = "TrialGun"; gun_picker.custom_minimum_size.y = 44
	for gun in GUN_IDS: gun_picker.add_item(str(Content.GUNS[gun].name))
	gun_picker.select(GUN_IDS.find(selected_gun)); stack.add_child(gun_picker)
	gun_picker.item_selected.connect(func(i): selected_gun = GUN_IDS[i])
	var fight_picker := OptionButton.new(); fight_picker.name = "TrialFight"; fight_picker.custom_minimum_size.y = 44
	for fight in FIGHTS: fight_picker.add_item(str(fight.label))
	fight_picker.select(selected_fight); stack.add_child(fight_picker)
	fight_picker.item_selected.connect(func(i): selected_fight = i)
	var mode_picker := OptionButton.new(); mode_picker.name = "TrialMode"; mode_picker.custom_minimum_size.y = 44
	for mode in MODES: mode_picker.add_item(str(mode.name))
	mode_picker.select(selected_mode); stack.add_child(mode_picker)
	mode_picker.item_selected.connect(func(i): selected_mode = i)
	var start := Button.new(); start.name = "TrialStart"; start.text = "같은 전투 시작"; start.custom_minimum_size.y = 54; stack.add_child(start)
	# Deferred: the setup (and this button) is freed when the fight starts.
	start.pressed.connect(start_trial, CONNECT_DEFERRED)
	var close := Button.new(); close.name = "TrialQuit"; close.text = "닫기"; close.custom_minimum_size.y = 44; stack.add_child(close)
	close.pressed.connect(func(): get_tree().quit())
	start.grab_focus.call_deferred()
