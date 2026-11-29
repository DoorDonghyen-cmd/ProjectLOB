@tool
extends "res://redesign/samples/hud/prototype_battle_view.gd"
## Mechanical gait bypasses biological squash. Combat distances remain unchanged.
const PatrolMotion = preload("res://redesign/patrol_animation.gd")
const SignalArt = preload("res://redesign/patrol_signal.gd")
var patrol_sprites: Dictionary = {}
var patrol_support: Dictionary={}
var patrol_shot: Dictionary={}

func sync(state: Dictionary, prediction: Dictionary={}) -> void:
	super.sync(state,prediction)
	patrol_support.clear();patrol_shot.clear()
	for collection in [patrol_sprites,creature_sprites]:
		for actor in collection.values():
			actor.rotation=0.0
			var signal_art=actor.get_node_or_null("PatrolSignal")
			if signal_art!=null:signal_art.clear()

func surface_material(index: int) -> String:
	if index>=0 and index<enemies.size() and machine(index):return "metal"
	return super.surface_material(index)

func _draw() -> void:
	for sprite in patrol_sprites.values(): sprite.hide()
	super._draw()

func machine(index: int) -> bool:
	return str(enemies[index].get("species","")).begins_with("patrol_")

func _after_advance_tick(events: Array) -> void:
	await super._after_advance_tick(events)
	var deploy: Array=[]
	for event in events:
		if event.kind=="support_command":
			enemies[int(event.target)].support_left=int(event.left)
			visual_events.append(event.duplicate(true))
		elif event.kind=="stance" and machine(int(event.target)):
			deploy.append(int(event.target))
			pattern_motion[int(event.target)]={"stage":"deploy","progress":0.0}
	if not deploy.is_empty():
		await _animate(0.14,func(t:float):
			for index in deploy:pattern_motion[index].progress=t
		)
	for index in deploy:pattern_motion.erase(index)

func _play_pull(event: Dictionary) -> void:
	if event.get("tactic","")=="support":
		caption="전열 지원 · 연결된 기계 접근"
		patrol_support=event.duplicate(true)
	await super._play_pull(event)
	patrol_support.clear()

func support_progress() -> float:
	if patrol_support.is_empty():return 0.0
	return clampf((float(patrol_support.from)-float(enemies[int(patrol_support.target)].distance))/maxf(1.0,float(patrol_support.from)-float(patrol_support.to)),0.0,1.0)

func actor_layer(index: int) -> int:
	return 7 if int(patrol_shot.get("source",-1))==index and actor_motion_enabled() and not fast_forward else super.actor_layer(index)

func _projectile_launch_frame(source: int, progress: float) -> void:
	super._projectile_launch_frame(source,progress)
	if not Ranged.is_gatekeeper(enemies[source]):return
	if progress<0.0:patrol_shot.clear()
	else:patrol_shot={"source":source,"progress":progress}

func signal_node(actor: Sprite2D):
	var signal_art=actor.get_node_or_null("PatrolSignal")
	if signal_art==null:
		signal_art=SignalArt.new();signal_art.name="PatrolSignal";actor.add_child(signal_art)
	return signal_art

func patrol_progress(index: int) -> float:
	if not actor_motion_enabled() or fast_forward or not moving_indices.has(index): return -1.0
	return clampf(march_phase/(TAU*2.0),0.0,1.0)

func patrol_foot(index: int) -> Vector2:
	var foot := enemy_feet(index)+_actor_offset(index)
	if PatrolMotion.grounded(str(enemies[index].kind)): return foot
	# Propelled machines keep their hard shell; only suspension/glide moves.
	var lift := 12.0
	if actor_motion_enabled() and not fast_forward:
		lift += roundf(sin(actor_clock*1.8+index*0.7)*1.5)
		var progress := patrol_progress(index)
		if progress >= 0.0: lift += roundf(sin(progress*PI)*3.0)
		if int(enemies[index].hp)<=0:lift*=1.0-clampf(pulse,0.0,1.0)
	return (foot-Vector2(0,lift*actor_factor())).round()

func patrol_texture(index: int) -> Texture2D:
	var kind := str(enemies[index].kind)
	return PatrolMotion.frame(kind,patrol_progress(index)) if PatrolMotion.grounded(kind) else Pixel.texture(kind)

func concept_rect(index: int) -> Rect2:
	if not machine(index): return super.concept_rect(index)
	var foot := patrol_foot(index)
	var kind := str(enemies[index].kind)
	if PatrolMotion.grounded(kind): return PatrolMotion.visible_rect(kind,foot,actor_factor())
	var rect := Pixel.sprite_rect(kind,foot,2)
	return Rect2((foot+(rect.position-foot)*actor_factor()).round(),(rect.size*actor_factor()).round())

func actor_rect(index: int, rect: Rect2) -> Rect2:
	if not machine(index) and not Ranged.is_gatekeeper(enemies[index]): return super.actor_rect(index,rect)
	if not actor_motion_enabled(): return rect
	# Preserve hit/death feedback, without organic breathing/stride deformation.
	var hit := _actor_hit(index)
	var death := pulse if int(enemies[index].hp)<=0 else 0.0
	var width := roundf(hit*3.0)
	var height := -roundf(hit*3.0+death*14.0)
	return Rect2((rect.position+Vector2(-width*0.5,-height)).round(),(rect.size+Vector2(width,height)).round())

func enemy_head_y(index: int) -> float:
	return concept_rect(index).position.y if machine(index) else super.enemy_head_y(index)

