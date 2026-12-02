extends Control

const Campaign = preload("res://redesign/campaign.gd")
const Data = preload("res://redesign/content.gd")
const Focus = preload("res://redesign/focus_build.gd")
const PartChoice = preload("res://redesign/part_choice.gd")
const BuildGuide = preload("res://redesign/build_guide.gd")
const Tags = preload("res://redesign/tag_build.gd")
const DarkPrimary = preload("res://redesign/ui/dark_primary.tres")
const ButtonFrame = preload("res://redesign/ui/button_frame.gd")
const EXCHANGE_PAGE_SIZE := 3

var run: Campaign
var selected := ""
var outgoing := ""
var choosing_outgoing := false
## Reward row "remove one round" (2026-11-11, reward_trim.gd): the outgoing list without an incoming round.
var trimming := false
## 보상 교체 (2026-12-02): the outgoing list is the mounted parts a full-slot part reward can replace.
var swapping_part := false
## The trim choice is the first reward card (seen without scrolling on phones; the card row scrolls).
const TRIM := "trim"
var exchange_page := 0
var prototype_card: Button
var cards: Dictionary = {}
var reveal: Tween
var reveal_duration := 0.26
var exchange_theme: Theme

func _ready() -> void:
	prototype_card = %Offers.get_child(0).duplicate()
	prototype_card.button_pressed = false
	# The exchange button sizes to its label. Keep the reward screen's padding.
	exchange_theme = DarkPrimary.duplicate() as Theme
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		var face := DarkPrimary.get_stylebox(state, &"Button")
		exchange_theme.set_stylebox(state, &"Button", ButtonFrame.with_margins(face, %Confirm.get_theme_stylebox(state)))
	%Confirm.pressed.connect(confirm)
	%Skip.pressed.connect(skip)
	%Credits.pressed.connect(claim.bind("credits"))
	%PrevPage.pressed.connect(change_exchange_page.bind(-1))
	%NextPage.pressed.connect(change_exchange_page.bind(1))
	resized.connect(fit_choices)
	resized.connect(fit_height)
	fit_height.call_deferred()

func _exit_tree() -> void:
	if is_instance_valid(prototype_card):
		prototype_card.free()

func present() -> void:
	var node := run.node()
	%Backdrop.present(run)
	%Location.text = "%s  /  %s" % [run.region_info().name, node.name]
	%Title.text = "보스 격파" if run.boss_loot() else "정예 격파" if node.get("elite", false) else "전투 승리"
	reset_choices()

func reset_choices(preferred: String = "") -> void:
	choosing_outgoing = false
	trimming = false
	swapping_part = false
	outgoing = ""
	var ids := reward_cards()
	selected = preferred if ids.has(preferred) else str(ids[0]) if not ids.is_empty() else ""
	# Elites keep a part selected first; the salvage round is the extra choice.
	if preferred.is_empty() and run.node().get("elite", false) and not run.part_rewards().is_empty(): selected = str(run.part_rewards()[0])
	rebuild_cards(with_trim(ids))
	refresh()
	if reveal != null:
		reveal.kill()
	%Offers.modulate.a = 1.0
	if reveal_duration <= 0.0:
		return
	%Offers.modulate.a = 0.35
	reveal = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	reveal.tween_property(%Offers, "modulate:a", 1.0, reveal_duration)

func reward_cards() -> Array:
	var parts := run.part_rewards()
	var ammo := run.reward_options()
	if (run.boss_loot() and not parts.is_empty()) or not run.opening_part_offer().is_empty(): return parts + ammo
	return ammo + parts

func with_trim(ids: Array) -> Array:
	if run.can_trim_reward(): ids.insert(0 if run.opening_part_offer().is_empty() else 1, TRIM)
	return ids

