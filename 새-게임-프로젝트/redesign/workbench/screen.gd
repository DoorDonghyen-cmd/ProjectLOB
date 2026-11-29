extends Control
## Approved workbench composition, bound to the existing campaign commands.
const Ammo = preload("res://redesign/content.gd")
const Campaign = preload("res://redesign/campaign.gd")
const Comparison = preload("res://redesign/ammo_comparison.gd")
const Readability = preload("res://redesign/readability.gd")
const Actors = preload("res://redesign/service_actor_catalog.gd")
const Item = preload("res://redesign/workbench/item.tscn")
const Candidate = preload("res://redesign/workbench/candidate.tscn")
const Upgrade = preload("res://redesign/ammo_upgrade.gd")
const DarkPrimary = preload("res://redesign/ui/dark_primary.tres")
const BASE_MODES := {0:"탄종 교체", 1:"탄환 강화", 3:"덱 정리", 4:"가방 확장"}
## Place roles (map version 5, docs/direction/place-roles.md): 5 파츠 개조 and 6 구동 성장 join.
var MODES: Dictionary = BASE_MODES.duplicate()
const SHORT_TABS := {0:"교체", 1:"강화", 3:"정리", 4:"가방", 5:"개조", 6:"성장"}
var selected_part := ""
var host
var presenter
var campaign
var mode := 1
var selected := ""
var incoming := ""
var upgrade_open := false
var offers: Array = []
var proposal: Dictionary = {}
var committing := false
@onready var content: VBoxContainer = $Inspector/Inset/BodyScroll/Content
@onready var slots: HBoxContainer = $Inventory/Inset/Rows/InventoryScroll/Slots
@onready var candidates: HBoxContainer = $Options/Candidates/CandidateScroll/Slots

func _feedback_transaction(event: Dictionary, effects) -> void:
	if str(event.command) in ["equip","replace_part"]:
		effects.pulse($Header/Menu,"installed")
		return
	if str(event.command) not in ["resolve","tune","shop_refine","shop_compress"]:return
	effects.pulse($Header/Budget,"complete")
	effects.pulse($Inspector,"complete")
	var added:Array=effects.added_ids(event.before.deck,event.after.deck)
	for item in slots.get_children():
		if added.has(item.get_meta("ammo")):effects.pulse(item,"upgraded")

## Short screens (2026-11-14): at 844x390 the fixed 540 layout pushed the owned-round row below
## the screen, so no round could be chosen. Under 500 the header, tabs and inspector tighten and
## the inspector ends above the owned-round row; taller screens keep the authored layout.
func fit_height() -> void:
	if size.y <= 0.0: return
	var short := size.y < 500.0
	$Header.offset_top = 6.0 if short else 12.0
	$Header.offset_bottom = 50.0 if short else 56.0
	$Tabs.offset_top = 54.0 if short else 68.0
	$Tabs.offset_bottom = 98.0 if short else 112.0
	$TopShade.offset_bottom = 102.0 if short else 118.0
	$Inventory.offset_top = -136.0 if short else -152.0
	var top := 104.0 if short else 128.0
	# Short: the inspector starts under the header, beside the tabs, so the comparison rows fit.
	# Six tabs on map version 5 (place roles, 2026-11-19): on short screens the row ends before the
	# inspector and the tabs share that width, at the 16px grid.
	var tab_count := maxi(1, $Tabs.get_children().filter(func(tab): return tab.visible).size())
	$Tabs.offset_right = -346.0 if short else -24.0
	var tab_room: float = size.x - 24.0 + $Tabs.offset_right
	var gap := float($Tabs.get_theme_constant("separation"))
	var tab_width := clampf(floorf((tab_room - gap * (tab_count - 1)) / tab_count), 56.0, 100.0 if short else 116.0)
	# The full names do not fit six across beside the inspector; the inspector title keeps them.
	var compact_tabs := short and tab_count > 4
	for tab in $Tabs.get_children():
		var button := tab as Button
		var index := int(str(button.name).trim_prefix("Tab"))
		button.custom_minimum_size.x = tab_width
		button.text = SHORT_TABS.get(index, button.text) if compact_tabs else str(MODES.get(index, button.text))
	$Inspector.offset_left = -330.0 if short else -360.0
	$Inspector.offset_top = 54.0 if short else top
	# The row grows upward to its content (grow_vertical begin), so measure it. Tall screens keep
	# the authored 384; shorter ones end the inspector above the row.
	var row_top := size.y - maxf(absf($Inventory.offset_top), $Inventory.get_combined_minimum_size().y)
	$Inspector.offset_bottom = minf(384.0, row_top - 6.0)
	$Options.offset_top = top
	$Options.offset_bottom = minf(top + 128.0, row_top - 6.0)

