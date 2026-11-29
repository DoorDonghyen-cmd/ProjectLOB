extends "res://redesign/campaign_hud/combat.gd"
var clock_label:Label
var clock_bar:ProgressBar
var command_kind:=""
var command_committed:=false

func _ready() -> void:
	super._ready()
	var row:=HBoxContainer.new();row.name="PressureClock";row.custom_minimum_size=Vector2(176,26);row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	clock_label=Label.new();clock_label.custom_minimum_size.x=100;clock_label.add_theme_font_size_override("font_size",16)
	clock_label.add_theme_font_override("font",preload("res://redesign/combat_pixel_font.tres"));row.add_child(clock_label)
	clock_bar=ProgressBar.new();clock_bar.custom_minimum_size=Vector2(64,10);clock_bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER;clock_bar.show_percentage=false;clock_bar.max_value=host.clock.INTERVAL;row.add_child(clock_bar)
	var shell:=StyleBoxFlat.new();shell.bg_color=Color("1c2527");shell.set_border_width_all(1);shell.border_color=Color("676d60")
	var fill:=StyleBoxFlat.new();fill.bg_color=Color("b79c66")
	clock_bar.add_theme_stylebox_override("background",shell);clock_bar.add_theme_stylebox_override("fill",fill)
	var parent:Node=node("MagazineTitle").get_parent();parent.add_child(row);parent.move_child(row,node("MagazineTitle").get_index()+1)
	row.tooltip_text="첫 사격부터 입력 대기 3초마다 적이 한 번 접근합니다. 냉각·교체는 기존 비용을 쓰고, 교체 완료 후 다시 준비합니다."
	update_clock()

func blocked() -> bool:
	if busy or host.busy or overlay_open or host.suspended or model.s.phase!="ready":return true
	for id in ["MenuLayer","Detail","JourneyPanel"]:
		var item:=node(id)
		if item!=null and item.visible:return true
	return false

func _process(delta:float) -> void:
	super._process(delta)
	if host.manual_clock:return
	advance_pressure(delta)

func advance_pressure(delta:float) -> void:
	if host.clock.advance(delta,blocked()):pressure_tick()
	update_clock()

func update_clock() -> void:
	if clock_label==null:return
	var c=host.clock
	clock_label.text="행동형" if not c.enabled else "준비" if c.stage=="planning" else "일시정지" if blocked() and not busy else "접근 %.1f초"%c.remaining
	clock_label.add_theme_color_override("font_color",Color("d9a17b") if c.remaining<0.8 and c.stage=="active" else Color("c8bd9d"))
	clock_bar.visible=c.enabled and c.stage=="active";clock_bar.value=c.remaining

func _begin(kind:String) -> void:
	command_kind=kind;command_committed=false

func fire() -> void:
	if busy or overlay_open:return
	_begin("fire");await super.fire();command_kind="";update_clock()

func cool() -> void:
	if busy or overlay_open:return
	_begin("cool");await super.cool();command_kind="";update_clock()

func reload_magazine() -> void:
	if busy or overlay_open:return
	_begin("reload");await super.reload_magazine();command_kind="";update_clock()

func persist() -> void:
	if not command_committed:
		if command_kind=="fire":host.clock.fired()
		elif command_kind=="reload":host.clock.reloaded(model.s.phase=="ready" and not model.s.magazine.is_empty())
		command_committed=true
	if model.s.phase!="ready":host.clock.stop()
	super.persist()

func refresh() -> void:
	super.refresh()
	if is_instance_valid(host.campaign_hud):
		node("Other").text="비교 설정"
		node("StatusNote").text="비교 저장됨" if save_ok else "비교 저장 실패"
	update_clock()

func pressure_tick() -> void:
	if blocked() or host.clock.stage!="active":return
	var before:Dictionary=model.s.duplicate(true)
	if not model.pressure_tick():return
	host.clock.idle_ticks+=1
	if model.s.phase!="ready":host.clock.stop()
	persist();lock_actions()
	await board.play_action(before,model.s,[],model.last_pressure_detail.advance_events,false,model.last_pressure_detail.deployments)
	busy=false;refresh()