func rebuild_cards(ids: Array) -> void:
	for child in %Offers.get_children():
		%Offers.remove_child(child)
		child.queue_free()
	cards.clear()
	var package := run.first_ammo_reward() and Focus.enabled(run.s)
	for id in ids:
		var card := prototype_card.duplicate() as Button
		card.name = ("part_replace_" if swapping_part else "ammo_replace_" if choosing_outgoing else "city_reward_") + str(id)
		var label := card.get_node("Caption") as Label
		var meta := card.get_node("Meta") as Label
		var quantity := card.get_node("Quantity") as Label
		var glyph = card.get_node("Glyph")
		var item_name := title_for(str(id))
		# The trim card shows the round it would remove first (basic first).
		glyph.item_id = str(run.trim_reward_options()[0]) if id == TRIM else id
		glyph.is_part = Data.PARTS.has(id)
		# 파츠 등급 v3: 희귀·에픽 cards carry their grade frame (ui/part_grade_style.gd).
		preload("res://redesign/ui/part_grade_style.gd").attach(card, Data.part_grade(str(id), run.model.s) if Data.PARTS.has(id) and Data.PartsV3.enabled(run.model.s) else -1)
		# 에픽 발견 연출 (2026-11-21): rising light, breathing glow and twinkles on an 에픽 card.
		if is_epic(str(id)):
			var glow = preload("res://redesign/ui/epic_reveal.gd").new()
			glow.name = "EpicReveal"
			glow.still = reveal_duration <= 0.0
			card.add_child(glow)
		label.text = item_name
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		meta.text = card_readout(str(id))
		# 파츠 등급 v3: the grade line takes the grade color (일반 stays muted).
		var part_grade: int = Data.part_grade(str(id), run.model.s) if Data.PARTS.has(id) and Data.PartsV3.enabled(run.model.s) else 0
		if Data.PARTS.has(id) and preload("res://redesign/ui/part_grade_style.gd").printed_active(): meta.add_theme_color_override("font_color",Color("d1c4aa"))
		elif part_grade > 0: meta.add_theme_color_override("font_color", preload("res://redesign/ui/part_grade_style.gd").color(part_grade))
		else: meta.remove_theme_color_override("font_color")
		meta.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		quantity.visible = (choosing_outgoing and not swapping_part) or package
		quantity.text = "×%d" % (run.opening_ammo_package(id).count(id) if package else run.model.s.deck.count(id))
		# Salvage card (salvage.gd): marked in the corner; the enemy is named in the inspector.
		if not choosing_outgoing and is_salvage(str(id)):
			quantity.visible = true
			quantity.text = "회수"
		# 탄환 v3 희귀 카드 (ammo_v3.gd RARE): marked like the salvage card; the inspector says where it comes from.
		elif not choosing_outgoing and Data.AMMO.has(str(id)) and bool(Data.AMMO[str(id)].get("rare", false)):
			quantity.visible = true
			quantity.text = "희귀"
		elif not choosing_outgoing and not package and not Tags.fire_combo_note(run.model.s, str(id)).is_empty():
			quantity.visible = true
			quantity.text = "화염 연계"
			quantity.offset_left = 8.0
		elif not choosing_outgoing and not package and not Tags.shared_note(run.model.s, str(id)).is_empty():
			quantity.visible = true
			quantity.text = "단타 +%d" % Tags.SHARED_SINGLE_BONUS
			quantity.offset_left = 8.0
		label.tooltip_text = item_name
		card.tooltip_text = item_name
		card.pressed.connect(pick.bind(str(id)))
		# PC (2026-11-25): right-click picks the card and opens its details at once.
		card.gui_input.connect(_card_right_click.bind(card, str(id)))
		%Offers.add_child(card)
		cards[id] = card
	%Offers.get_parent().scroll_horizontal = 0
	fit_choices.call_deferred()

## Launch pass (2026-11-12): four or five cards (trim, main, other, support, salvage) were cut
## at the row's right edge on phones. Give the card row the width its cards need, up to about
## two thirds of the tray; the inspector takes the rest. Wider rows still scroll.
func fit_choices() -> void:
	if not is_inside_tree(): return
	var offers: HBoxContainer = %Offers
	var choices := offers.get_parent() as Control
	var bench := choices.get_parent() as Control
	var count: int = offers.get_child_count()
	if count == 0 or bench.size.x <= 0.0: return
	var card := offers.get_child(0) as Control
	var need: float = count * card.custom_minimum_size.x + (count - 1) * offers.get_theme_constant("separation") + 4.0
	var available: float = bench.size.x - 2.0 * bench.get_theme_constant("separation") - 4.0
	var rest: float = maxf(available - need, available * 0.34)
	choices.size_flags_stretch_ratio = clampf((available - rest) / rest * 1.05, 1.0, 2.1)