func configure(screen, owner) -> void:
	host = screen
	presenter = owner
	if not resized.is_connected(fit_height): resized.connect(fit_height)
	if not $Inventory.resized.is_connected(fit_height): $Inventory.resized.connect(fit_height)
	fit_height.call_deferred()
	campaign = host.campaign
	$Room/Actor.profile = Actors.resolve(str(campaign.model.s.get("outfit", "work")), "workshop").profile
	offers = campaign.workshop_ammo_options()
	for child in slots.get_children():
		slots.remove_child(child)
		child.queue_free()
	var counts: Dictionary = {}
	for id in campaign.model.s.deck: counts[id] = int(counts.get(id, 0)) + 1
	for id in counts:
		var item := _item(str(id), int(counts[id]), slots, "Owned_")
		item.pressed.connect(_select.bind(str(id)))
	for id in offers:
		var item := _item(str(id), 1, candidates, "Candidate_")
		item.pressed.connect(_receive.bind(str(id)))
	_place_role_tabs()
	for i in MODES: get_node("Tabs/Tab%d" % i).pressed.connect(_mode.bind(i))
	$Header/Exit.pressed.connect(_leave)
	$Header/Menu.pressed.connect(func(): $UtilityMenu.visible = not $UtilityMenu.visible)
	$UtilityMenu/Actions/CloseMenu.pressed.connect(func(): $UtilityMenu.hide())
	for entry in [["Build", presenter.deck], ["Archive", presenter.archive], ["Settings", host._settings], ["ReturnTitle", host._to_menu]]:
		get_node("UtilityMenu/Actions/" + str(entry[0])).pressed.connect(_utility.bind(entry[1]))
	$Inspector/Inset/Actions/Apply.pressed.connect(_apply)
	$Inspector/Inset/Actions/Cancel.pressed.connect(_cancel)
	for dialog in $UpgradeLayer.get_children():
		dialog.closed.connect(_upgrade_closed)
		dialog.selection_changed.connect(_upgrade_selected)
	var memory: Dictionary = presenter.workbench_memory
	if memory.get("owner") == campaign and memory.get("node") == campaign.s.node:
		mode = int(memory.get("mode", 1))
		if not MODES.has(mode): mode = 1
		upgrade_open = bool(memory.get("upgrade_open", false)) and not _done()
		selected = str(memory.get("selected", ""))
		incoming = str(memory.get("incoming", ""))
		if not campaign.model.s.deck.has(selected): selected = ""
		if not offers.has(incoming): incoming = ""
		_refresh()
	else: _mode(mode)
	if upgrade_open: _open_upgrade.call_deferred()