func enemy_position(index: int) -> Vector2:
	if not Ranged.is_projectile(index) and index>=0 and index<enemies.size() and machine(index):
		return concept_rect(index).get_center()
	return super.enemy_position(index)

func _draw_enemy_actor(index: int, foot: Vector2, lift: float, stride: float) -> void:
	if not machine(index):
		super._draw_enemy_actor(index,foot,lift,stride)
		if creature_sprites.has(index):
			var actor: Sprite2D=creature_sprites[index]
			actor.rotation=0.0
			if Ranged.is_gatekeeper(enemies[index]):
				# concept_rect already includes compact scaling. Applying it a
				# second time shrank the gatekeeper above its registered feet.
				var pose:=ChallengeArt.pose(enemies[index],challenge_target==index)
				var p:=float(patrol_shot.get("progress",0.0)) if int(patrol_shot.get("source",-1))==index else -1.0
				var enabled:=actor_motion_enabled() and not fast_forward
				if enabled and p>=0.0:
					var pivot: Vector2=pose.anchor*actor.scale
					var anchor:=actor.position+pivot
					actor.rotation=deg_to_rad(1.5)*sin(clampf(p*2.0,0.0,1.0)*PI)
					actor.position=anchor-pivot.rotated(actor.rotation)
				var enemy: Dictionary=enemies[index]
				var armed:=int(enemy.get("jammed",0))==0 and str(enemy.ranged_phase) in ["guard","prepare","burst"] and int(enemy.ranged_left)==1
				var action:="shot" if enabled and p>=0.0 else "door" if enabled and challenge_target==index else ""
				signal_node(actor).configure("gate",Rect2(Vector2.ZERO,pose.source.size),1.5/float(pose.scale),armed,str(enemy.ranged_phase)=="guard",action,p if p>=0.0 else challenge_pulse)
				if int(enemy.hp)<=0:signal_node(actor).clear()
			else:
				actor.scale*=actor_factor()
				var signal_art=actor.get_node_or_null("PatrolSignal")
				if signal_art!=null:signal_art.clear()
		return
	var kind := str(enemies[index].kind)
	var base := PatrolMotion.canvas_rect(kind,patrol_foot(index),actor_factor()) if PatrolMotion.grounded(kind) else concept_rect(index)
	var rect := actor_rect(index,base)
	draw_set_transform_matrix(finish_camera())
	var target := preload("res://redesign/faction_combat.gd").link_target(enemies,index)
	if target>=0:
		var start := enemy_position(index)+Vector2(-8,-10)*actor_factor()
		var end := enemy_position(target)+Vector2(8,-10)*actor_factor()
		var count := maxi(1,ceili(start.distance_to(end)/8.0))
		for dot in range(count+1):
			var point := start.lerp(end,float(dot)/count).snapped(Vector2(2,2))
			var armed:=int(enemies[index].get("support_left",3))==1
			draw_rect(Rect2(point,Vector2(2,2)),Color("c8b080",0.85) if armed else Color("82765b",0.65))
		if int(patrol_support.get("source",-1))==index and actor_motion_enabled() and not fast_forward:
			var point:=start.lerp(end,support_progress()).snapped(Vector2(2,2))
			draw_rect(Rect2(point-Vector2(1,1),Vector2(4,3)),Color("e1c58e"))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# Named enemies already use child CanvasItems. Keep ordinary machines in
	# that same depth stack: canvas draw order alone cannot put them over a boss.
	if not patrol_sprites.has(index):
		var sprite := Sprite2D.new()
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
		patrol_sprites[index] = sprite
	var actor: Sprite2D = patrol_sprites[index]
	actor.texture = patrol_texture(index)
	actor.position = (finish_camera() * rect.position).round()
	actor.scale = rect.size / actor.texture.get_size() * finish_camera().get_scale()
	actor.z_index = actor_layer(index)
	actor.modulate = actor_tint(index)
	actor.show()
	if kind in ["caster","stance"]:
		var enabled:=actor_motion_enabled() and not fast_forward
		var bounds: Rect2=PatrolMotion.BOUNDS[kind] if kind=="stance" else Rect2(Vector2.ZERO,actor.texture.get_size())
		var motion: Dictionary=pattern_motion.get(index,{})
		var action:=str(motion.get("stage","")) if enabled else ""
		var progress:=float(motion.get("progress",0.0))
		if kind=="caster" and int(patrol_support.get("source",-1))==index and enabled:action="support";progress=support_progress()
		var armed:=kind=="caster" and target>=0 and int(enemies[index].get("support_left",3))==1
		signal_node(actor).configure("artillery" if kind=="stance" else "watcher",bounds,1.0 if kind=="stance" else actor.texture.get_height()/46.0,armed,bool(enemies[index].get("stance_closed",false)),action,progress)
		if int(enemies[index].hp)<=0:signal_node(actor).clear()
	else:
		var signal_art=actor.get_node_or_null("PatrolSignal")
		if signal_art!=null:signal_art.clear()

func _draw_reinforcement_actor(index: int, rect: Rect2) -> void:
	var enemy: Dictionary = reinforcements[index]
	if not str(enemy.get("species","")).begins_with("patrol_"):
		super._draw_reinforcement_actor(index,rect)
		return
	var art := Pixel.texture(str(enemy.kind))
	var ratio := minf(24.0/art.get_width(),24.0/art.get_height())
	var extent := art.get_size()*ratio
	draw_texture_rect(art,Rect2((rect.position+Vector2(12,24)-Vector2(extent.x*0.5,extent.y)).round(),extent),false,Color("a7b6b5"))
