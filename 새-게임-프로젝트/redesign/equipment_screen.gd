extends Control
## Authored equipment room. Selection changes bindings without rebuilding the page.
const Content = preload("res://redesign/content.gd")
const CampaignContent = preload("res://redesign/campaign_content.gd")
const EquipmentSkin = preload("res://redesign/equipment/skin.gd")
const Equipment = preload("res://redesign/equipment_unlocks.gd")
const Reserve = preload("res://redesign/ammo_reserve.gd")
const Ascension = preload("res://redesign/ascension.gd")
const AscensionView = preload("res://redesign/ascension_view.gd")
@onready var launch: Button = %Launch
var host: Control
var profile: Dictionary

func _ready() -> void:
	%Stage.resized.connect(_fit_art)
	%SelectionScroll.get_v_scroll_bar().value_changed.connect(func(_value: float): _fit_art())
	_fit_art.call_deferred()

func _fit_art() -> void:
	# Keep boots on the workshop floor at both short and tall aspect ratios.
	%Backdrop.offset_bottom = (%Stage.get_global_rect().end.y - global_position.y - 16.0) / 0.70

func bind_screen(owner_screen: Control, run_profile: Dictionary) -> void:
	host = owner_screen
	profile = run_profile
	if not host.preferences.dev_tools(): host.selected_tag_build = false
	%Heading.text = "훈련 장비" if host.preparation_training else "원정 장비"
	%loadout_back.pressed.connect(host._to_menu)
	%preparation_options.pressed.connect(_options)
	%starting_deck.pressed.connect(_deck_details)
	%weapon_info.pressed.connect(func(): host._weapon_details(host.selected_weapon_id))
	launch.pressed.connect(func(): host._request_start(host.selected_weapon_id, false))
	for id in Content.GUNS:
		var button := find_child("weapon_select_" + id, true, false) as Button
		button.set_meta("caption", Content.GUNS[id].name)
		button.get_node("Name").text = Content.GUNS[id].name
		button.disabled=host.preparation_training and id in Content.WeaponRoles.KINDS
		button.pressed.connect(_select_weapon.bind(id))
	for id in Content.OUTFITS:
		var button := find_child("outfit_select_" + id, true, false) as Button
		var outfit: Dictionary = Content.OUTFITS[id]
		button.set_meta("caption", outfit.name)
		var name_label: Label = button.get_node("Content/Copy/Name")
		var stats: Label = button.get_node("Content/Copy/Stats")
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.custom_minimum_size.x = 0
		name_label.text = outfit.name
		stats.text = "탄약 최대 %d발" % Content.Roles.CARRY[id]
		if host.preparation_training: stats.text = "손패 %d · 교환 %d회" % [outfit.hand, outfit.exchange]
		button.disabled = host.preparation_training and id != "work"
		button.pressed.connect(_select_outfit.bind(id))
	_build_ascension()
	for button in find_children("*", "Button", true, false):
		button.pressed.connect(func(): host.feedback.play("click"))
		button.add_theme_font_size_override("font_size", host._scaled(18))
	for label in find_children("*", "Label", true, false):
		var base: int = label.get_theme_font_size("font_size")
		label.add_theme_font_size_override("font_size", host._scaled(base))
	refresh()
	%OutfitScroll.ensure_control_visible.call_deferred(find_child("outfit_select_" + host.selected_outfit_id, true, false))
	%loadout_back.custom_minimum_size.x = host._scaled(150)
	%preparation_options.custom_minimum_size.x = host._scaled(150)
	_fit_layout.call_deferred()
	host._focus_control.call_deferred(find_child("weapon_select_" + host.selected_weapon_id, true, false))

func _select_weapon(id: String) -> void:
	if _weapon_locked(id):
		refresh()
		_show_unlock(id, Equipment.WEAPON_GOALS[id])
		return
	host.selected_weapon_id = id
	# Each gun climbs its own ladder: switching guns starts at that gun's highest open 대.
	host.selected_difficulty = Ascension.open_level(profile, id)
	refresh()
	%WeaponScroll.ensure_control_visible.call_deferred(find_child("weapon_select_"+id,true,false))

func _select_outfit(id: String) -> void:
	if _outfit_locked(id):
		refresh()
		_show_unlock(id, "원정을 %d회 더 완주하세요.\n%s" % [Equipment.wins_needed(profile, id), _outfit_capacity(id)])
		return
	host.selected_outfit_id = id
	refresh()
	%OutfitScroll.ensure_control_visible.call_deferred(find_child("outfit_select_" + id,true,false))

