extends "res://tests/button_finish_audit.gd"
## Native states on a real bound forge action. Cancel held input outside the button.
func move_mouse(point:Vector2) -> void:
	var event:=InputEventMouseMotion.new()
	event.position=point
	root.push_input(event,true)
	await settle()

func mouse_button(point:Vector2,pressed:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed
	root.push_input(event,true)
	await settle()

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/art_finish_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	DisplayOptions.in_tests=true
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1
	root.size=Vector2i(1920,1080)
	host=load("res://redesign/main.tscn").instantiate();host.save_enabled=false;root.add_child(host);await settle()
	root.size=Vector2i(1920,1080);await settle()
	var c=WorkbenchFixture.make("single")
	await remount(c)
	var action:Button=host.find_child("Apply",true,false)
	var outside:=Vector2(4,4)
	var point:Vector2=action.get_global_transform_with_canvas()*(action.size*0.5)
	var wallet:int=c.s.credits
	for state in ["normal","hover","pressed","focus","disabled"]:
		action.release_focus()
		await move_mouse(outside)
		match state:
			"hover":await move_mouse(point);check(action.is_hovered(),"real mouse hover")
			"pressed":
				await move_mouse(point);await mouse_button(point,true)
				check(action.get_draw_mode() in [BaseButton.DRAW_PRESSED,BaseButton.DRAW_HOVER_PRESSED],"real mouse held down")
			"focus":action.grab_focus();check(action.has_focus(),"keyboard focus")
			"disabled":action.disabled=true
		await photo("action_"+state)
		if state=="pressed":await move_mouse(outside);await mouse_button(outside,false)
		if state=="disabled":
			await mouse_button(point,true);await mouse_button(point,false)
			action.disabled=false
	check(c.s.credits==wallet,"held input cancelled and disabled input spend nothing")
	# Check bounded action against the same actual inspector at two PC window sizes.
	var action_sizes:Array=[]
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=extent;await settle()
		action=host.find_child("Apply",true,false)
		action_sizes.append(action.size)
		check(action.size.y==44 and action.size.x<=216,"forge action bounded at "+str(extent))
	check(action_sizes[0]==action_sizes[1],"inspector resizing does not stretch action")
	# Actual current boss reward screen, before accepting any reward.
	var boss=RegionCases.make(1,1,"boss","single",17)
	boss.model.s.phase="won";boss.sync_combat()
	await remount(boss);await photo("boss_reward")
	FileAccess.open(output.path_join("screens.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"screens":screens},"\t"))
	print("BUTTON STATES COMPLETE captures=",screens.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
