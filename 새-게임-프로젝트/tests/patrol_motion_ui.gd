extends "res://tests/supply_live_ui.gd"
const Live = preload("res://redesign/live_campaign.gd")
const Motion = preload("res://redesign/patrol_animation.gd")
const FIXTURES := "res://../qa_runtime/six_regions_20261119/six_regions_rules/"
var observing := false
var current_case := ""
var actors: Dictionary = {}
var captures: Dictionary = {}
var public_rows: Array = []
var clip: Array = []

func sample() -> void:
	if not observing or not is_instance_valid(host.campaign_hud): return
	var board=host.campaign_hud.board
	if current_case in ["opening_1280x800","late_1280x800","elite_1280x800"] and not board.moving_indices.is_empty():
		clip.append({"image":root.get_texture().get_image(),"time":Time.get_ticks_msec()})
	for i in range(board.enemies.size()):
		if not board.machine(i): continue
		var e: Dictionary=board.enemies[i]
		var id:=str(e.species)
		if not actors.has(id): actors[id]={"name":e.name,"sources":{},"sizes":{},"hover_y":{},"moving":0,"idle":0}
		var row: Dictionary=actors[id]
		var texture: Texture2D=board.patrol_texture(i)
		var moving: bool=board.patrol_progress(i)>=0
		var rect: Rect2=board.actor_rect(i,board.concept_rect(i))
		var source:=str(texture.region) if texture is AtlasTexture else texture.resource_path
		if moving:
			row.moving+=1;row.sources[source]=true;row.sizes[str(rect.size)]=true
			row.hover_y[str(board.patrol_foot(i).y-board.enemy_feet(i).y)]=true
		else: row.idle+=1
		# Save each actually presented pose, once per authored encounter/viewport.
		var key:=current_case+"_"+id+"_"+str(int(texture.region.position.x/texture.region.size.x)) if texture is AtlasTexture else current_case+"_"+id
		if moving and not captures.has(key) and Motion.grounded(str(e.kind)):
			captures[key]=true
			root.get_texture().get_image().save_png(output.path_join(key+".png"))

func entry(role: String):
	var c:=Live.new()
	if not check(c.restore(FIXTURES.path_join("entry_3.json")),"six-region entry restores"): return null
	var choices:=c.current_nodes().filter(func(n):
		if role=="boss": return n.kind=="boss"
		if role=="elite": return n.get("elite",false)
		return n.kind=="combat" and not n.get("elite",false) and (int(n.floor)==1 if role=="opening" else int(n.floor)>=4))
	if not check(not choices.is_empty(),"authored formation exists "+role): return null
	var room: Dictionary=choices[0]
	c.s.node=room.id;c.s.floor=room.floor;c._begin_combat(room)
	return c

func geometry(board) -> void:
	board.set_process(false);board.actor_clock=0.0
	for i in range(board.enemies.size()):
		if not board.machine(i): continue
		var kind:=str(board.enemies[i].kind)
		var initial: Rect2=board.concept_rect(i)
		var sizes: Dictionary={}
		var seen: Dictionary={}
		if Motion.grounded(kind):
			for progress in [0.1,0.4,0.6,0.9]:
				board.moving_indices=[i];board.march_phase=progress*TAU*2
				var texture: AtlasTexture=board.patrol_texture(i)
				seen[str(texture.region)]=true
				var canvas: Rect2=Motion.canvas_rect(kind,board.patrol_foot(i),board.actor_factor())
				var rect: Rect2=board.actor_rect(i,canvas)
				sizes[str(rect.size)]=true
				check(absf(rect.end.y-board.patrol_foot(i).y)<=1,"grounded feet stay registered "+kind)
				check(board.concept_rect(i)==initial,"HP and impact geometry stable across gait "+kind)
			check(seen.size()==4 and sizes.size()==1,"four distinct rigid walk poses "+kind)
			board.moving_indices.clear()
			check(board.patrol_texture(i)==Motion.frame(kind),"stopped/blocked actor returns to idle "+kind)
			board.moving_indices=[i];board.reduced_feedback=true
			check(board.patrol_texture(i)==Motion.frame(kind),"instant mode uses idle "+kind)
			board.reduced_feedback=false;board.fast_forward=true
			check(board.patrol_texture(i)==Motion.frame(kind),"skipped replay uses idle "+kind)
			board.fast_forward=false
			var frames: SpriteFrames=Motion.SETS[kind]
			var pixels: Dictionary={}
			for j in range(4):
				var t: AtlasTexture=frames.get_frame_texture("walk",j)
				var image: Image=t.atlas.get_image().get_region(Rect2i(t.region))
				pixels[image.get_data().hex_encode()]=true
			check(pixels.size()==4,"four different bitmap poses "+kind)
		else:
			check(board.patrol_foot(i).y<board.enemy_feet(i).y,"propelled machine visibly hovers "+kind)
			check(board.actor_rect(i,initial).size==initial.size,"hover shell avoids organic squeeze "+kind)
		board.moving_indices.clear();board.march_phase=0.0
		var pick: Rect2=board.actor_pick_rect(i)
		check(pick.has_point(board.enemy_position(i)) or pick.intersects(initial),"inspection and impact remain on the machine")
	board.set_process(true)

