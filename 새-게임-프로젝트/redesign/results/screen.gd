extends PanelContainer

signal new_run_requested
signal archive_requested
signal details_changed(open: bool)
signal combat_log_requested(button: Button)

const Ammo = preload("res://redesign/content.gd")
const Insight = preload("res://redesign/run_insight.gd")
const Equipment = preload("res://redesign/equipment_unlocks.gd")
const LastMoments = preload("res://redesign/results/last_moments.gd")
const COMPLETE := Color("f6ddb4")
const FAILED := Color("e5a28d")

func _ready() -> void:
	%DetailsButton.pressed.connect(toggle_details)
	%NewRun.pressed.connect(new_run_requested.emit)
	%Archive.pressed.connect(archive_requested.emit)
	%CombatLogExport.pressed.connect(combat_log_requested.emit.bind(%CombatLogExport))

func fit_available(extent: Vector2) -> void:
	var compact := extent.y < 700.0
	# 1440p phones are 1040x480 in game units (found 2026-11-12): the 500 floor pushed the
	# 새 원정 row under the screen edge. Short screens get tighter spacing and a smaller title.
	var short := extent.y < 520.0
	# 844x390 (2026-11-14): the 454 floor still pushed 새 원정 off screen. Very short screens
	# also shrink the 32-size lines and icon wells and drop the "마지막 장비" caption.
	var tiny := extent.y < 420.0
	custom_minimum_size.y = maxf(360.0, extent.y)
	for path in ["Frame/Record/Stack/Outcome/Achievement", "Frame/Record/Stack/Body/Summary/Loadout", "Frame/Record/Stack/Body/Summary/Round/Copy/RoundName", "Frame/Record/Stack/Body/Summary/Round/RoundDamage"]:
		var line := get_node_or_null(path) as Label
		# 16, not 24, on very short screens: the pixel font keeps even strokes only on its 16px
		# grid (font audit 2026-11-15).
		if line != null: line.add_theme_font_size_override("font_size", 16 if tiny else 32)
	for well in ["Frame/Record/Stack/Body/Summary/Core/IconWell", "Frame/Record/Stack/Body/Summary/Round/IconWell"]:
		var box := get_node_or_null(well) as Control
		if box != null: box.custom_minimum_size = Vector2(44, 44) if tiny else Vector2(62, 62)
	var caption := get_node_or_null("Frame/Record/Stack/Body/Summary/EquipmentHeader") as Control
	if caption != null: caption.visible = not tiny
	%Record.custom_minimum_size.x = 512 if compact else 562
	%Caption.offset_left = 28 if compact else 42
	%Caption.offset_top = -110 if compact else -154
	%Caption.offset_bottom = -10 if compact else -37
	%Record.add_theme_constant_override("margin_top", 8 if short else 16 if compact else 55)
	%Record.add_theme_constant_override("margin_bottom", 6 if short else 12 if compact else 27)
	%Record.add_theme_constant_override("margin_left", 30 if compact else 48)
	%Record.add_theme_constant_override("margin_right", 26 if compact else 42)
	%Stack.add_theme_constant_override("separation", 4 if short else 8 if compact else 18)
	%Outcome.add_theme_constant_override("separation", 2 if short else 6 if compact else 15)
	%ResultTitle.add_theme_font_size_override("font_size", 32 if short else 48 if compact else 64)
	%ActionNote.visible = not compact or not %ActionNote.text.is_empty()
	# 원정 여정 takes one chart line on the 상세 기록 page; 540-high screens (1080p at ×2) and
	# 1440p phones give it room with a smaller heading and tighter lines.
	var low := extent.y < 600.0
	%Details.add_theme_constant_override("separation", 4 if low else 9)
	%DetailsHeading.add_theme_font_size_override("font_size", 16 if low else 32)

func show_note(note: String) -> void:
	%ActionNote.text = note