## Short screens (2026-11-14): at 844x390 the bottom action row (보류·대신 N Cr·…·받기) was cut
## off. Under 440 the margins and gaps tighten, the location line goes and the title shrinks.
func fit_height() -> void:
	if not is_inside_tree() or size.y <= 0.0: return
	var short := size.y < 440.0
	var layout := $Layout as MarginContainer
	for side in ["top", "bottom"]: layout.add_theme_constant_override("margin_" + side, 8 if short else 25)
	$Layout/Stack.add_theme_constant_override("separation", 4 if short else 10)
	%Location.visible = not short
	%Title.add_theme_font_size_override("font_size", 32 if short else 48)
	$Layout/Stack/Tray/Content.add_theme_constant_override("separation", 6 if short else 10)
	($Layout/Stack/Tray/Content/Bench as Control).custom_minimum_size.y = 136 if short else 160
	for card in %Offers.get_children() + [prototype_card]: fit_card(card, short)

## Card children are placed by offsets inside the 148 card; the short card lifts them by 18.
func fit_card(card: Control, short: bool) -> void:
	if not is_instance_valid(card): return
	card.custom_minimum_size.y = 128 if short else 148
	var lift := 18.0 if short else 0.0
	(card.get_node("Glyph") as Control).offset_bottom = 88.0 - lift
	(card.get_node("Caption") as Control).offset_top = 90.0 - lift
	(card.get_node("Meta") as Control).offset_top = 116.0 - lift

func is_salvage(id: String) -> bool:
	var salvage := run.salvage_card()
	return not salvage.is_empty() and str(salvage.id) == id

## Short stat names for the 128px cards; the inspector shows the full line.
const CARD_LABELS := {"다음 공격": "증폭", "고열 공격": "고열 증폭", "경직 기간": "경직", "행동당 화상": "화상", "화상 옮김": "화상 옮김", "화상 폭발": "폭발"}

func title_for(id: String) -> String:
	if id == TRIM: return "탄 1장 빼기"
	return str(Data.part_spec(id, run.model.s).name) if Data.PARTS.has(id) else str(Data.AMMO[id].name)

func ammo_stats(id: String) -> String:
	if not Data.AMMO.has(id): return ""
	var stat := Data.primary_stat(id, run.model.s)
	if str(Data.AMMO[id].effect) == "cool": return "%s %s" % [stat.label, stat.value]
	return "%s %s   ·   열 %s" % [stat.label, stat.value, Data.heat_label(id, run.model.s)]

func card_readout(id: String) -> String:
	if id == TRIM: return "덱 정리"
	if Data.PARTS.has(id):
		var show_grade := (run.boss_loot() and Data.collectible_drives(run.model.s)) or id == run.opening_part_offer() or Data.PartsV3.enabled(run.model.s)
		var name := Data.part_grade_name(id, run.model.s) if show_grade else str(preload("res://redesign/part_slots.gd").name_of(id))
		# The 128px card fits about 11 characters after the slot name; a growing value such as
		# "현재 +0 / 최대 +6" keeps only its current part (2026-11-14).
		var value := str(Data.part_spec(id, run.model.s).get("value", "")).get_slice(" · ", 0).get_slice(" / ", 0).trim_prefix("현재 ")
		if preload("res://redesign/ui/part_grade_style.gd").printed_active(): return value
		# "약실 · 타격마다…" (text review 2026-11-15): drop the slot before cutting the value.
		if (name + " · " + value).length() <= 13 or value.is_empty(): return name + (" · " + value if not value.is_empty() else "")
		return value if value.length() <= 11 else name
	var stat := Data.primary_stat(id, run.model.s)
	if str(Data.AMMO[id].effect) == "cool": return "%s %s" % [CARD_LABELS.get(str(stat.label), stat.label), stat.value]
	return "%s %s · 열%s" % [CARD_LABELS.get(str(stat.label), stat.label), stat.value, Data.heat_label(id, run.model.s)]