## 파츠 개조 / 구동 성장 tabs and the part list, for runs on map version 5.
func _place_role_tabs() -> void:
	MODES = BASE_MODES.duplicate()
	if not campaign.place_roles(): return
	MODES[5] = "파츠 개조"
	# 파츠 등급 v3: a drive's ★ is one of the 파츠 개조 choices, so 구동 성장 has no tab.
	var v3: bool = Ammo.PartsV3.enabled(campaign.model.s)
	if not v3: MODES[6] = "구동 성장"
	elif has_node("Tabs/Tab6"): $Tabs/Tab6.queue_free()
	# 파츠 등급 v3 공방 (2026-11-20): only 탄환 강화 and 파츠 개조; the other tabs stay hidden.
	if v3:
		for i in [0, 3, 4]:
			MODES.erase(i)
			get_node("Tabs/Tab%d" % i).hide()
	for i in ([5] if v3 else [5, 6]):
		if not has_node("Tabs/Tab%d" % i):
			var tab: Button = $Tabs/Tab4.duplicate()
			tab.name = "Tab%d" % i
			tab.show()  # Tab4 (가방) may already be hidden on a v3 공방
			tab.text = MODES[i]
			$Tabs.add_child(tab)
	var box: VBoxContainer = $Options.get_node_or_null("PartChoices")
	if box == null:
		box = VBoxContainer.new()
		box.name = "PartChoices"
		box.add_theme_constant_override("separation", 6)
		$Options.add_child(box)
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for id in campaign.workshop_part_options():
		var choice := Button.new()
		choice.name = "Part_" + str(id)
		choice.text = str(Ammo.PARTS[id].name)
		if v3:
			choice.text += "  ★%d/%d" % [Ammo.PartsV3.stars(campaign.model.s, str(id)), Ammo.PartsV3.star_limit(campaign.model.s, str(id))]
			var grade := Ammo.part_grade(str(id), campaign.model.s)
			choice.add_theme_color_override("font_color", preload("res://redesign/ui/part_grade_style.gd").color(grade).lightened(0.25))
			preload("res://redesign/ui/part_grade_style.gd").attach(choice, grade)
		choice.toggle_mode = true
		choice.custom_minimum_size = Vector2(0, 40)
		choice.pressed.connect(func():
			selected_part = str(id)
			_refresh())
		box.add_child(choice)
	if selected_part.is_empty() and not campaign.workshop_part_options().is_empty(): selected_part = str(campaign.workshop_part_options()[0])

func _utility(callback: Callable) -> void:
	$UtilityMenu.hide()
	callback.call()

func _input(event: InputEvent) -> void:
	if $UtilityMenu.visible and event.is_action_pressed("ui_cancel"):
		$UtilityMenu.hide()
		get_viewport().set_input_as_handled()

func _item(id: String, count: int, parent: Node, prefix: String) -> Button:
	var item: Button = (Candidate if prefix == "Candidate_" else Item).instantiate()
	item.name = prefix + id
	parent.add_child(item)
	item.set_meta("ammo", id)
	item.get_node("Content/Icon").item_id = id
	item.get_node("Content/Name").text = Ammo.AMMO[id].name
	item.get_node("Content/Count").text = "%s · ×%d" % [Comparison.power(id, campaign.model.s), count]
	if Ammo.Growth.level(id, Ammo.AMMO) > 0: item.get_node("Content/Count").text += " · %d/%d" % [Ammo.Growth.level(id, Ammo.AMMO), Ammo.Growth.limit(id, Ammo.AMMO)]
	item.tooltip_text = "%s\n%s\n발열 %s · 탄창 %d칸" % [Ammo.AMMO[id].name, Readability.description(id, campaign.model.s), Ammo.heat_label(id, campaign.model.s), Ammo.slot_cost(id)]
	return item

func _mode(index: int) -> void:
	mode = index if MODES.has(index) else 1
	if not offers.has(incoming): incoming = str(offers[0]) if not offers.is_empty() else ""
	if not campaign.model.s.deck.has(selected): selected = ""
	# Prefer a usable owned round; every owned round remains inspectable.
	var available := _available_sources()
	if not available.is_empty() and not available.has(selected): selected = str(available[0])
	if selected.is_empty() and not campaign.model.s.deck.is_empty(): selected = str(campaign.model.s.deck[0])
	_refresh()