func present(run, motion: float = 1.0, note: String = "") -> void:
	var won: bool = run.s.phase == "won"
	var state: Dictionary = run.model.s
	%CombatLogExport.visible = not state.get("history", []).is_empty()
	var accent := COMPLETE if won else FAILED
	%Stage.present(run, won, motion)
	%SceneLabel.text = "귀환 지점" if won else "마지막 전장"
	%SceneTitle.text = "우리 동네" if won else str(run.region_info().name)
	%SceneSub.text = "주거 구역" if won else "%d층  /  %s" % [int(run.s.floor), str(run.node().get("name", "전투 구역"))]
	%SceneLabel.add_theme_color_override("font_color", accent)
	%ResultTitle.text = "탑 돌파" if won else "돌파 실패"
	%ResultTitle.add_theme_color_override("font_color", accent)
	# Launch pass (2026-11-12): a defeat names its cause and one thing to try next.
	%ResultLine.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%ResultLine.text = "기상 설비 재가동 · 현장 제어권 복구" if won else loss_line(state) + "\n" + loss_hint(state)
	%Achievement.text = "전투 %d회 통과" % int(run.s.clears)
	_present_ascension(run, won)
	%Loadout.text = "%s  /  %s" % [str(Ammo.GUNS[run.s.gun].name), Ammo.outfit_name(state)]
	# The summary represents the whole loadout; ordinary/rare builds need no core.
	# Retain an innate drive only on historical saves which actually have one.
	var drive := str(Ammo.innate_engine(state))
	var parts: Array = run.equipped_parts().duplicate()
	if not drive.is_empty() and not parts.has(drive): parts.push_front(drive)
	var names: PackedStringArray = []
	var effects: PackedStringArray = []
	for id in parts:
		var spec: Dictionary = Ammo.part_spec(str(id), state)
		var title := str(spec.name)
		var stars := Ammo.PartsV3.stars(state, str(id))
		if stars > 0 and not title.contains("★"): title += " ★%d" % stars
		names.append(title)
		effects.append("%s · %s" % [title, str(spec.get("value", ""))])
	%CoreIcon.visible = not parts.is_empty()
	%CoreIcon.part_id = str(parts[0]) if not parts.is_empty() else ""
	%CoreIcon.queue_redraw()
	%CoreCaption.text = "장착 파츠 · %d개" % parts.size() if drive.is_empty() else "장착 파츠 · 내장 구동 포함"
	%CoreName.text = " · ".join(names) if not names.is_empty() else "없음"
	%CoreName.tooltip_text = "\n".join(effects)
	var peak := recorded_peak(state)
	var round_id := str(peak.get("id", ""))
	%RoundIcon.visible = Ammo.AMMO.has(round_id)
	%RoundIcon.ammo_id = round_id
	%RoundIcon.queue_redraw()
	%RoundName.text = str(Ammo.AMMO[round_id].name) if Ammo.AMMO.has(round_id) else "기록 없음"
	%RoundDamage.text = "피해 %d" % int(peak.damage) if Ammo.AMMO.has(round_id) else ""
	# 원정 여정: the regions of this run with their biggest shot, under the 상세 기록 heading.
	var journey := %Details.get_node_or_null("Journey")
	if journey == null:
		journey = preload("res://redesign/results/journey.gd").new()
		journey.name = "Journey"
		%Details.add_child(journey)
		%Details.move_child(journey, 1)
	journey.present(run, won, size.y > 0.0 and size.y < 520.0)
	# 패배 직전 (2026-11-25): the enemy that reached the line and its distance over the last actions.
	var moments := %Details.get_node_or_null("LastMoments") as Label
	if moments == null:
		moments = Label.new()
		moments.name = "LastMoments"
		moments.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		moments.add_theme_font_size_override("font_size", 16)
		moments.add_theme_color_override("font_color", FAILED)
		%Details.add_child(moments)
		%Details.move_child(moments, journey.get_index() + 1)
	var found: Dictionary = {} if won else LastMoments.contact(state)
	moments.text = "" if found.is_empty() else "닿기 직전  " + LastMoments.line(found)
	moments.visible = not found.is_empty()
	var report := Insight.combat_report(state)
	# One line less than before, so the parts line below fits short phones without scrolling.
	%Travel.text = "방문  %d곳    ·    최고 열  %d    ·    과열  %d회" % [run.s.visited.size(), int(report.heat_peak), int(report.overheats)]
	%Actions.text = "적 행동  %d회    ·    사격  %d발    ·    탄창 교체  %d회" % [int(state.turns), int(state.shots), int(state.reloads)]
	%Heat.hide()
	%Deck.text = "최종 탄약  %d발" % state.deck.size()
	%DeckSummary.text = Insight.deck_summary(state.deck)
	var part_names: PackedStringArray = []
	for id in run.equipped_parts():
		if str(id) != drive: part_names.append(str(Ammo.part_spec(str(id), state).name))
	if not part_names.is_empty(): %DeckSummary.text += "\n파츠  ·  " + " · ".join(part_names)
	var awards := Equipment.award_text(run.s.get("equipment_awards", []))
	show_note("\n".join(PackedStringArray([awards, note].filter(func(line): return not line.is_empty()))))