func _card_right_click(event: InputEvent, card: Control, id: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT): return
	card.accept_event()
	if choosing_outgoing or not has_method("open_details"): return
	pick(id)
	call("open_details")

func pick(id: String) -> void:
	if choosing_outgoing:
		outgoing = id
	else:
		selected = id
	refresh()

func refresh() -> void:
	var state: Dictionary = run.model.s
	var is_part := Data.PARTS.has(selected)
	var opening := run.engine_reward()
	var core := is_part and Data.is_core_part(selected, state)
	var opening_title := "첫 파츠 · 1/2" if is_part and not core else "성장 코어 · 1/2"
	var package := run.first_ammo_reward() and Focus.enabled(run.s)
	var has_room := not selected.is_empty() and run.can_acquire_ammo(selected)
	var basic_swap := refine_target()
	var bag := "탄약 %d / %d" % [state.deck.size(), run.model.deck_limit()]
	var mixed := not choosing_outgoing and cards.keys().any(func(id): return Data.PARTS.has(id) != is_part)
	%Section.text = "뺄 탄환" if trimming else "뺄 장착 파츠" if swapping_part else "내보낼 탄환" if choosing_outgoing else opening_title if opening else ("주력 탄 묶음 · %d가지" % cards.size() if run.model.GrowthV2.enabled(state) else "주력 탄 묶음 · 2/2") if package else "전투 보상 · 1개 선택" if mixed else "받을 파츠" if is_part else "받을 탄환"
	%Count.text = "장착대 %d / %d" % [run.equipped_parts().size(), Campaign.MAX_EQUIPPED_PARTS] if is_part else bag
	%Credits.text = "대신 %d Cr" % run.credit_reward()
	%Credits.visible = not choosing_outgoing
	%Pages.visible = choosing_outgoing and exchange_choices().size() > EXCHANGE_PAGE_SIZE
	%Skip.show()
	%Skip.text = "후보로 돌아가기" if choosing_outgoing else "보류"
	for id in cards:
		cards[id].set_pressed_no_signal(id == (outgoing if choosing_outgoing else selected))
	%Item.text = title_for(selected) if not selected.is_empty() else "받을 물건 없음"
	# 2026-11-14 button roles: 이 탄으로 교체 / 이 탄 빼기 gain or spend here, like 받기.
	%Confirm.theme = null
	%Confirm.theme_type_variation = &"Claim"
	%Confirm.disabled = selected.is_empty()
	%Fit.text = ""
	%Gain.text = ""
	%Cost.text = ""
	%Status.text = ""
	%Exchange.visible = choosing_outgoing
	%Item.visible = not choosing_outgoing
	%Gain.visible = not choosing_outgoing
	if choosing_outgoing:
		var incoming_count: int = state.deck.count(selected)
		var outgoing_count: int = state.deck.count(outgoing)
		%IncomingName.text = title_for(selected)
		%IncomingStats.text = ammo_stats(selected)
		%IncomingCount.text = "%d → %d장" % [incoming_count, incoming_count + 1]
		%OutgoingName.text = "선택 대기" if outgoing.is_empty() else title_for(outgoing)
		%OutgoingStats.text = "" if outgoing.is_empty() else ammo_stats(outgoing)
		%OutgoingCount.text = "" if outgoing.is_empty() else "%d → %d장" % [outgoing_count, outgoing_count - 1]
		%Confirm.disabled = outgoing.is_empty()
		%Confirm.text = "이 탄으로 교체"
		%Status.text = "탄약 수 그대로"
		%Exchange.get_node("Incoming/Direction").text = "보상" if trimming else "받을 탄"
		%Exchange.get_node("Outgoing/Direction").text = "뺄 파츠" if swapping_part else "내보낼 탄"
		if swapping_part:
			%IncomingStats.text = part_grade_line(selected)
			%IncomingCount.text = "장착"
			%OutgoingStats.text = "" if outgoing.is_empty() else part_grade_line(outgoing)
			%OutgoingCount.text = "" if outgoing.is_empty() else "보관함으로"
			%Exchange.get_node("Incoming/Direction").text = "받을 파츠"
			%Confirm.text = "이 파츠와 교체"
			%Status.text = "장착대 %d / %d 그대로" % [run.equipped_parts().size(), Campaign.MAX_EQUIPPED_PARTS]
		if trimming:
			%IncomingName.text = "덱 정리"
			%IncomingStats.text = "탄 1장을 덱에서 뺍니다"
			%IncomingCount.text = "탄약 %d → %d장" % [state.deck.size(), state.deck.size() - 1]
			%Confirm.text = "이 탄 빼기"
			%Status.text = "최소 %d장까지" % run.minimum_deck()
	elif is_part:
		var spec := Data.part_spec(selected, state)
		# Words kept whole when the inspector wraps ("곱해" / "짐", text review 2026-11-15).
		var readable := preload("res://redesign/ui_readability.gd")
		%Gain.text = readable.keep_words(PartChoice.effect(selected, state))
		%Cost.text = readable.keep_words(str(spec.get("downside", "")))
		%Fit.text = readable.keep_words(BuildGuide.connection(selected, state))
		var main := Focus.main_round(state)
		if selected == Focus.NEW_PART and not main.is_empty():
			%Fit.text = "현재 주력 · %s %d장" % [title_for(main), PartChoice.family_count(state, Data.source_id(main))]
		var note := run.reward_note(selected)
		if not note.is_empty(): %Fit.text = readable.keep_words(note)
		%Status.text = "획득 시 장착" if run.can_equip_reward(selected) else "획득 후 보관"
		%Confirm.text = "코어 받기" if opening and core else "파츠 받기"
		if not run.reward_part_exchange_options(selected).is_empty():
			# Every slot is full: the main key swaps one mounted part out (it goes to storage).
			%Status.text = "장착대 가득 · 1개와 교체"
			%Confirm.text = "교체할 파츠 고르기"
	elif selected == TRIM:
		%Gain.text = "보유 탄 1장을 덱에서 뺍니다"
		%Fit.text = "일반탄부터 · 덱 최소 %d장" % run.minimum_deck()
		%Status.text = "탄약 %d → %d장" % [state.deck.size(), state.deck.size() - 1]
		%Confirm.text = "뺄 탄 고르기"
	elif not selected.is_empty():
		%Gain.text = preload("res://redesign/ui_readability.gd").keep_words(run.opening_ammo_package_text(selected)) if package else ammo_stats(selected)
		%Fit.text = (run.package_trade_text(3) if run.has_method("package_trade_text") else "일반탄 3장 교체") if package else Focus.offer_label(state, selected)
		var salvage := run.salvage_card()
		if not salvage.is_empty() and str(salvage.id) == selected: %Fit.text = "회수 · 마지막으로 쓰러뜨린 %s" % salvage.name
		if Data.AMMO.has(selected) and bool(Data.AMMO[selected].get("rare", false)): %Fit.text = "희귀 · 보스·정예 보상에만 나옴 · 성장·숙련 없음"
		if package:
			var note := run.reward_note(selected)
			if not note.is_empty(): %Fit.text += "\n" + preload("res://redesign/ui_readability.gd").keep_words(note)
		else:
			%Cost.text = "\n".join(Tags.ammo_connections(state, selected))
		%Status.text = "" if package else "1장 추가" if has_room else ("특수탄 %d/%d 가득 · 1장과 교체" % [run.model.special_count(), run.special_capacity()] if run.has_method("special_pile_full") and run.special_pile_full(selected) else "탄약 가득 참")
		%Confirm.text = "묶음 받기" if package else "탄환 받기" if has_room else "교체할 탄 고르기"
		%Confirm.disabled = run.deck_with_opening_package(selected).is_empty() if package else not has_room and exchange_choices().is_empty()
		if not package and not basic_swap.is_empty():
			# The detail panel carries the swap; the narrow status beside the buttons stays empty at 844.
			%Status.text = ""
			var swap_note := "%s(%s) 1장과 바꿈 · 탄약 수 그대로" % [title_for(basic_swap), ammo_stats(basic_swap).get_slice("   ·   ", 0)]
			%Fit.text = swap_note if %Fit.text.is_empty() else %Fit.text + "\n" + swap_note
			%Confirm.text = "일반탄과 교체"
			%Confirm.disabled = false
	%Cost.visible = not %Cost.text.is_empty()
	%Fit.visible = not %Fit.text.is_empty()

