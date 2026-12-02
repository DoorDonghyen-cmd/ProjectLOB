@tool
extends VBoxContainer
const SpecialBelt = preload("res://redesign/ui/special_belt_view.gd")
const Data = preload("res://redesign/campaign_content.gd")
const Place = preload("res://redesign/pipe_map/place.gd")
const MapMaterial = preload("res://redesign/pipe_map/material.gd")
const Story = preload("res://redesign/city_story.gd")
const Ascension = preload("res://redesign/ascension.gd")
var host
var director
var campaign
var memory_key := ""
var restoring := true
var selected_id := 0
var gate_id := 0
var enter_button: Button

func _feedback_transaction(event: Dictionary, effects) -> void:
	effects.pulse(node("RunStatusBar"),"complete")
	if event.before.credits!=event.after.credits: effects.pulse(node("RunCredits"),"complete")
	if event.before.deck!=event.after.deck or event.before.parts!=event.after.parts or event.before.equipped!=event.after.equipped:
		effects.pulse(node("city_deck"),"acquired")

func node(id: String): return find_child(id,true,false)

func _ready() -> void:
	resized.connect(_responsive)
	node("Spacer").resized.connect(_fit_state_key)
	_responsive()

func bind(screen, presenter) -> void:
	host=screen; director=presenter; campaign=host.campaign
	memory_key = "%d:%d:%d" % [campaign.get_instance_id(),campaign.s.region,campaign.s.node]
	node("RunLocation").text = str(campaign.region_info().name)
	node("RunCredits").text = "%d Cr" % int(campaign.s.credits)
	# 아트 마감 점검 (2026-11-30): the legend lists only the places this map has — v3 maps have no 탄약고.
	var supply_legend := find_child("LegendSupply", true, false) as Control
	if supply_legend != null: supply_legend.visible = campaign.current_nodes().any(func(room): return str(room.kind) == "supply" and not bool(room.get("workshop", false)))
	var ladder: bool = Ascension.enabled(campaign.s)
	var belt_cap: int = campaign.special_capacity() if campaign.has_method("special_capacity") else 0
	var level := (Ascension.label(int(campaign.s.difficulty)) + " ›") if ladder else "난도 %d" % int(campaign.s.difficulty)
	if belt_cap > 0: node("RunStatusBar").text = "일반탄 %d/%d · %s" % [host.model.carried(), host.model.deck_limit(), level]
	else: node("RunStatusBar").text = "탄약 %d/%d%s · %s" % [host.model.carried(), host.model.deck_limit(), (" · 특수탄 %d" % host.model.special_count()) if host.model.special_count() > 0 and host.model.carried() != host.model.s.deck.size() else "", level]
	# 탄띠 (ui/special_belt_view.gd): the special pile's loops, right of the place and status.
	var header: Node = node("RunLocation").get_parent().get_parent() if node("RunLocation").get_parent().name == "Location" else node("RunLocation").get_parent()
	var belt: Node = header.get_node_or_null("SpecialBelt")
	if belt_cap > 0:
		if belt == null:
			belt = SpecialBelt.new()
			header.add_child(belt)
			header.move_child(belt, header.get_node("Location").get_index() + 1 if header.has_node("Location") else 1)
		belt.setup(host.model.s.deck, belt_cap)
		belt.reveal_growth.call_deferred()
	elif belt != null: belt.queue_free()
	# 승천: pressing the level opens the read-only rule window (docs/direction/ascension-endgame.md).
	if ladder:
		node("RunStatusBar").mouse_filter = Control.MOUSE_FILTER_STOP
		node("RunStatusBar").gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: host._ascension_rules())
	var terminal: Button = node("FieldShop")
	terminal.visible = campaign.field_shop_ready() and not campaign.opening_supply_ready()
	terminal.pressed.connect(director.action.bind("field_shop"))
	if terminal.visible: _announce_terminal.call_deferred(terminal)
	# 2026-11-14: the header keeps 빌드 and 메뉴; 기록실·설정·타이틀로 나가기 live in 메뉴.
	node("city_deck").pressed.connect(director.deck)
	node("city_archive").pressed.connect(director.archive)
	node("settings").pressed.connect(host._settings)
	node("city_archive").hide()
	node("settings").hide()
	node("menu").pressed.connect(_open_menu)
	node("Notice").text = host.save_error if not host.save_error.is_empty() else "개발자 연습 · 실제 진행 저장 보존" if host.debug_session else ""
	node("Notice").visible = not node("Notice").text.is_empty()
	# 승천 (ascension.gd): the resident's own district; base runs keep the story objective.
	var ladder_level: int = int(campaign.s.difficulty) if Ascension.enabled(campaign.s) else 0
	node("StoryObjective").text = Ascension.objective(ladder_level, int(campaign.s.seed)) if ladder_level > 0 else Story.OBJECTIVE
	node("StoryObjective").visible = int(campaign.s.region) == 0 and int(campaign.s.floor) == 0
	var graph = node("CityMap")
	graph.feedback_scale = 0.0 if str(host.preferences.data.motion)=="instant" else host.preferences.motion_scale()
	graph.setup(campaign)
	gate_id=graph.gate_id
	node("Gate").name="map_node_"+str(gate_id)
	node("GateTitle").text="구역 관문" if int(campaign.s.region)!=4 else "최종 관문"
	node("map_node_"+str(gate_id)).pressed.connect(_select.bind(gate_id))
	graph.selected.connect(_select)
	graph.inspected.connect(_select)
	node("city_map_details").pressed.connect(func():
		director.inspect_node(selected_id)
		MapMaterial.style_workspace(host.workspace_overlay))
	node("MapKey").pressed.connect(_open_key)
	enter_button=node("Enter")
	enter_button.pressed.connect(func():
		if campaign.opening_supply_ready():
			director.action("field_shop")
			return
		if campaign.choices().any(func(n):return int(n.id)==selected_id): director.action("enter",selected_id))
	var depth := 0.0
	for item in graph.nodes:
		if int(item.id)==int(campaign.s.node): depth=float(item.floor)/graph.floors
	node("RegionRail").configure(int(campaign.s.region),depth,int(campaign.s.get("map_version",1)))
	node("MapScroll").get_v_scroll_bar().value_changed.connect(func(_value): _remember())
	var initial: int = int(campaign.choices()[0].id) if not campaign.choices().is_empty() else gate_id
	if director.map_memory.get("key","")==memory_key: initial=int(director.map_memory.get("selected",initial))
	_select(initial,false)
	_restore_view.call_deferred()
	_region_banner.call_deferred()
	_trail_arrival.call_deferred()

