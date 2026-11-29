extends Control

const Campaign = preload("res://redesign/campaign.gd")
const PartsCampaign = preload("res://redesign/samples/opening_build/parts_campaign.gd")
const LiveCampaign = preload("res://redesign/live_campaign.gd")
const MixedCampaign = preload("res://redesign/samples/opening_build/mixed_campaign.gd")
const Game = preload("res://redesign/main.tscn")
const FONT = preload("res://redesign/combat_pixel_font.tres")
const SEED := 731042
const OPTIONS := [
	["CoreStart", "A  기존 성장 코어"],
	["PartsStart", "B  첫 파츠 보상"],
	["SupportStart", "C  첫 파츠 + 지원탄 장전"],
	["FollowUpStart", "D  지원탄 장전 + 두 번째 파츠 후보"],
]
const MIXED_OPTIONS := [["CurrentStart", "A  이전 일반탄 시작"], ["MixedStart", "B  현행 혼합 시작"]]
const MIXED_SEEDS := [963660, 963519, 17]

var chooser: Control
var game
var mixed_comparison := "--mixed-opening" in OS.get_cmdline_user_args()
var seed_choice: OptionButton

func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("141610")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	chooser = center
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 380
	stack.add_theme_constant_override("separation", 12)
	center.add_child(stack)
	var ui_theme := Theme.new()
	ui_theme.default_font = FONT
	ui_theme.default_font_size = 18
	stack.theme = ui_theme
	var heading := Label.new()
	heading.text = "시작 덱 비교" if mixed_comparison else "첫 보상 비교"
	heading.add_theme_font_size_override("font_size", 28)
	heading.add_theme_color_override("font_color", Color("dfca9a"))
	stack.add_child(heading)
	var context := Label.new()
	context.text = "리벳 · 해진 작업복" if mixed_comparison else "리벳 · 운반복 · 시드 %d" % SEED
	stack.add_child(context)
	if mixed_comparison:
		seed_choice = OptionButton.new()
		seed_choice.name = "ComparisonSeed"
		seed_choice.custom_minimum_size.y = 44
		for seed in MIXED_SEEDS: seed_choice.add_item("지도 시드 %d" % seed, seed)
		stack.add_child(seed_choice)
	var options := MIXED_OPTIONS if mixed_comparison else OPTIONS
	for option in range(options.size()):
		var button := Button.new()
		button.name = options[option][0]
		button.text = options[option][1]
		button.custom_minimum_size.y = 48
		button.pressed.connect(start.bind(option))
		stack.add_child(button)
	var hint := Label.new()
	hint.text = "F8 · 비교 선택으로 돌아가기"
	stack.add_child(hint)
	stack.get_node(options[0][0]).grab_focus()

func start(option: int) -> void:
	if is_instance_valid(game): return
	var run: Campaign
	if mixed_comparison:
		run = LiveCampaign.new() if option == 0 else MixedCampaign.new()
		run.start("single", seed_choice.get_selected_id(), 0, "balanced", 4, "work", true)
		if option == 0:
			run.model.s.erase("mixed_start_version")
			run.model.s.deck = run.Model.MagazineBuild.start_deck("single")
			run.s.opening_reward_step = 0
		run.begin_ascension()
	else:
		run = Campaign.new() if option == 0 else PartsCampaign.new()
		if run is PartsCampaign: run.mode = option - 1
		run.start("single", SEED, 0, "balanced", 4, "carrier", true)
	run.advance_departure(true)
	game = Game.instantiate()
	game.save_enabled = false
	game.debug_session = true
	game.campaign = run
	game.model = run.model
	game.page = "run"
	chooser.hide()
	add_child(game)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8 and is_instance_valid(game) and not game.busy:
		get_viewport().set_input_as_handled()
		show_comparison.call_deferred()

func show_comparison() -> void:
	if not is_instance_valid(game): return
	remove_child(game)
	game.queue_free()
	game = null
	chooser.show()
	chooser.find_child("CurrentStart" if mixed_comparison else "CoreStart", true, false).grab_focus()
