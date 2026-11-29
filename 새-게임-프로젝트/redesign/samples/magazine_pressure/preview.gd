extends "res://redesign/screen.gd"
## Explicit one-battle entry; never loaded by the production title or project main.
const TrialModel=preload("res://redesign/samples/magazine_pressure/model.gd")
const PressureClock=preload("res://redesign/samples/magazine_pressure/clock.gd")
const TrialHUD=preload("res://redesign/samples/magazine_pressure/hud.tscn")
const TRIAL_SAVE:="user://magazine_pressure_trial_v1.json"
const GUN_IDS:=["single","amplifier","deadbolt"]
var clock=PressureClock.new()
var manual_clock:=false
var suspended:=false
var initialized:=false
var setup:Control
var gun_picker:OptionButton
var mode_picker:OptionButton
var selected_trial_gun:="single"
var selected_timed:=true

func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/magazine_pressure_20261125/"):
		push_error("탄창 압박 비교판은 전용 실행기로 열어 주세요.");get_tree().quit(2);return
	save_enabled=false
	super._ready()
	get_tree().auto_accept_quit=false
	preferences.data.first_steps_done=true
	initialized=true
	show_setup()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		suspended=true
		if initialized:_persist()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:suspended=false
	elif what==NOTIFICATION_WM_CLOSE_REQUEST and initialized:
		_persist();get_tree().quit()