## 지나온 길 (2026-11-26): the first look at the map after a place lights the edge just travelled
## (graph.gd play_arrival), once per run and place; 즉시 skips it. Nothing waits on it.
func _trail_arrival() -> void:
	if not is_inside_tree(): return
	var key := "%d:%d:%d:%d" % [int(campaign.s.seed), int(campaign.s.difficulty), int(campaign.s.region), int(campaign.s.node)]
	if str(host.get_meta("map_arrival", "")) == key: return
	host.set_meta("map_arrival", key)
	node("CityMap").play_arrival()

## 구역 전환 (2026-11-25, Steam quality): the first look at a new region's map, after its gate, shows
## the region's number, name and one line for about two seconds. Input passes through; once per run
## and region; skipped under 즉시.
func _region_banner() -> void:
	if not is_inside_tree() or int(campaign.s.region) == 0 or int(campaign.s.floor) != 0: return
	# The run object is rebuilt on every mount; seed, ladder level and region name the moment.
	var key := "%d:%d:%d" % [int(campaign.s.seed), int(campaign.s.difficulty), int(campaign.s.region)]
	if str(host.get_meta("region_banner", "")) == key: return
	host.set_meta("region_banner", key)
	if str(host.preferences.data.motion) == "instant": return
	var info: Dictionary = campaign.region_info()
	var banner := PanelContainer.new()
	banner.name = "RegionBanner"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.035, 0.92)
	style.border_color = Color("e9c27f")
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.set_content_margin_all(18)
	style.anti_aliasing = false
	banner.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	banner.add_child(column)
	for entry in [["%d구역" % campaign.region_number(), 16, Color("e9c27f")], [str(info.get("name", "")), 48, Color("ebe2d1")], [str(info.get("brief", "")), 16, Color("a59c8b")]]:
		var label := Label.new()
		label.text = str(entry[0])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", int(entry[1]))
		label.add_theme_color_override("font_color", entry[2])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(label)
	# Its own layer: the map scrolls inside the page, the banner sits on the screen's middle.
	var layer := CanvasLayer.new()
	layer.name = "RegionBannerLayer"
	layer.layer = 30
	add_child(layer)
	layer.add_child(banner)
	banner.anchor_left = 0.0; banner.anchor_right = 1.0
	banner.anchor_top = 0.5; banner.anchor_bottom = 0.5
	banner.offset_left = 0.0; banner.offset_right = 0.0
	banner.offset_top = -64.0; banner.offset_bottom = 64.0
	banner.modulate.a = 0.0
	var speed: float = maxf(0.3, float(host.preferences.motion_scale()))
	var tween := banner.create_tween()
	tween.tween_property(banner, "modulate:a", 1.0, 0.25 * speed)
	tween.tween_interval(1.6 * speed)
	tween.tween_property(banner, "modulate:a", 0.0, 0.4 * speed)
	tween.tween_callback(layer.queue_free)

