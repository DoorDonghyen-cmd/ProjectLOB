extends Control
## Authored title layout; runtime only binds save state, actions and preferences.
const Campaign = preload("res://redesign/campaign.gd")
const Content = preload("res://redesign/content.gd")
const RESUME_DESTINATIONS := {
	"map": "지도", "combat": "전투", "reward": "보상", "gate": "관문",
	"shop": "상점", "supply": "탄약고", "event": "조우", "bypass": "샛길",
	"won": "귀환", "lost": "결과",
}
var host: Control

func _ready() -> void:
	resized.connect(_fit_art)
	_fit_art()

func _fit_art() -> void:
	var native: Vector2 = %Backdrop.texture.get_size()
	var factor := maxf(size.x / native.x, size.y / native.y)
	%ArtFrame.size = (native * factor).ceil()
	%ArtFrame.position = ((size - %ArtFrame.size) * 0.5).floor()
	_fit_hero()

## Short landscape phones (844x390): with a saved run the resume / new run / settings
## stack ran under the footer and settings left the screen (found 2026-11-08). Tighten
## the stack and end it above the footer; taller screens keep the authored layout.
func _fit_hero() -> void:
	var short := size.y < 560
	var hero := $TitleHero as VBoxContainer
	hero.anchor_top = 0.06 if short else 0.145
	hero.anchor_bottom = 1.0 if short else 0.79
	hero.offset_top = 0.0
	hero.offset_bottom = -88.0 if short else 0.0
	hero.add_theme_constant_override("separation", 6 if short else 12)
	$TitleHero/Wordmark.custom_minimum_size.y = 56 if short else 84
	$TitleHero/KoreanTitle.visible = not short
	$TitleHero/BreathingRoom.visible = not short
	for id in ["resume", "new_run_setup"]: (hero.get_node(id) as Control).custom_minimum_size.y = 48 if short else 60
	(hero.get_node("settings") as Control).custom_minimum_size.y = 44 if short else 52

func bind_screen(owner_screen: Control, saved_run, has_save: bool, training_saved: bool) -> void:
	host = owner_screen
	var can_resume: bool = has_save and saved_run.can_resume()
	%resume.visible = can_resume
	%SaveCaption.visible = can_resume
	# Launch build (2026-11-12): the developer menu and the legacy hand-loading training are
	# not part of the game a player meets. They appear only with the developer switch.
	var dev: bool = host.preferences.dev_tools()
	%dev.visible = dev
	%training_setup.visible = dev
	%resume_training.visible = training_saved and dev
	training_saved = training_saved and dev
	var wordmark: Control = $TitleHero/Wordmark
	wordmark.mouse_filter = Control.MOUSE_FILTER_STOP
	wordmark.gui_input.connect(_wordmark_input)
	%first_guide.visible = not can_resume and not training_saved and not bool(host.preferences.data.get("guide_seen", false))
	%guide.visible = not %first_guide.visible
	if can_resume:
		if saved_run.restoration_pending():
			%resume.text = "정상 제어실로  ›"
		elif saved_run.s.phase == "won":
			%resume.text = "귀환 보기  ›"
		else:
			%resume.text = "원정 계속  ›"
		%SaveCaption.text = _resume_caption(saved_run)
		%resume.tooltip_text = "%s · %s" % [%SaveCaption.text, Content.GUNS[saved_run.s.gun].name]
	var actions := {
		"resume": host._resume, "new_run_setup": host._open_preparation.bind(false),
		"settings": host._settings, "training_setup": host._open_preparation.bind(true),
		"resume_training": host._resume_training, "city_archive": host._city_archive,
		"guide": host._guide, "first_guide": host._guide, "rules": host._rules, "dev": host._developer,
	}
	for key in actions:
		var button := find_child(key, true, false) as Button
		button.add_theme_font_size_override("font_size", host._scaled(20 if key in ["resume", "new_run_setup", "settings"] else 17))
		button.pressed.connect(func(): host.feedback.play("click"))
		button.pressed.connect(actions[key])
	%new_run_setup.theme = %settings.theme if can_resume else %resume.theme
	for button: Button in [%resume, %new_run_setup, %settings]:
		button.add_theme_color_override("font_focus_color", button.get_theme_color("font_color"))
	var warnings: Array[String] = []
	var run_path: String = Campaign.SAVE if host.comparison_save_path.is_empty() else host.comparison_save_path
	if FileAccess.file_exists(run_path) and not has_save:
		warnings.append("원정 저장을 읽을 수 없습니다. 원본은 보존됩니다.")
	if dev and host.comparison_save_path.is_empty() and FileAccess.file_exists(host.SAVE) and not training_saved:
		warnings.append("훈련 저장을 읽을 수 없습니다. 원본은 보존됩니다.")
	%SaveWarning.text = "\n".join(warnings)
	%SaveWarning.visible = not warnings.is_empty()
	for label in [%Tagline, %SaveCaption, %SaveWarning]:
		label.add_theme_font_size_override("font_size", host._scaled(17))
	(%Backdrop.material as ShaderMaterial).set_shader_parameter("animate_light", host.preferences.data.get("motion", "normal") != "instant")
	%Reclaimer.set_motion_enabled(host.preferences.data.get("motion", "normal") != "instant")
	host._focus_control.call_deferred(%resume if can_resume else %new_run_setup)

## Developer switch: seven quick taps on the wordmark (no visible control for players).
const DEV_TAPS := 7
var wordmark_taps: Array = []

func _wordmark_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if not pressed: return
	var now := Time.get_ticks_msec()
	wordmark_taps = wordmark_taps.filter(func(at): return now - int(at) < 4000)
	wordmark_taps.append(now)
	if wordmark_taps.size() < DEV_TAPS: return
	wordmark_taps.clear()
	toggle_dev_tools()

func toggle_dev_tools() -> void:
	host.preferences.set_value("dev_tools", not host.preferences.dev_tools())
	host.feedback.play("load")
	host.redraw.call_deferred()

func _resume_caption(saved_run) -> String:
	if saved_run.departure_pending(): return "출발 전 · 우리 동네 정비소"
	if saved_run.restoration_pending(): return "정상 · 공급 복구"
	var phase: String = saved_run.s.phase
	var destination: String = RESUME_DESTINATIONS[phase]
	if phase == "supply" and saved_run.node().get("workshop", false): destination = "공방"
	var region: String = saved_run.region_info().name
	var floor := int(saved_run.s.floor)
	if floor > 0: region += " %d층" % floor
	return "%s · %s" % [region, destination]