## Done when no work is left this visit; after the free work a version-5 공방 sells extra works.
func _done() -> bool:
	return not campaign.workshop_open()

func _available_sources() -> Array:
	if _done(): return []
	match mode:
		0: return campaign.replaceable_ammo().filter(func(id): return campaign.can_acquire_ammo(incoming, str(id)))
		1: return campaign.growable_ammo_ids() if Ammo.Growth.enabled(campaign.model.s) else campaign.compressible_ids()
		3: return campaign.model.s.deck if campaign.model.s.deck.size() > campaign.minimum_deck() else []
	return []

func _select(id: String) -> void:
	selected = id
	_refresh()

func _receive(id: String) -> void:
	incoming = id
	_refresh()

func _cancel() -> void:
	selected = ""
	incoming = ""
	selected_part = ""
	_refresh()

func _preview(source: String) -> Dictionary:
	var result := {"valid":false, "reason":"탄환을 선택하세요.", "target":source, "command":"resolve", "value":"", "extra":source, "replacement":""}
	if _done():
		result.reason = "이번 정비를 마쳤습니다."
		return result
	if not mode in [4, 5, 6] and not campaign.model.s.deck.has(source): return result
	if mode == 1:
		result.merge(Upgrade.inspect(campaign, source), true)
		result.value = "grow_ammo" if Ammo.Growth.enabled(campaign.model.s) else "compress"
		return result
	# Data-only sandbox: public domain commands, no disk I/O and no live references.
	var sandbox = Campaign.new()
	sandbox.s = campaign.s.duplicate(true)
	sandbox.model.s = campaign.model.s.duplicate(true)
	sandbox.profile = campaign.profile.duplicate(true)
	# The preview judges the work itself; a shortfall of credits is reported apart (_refresh).
	sandbox.s.credits = maxi(int(sandbox.s.credits), campaign.workshop_work_price())
	if mode == 5: sandbox.s.credits = maxi(int(sandbox.s.credits), campaign.workshop_part_price(selected_part))
	match mode:
		0:
			result.value = "refit"
			result.extra = incoming
			result.replacement = source
			result.target = incoming
			result.reason = "받을 탄과 내보낼 탄을 각각 선택하세요."
			if not incoming.is_empty() and source == incoming: result.reason = "서로 다른 탄환을 선택하세요."
			elif not campaign.replaceable_ammo().has(source): result.reason = "이 탄환은 교체할 수 없습니다."
			result.valid = sandbox.resolve("refit", incoming, source)
		3:
			result.value = "remove"
			result.reason = "최소 보유 %d발을 유지해야 합니다." % campaign.minimum_deck()
			result.valid = sandbox.resolve("remove", source)
		4:
			result.value = "bag"
			result.extra = ""
			result.reason = campaign.bag_growth_hint()
			result.valid = sandbox.resolve("bag")
		5:
			result.value = "part_tune"
			result.extra = selected_part
			result.target = selected_part
			result.reason = "개조할 수 있는 장착 파츠가 없습니다." if campaign.workshop_part_options().is_empty() else "개조할 파츠를 고르세요."
			if campaign.workshop_part_used(): result.reason = "이번 공방에서 파츠를 개조했습니다."
			result.valid = not selected_part.is_empty() and sandbox.resolve("part_tune", selected_part)
		6:
			result.value = "drive"
			result.extra = ""
			result.reason = "키울 구동핵이 없거나 이미 최고 단계입니다."
			result.valid = sandbox.resolve("drive")
	if result.valid:
		result.after = sandbox.model.s
		result.limit = sandbox.model.deck_limit()
	return result