## 보급 단말기 표시 (2026-12-02, 사용자 "단말기 버튼 눈에 띄게 해주고"): the playtest save never opened
## the terminal — a small header button beside 빌드·메뉴. While it is open the button wears the primary
## (brass) action style, says it is open and glows slowly; each time a terminal opens, a callout under
## it says what it sells, until the next press. Instant motion keeps the style and callout, no glow.
const ACTION_THEME = preload("res://redesign/ui/dark_primary.tres")
const TERMINAL_CALLOUT := "TerminalCalloutLayer"

func _announce_terminal(terminal: Button) -> void:
	if not is_inside_tree() or not terminal.is_visible_in_tree(): return
	terminal.theme = ACTION_THEME
	terminal.text = "보급 단말기 열림"
	terminal.tooltip_text = "지도에서 이동하지 않고 파츠를 1개 살 수 있습니다. 상점에 들르지 않고 %d번 이기면 다시 열립니다." % int(campaign.terminal_wins()) if campaign.has_method("terminal_wins") else ""
	if str(host.preferences.data.motion) != "instant":
		var glow := terminal.create_tween().set_loops()
		glow.tween_property(terminal, "self_modulate", Color(1.3, 1.2, 0.95), 0.7)
		glow.tween_property(terminal, "self_modulate", Color.WHITE, 0.7)
	# One callout per opening: the run, its region and its win count name the moment.
	var key := "%d:%d:%d:%d" % [int(campaign.s.seed), int(campaign.s.difficulty), int(campaign.s.region), int(campaign.s.get("clears", 0))]
	if str(host.get_meta("terminal_callout", "")) == key: return
	host.set_meta("terminal_callout", key)
	var callout := PanelContainer.new()
	callout.name = "TerminalCallout"
	callout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.035, 0.94)
	style.border_color = Color("e9c27f")
	style.set_border_width_all(2)
	style.set_content_margin_all(12)
	style.anti_aliasing = false
	callout.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout.add_child(column)
	for entry in [["보급 단말기가 열렸습니다", 18, Color("e9c27f")], ["지도에서 이동하지 않고 파츠를 1개 살 수 있습니다", 16, Color("ebe2d1")]]:
		var label := Label.new()
		label.text = str(entry[0])
		label.add_theme_font_size_override("font_size", int(entry[1]))
		label.add_theme_color_override("font_color", entry[2])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(label)
	var layer := CanvasLayer.new()
	layer.name = TERMINAL_CALLOUT
	layer.layer = 29
	add_child(layer)
	layer.add_child(callout)
	# Under the button, over the map only: its right edge stops before the side column (state key and
	# legend text), kept on screen.
	var button_rect := terminal.get_global_rect()
	var size_now := callout.get_combined_minimum_size()
	var view := get_viewport_rect().size
	var right := button_rect.end.x
	var side := node("SideColumn") as Control
	if side != null and side.is_visible_in_tree(): right = minf(right, side.get_global_rect().position.x - 12.0)
	callout.position = Vector2(clampf(right - size_now.x, 8.0, view.x - size_now.x - 8.0), button_rect.end.y + 8.0)

func terminal_callout() -> Control:
	var layer := get_node_or_null(TERMINAL_CALLOUT)
	return layer.get_node_or_null("TerminalCallout") if layer != null and not layer.is_queued_for_deletion() else null

## The banner never sits over what the player opens next: any press clears it (the press itself
## still goes through to the map).
func _input(event: InputEvent) -> void:
	var pressed := (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch or event is InputEventJoypadButton) and event.is_pressed()
	if not pressed: return
	var callout_layer := get_node_or_null(TERMINAL_CALLOUT)
	if callout_layer != null and not callout_layer.is_queued_for_deletion(): callout_layer.queue_free()
	var layer := get_node_or_null("RegionBannerLayer")
	if layer != null and not layer.is_queued_for_deletion(): layer.queue_free()

func _responsive() -> void:
	var compact := size.x<=900
	node("RegionRail").custom_minimum_size.x=104 if compact else 128
	node("SideColumn").custom_minimum_size.x=176 if compact else 216
	_place_legend(compact)
	node("CityMap").viewport_height=node("MapScroll").size.y
	node("CityMap")._layout()
	_fit_state_key()
	queue_redraw()