func _weapon_locked(id: String) -> bool:
	return not host.preparation_training and not host.preferences.dev_tools() and not Equipment.weapon_owned(profile, id)

func _outfit_locked(id: String) -> bool:
	return not host.preparation_training and not host.preferences.dev_tools() and not Equipment.outfit_owned(profile, id)

func _show_unlock(id: String, condition: String) -> void:
	var column: VBoxContainer = host._dialog(Equipment.item_name(id), true)
	column.name = "EquipmentUnlock"
	var dialog: Control = column.get_meta("dialog")
	dialog.set_meta("preferred_size", Vector2(520, 184))
	dialog._fit()
	var label: Label = host._label(column, condition, 20)
	label.name = "UnlockCondition"

func refresh() -> void:
	# New runs use 파츠 등급 v3 and its tuned gun values (gun_balance_v3.gd); training keeps the authored ones.
	var gun: Dictionary = Content.weapon_spec({"gun":host.selected_weapon_id,"weapon_version":1,"combat_revision":0 if host.preparation_training else Content.COMBAT_REVISION,"parts_version":0 if host.preparation_training else Content.PartsV3.VERSION,"ammo_v3":Content.AmmoV3.VERSION if _v3_preview() else 0})
	var outfit_id: String = "work" if host.preparation_training else host.selected_outfit_id
	var outfit: Dictionary = Content.OUTFITS[outfit_id]
	%WeaponName.text = gun.name
	%WeaponRole.text = gun.role
	%WeaponIdentity.text = gun.identity
	%WeaponArt.gun_id = host.selected_weapon_id
	%Capacity.text = "탄창  %d칸" % (int(gun.capacity) + (0 if host.preparation_training else 3))
	%Reload.text = "재장전  %d턴" % gun.reload
	%Heat.text = "열 한계  %d" % gun.heat_limit
	%Cooling.text = "냉각  %d" % gun.reload_cooling
	%FireMode.text = "연속 발사" if gun.mode == "chain" else "단발 발사"
	if not host.preparation_training:
		%Reload.text="탄창 교체  적 %d행동"%maxi(2,int(gun.reload))
		%Cooling.text="냉각  열 0 · 적 1행동"
	%OutfitName.text = outfit.name
	%OutfitSummary.text = "손패 %d장 · 교환 %d회" % [outfit.hand, outfit.exchange]
	if not host.preparation_training:
		%WeaponIdentity.text = preload("res://redesign/gun_balance_v3.gd").identity(host.selected_weapon_id, {"single":"공격탄 피해 +1","burst":"같은 적 3회 적중 시 +4","scatter":"탄마다 무작위 표적","heavy":"과열 뒤 1발 강행","amplifier":"단발 효과 2배 · 처치 연속","rewinder":"냉각하면 남은 탄 순서 반대 · 첫 발 ×3","deadbolt":"무작위 1발 ×3 · 그 탄은 못 빼냄"}[host.selected_weapon_id], {"ammo_v3": Content.AmmoV3.VERSION if _v3_preview() else 0})
		# 파츠 등급 v3: no bag expansion; the outfit sets the round limit.
		%OutfitSummary.text = "탄약 %d~%d발 · 시작 %d발" % [Content.Roles.MINIMUM[outfit_id],Content.Roles.CARRY[outfit_id],preload("res://redesign/magazine_build.gd").start_deck(host.selected_weapon_id).size()]
		%Reload.text = "교체  적 %d행동" % maxi(2,int(gun.reload))
		%Cooling.text = "냉각  적 1행동"
		%Heat.text = "열 한계  %d" % gun.heat_limit
		%FireMode.text = {"single":"사격 1~2발","burst":"사격 1~3발","scatter":"사격 1~3발","heavy":"기본 사격 1~3발","amplifier":"사격 1발","rewinder":"사격 1~3발","deadbolt":"사격 1~3발"}[host.selected_weapon_id]
		if host.selected_weapon_id=="amplifier":%WeaponIdentity.text="단발 피해·효과 ×2"
		# 탄환 v3 복장별 탄창 (2026-11-29, ammo_v3.gd OUTFIT_*): the outfit sets the magazine for the run.
		if _v3_preview():
			var V3 = Content.AmmoV3
			%Capacity.text = "탄창  %d칸" % (int(gun.capacity) + 3 + int(V3.OUTFIT_MAGAZINE.get(outfit_id, 0)))
			%Reload.text = "교체  적 %d행동" % (maxi(2, int(gun.reload)) + int(V3.OUTFIT_RELOAD.get(outfit_id, 0)))
			%Heat.text = "열 한계  %d" % (int(gun.heat_limit) + int(V3.OUTFIT_HEAT.get(outfit_id, 0)))
			%OutfitSummary.text = V3.outfit_line(outfit_id, int(gun.capacity) + 3)
	var outfit_heading := find_child("OutfitHeading", true, false) as Label
	if outfit_heading != null: outfit_heading.text = "복장 · 탄창 크기" if _v3_preview() else "복장 · 탄약 보유 한도"
	%OutfitHint.text = "훈련 복장 · " + Content.OUTFITS.work.name if host.preparation_training else ""
	%OutfitHint.visible = host.preparation_training
	%OutfitPortrait.set_loadout(outfit_id, host.selected_weapon_id)
	for id in Content.GUNS:
		var button := find_child("weapon_select_" + id, true, false) as Button
		var locked := _weapon_locked(id)
		_style_choice(button, id == host.selected_weapon_id, locked)
		if locked: button.tooltip_text = "%s · 잠김\n%s" % [Content.GUNS[id].name, Equipment.WEAPON_GOALS[id]]
		button.accessibility_name = button.tooltip_text
	for id in Content.OUTFITS:
		var button:=find_child("outfit_select_" + id, true, false) as Button
		var locked := _outfit_locked(id)
		_style_choice(button, id == outfit_id, locked)
		if not host.preparation_training:
			var stats: Label = button.get_node("Content/Copy/Stats")
			stats.text = "잠김 · 완주 %d회" % Equipment.wins_needed(profile, id) if locked else ("탄창 %d칸" % (int(gun.capacity) + 3 + int(Content.AmmoV3.OUTFIT_MAGAZINE.get(id, 0))) if _v3_preview() else "탄약 최대 %d발" % Content.Roles.CARRY[id])
			button.tooltip_text = Content.OUTFITS[id].name + "\n" + stats.text if locked else Content.OUTFITS[id].name + "\n" + (Content.AmmoV3.outfit_line(id, int(gun.capacity) + 3) if _v3_preview() else _outfit_capacity(id))
		button.accessibility_name = button.tooltip_text
	launch.name = "start_" + host.selected_weapon_id
	launch.text = "훈련 시작  ›" if host.preparation_training else "원정 시작  ›"
	%SelectionSummary.text = "%s  /  %s" % [gun.name, outfit.name]
	%starting_deck.text = "시작 탄환  %d장  ›" % _start_deck().size()
	%preparation_options.text = "원정 설정"
	_refresh_ascension()
	if host.selected_tag_build and not host.preparation_training: %preparation_options.text += " · 태그"
	_fit_layout.call_deferred()

