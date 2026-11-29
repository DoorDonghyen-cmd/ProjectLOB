extends "res://redesign/screen.gd"
## Isolated current/candidate presentation on the same live combat state.
const Cases=preload("res://tests/faction_combat_cases.gd")
const Live=preload("res://redesign/live_campaign.gd")
const Sizing=preload("res://redesign/samples/pc_balance/sizing.gd")
const CandidateHUD=preload("res://redesign/samples/pc_balance/hud.tscn")
const CompactHUD=preload("res://redesign/samples/pc_balance/hud_compact.tscn")
const OriginalHUD=preload("res://redesign/samples/pc_balance/review_hud.tscn")
var initialized:=false
var candidate:=true
var case_index:=0
var mounted_profile:=""
var case_names:=["일반전","백동 후작","실제 원정 최종전"]

func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/pc_balance_20261125/"):
		push_error("PC 비율 비교는 전용 실행기로 열어 주세요.");get_tree().quit(2);return
	save_enabled=false;super._ready()
	preferences.data.first_steps_done=true
	if get_tree().get_script()==null:
		# The review's F-key guide lives in its window title. QA owns its off-screen window.
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var usable:=DisplayServer.screen_get_usable_rect()
		get_window().size=Vector2i(mini(1920,usable.size.x),mini(1080,usable.size.y))
		DisplayServer.window_set_position(usable.position+(usable.size-get_window().size)/2)
	initialized=true
	set_case(0)

func set_case(index:int) -> void:
	if busy:return
	case_index=posmod(index,3)
	var c
	if case_index==2:
		var source_index:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_growth_final_command_20261123/cases.json")))
		var item:Dictionary=source_index.cases.filter(func(row):return row.gun=="single")[0]
		c=Live.new()
		if not c.restore(item.source):push_error("후반 비교 저장을 열지 못했습니다.");return
	else:c=Cases.make(0 if case_index==0 else 3,1,"normal" if case_index==0 else "boss","single",17)
	campaign=c;model=c.model;page="run";redraw(true)

func set_mode(value:bool) -> void:
	if busy or not initialized:return
	candidate=value;redraw(true)

func redraw(force:bool=false) -> void:
	if not initialized:return
	var profile:="original" if not candidate else "compact" if Sizing.compact_console(get_window()) else "normal"
	if not force and is_instance_valid(campaign_hud) and campaign_hud.model==model and profile==mounted_profile:return
	if is_instance_valid(campaign_hud):campaign_hud.free();campaign_hud=null
	main_scroll.hide();_close_workspace();forecast_worker.cancel_request()
	$ReviewNote.visible=model.s.get("phase","")!="ready"
	if not $ReviewNote.visible:
		campaign_hud=(OriginalHUD if not candidate else CompactHUD if profile=="compact" else CandidateHUD).instantiate()
		campaign_hud.host=self;campaign_hud.model=model;add_child(campaign_hud)
	mounted_profile=profile
	DisplayServer.window_set_title("PC 비율 비교 · %s · %s | F1 현재 / F2 균형안 / F3 전투 변경 / F4 다시 시작"%[case_names[case_index],"균형안" if candidate else "현재"])

func _input(event:InputEvent) -> void:
	if initialized and event is InputEventKey and event.pressed and not event.echo and not busy:
		match event.physical_keycode:
			KEY_F1:set_mode(false)
			KEY_F2:set_mode(true)
			KEY_F3:set_case(case_index+1)
			KEY_F4:set_case(case_index)
			_:super._input(event);return
		get_viewport().set_input_as_handled();return
	super._input(event)

func _viewport_resized() -> void:
	if initialized and not busy:redraw.call_deferred()

func _persist() -> void:
	if campaign!=null:campaign.sync_combat()

func _to_menu() -> void:
	if busy:return
	set_case(case_index)