func replay(role: String, extent: Vector2i) -> void:
	var c=entry(role)
	if c==null:return
	await mount(c);host.save_enabled=false
	var board=host.campaign_hud.board
	board.reduced_feedback=false;board.speed_scale=1.0
	geometry(board)
	current_case="%s_%dx%d"%[role,extent.x,extent.y]
	clip.clear()
	await capture(current_case+"_idle")
	observing=true
	for tick in range(2):
		var before: Dictionary=c.model.s.duplicate(true)
		var events: Array=c.model._advance(1,true)
		var after: Dictionary=c.model.s.duplicate(true)
		var exact: String=c.model.serialized_state()
		await board.play_action(before,after,[],events,false)
		check(c.model.serialized_state()==exact,"render replay preserves model and random state")
		check(board.moving_indices.is_empty() and is_zero_approx(board.march_phase),"advance settles at idle")
		if role=="boss":
			check(not events.any(func(event):return event.kind=="move" and int(event.target)==0 and float(event.from)!=float(event.to)),"fixed boss does not gain movement")
	observing=false
	if not clip.is_empty():
		var folder:=output.path_join(current_case+"_clip")
		DirAccess.make_dir_recursive_absolute(folder)
		var times: Array=[]
		for j in range(clip.size()):
			clip[j].image.save_png(folder.path_join("%03d.png"%j));times.append(clip[j].time)
		FileAccess.open(folder.path_join("times.json"),FileAccess.WRITE).store_string(JSON.stringify(times))
		clip.clear()
	await capture(current_case+"_after")

func canonical(value) -> String:
	if value is Dictionary:
		var keys: Array=value.keys();keys.sort()
		var fields: Array=[]
		for key in keys: fields.append(str(key)+":"+canonical(value[key]))
		return "{"+",".join(fields)+"}"
	if value is Array:
		var items: Array=[]
		for item in value: items.append(canonical(item))
		return "["+",".join(items)+"]"
	return JSON.stringify(value)

func public_reload(mode: String, extent: Vector2i) -> void:
	var c=entry("opening")
	await mount(c);host.save_enabled=false
	var hud=host.campaign_hud
	var feedback=hud.hud.feedback
	feedback.preferences.data.motion=mode
	feedback.preferences.data.effects_volume=0.0
	feedback.configure()
	var oracle=c.model.get_script().new()
	oracle.s=c.model.s.duplicate(true)
	check(oracle.reload_magazine(),"public reload has a legal oracle")
	current_case="reload_"+mode+"_"+str(extent.x)
	observing=true
	await tap("Reload")
	# Input starts an asynchronous replay; wait for its public busy flag.
	for j in range(600):
		if not hud.busy:break
		await process_frame
	observing=false
	check(canonical(c.model.s)==canonical(oracle.s),"public reload matches exact calculation and RNG "+mode)
	var board=hud.board
	check(board.moving_indices.is_empty() and is_zero_approx(board.march_phase),"public reload returns all actors to idle "+mode)
	public_rows.append({"mode":mode,"viewport":str(extent),"turns":c.model.s.turns,"phase":c.model.s.phase})
	await capture(current_case+"_settled")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/patrol_motion_20261120/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1
	Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(sample)
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		for role in ["opening","late","elite","boss"]: await replay(role,extent)
		await public_reload("normal" if extent.x==1280 else "fast",extent)
	await public_reload("instant",root.size)
	RenderingServer.frame_post_draw.disconnect(sample)
	for id in actors:
		var row: Dictionary=actors[id]
		check(int(row.moving)>0,"actual model movement presented "+id)
		check(row.sources.size()>=4 if id in ["patrol_hound","patrol_strider","patrol_guard","patrol_artillery"] else row.sources.size()==1,"actual source pose count correct "+id)
		if id in ["patrol_watcher","patrol_absorber"]:check(row.hover_y.size()>=2,"actual hovering changes height "+id)
	check(actors.size()==6,"all six patrol species observed")
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"actors":actors,"public_actions":public_rows,"scope":"authored formations with controlled direct entry; actual model advance replay and public reload; no balance or human preference claim"},"  "))
	print("PATROL MOTION UI checks=%d failures=%d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