## 승천 (ascension.gd, docs/direction/ascension-endgame.md): a two-line selector key in
## the footer and a 대 badge on each gun card. Hidden until the first win opens 1대 for any gun.
var ascension_key: Button

func _ladder_visible() -> bool:
	return not host.preparation_training and int(profile.get("ascension", 0)) > 0

func _build_ascension() -> void:
	host.selected_difficulty = clampi(host.selected_difficulty, 0, Ascension.open_level(profile, host.selected_weapon_id))
	if host.selected_difficulty == 0: host.selected_difficulty = Ascension.open_level(profile, host.selected_weapon_id)
	ascension_key = Button.new()
	ascension_key.name = "ascension_select"
	ascension_key.custom_minimum_size = Vector2(host._scaled(176), 0)
	ascension_key.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ascension_key.add_theme_color_override("font_color", AscensionView.SEAL)
	ascension_key.add_theme_color_override("font_hover_color", AscensionView.SEAL)
	ascension_key.pressed.connect(_ladder)
	launch.get_parent().add_child(ascension_key)
	launch.get_parent().move_child(ascension_key, launch.get_index())
	for id in Content.GUNS:
		var card := find_child("weapon_select_" + id, true, false) as Button
		var badge := Label.new()
		badge.name = "AscensionBadge"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -host._scaled(84); badge.offset_right = -6; badge.offset_top = 4; badge.offset_bottom = 24
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_font_size_override("font_size", 16)
		card.add_child(badge)