func start_trial(gun:String="single",timed:bool=true) -> void:
	if busy or not GUN_IDS.has(gun):return
	if is_instance_valid(setup):setup.free();setup=null
	if is_instance_valid(campaign_hud):campaign_hud.free();campaign_hud=null
	selected_trial_gun=gun;selected_timed=timed
	clock=PressureClock.new();clock.enabled=timed
	var c=preload("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay=func():return "731043"
	c.start(gun,731042,0,"balanced",c.Content.RouteMap.VERSION,"work",true)
	while c.departure_pending():c.advance_departure(false)
	var rooms:Array=c.choices().filter(func(room):return str(room.kind)=="combat")
	if rooms.is_empty() or not c.enter(int(rooms[0].id)):push_error("비교 전투를 시작할 수 없습니다.");return
	var timed_model=TrialModel.new();timed_model.s=c.model.s.duplicate(true);c.model=timed_model
	campaign=c;model=timed_model;page="run";save_error=""
	redraw();_persist()

func redraw() -> void:
	if not initialized:return
	if campaign==null or page!="run" or model.s.get("phase","")!="ready":
		show_setup();return
	if is_instance_valid(campaign_hud) and campaign_hud.model==model:return
	if is_instance_valid(setup):setup.free();setup=null
	if is_instance_valid(campaign_hud):campaign_hud.free();campaign_hud=null
	_sync_ui_scale()
	main_scroll.hide();forecast_worker.cancel_request();_close_workspace()
	for child in body.get_children():body.remove_child(child);child.queue_free()
	campaign_hud=TrialHUD.instantiate();campaign_hud.host=self;campaign_hud.model=model;add_child(campaign_hud)

func _to_menu() -> void:
	if busy:return
	_persist();page="menu";show_setup()

func _persist() -> void:
	if campaign==null:return
	campaign.sync_combat()
	if model.s.get("phase","")!="ready":clock.stop()
	var data:Dictionary={"version":1,"gun":selected_trial_gun,"timed":selected_timed,"clock":clock.snapshot(),"campaign":campaign.s,"combat":model.s,"profile":campaign.profile}
	var file:=FileAccess.open(TRIAL_SAVE+".tmp",FileAccess.WRITE)
	if file==null:save_error="비교 저장 실패";return
	file.store_string(JSON.stringify(data));file.close()
	var error:=DirAccess.rename_absolute(ProjectSettings.globalize_path(TRIAL_SAVE+".tmp"),ProjectSettings.globalize_path(TRIAL_SAVE))
	save_error="" if error==OK else "비교 저장 실패 (%d)"%error

func resume_trial() -> bool:
	if not FileAccess.file_exists(TRIAL_SAVE):return false
	var data=JSON.parse_string(FileAccess.get_file_as_string(TRIAL_SAVE))
	if not data is Dictionary or data.get("version")!=1 or data.get("gun") not in GUN_IDS or not data.get("timed") is bool:return false
	if not data.get("clock") is Dictionary or not data.get("combat") is Dictionary:return false
	var restored_clock=PressureClock.new();var restored_model=TrialModel.new()
	if not restored_clock.restore(data.clock) or not restored_model.restore_state(data.combat):return false
	if restored_model.s.phase!="ready" or restored_clock.stage=="ended" or restored_clock.enabled!=data.timed:return false
	var c=preload("res://redesign/live_campaign.gd").new()
	# The same supported campaign validator checks the stored route/profile too.
	if not c.restore_state({"campaign":data.get("campaign",{}),"combat":data.combat,"profile":data.get("profile",{})}):return false
	c.model=restored_model;campaign=c;model=restored_model;clock=restored_clock
	selected_trial_gun=str(data.gun);selected_timed=data.timed
	page="run";redraw();return true

func show_setup() -> void:
	if not initialized:return
	if is_instance_valid(campaign_hud):campaign_hud.free();campaign_hud=null
	_restore_ui_scale();main_scroll.hide();_close_workspace()
	if is_instance_valid(setup):setup.free()
	setup=MarginContainer.new();setup.name="PressureSetup";setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:setup.add_theme_constant_override("margin_"+side,36)
	add_child(setup)
	var center:=CenterContainer.new();setup.add_child(center)
	var panel:=PanelContainer.new();panel.theme=preload("res://redesign/ui/dark_primary.tres");panel.custom_minimum_size=Vector2(620,0);center.add_child(panel)
	var margin:=MarginContainer.new();panel.add_child(margin)
	for side in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+side,24)
	var stack:=VBoxContainer.new();stack.add_theme_constant_override("separation",16);margin.add_child(stack)
	var title:=Label.new();title.text="탄창 압박 비교";title.add_theme_font_size_override("font_size",32);stack.add_child(title)
	var note:=Label.new();note.text="준비 → 첫 사격부터 압박 → 탄창 교체 후 준비\n같은 총기는 같은 적·탄 순서로 비교합니다.\n입력 대기 3초마다 적 1행동 · 연출 중에는 정지";note.add_theme_font_size_override("font_size",16);stack.add_child(note)
	if campaign!=null and model.s.get("phase","")=="ready":
		var keep:=Button.new();keep.name="TrialContinue";keep.text="이어서 플레이";keep.custom_minimum_size.y=48;stack.add_child(keep)
		keep.pressed.connect(func():page="run";redraw())
	elif FileAccess.file_exists(TRIAL_SAVE) and campaign==null:
		var resume:=Button.new();resume.name="TrialResume";resume.text="비교 저장 이어하기";resume.custom_minimum_size.y=48;stack.add_child(resume)
		resume.pressed.connect(func():if not resume_trial():resume.text="이어갈 전투가 없습니다")
	if campaign!=null and model.s.get("phase","") in ["reward","won","lost"]:
		var outcome:=Label.new();outcome.text="%s · 사격 %d발 · 대기 접근 %d회"%["승리" if model.s.phase!="lost" else "패배",int(model.s.shots),clock.idle_ticks];outcome.add_theme_font_size_override("font_size",20);stack.add_child(outcome)
	gun_picker=OptionButton.new();gun_picker.name="TrialGun";gun_picker.custom_minimum_size.y=44
	for gun in GUN_IDS:gun_picker.add_item(str(Content.GUNS[gun].name))
	gun_picker.select(GUN_IDS.find(selected_trial_gun));stack.add_child(gun_picker)
	mode_picker=OptionButton.new();mode_picker.name="TrialMode";mode_picker.custom_minimum_size.y=44
	mode_picker.add_item("기존 · 행동형");mode_picker.add_item("탄창 · 시간 압박");mode_picker.select(1 if selected_timed else 0);stack.add_child(mode_picker)
	var start:=Button.new();start.name="TrialStart";start.text="같은 전투 시작";start.custom_minimum_size.y=54;stack.add_child(start)
	start.pressed.connect(func():start_trial(GUN_IDS[gun_picker.selected],mode_picker.selected==1))
	var close:=Button.new();close.name="TrialQuit";close.text="닫기";close.custom_minimum_size.y=44;stack.add_child(close);close.pressed.connect(func():_persist();get_tree().quit())