## 지도 공간 (2026-11-26, art finish review §3): the place-kind legend row above the map takes
## height from the routes. Where the side column has room under the state key, the legend moves
## there in two columns and the map grows; otherwise (phones, short windows) it stays on top.
## Kept whole either way, and the 범례 window still explains everything.
const LEGEND_TOP := 110.0
const LEGEND_SIDE_ICON := 24.0
var legend_index := -1

func legend_in_side() -> bool:
	return node("MapLegend") != null and node("MapLegend").get_parent() == node("Spacer")

func _legend_side_height() -> float:
	var rows := ceili(node("MapLegend").get_children().filter(func(child): return child is CanvasItem and child.visible).size() / 2.0)
	return rows * LEGEND_SIDE_ICON + (rows - 1) * 4.0

func _place_legend(compact: bool) -> void:
	var legend: HFlowContainer = node("MapLegend")
	var spacer: Control = node("Spacer")
	# A @tool script: never move nodes inside the scene editor (it would save them moved).
	if legend == null or spacer == null or Engine.is_editor_hint(): return
	if legend_index < 0 and legend.get_parent() == self: legend_index = legend.get_index()
	var room := spacer.size.y + (0.0 if legend_in_side() else legend.size.y + float(get_theme_constant("separation")))
	var side := not compact and room >= LEGEND_TOP + _legend_side_height() + 4.0
	if side == legend_in_side(): return
	legend.get_parent().remove_child(legend)
	if side:
		spacer.add_child(legend)
		legend.set_anchors_preset(Control.PRESET_TOP_WIDE)
		legend.offset_left = 0.0; legend.offset_right = 0.0
		legend.offset_top = LEGEND_TOP; legend.offset_bottom = LEGEND_TOP + _legend_side_height()
		legend.add_theme_constant_override("v_separation", 4)
	else:
		add_child(legend)
		move_child(legend, legend_index)
		legend.add_theme_constant_override("v_separation", 0)
	for item in legend.get_children():
		var icon := item.get_node_or_null("Icon") as Control
		if icon != null: icon.custom_minimum_size = Vector2.ONE * (LEGEND_SIDE_ICON if side else 36.0)
		# Two per row in the side column: each entry takes half its width.
		item.custom_minimum_size.x = (spacer.size.x - 12.0) / 2.0 if side else 0.0
	_responsive.call_deferred()

func _fit_state_key() -> void:
	# Decorative children do not set this spacer's minimum size. A long selection
	# retains its fixed actions; the same state key remains in the legend modal.
	if node("StateKey")!=null:node("StateKey").visible=node("Spacer").size.y>=112.0

func _restore_view() -> void:
	if not is_inside_tree(): return
	var tree := get_tree()
	for i in range(4):
		await tree.process_frame
		if not is_inside_tree(): return
	_responsive()
	await tree.process_frame
	if not is_inside_tree(): return
	var scroll: ScrollContainer=node("MapScroll")
	if director.map_memory.get("key","")==memory_key: scroll.scroll_vertical=int(director.map_memory.get("scroll",0))
	_reveal(true)
	restoring=false
	_remember()