func _refresh_ascension() -> void:
	if ascension_key == null: return
	ascension_key.visible = _ladder_visible()
	ascension_key.text = AscensionView.key_text(host.selected_difficulty)
	for id in Content.GUNS:
		var badge := find_child("weapon_select_" + id, true, false).get_node_or_null("AscensionBadge") as Label
		if badge == null: continue
		var open := Ascension.open_level(profile, id)
		var top := Ascension.clear_level(profile, id) >= Ascension.MAX
		var locked := _weapon_locked(id)
		badge.visible = locked or (_ladder_visible() and open > 0)
		badge.text = "잠김" if locked else ("★ " if top else "") + Ascension.label(open)
		badge.add_theme_color_override("font_color", AscensionView.GOLD if top else AscensionView.SEAL)

func _ladder() -> void:
	var column: VBoxContainer = host._dialog("승천", false)
	column.name = "AscensionLadder"
	var dialog: Control = column.get_meta("dialog")
	AscensionView.build(column, host, profile, host.selected_weapon_id, host.selected_difficulty, func(level: int):
		host.selected_difficulty = level
		dialog.close()
		refresh())

func _fit_layout() -> void:
	var stage_min := maxf(%SelectedWeaponPanel.get_combined_minimum_size().y, %OutfitSelection.get_combined_minimum_size().y) + 8.0
	%Stage.custom_minimum_size.y = maxf(256.0, stage_min)
	# The authored middle scroll owns overflow; header and launch stay outside it.
	# Never force the whole screen taller than the host's safe area.

func _style_choice(button: Button, chosen: bool, locked: bool = false) -> void:
	button.set_pressed_no_signal(chosen)
	EquipmentSkin.apply_choice(button, chosen, locked)
	button.tooltip_text = ("선택됨 · " if chosen else "선택 · ") + button.get_meta("caption", "")
	if button.disabled: button.tooltip_text = "탄창 사격 모드에서 사용하는 총기입니다." if str(button.name).begins_with("weapon_select_") else "훈련 복장 · " + Content.OUTFITS.work.name

func _start_deck() -> Array:
	if host.preparation_training: return Content.cycle_start_deck(Content.COURSE_GRANTS[0])
	# New climbs use the leaner magazine-build start deck (magazine_build.gd).
	var deck: Array = preload("res://redesign/magazine_build.gd").start_deck(host.selected_weapon_id)
	if host.selected_tag_build: return deck
	# 탄환 v3 (2026-11-28): a new run loads its specials by hand with the gun's v3 starters; the preview
	# shows exactly the bag the title flow prepares (live_campaign.gd prepare_hand_bag).
	var state := {"deck": deck, "gun": host.selected_weapon_id}
	load("res://redesign/live_campaign.gd").prepare_hand_bag(state, true)
	return state.deck

func _v3_preview() -> bool:
	return not host.preparation_training and not host.selected_tag_build

func _outfit_capacity(id: String) -> String:
	return "탄약 %d~%d발" % [Content.Roles.MINIMUM[id],Content.Roles.CARRY[id]]

func _deck_details() -> void:
	var column: VBoxContainer = host._dialog("시작 탄환 · " + str(Content.GUNS[host.selected_weapon_id].name), false)
	column.name = "StartingDeckPreview"
	# Launch pass (2026-11-12): the deck first, then the two facts a first run needs.
	var deck := _start_deck()
	var seen: Array = []
	for id in deck:
		if seen.has(id): continue
		seen.append(id)
		var row: HBoxContainer = host._row(column)
		# Steam quality (2026-11-24): the round's picture leads its row (×2 of the 14×28 art).
		var art := preload("res://redesign/ammo_art_view.gd").new()
		art.ammo_id = str(id)
		art.custom_minimum_size = Vector2(30, 58)
		row.add_child(art)
		var caption: Label = host._label(row, "%s ×%d" % [Content.AMMO[id].name, deck.count(id)], 21)
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		caption.name = "StartingRound_" + str(id)
		if host.preparation_training:
			host._label(row, preload("res://redesign/readability.gd").stats(id,{"gun":host.selected_weapon_id},true), 18, host.MUTED)
		else:
			var state := {"gun":host.selected_weapon_id,"weapon_version":1,"combat_revision":Content.COMBAT_REVISION}
			if _v3_preview(): state.ammo_v3 = Content.AmmoV3.VERSION
			var stat: Dictionary = Content.primary_stat(id, state)
			host._label(row, "%s %s · 열 %s" % [stat.label, stat.value, Content.heat_label(id, state)], 18, host.MUTED)
	if not host.preparation_training:
		host._label(column,"특수탄은 탄창마다 손패로 받아 직접 장전합니다. 전투가 끝나면 쓴 탄이 모두 돌아옵니다." if _v3_preview() else "전투가 끝나면 쓴 탄이 모두 돌아옵니다. 첫 승리 보상에서 주력 탄을 고릅니다.",18,host.MUTED)
		var capacity: Label=host._label(column,Content.OUTFITS[host.selected_outfit_id].name+" · "+_outfit_capacity(host.selected_outfit_id),18,host.MUTED)
		capacity.name="OutfitCapacityRule"

