extends "res://redesign/rewards/screen.gd"

const AmmoReadability = preload("res://redesign/readability.gd")
const Engines = preload("res://redesign/damage_engines.gd")
const PartFeedback = preload("res://redesign/part_feedback.gd")
const SpecialBelt = preload("res://redesign/ui/special_belt_view.gd")

var host
var committed := false

func configure(screen) -> void:
	host = screen
	run = host.campaign
	reveal_duration = 0.0 if str(host.preferences.data.motion) == "instant" else 0.26 * host.preferences.motion_scale()

func _ready() -> void:
	super._ready()
	%Trade.pressed.connect(trade)
	%RewardDetails.pressed.connect(open_details)
	%RewardRecord.pressed.connect(open_record)
	%RewardTools.pressed.connect(open_tools)
	present()
	# 에픽 발견 (2026-11-21): the rare chime once when the reward shows an 에픽.
	if cards.keys().any(func(id): return is_epic(str(id))) and host != null and "feedback" in host: host.feedback.play("equip_rare")

func refresh() -> void:
	super.refresh()
	var boss := run.boss_loot()
	var package := run.first_ammo_reward() and Focus.enabled(run.s)
	var payout := run.combat_credit_receipt()
	var cash_only := not payout.is_empty() and not package and run.opening_part_offer().is_empty()
	var inspecting := not choosing_outgoing and not selected.is_empty() and selected != TRIM
	%Credits.visible = not choosing_outgoing and not boss and payout.is_empty()
	%Trade.visible = inspecting and not package and run.can_acquire_ammo(selected) and not exchange_choices().is_empty()
	%Trade.text = "보유 탄과 교체"
	if inspecting and Data.PARTS.has(selected) and not run.reward_part_exchange_options(selected).is_empty():
		# 보상 교체 (2026-12-02): the main key picks a part to swap out; this one keeps the plain claim.
		%Trade.visible = true
		%Trade.text = "보관함에 두고 받기"
	%RewardDetails.visible = inspecting
	%RewardRecord.visible = not choosing_outgoing
	%RewardTools.visible = not choosing_outgoing
	if not choosing_outgoing and cards.keys().any(func(id): return is_epic(str(id))):
		%Section.text = "에픽 발견 · 1개 선택"
		%Section.add_theme_color_override("font_color", preload("res://redesign/ui/part_grade_style.gd").COLORS[2])
	else: %Section.remove_theme_color_override("font_color")
	if boss and not choosing_outgoing:
		%Skip.text = "관문으로" if int(run.s.region) != 4 else "정상으로"
	var receipts: PackedStringArray = []
	if boss:
		receipts.append("+%d Cr 수령" % run.boss_credits())
	elif run.s.get("encounter", {}).get("stage", "") == "cleared":
		receipts.append(str(run.s.message))
	if cash_only:
		%Section.text = "전투 정산"
		%Count.text = "보유 %d Cr" % int(run.s.credits)
		%Choices.hide()
		%Choices.get_parent().get_node("Division").hide()
		%Confirm.hide()
		%Skip.text = "지도로"
		%Item.text = "+%d Cr 수령" % int(payout.total)
		var reserve_note := "비상 보급 사용" if payout.emergency else "잔탄 %d/%d" % [payout.reserve, payout.initial_ammo]
		var lines: PackedStringArray = ["기본 +%d Cr" % int(payout.base), "탄약 절약 +%d Cr · %s" % [payout.efficiency, reserve_note]]
		if int(payout.intercept) > 0: lines.append("첫 요격 +%d Cr" % int(payout.intercept))
		if int(payout.route) > 0: lines.append("환기구 +%d Cr" % int(payout.route))
		%Gain.text = "\n".join(lines)
		%Fit.text = "보유 탄약 25%를 남길 때마다 +1 Cr · 최대 3 Cr"
		%Fit.show()
	elif not payout.is_empty():
		receipts.append("+%d Cr · 절약 +%d" % [payout.total, payout.efficiency])
		# 일반 전투 파츠 (ammo_v3 10): the settlement is paid; the part is the one choice.
		if not choosing_outgoing:
			%Section.text = "구역 파츠 · 1개 받기"
			%Skip.text = "파츠 없이 계속"
	if run.opening_supply_active():
		%Title.text = "첫 탄 보급"
		%Location.text = str(run.region_info().name)
		%Credits.hide()
		%Skip.hide()
		%Confirm.text = "묶음 받기"
		%RewardRecord.hide()
		%RewardTools.hide()
	for id in run.model.s.get("engine", {}).get("gains", []):
		# "단타 ×2.00 → 단타 ×2.15" reads as "… 성장 · 단타 ×2.00 → ×2.15".
		var gain := Engines.gain_summary(run.model.s, id)
		var sides := gain.split(" → ")
		if sides.size() == 2 and sides[0].get_slice(" ", 0) == sides[1].get_slice(" ", 0):
			gain = sides[0] + " → " + sides[1].trim_prefix(sides[0].get_slice(" ", 0) + " ")
		receipts.append("%s 성장 · %s" % [Data.PARTS[id].name, gain])
	if not host.save_error.is_empty():
		receipts.insert(0, host.save_error)
	%Receipt.text = "  /  ".join(receipts)
	%Receipt.tooltip_text = %Receipt.text
	%Receipt.visible = not receipts.is_empty()
	_sync_belt()