## The 일반탄 the main button would swap out (empty: plain add / exchange as before).
func refine_target() -> String:
	if choosing_outgoing or selected.is_empty() or selected == TRIM or Data.PARTS.has(selected): return ""
	if run.first_ammo_reward() and Focus.enabled(run.s): return ""
	return run.basic_swap_target(selected) if run.has_method("basic_swap_target") else ""

## An 에픽 card on a 파츠 등급 v3 run (the reveal and the 에픽 발견 banner).
func is_epic(id: String) -> bool:
	return Data.PARTS.has(id) and Data.PartsV3.enabled(run.model.s) and Data.part_grade(id, run.model.s) == Data.PartsV3.EPIC

func exchange_choices() -> Array:
	if trimming: return run.trim_reward_options()
	if swapping_part: return run.reward_part_exchange_options(selected)
	return run.replaceable_ammo().filter(func(id): return run.can_acquire_ammo(selected, id))

func change_exchange_page(delta: int) -> void:
	var candidates := exchange_choices()
	var pages := maxi(1, ceili(float(candidates.size()) / EXCHANGE_PAGE_SIZE))
	exchange_page = clampi(exchange_page + delta, 0, pages - 1)
	var start := exchange_page * EXCHANGE_PAGE_SIZE
	rebuild_cards(candidates.slice(start, start + EXCHANGE_PAGE_SIZE))
	%Page.text = "%d / %d" % [exchange_page + 1, pages]
	%PrevPage.disabled = exchange_page == 0
	%NextPage.disabled = exchange_page == pages - 1
	refresh()
	if not cards.is_empty():
		var first: Button = cards.values()[0]
		first.grab_focus()

