extends Control

const Trial = preload("res://redesign/samples/opening_build/early_parts_campaign.gd")
const FirstReward = preload("res://redesign/samples/opening_build/first_reward_campaign.gd")
const CreditReward = preload("res://redesign/samples/opening_build/credit_reward_campaign.gd")
const RewardFlow = preload("res://redesign/samples/opening_build/reward_flow_campaign.gd")
const Game = preload("res://redesign/main.tscn")
const PIXEL_FONT = preload("res://redesign/combat_pixel_font.tres")
const ActionTheme = preload("res://redesign/ui/dark_primary.tres")
const Data = preload("res://redesign/content.gd")
const INVESTMENT_ROUTE := "res://redesign/samples/opening_build/striker_shop_route.json"
const LATE_SHOP_SAVE := "user://late_shop_trial.json"
const LATE_SHOPS := "res://redesign/samples/opening_build/checkpoints/"

var chooser: Control
var hint: Label
var game: Control
var second_reward_menu: Control
var second_reward_hint: Label
var shop_menu: Control
var shop_run: Trial
var shop_plan: Dictionary
var late_shop_menu: Control
var late_resume: Button
var late_shop_hint: Label

func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("151613")
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(backdrop)
	var column := _menu_column()
	column.add_theme_constant_override("separation", 6)
	chooser = column.get_parent()
	var title := Label.new()
	title.text = "전투 보상 비교"
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", Color("dfca9a"))
	column.add_child(title)
	var header := HBoxContainer.new()
	column.add_child(header)
	var context := Label.new()
	context.text = "첫 승리 보상 · 리벳 / 해진 작업복"
	context.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(context)
	var second_reward := _button(header, "SecondReward", "두 번째 보상부터", _open_second_reward)
	second_reward.custom_minimum_size.y = 32
	var first_reward_row := HBoxContainer.new()
	first_reward_row.add_theme_constant_override("separation", 10)
	column.add_child(first_reward_row)
	var ammo_button := _button(first_reward_row, "FirstRewardAmmo", "기존 · 탄 먼저", _start_first_reward.bind(false))
	ammo_button.size_flags_horizontal = SIZE_EXPAND_FILL
	var part_button := _button(first_reward_row, "FirstRewardPart", "비교 · 파츠 먼저", _start_first_reward.bind(true))
	part_button.size_flags_horizontal = SIZE_EXPAND_FILL
	var starter_button := _button(first_reward_row, "FirstRewardStarter", "비교 · 시작 차단탄", _start_first_reward.bind(true, true))
	starter_button.size_flags_horizontal = SIZE_EXPAND_FILL
	var package_button := _button(first_reward_row, "FirstRewardPackage", "비교 · 파츠별 탄", _start_first_reward.bind(true, true, true))
	package_button.size_flags_horizontal = SIZE_EXPAND_FILL
	var economy_row := HBoxContainer.new()
	economy_row.add_theme_constant_override("separation", 10)
	column.add_child(economy_row)
	_button(economy_row, "CreditBaseline", "기존 · 전투 보상", _start_credit_reward.bind(false)).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(economy_row, "CreditTrial", "비교 · 크레딧 보상", _start_credit_reward.bind(true)).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(economy_row, "RewardFlow", "비교 · 전투 정산만", _start_reward_flow).size_flags_horizontal = SIZE_EXPAND_FILL
	var earlier := Label.new()
	earlier.text = "두 번째 승리 보상 비교"
	column.add_child(earlier)
	for gun: String in Trial.FIRST_PARTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		column.add_child(row)
		var label := Label.new()
		label.text = str(Data.GUNS[gun].name)
		label.custom_minimum_size.x = 90
		row.add_child(label)
		_add_choice(row, gun, false, "현재 보상", 122)
		_add_choice(row, gun, true, str(Data.PARTS[Trial.FIRST_PARTS[gun]].name) + " 추가", 202)
	var checkpoints := HBoxContainer.new()
	checkpoints.add_theme_constant_override("separation", 10)
	column.add_child(checkpoints)
	_button(checkpoints, "Investment", "2구역 · 제3 격발기 투자", _open_investment).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(checkpoints, "LateShopTrial", "4~5구역 상점부터", _open_late_shop).size_flags_horizontal = SIZE_EXPAND_FILL
	hint = Label.new()
	hint.text = "F8 · 비교 선택으로 돌아가기"
	column.add_child(hint)
	_build_second_reward_menu()
	_build_late_shop_menu()
	part_button.grab_focus()