func _select(id: int, reveal: bool=true) -> void:
	var item: Dictionary={}
	for candidate in campaign.current_nodes():
		if int(candidate.id)==id: item=candidate; break
	if item.is_empty(): return
	selected_id=id
	var can_enter: bool=campaign.choices().any(func(n):return int(n.id)==id)
	var shortcut: bool=campaign.is_shortcut(id)
	var role: String=Data.room_kind(item)
	node("CityMap").select_room(id)
	node("SelectionMode").text="이동할 장소" if can_enter else "미리보기"
	node("MapSelectionPrompt").text=("샛길 → " if shortcut else "")+str(item.name)
	node("SelectionIcon").texture=Place.icon(role, true)
	node("SelectionKind").text=Data.kind_name(role)
	var brief: PackedStringArray=[]
	if not can_enter: brief.append("연결된 길로만 갈 수 있음")
	elif shortcut:
		var shortcut_hint := "전투 1곳 생략\n전투 보상 없음"
		if not campaign.has_lore(campaign.shortcut_record_id()):
			shortcut_hint += "\n도시 기록 1편"
		brief.append(shortcut_hint)
	elif item.get("elite",false): brief.append("강한 적 · 파츠 보상")
	elif not campaign.opening_part_at(item).is_empty(): brief.append("일반 파츠 보상")
	elif item.get("workshop",false): brief.append("무료 정비 1회")
	elif item.kind=="event": brief.append("결과는 고른 뒤 공개")
	elif item.kind=="boss": brief.append("이기면 다음 구역" if int(campaign.s.region)!=4 else "중앙 제어실로")
	if can_enter and item.route=="duct": brief.append("시작 거리 −2m · 추가 보상")
	elif can_enter and item.kind in ["combat","boss"] and int(campaign.s.pressure)>0: brief.append("이전 선택으로 시작 거리 −2m")
	var route_detail := " · ".join(brief)
	if item.kind == "boss" and int(campaign.s.region) == 4:
		var final_level: int = int(campaign.s.difficulty) if Ascension.enabled(campaign.s) else 0
		route_detail += "\n" + (Ascension.final_order(final_level) if final_level > 0 else Story.FINAL_GATE_ORDER)
	node("MapRouteDetail").text=route_detail
	node("MapRouteDetail").visible=not route_detail.is_empty()
	var enter: Button=enter_button
	# A stable owner path supports the legacy public command name without duplicate buttons.
	if can_enter: enter.name="city_enter_"+str(id)
	enter.visible=can_enter; enter.disabled=not can_enter or host.busy
	enter.text="전투 건너뛰기" if shortcut else "이동"
	if campaign.opening_supply_ready():
		enter.name = "OpeningSupply"
		enter.show()
		enter.disabled = host.busy
		enter.text = "첫 탄 보급  ›"
	var gate: Button=node("map_node_"+str(gate_id))
	gate.set_available(node("CityMap").available.has(gate_id))
	gate.add_theme_stylebox_override("normal",MapMaterial.SELECTION if id==gate_id else MapMaterial.GATE)
	gate.modulate=Color.WHITE if id==gate_id or node("CityMap").available.has(gate_id) else MapMaterial.MUTED
	if reveal: _reveal.call_deferred(false)
	_remember()

func _reveal(force: bool) -> void:
	if not is_inside_tree(): return
	var graph=node("CityMap")
	if not graph.positions.has(selected_id): return
	var scroll: ScrollContainer=node("MapScroll")
	var y: float=graph.positions[selected_id].y
	var top:=y-30; var bottom:=y+30
	if graph.positions.has(int(campaign.s.node)):
		var here: float=graph.positions[int(campaign.s.node)].y
		if maxf(bottom,here+30)-minf(top,here-30)<=scroll.size.y:
			top=minf(top,here-30);bottom=maxf(bottom,here+30)
	# Keep the last travelled edge in context when three neighboring places fit.
	var current_index: int=graph.visited.find(int(campaign.s.node))
	if current_index>0 and graph.positions.has(graph.visited[current_index-1]):
		var previous: float=graph.positions[graph.visited[current_index-1]].y
		if maxf(bottom,previous+30)-minf(top,previous-30)<=scroll.size.y:
			top=minf(top,previous-30);bottom=maxf(bottom,previous+30)
	if force or top<scroll.scroll_vertical or bottom>scroll.scroll_vertical+scroll.size.y:
		scroll.scroll_vertical=int((top+bottom-scroll.size.y)*0.5)

func _remember() -> void:
	if restoring or director==null: return
	director.map_memory={"key":memory_key,"selected":selected_id,"scroll":node("MapScroll").scroll_vertical}

func _open_menu() -> void:
	var body: VBoxContainer=host._workspace_card("메뉴","")
	host._button(body,"기록실","map_menu_archive",func(): host._close_workspace(); director.archive.call_deferred())
	host._button(body,"설정","map_menu_settings",func(): host._close_workspace(); host._settings.call_deferred())
	host._button(body,"타이틀로 나가기","map_menu_title",func(): host._close_workspace(); host._to_menu())
	MapMaterial.style_workspace(host.workspace_overlay)

func _open_key() -> void:
	var body: VBoxContainer=host._workspace_card("지도 범례","")
	var key := preload("res://redesign/pipe_map/key.tscn").instantiate()
	body.add_child(key)
	# The legend window lists the same places as the map (no 탄약고 on v3 maps).
	var supply_key := key.get_node_or_null("Kinds/supply") as Control
	var supply_legend := find_child("LegendSupply", true, false) as Control
	if supply_key != null and supply_legend != null: supply_key.visible = supply_legend.visible
	MapMaterial.style_workspace(host.workspace_overlay)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),MapMaterial.BACKGROUND)
	if has_node("Header"):
		draw_line(Vector2(0,$Header.size.y),Vector2(size.x,$Header.size.y),MapMaterial.METAL,1,false)