func _pick_scheme(tags: bool, dialog: Control) -> void:
	host.selected_tag_build = tags
	dialog.close()
	refresh()
	_options.call_deferred()

func _options() -> void:
	var column: VBoxContainer = host._dialog("원정 설정", false)
	column.name = "PreparationOptions"
	var dialog: Control = column.get_meta("dialog")
	if not host.preparation_training:
		if CampaignContent.SUPPLY_PREFERENCE_VISIBLE:
			host._label(column, "첫 특수탄 보급 선호", 22)
			host._label(column, "시작 덱은 일반탄입니다. 첫 승리 후 후보에 선호 탄종이 포함됩니다.", 17, host.MUTED)
			var choices: HBoxContainer = host._row(column)
			choices.name = "LoadoutSelection"
			for id in profile.unlocks:
				var button: Button = host._button(choices, str(CampaignContent.LOADOUTS[id].name), "loadout_select_" + id, func():
					host.selected_loadout_id = id
					dialog.close()
					refresh()
					_options.call_deferred()
				)
				if id == host.selected_loadout_id: host._primary_button(button)
		# 2026-11-15: 승천 replaces the 난도 stepper (ascension.gd). Same row name.
		var difficulty: HBoxContainer = host._row(column)
		difficulty.name = "CityDifficulty"
		var level: Label = host._label(difficulty, Ascension.title(host.selected_difficulty), 22)
		level.name = "DifficultyValue"
		level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _ladder_visible():
			var open_ladder: Button = host._button(difficulty, "승천 규칙 ›", "ascension_open", func():
				dialog.close()
				_ladder.call_deferred())
			open_ladder.size_flags_horizontal = Control.SIZE_SHRINK_END
			open_ladder.autowrap_mode = TextServer.AUTOWRAP_OFF
			open_ladder.custom_minimum_size = Vector2(host._scaled(240), 52)
		var effect: Label = host._label(column, Ascension.newest(host.selected_difficulty), 18)
		effect.name = "DifficultyEffect"
		effect.visible = _ladder_visible()
		host._label(column, "총기마다 해금한 승천까지 고를 수 있습니다." if _ladder_visible() else "첫 원정을 마치면 다음 대가 열립니다.", 17, host.MUTED)
		# Tag-based rounds and parts prototype (2026-11-10, tag_build.gd): a comparison build,
		# shown only with the developer switch (title_screen.gd).
		if host.preferences.dev_tools():
			host._label(column, "개발 도구 · 탄환·파츠 구성 비교", 18, host.MUTED)
			var schemes: HBoxContainer = host._row(column)
			schemes.name = "PartSchemeSelection"
			for entry in [[false, "현재 구성", "part_scheme_current"], [true, "태그 시험판", "part_scheme_tags"]]:
				var scheme_button: Button = host._button(schemes, str(entry[1]), str(entry[2]), _pick_scheme.bind(bool(entry[0]), dialog))
				if bool(entry[0]) == host.selected_tag_build: host._primary_button(scheme_button)
	host._label(column, "시드 · 같은 번호는 같은 지도로 시작합니다", 18, host.MUTED)
	var row: HBoxContainer = host._row(column)
	host.seed_input = LineEdit.new()
	host.seed_input.name = "Seed"
	host.seed_input.custom_minimum_size = Vector2(180, 52)
	host.seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.seed_input.text = host.preparation_seed
	host.seed_input.text_changed.connect(func(value: String): host.preparation_seed = value)
	row.add_child(host.seed_input)
	host._button(row, "새 시드", "randomize_seed", func():
		host.preparation_seed = str(int(Time.get_ticks_usec()) % 1000000)
		host.seed_input.text = host.preparation_seed
	)