func _menu_column() -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.theme = ActionTheme.duplicate()
	column.theme.default_font = PIXEL_FONT
	column.theme.default_font_size = 18
	center.add_child(column)
	return column

func _button(parent: Container, id: String, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.custom_minimum_size.y = 48
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _add_choice(row: HBoxContainer, gun: String, trial: bool, title: String, width: int) -> void:
	var button := _button(row, gun + ("_trial" if trial else "_current"), title, _start.bind(gun, trial))
	button.custom_minimum_size.x = width

func _start(gun: String, trial: bool) -> void:
	if is_instance_valid(game): return
	var run := Trial.new()
	run.offer_enabled = trial
	if not run.prepare_checkpoint(gun):
		hint.text = "현재 전투 규칙에서 시작 지점을 불러오지 못했습니다."
		return
	_mount(run)
	if trial: _show_first_part(run)

func _start_first_reward(parts_first: bool, starter_support_round := false, tailored_packages := false) -> void:
	if is_instance_valid(game): return
	var run := FirstReward.new()
	run.parts_first = parts_first
	run.starter_support_round = starter_support_round
	run.tailored_packages = tailored_packages
	if not run.prepare_first_reward():
		hint.text = "첫 승리 상태를 불러오지 못했습니다."
		return
	_mount(run)

func _build_second_reward_menu() -> void:
	var column := _menu_column()
	second_reward_menu = column.get_parent()
	var title := Label.new()
	title.text = "두 번째 승리 보상"
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", Color("dfca9a"))
	column.add_child(title)
	var context := Label.new()
	context.text = "리벳 / 해진 작업복"
	column.add_child(context)
	for part: String in FirstReward.SECOND_REWARD_ACTIONS:
		_button(column, "SecondReward_" + part, str(Data.PARTS[part].name), _start_second_reward.bind(part))
	_button(column, "SecondRewardBack", "돌아가기", _close_second_reward)
	second_reward_hint = Label.new()
	column.add_child(second_reward_hint)
	second_reward_menu.hide()

func _open_second_reward() -> void:
	chooser.hide()
	second_reward_menu.show()
	second_reward_menu.find_child("SecondReward_support_link", true, false).grab_focus()

func _close_second_reward() -> void:
	second_reward_menu.hide()
	chooser.show()
	chooser.find_child("SecondReward", true, false).grab_focus()

func _start_second_reward(part: String) -> void:
	if is_instance_valid(game): return
	var run := FirstReward.new()
	if not run.prepare_second_reward(part):
		second_reward_hint.text = "두 번째 승리 상태를 불러오지 못했습니다."
		return
	second_reward_menu.hide()
	_mount(run)

func _start_credit_reward(use_credits: bool) -> void:
	if is_instance_valid(game): return
	var run := CreditReward.new()
	if run.prepare(use_credits):
		_mount(run)

func _start_reward_flow() -> void:
	if is_instance_valid(game): return
	var run := RewardFlow.new()
	if run.prepare(true): _mount(run)

func _build_late_shop_menu() -> void:
	var column := _menu_column()
	late_shop_menu = column.get_parent()
	var title := Label.new()
	title.text = "난도 1 · 후반 상점 비교"
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", Color("dfca9a"))
	column.add_child(title)
	for region in [4, 5]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		column.add_child(row)
		for gun in ["spike", "deadbolt"]:
			var key := "%s_r%d" % [gun, region]
			var caption := "스파이크" if gun == "spike" else "데드볼트"
			_button(row, "LateShop_" + key, "%d구역 · %s" % [region, caption], _start_late_shop.bind(LATE_SHOPS + key + ".json")).size_flags_horizontal = SIZE_EXPAND_FILL
	late_resume = _button(column, "LateShopResume", "후반 테스트 이어하기", _start_late_shop.bind(LATE_SHOP_SAVE))
	_button(column, "LateShopBack", "돌아가기", _close_late_shop)
	late_shop_hint = Label.new()
	column.add_child(late_shop_hint)
	late_shop_menu.hide()

func _open_late_shop() -> void:
	chooser.hide()
	late_shop_menu.show()
	var saved := RewardFlow.new()
	late_resume.disabled = not saved.restore(LATE_SHOP_SAVE) or not saved.can_resume()
	late_shop_hint.text = "새 지점을 고르면 이전 후반 테스트가 교체됩니다."
	late_shop_menu.find_child("LateShop_spike_r4", true, false).grab_focus()

func _close_late_shop() -> void:
	late_shop_menu.hide()
	chooser.show()
	chooser.find_child("LateShopTrial", true, false).grab_focus()

func _start_late_shop(path: String) -> void:
	if is_instance_valid(game): return
	var run := RewardFlow.new()
	if not run.restore(path) or not run.can_resume():
		late_shop_hint.text = "후반 테스트 저장을 불러오지 못했습니다."
		return
	late_shop_menu.hide()
	_mount(run, LATE_SHOP_SAVE)
	game._persist()

func _mount(run, save_path: String = "") -> void:
	game = Game.instantiate()
	game.save_enabled = false
	game.debug_session = true
	if not save_path.is_empty():
		game.comparison_save_path = save_path
		game.comparison_campaign_script = RewardFlow
		game.comparison_return = _show_comparison
	game.campaign = run
	game.model = run.model
	game.page = "run"
	chooser.hide()
	add_child(game)

func _open_investment() -> void:
	var plan: Variant = JSON.parse_string(FileAccess.get_file_as_string(INVESTMENT_ROUTE))
	shop_run = Trial.new()
	if not plan is Dictionary or not shop_run.prepare_investment(plan):
		hint.text = "상점까지의 비교 경로를 재생하지 못했습니다."
		shop_run = null
		return
	shop_plan = plan
	var index := _shop_offer()
	if index < 0:
		hint.text = "비교할 파츠가 상점에 없습니다."
		shop_run = null
		return
	var column := _menu_column()
	shop_menu = column.get_parent()
	chooser.hide()
	var title := Label.new()
	title.text = "2구역 · 제3 격발기 투자 비교"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("dfca9a"))
	column.add_child(title)
	var balance := Label.new()
	balance.text = "%s · %d Cr" % [shop_run.node().name, int(shop_run.s.credits)]
	column.add_child(balance)
	var offer: Dictionary = shop_run.s.offers[index]
	_button(column, "Keep", "제3 격발기 유지 · ×3", _take_investment.bind("keep"))
	_button(column, "Upgrade", "제3 격발기 ★2 · ×3 → ×3.5 · %d Cr" % Trial.StrikerUpgrade.PRICE, _take_investment.bind("upgrade")).disabled = not shop_run.can_upgrade_striker()
	_button(column, "Buy", "%s 구매 · %d Cr" % [Data.PARTS[offer.id].name, int(offer.price)], _take_investment.bind("buy")).disabled = int(shop_run.s.credits) < int(offer.price)
	_button(column, "Back", "돌아가기", _close_investment).grab_focus()