func _refresh() -> void:
	if campaign == null: return
	var done: bool = _done()
	var extra: bool = campaign.workshop_extra_open()
	var price: int = campaign.ammo_growth_price(selected) if mode == 1 and Ammo.Growth.enabled(campaign.model.s) else campaign.workshop_work_price()
	if mode == 5: price = campaign.workshop_part_price(selected_part)
	var short: bool = not done and int(campaign.s.credits) < price
	presenter.workbench_memory = {"owner":campaign, "node":campaign.s.node, "mode":mode, "upgrade_open":upgrade_open, "selected":selected, "incoming":incoming}
	for i in MODES:
		var tab: Button = get_node("Tabs/Tab%d" % i)
		tab.set_pressed_no_signal(i == mode)
		tab.disabled = done
	for item in slots.get_children():
		item.set_pressed_no_signal(item.get_meta("ammo") == selected and not mode in [4, 5, 6] and not done)
		item.disabled = done or mode in [4, 5, 6]
	for item in candidates.get_children(): item.set_pressed_no_signal(item.get_meta("ammo") == incoming)
	$Options/Candidates.visible = mode == 0 and not done
	var part_box: Node = $Options.get_node_or_null("PartChoices")
	if part_box != null:
		part_box.visible = mode == 5 and not done
		for choice in part_box.get_children(): choice.set_pressed_no_signal(str(choice.name).trim_prefix("Part_") == selected_part)
	$Header/Budget.text = ("정비 완료" if done else campaign.workshop_cost_text()) + "   보유 %d Cr" % campaign.s.credits
	if mode == 1 and Ammo.Growth.enabled(campaign.model.s) and not done: $Header/Budget.text = "강화 %d Cr   보유 %d Cr" % [price, campaign.s.credits]
	if mode == 5 and not done and not selected_part.is_empty() and not campaign.workshop_part_used(): $Header/Budget.text = "개조 %d Cr   보유 %d Cr" % [price, campaign.s.credits]
	$Header/Exit.text = "나가기" if done or extra else "작업 없이 나가기"
	$Inventory/Inset/Rows/Title.text = ("내보낼 탄 · " if mode == 0 and not done else "") + "보유 탄약 %d / %d" % [campaign.model.s.deck.size(), campaign.model.deck_limit()]
	content.get_node("Title").text = "정비 완료" if done else MODES[mode]
	content.get_node("Name").text = str(Ammo.AMMO.get(selected, {}).get("name", ""))
	content.get_node("Name").visible = mode != 4 and not done and not selected.is_empty()
	if mode == 5:
		content.get_node("Name").text = str(Ammo.PARTS.get(selected_part, {}).get("name", ""))
		content.get_node("Name").visible = not done and not selected_part.is_empty()
	elif mode == 6:
		var drive_id := Ammo.tunable_drive(campaign.model.s)
		content.get_node("Name").text = str(Ammo.PARTS.get(drive_id, {}).get("name", ""))
		content.get_node("Name").visible = not done and not drive_id.is_empty()
	proposal = _preview(selected)
	var pairs: Array = []
	var detail := ""
	var n: int = campaign.model.s.deck.size()
	var action: String = {0:"탄종 교체",1:"강화하기",3:"1발 제거",4:"가방 확장",5:"파츠 개조",6:"구동 성장"}[mode]
	if done:
		detail = str(campaign.s.message)
		action = "지도로 나가기"
	elif proposal.valid:
		var target := str(proposal.target)
		match mode:
			0, 1:
				var a: Dictionary = Ammo.primary_stat(selected, campaign.model.s)
				var b: Dictionary = Ammo.primary_stat(target, campaign.model.s)
				var recipe := "2발 → 1발" if mode == 1 else "1발 → 1발"
				pairs = [["작업", recipe], [a.label, "%s → %s" % [a.value, b.value] if a.label == b.label else str(a.value) + " → " + str(b.label) + " " + str(b.value)], ["발열", Ammo.heat_label(selected, campaign.model.s) + " → " + Ammo.heat_label(target, campaign.model.s)], ["보유 탄약", "%d → %d발" % [n, proposal.after.deck.size()]]]
				detail = ("받을 탄: %s\n" % Ammo.AMMO[target].name if mode == 0 else "") + _round_rules(selected, target)
				detail = detail.strip_edges()
			3:
				pairs = [["제거", "1발"], ["보유 수량", "%d → %d발" % [campaign.model.s.deck.count(selected), proposal.after.deck.count(selected)]], ["보유 탄약", "%d → %d발" % [n, n-1]], ["최소 보유", "%d발" % campaign.minimum_deck()]]
			4:
				pairs = [["탄약 상한", "%d → %d발" % [campaign.model.deck_limit(), proposal.limit]], ["보유 탄약", "%d발 그대로" % n]]
			5:
				if Ammo.PartsV3.enabled(campaign.model.s):
					pairs = [["파츠", str(Ammo.PARTS[selected_part].name)], ["등급", Ammo.part_grade_name(selected_part, campaign.model.s)], ["개조", Ammo.PartsV3.star_text(campaign.model.s, selected_part)]]
					detail = "장착한 파츠를 ★ 한 단계 키웁니다. 일반·희귀는 ★1, 에픽은 ★2까지."
					if Ammo.Growth.enabled(campaign.model.s): detail = "파츠 개조는 공방마다 1회. 나머지 작업으로 탄환을 강화할 수 있습니다."
				else:
					pairs = [["파츠", str(Ammo.PARTS[selected_part].name)], ["개조", str(Campaign.Model.PartTuning.SHOP_UPGRADES[selected_part])]]
					detail = "장착한 파츠의 효과를 한 단계 올립니다. 파츠마다 한 번."
			6:
				var level: int = campaign.drive_level()
				pairs = [["구동핵", str(Ammo.PARTS[Ammo.tunable_drive(campaign.model.s)].name)], ["단계", "%d → %d" % [level, int(proposal.after.engine.levels[Ammo.tunable_drive(campaign.model.s)])]]]
				detail = "구동핵 단계가 오르면 발동 효과가 커집니다."
	if not done and mode == 1 and proposal.valid:
		pairs = Upgrade.comparison(selected, str(proposal.target), campaign.model.s, n, proposal.after.deck.size()).map(func(row): return [row[0],str(row[1])+" → "+str(row[2])])
		detail = ("두 발을 한 발로 합칩니다. 사격 한 번에 두 발 몫이 나갑니다.\n" + _round_rules(selected, str(proposal.target)).strip_edges()).strip_edges()
		if Ammo.Growth.enabled(campaign.model.s): detail = "선택한 1발을 강화합니다.\n" + _round_rules(selected, str(proposal.target))
		detail = detail.strip_edges()
	for i in range(4):
		var key: Label = content.get_node("Stats/Key%d" % i)
		var value: Label = content.get_node("Stats/Value%d" % i)
		key.visible = i < pairs.size()
		value.visible = i < pairs.size()
		if i < pairs.size():
			key.text = str(pairs[i][0])
			value.text = str(pairs[i][1])
	# After a work, the last result stays above the next choice.
	if extra and not str(campaign.s.message).is_empty():
		detail = ("방금: " + str(campaign.s.message) + ("\n\n" + detail if not detail.is_empty() else "")).strip_edges()
	content.get_node("Detail").text = detail
	content.get_node("Detail").visible = not detail.is_empty()
	content.get_node("Condition").text = proposal.reason
	content.get_node("Condition").visible = not done and not proposal.valid
	if proposal.valid and short:
		content.get_node("Condition").text = "크레딧이 부족합니다 · %d Cr 필요" % price
		content.get_node("Condition").visible = true
	if not host.save_error.is_empty():
		content.get_node("Condition").text = host.save_error
		content.get_node("Condition").visible = true
	var apply: Button = $Inspector/Inset/Actions/Apply
	if done: preload("res://redesign/ui/button_roles.gd").flow(apply)
	else: preload("res://redesign/ui/button_roles.gd").use(apply)
	apply.text = action + (" · %d Cr" % price if not done and price > 0 else "")
	# Short screens clip the inspector's condition line, so the button names the shortfall too.
	if short and (proposal.valid or mode == 1): apply.text = "크레딧 부족 · %d Cr" % price
	apply.disabled = not done and (not proposal.valid or short)
	if mode == 5 and campaign.workshop_part_used(): apply.text = "이번 공방 개조 완료"
	if mode == 1 and not done:
		apply.disabled = selected.is_empty() or short
		if Ammo.Growth.enabled(campaign.model.s):
			# Even an unaffordable/maxed round can be inspected; only Confirm spends.
			apply.disabled = selected.is_empty()
			if short and proposal.valid: apply.text = "강화 비교 · %d Cr" % price
			if not proposal.valid:
				apply.text = "탄환 선택" if selected.is_empty() else "강화 정보"
				$Header/Budget.text = "보유 %d Cr" % campaign.s.credits
	$Inspector/Inset/Actions/Cancel.visible = not done and not mode in [4, 6]
	$Inspector/Inset/Actions/Cancel.disabled = selected.is_empty() and incoming.is_empty() and selected_part.is_empty() and mode != 4
	$Inspector/Inset/BodyScroll.scroll_vertical = 0