## 탄띠 (ui/special_belt_view.gd) beside the section title while a round is picked: the belt with the
## round coming in and, on a full belt, the special picked to go out.
func _sync_belt() -> void:
	var cap: int = run.special_capacity() if run.has_method("special_capacity") else 0
	var header: Node = %Count.get_parent()
	var belt: Node = header.get_node_or_null("SpecialBelt")
	var ammo := not selected.is_empty() and Data.AMMO.has(selected) and not Data.PARTS.has(selected)
	var shown: bool = cap > 0 and (ammo or choosing_outgoing) and not trimming and not swapping_part and %Choices.visible
	if not shown:
		if belt != null: (belt as CanvasItem).hide()
		%Count.show()
		return
	if belt == null:
		belt = SpecialBelt.new()
		header.add_child(belt)
		header.move_child(belt, %Count.get_index() + 1)
	(belt as CanvasItem).show()
	belt.setup(run.model.s.deck, cap, selected, outgoing if choosing_outgoing else "")
	%Count.hide()

func claim(id: String, removed: String = "") -> void:
	if committed or not host._campaign_action("reward", id, removed):
		return
	committed = true
	%Confirm.disabled = true
	%Skip.disabled = true
	%Credits.disabled = true

## The second key: 보유 탄과 교체 for a round, 보관함에 두고 받기 for a part with every slot full.
func trade() -> void:
	if Data.PARTS.has(selected) and not choosing_outgoing: claim(selected)
	else: open_exchange()

func open_details() -> void:
	if Data.PARTS.has(selected):
		host.city_ui.part_details(selected)
	elif Data.AMMO.has(selected):
		var column: VBoxContainer = host._dialog(title_for(selected), true)
		host._label(column, AmmoReadability.description(selected, run.model.s), 18)

func open_record() -> void:
	host._encounter_record(PartFeedback.encounter_state(run.encounter_report_state()))

func open_tools() -> void:
	var column: VBoxContainer = host._workspace_card("메뉴")
	host._button(column, "빌드", "city_deck", host.city_ui.deck)
	host._button(column, "기록실", "city_archive", host.city_ui.archive)
	host._button(column, "설정", "settings", host._settings)
	host._button(column, "타이틀로 나가기", "menu", host._to_menu)

func _input(event: InputEvent) -> void:
	if choosing_outgoing and event.is_action_pressed("ui_cancel"):
		cancel_exchange()
		get_viewport().set_input_as_handled()