func _shop_offer() -> int:
	return shop_run.s.offers.find_custom(func(offer): return offer.type == "part" and offer.id == shop_plan.purchase and not offer.sold)

func _take_investment(choice: String) -> void:
	if choice == "upgrade" and not shop_run.upgrade_striker(): return
	if choice == "buy" and not shop_run.buy(_shop_offer()): return
	var run := shop_run
	if not run.leave() or not run.enter(int(shop_plan.next_node)):
		_close_investment()
		hint.text = "상점 다음 전투에 진입하지 못했습니다."
		return
	_close_investment()
	_mount(run)

func _close_investment() -> void:
	shop_menu.hide()
	shop_menu.queue_free()
	shop_menu = null
	shop_run = null
	chooser.show()
	chooser.find_child("Investment", true, false).grab_focus()

func _show_first_part(run: Trial) -> void:
	var id: String = Trial.FIRST_PARTS[run.s.gun]
	var card_name := "city_reward_" + id
	var card := game.find_child(card_name, true, false) as Button
	if card == null: return
	# The trial offer needs to be visible before the horizontal reward row scrolls.
	var offers := card.get_parent()
	offers.move_child(card, 0)
	offers.child_entered_tree.connect(func(child: Node):
		if child.name == card_name: offers.move_child.call_deferred(child, 0))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8 and is_instance_valid(game) and not game.busy:
		get_viewport().set_input_as_handled()
		_show_comparison.call_deferred()

func _show_comparison() -> void:
	if not is_instance_valid(game): return
	remove_child(game)
	game.queue_free()
	game = null
	chooser.show()
	chooser.find_child("FirstRewardPart", true, false).grab_focus()