func _round_rules(source: String, target: String) -> String:
	# The workbench shows the selected round's effect, not the whole combat manual.
	var text := "" if Ammo.source_id(target) == "basic" else Readability._description(target, campaign.model.s)
	if Ammo.slot_cost(source) != Ammo.slot_cost(target):
		text += "\n탄창 %d → %d칸" % [Ammo.slot_cost(source), Ammo.slot_cost(target)]
	if Ammo.source_id(target) == "basic" and Ammo.anchor(source) != Ammo.anchor(target):
		match Ammo.anchor(target):
			"first": text += "\n탄창 맨 앞에 장전됩니다."
			"last": text += "\n탄창 맨 뒤에 장전됩니다."
	return text

func _apply() -> void:
	if committing or host.busy: return
	if _done():
		_leave()
		return
	if mode == 1:
		if not selected.is_empty(): _open_upgrade()
		return
	proposal = _preview(selected)
	if not proposal.valid:
		_refresh()
		return
	committing = true
	host._campaign_action(str(proposal.command), proposal.value, str(proposal.extra), str(proposal.replacement))
	committing = false
	# A rejected stale command leaves the view alive; show the current restriction.
	if is_inside_tree(): _refresh()

func _leave() -> void:
	if committing or host.busy: return
	committing = true
	if not campaign.s.resolved: host._campaign_action("resolve", "skip")
	host._campaign_action("leave")
	committing = false

func _open_upgrade() -> void:
	if not is_inside_tree() or _done() or host.busy: return
	upgrade_open = true
	$UtilityMenu.hide()
	upgrade_dialog().open(campaign, selected, _commit_upgrade, $Inspector/Inset/Actions/Apply)
	_refresh()

func upgrade_dialog():
	var extent := get_viewport().get_visible_rect().size
	return $UpgradeLayer/SmallUpgrade if extent.x < 1008 or extent.y < 454 else $UpgradeLayer/Upgrade

func _upgrade_selected(id: String) -> void:
	selected = id
	_refresh()

func _upgrade_closed() -> void:
	upgrade_open = false
	if is_inside_tree(): _refresh()

func _commit_upgrade(id: String) -> bool:
	if committing or host.busy or not Upgrade.inspect(campaign, id).valid: return false
	committing = true
	upgrade_open = false
	presenter.workbench_memory.upgrade_open = false
	var accepted: bool = host._campaign_action("resolve", "grow_ammo" if Ammo.Growth.enabled(campaign.model.s) else "compress", id)
	committing = false
	return accepted