func cancel_exchange() -> void:
	choosing_outgoing = false
	trimming = false
	swapping_part = false
	outgoing = ""
	rebuild_cards(with_trim(reward_cards()))
	refresh()
	if cards.has(selected):
		cards[selected].grab_focus()

func skip() -> void:
	if choosing_outgoing:
		cancel_exchange()
	else:
		claim("skip")

func confirm() -> void:
	if choosing_outgoing:
		if not outgoing.is_empty():
			claim("trim" if trimming else selected, outgoing)
	elif selected == TRIM:
		open_trim()
	elif Data.PARTS.has(selected) and not run.reward_part_exchange_options(selected).is_empty():
		open_part_exchange()
	elif not refine_target().is_empty():
		claim(selected, refine_target())
	elif Data.PARTS.has(selected) or (run.first_ammo_reward() and Focus.enabled(run.s)) or run.can_acquire_ammo(selected):
		claim(selected)
	elif not selected.is_empty():
		open_exchange()

func open_trim() -> void:
	if not run.can_trim_reward(): return
	trimming = true
	choosing_outgoing = true
	outgoing = ""
	exchange_page = 0
	change_exchange_page(0)

func open_exchange() -> void:
	choosing_outgoing = true
	swapping_part = false
	exchange_page = 0
	change_exchange_page(0)

func open_part_exchange() -> void:
	choosing_outgoing = true
	swapping_part = true
	trimming = false
	outgoing = ""
	exchange_page = 0
	change_exchange_page(0)

## "희귀 · 약실" on a v3 run, the slot name otherwise.
func part_grade_line(id: String) -> String:
	var state: Dictionary = run.model.s
	return Data.part_grade_name(id, state) if Data.PartsV3.enabled(state) else str(preload("res://redesign/part_slots.gd").name_of(id))

func claim(_id: String, _removed: String = "") -> void:
	pass