## What ended the run, in one short line.
## 승천 (docs/direction/ascension-endgame.md): the level of this run, a newly unlocked level with its
## rule, a 제어반 일지, and on a defeat this level's best record.
func _present_ascension(run, won: bool) -> void:
	var A = preload("res://redesign/ascension.gd")
	var banner := %Outcome.get_node_or_null("AscensionBanner") as Label
	if banner == null:
		banner = Label.new()
		banner.name = "AscensionBanner"
		banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		banner.add_theme_font_size_override("font_size", 16)
		banner.add_theme_color_override("font_color", Color("d8644a"))
		%Outcome.add_child(banner)
	banner.hide()
	if not A.enabled(run.s): return
	var level := int(run.s.difficulty)
	var result: Dictionary = run.s.get("ascension_result", {})
	if won:
		if level > 0: %ResultLine.text += " · %s 클리어" % A.label(level)
		if result.has("opened"):
			var opened := int(result.opened)
			banner.text = "%s 해금" % A.label(opened)
			banner.text += "\n" + A.newest(opened)
			if result.has("note"): banner.text += "\n제어반 일지 획득"
			banner.show()
	elif level > 0 or result.get("best", false):
		var best: Array = run.profile.get("ascension_best", {}).get("%s:%d" % [run.s.gun, level], [])
		var where := "" if best.size() != 2 or int(best[0]) >= 5 else "%d구역 %d층" % [int(best[0]) + 1, int(best[1])]
		%Achievement.text += " · %s" % A.label(level)
		if not where.is_empty(): %Achievement.text += " · 최고 기록 %s%s" % [where, " · 최고 갱신" if result.get("best", false) else ""]

static func loss_line(state: Dictionary) -> String:
	var text := str(loss_cause(state)[0])
	# Name the enemy and where it was when the last action began (2026-11-25).
	var found := LastMoments.contact(state)
	if found.is_empty() or not text.contains("적이 "): return text
	var who := LastMoments.subject(str(found.name)) + (" %dm에서" % int(found.from) if int(found.from) > 0 else "")
	return text.replace("적이 ", who + " ")

## One thing to try next, in one short line (each fits the record column on a phone).
static func loss_hint(state: Dictionary) -> String:
	return str(loss_cause(state)[1])

## [what happened, what to try], from how the last fight ended (magazine rules).
static func loss_cause(state: Dictionary) -> Array:
	match str(state.get("loss_reason", "")):
		"ammo": return ["쏠 탄약이 남지 않았습니다.", "빼내거나 교체한 탄은 그 전투에 돌아오지 않습니다."]
		"projectile": return ["적의 발사체가 닿았습니다.", "날아오는 탄은 다음 공격탄이 요격합니다."]
	var history: Array = state.get("history", [])
	for index in range(history.size() - 1, -1, -1):
		var event: Dictionary = history[index]
		var action := str(event.get("action", ""))
		if action == "fire" and not event.get("detail", {}).get("forced_cooling", {}).is_empty():
			return ["과열로 식히는 동안 적이 닿았습니다.", "한계에 닿기 전에 미리 냉각하세요."]
		if action == "reload": return ["탄창을 교체하는 동안 적이 닿았습니다.", "탄창 교체는 적 2행동 이상 걸립니다."]
		if action in ["fire", "cool"]: break
	return ["적이 사격선에 닿았습니다.", "가까운 적부터 쓰러뜨리세요. 충격은 밀어냅니다."]

static func recorded_peak(state: Dictionary) -> Dictionary:
	var highest := {"id": "", "damage": 0}
	for entry in state.get("history", []):
		if str(entry.get("action", "")) != "fire":
			continue
		for shot in entry.get("detail", {}).get("results", []):
			var id := str(shot.get("id", ""))
			var damage := int(shot.get("damage", 0))
			if Ammo.AMMO.has(id) and damage > int(highest.damage):
				highest = {"id": id, "damage": damage}
	return highest

func toggle_details() -> void:
	set_details(not details_open())

func details_open() -> bool:
	return %Details.visible

func set_details(open: bool) -> void:
	%Summary.visible = not open
	%Details.visible = open
	%DetailsButton.text = "기록 접기  −" if open else "상세 기록  +"
	details_changed.emit(open)
