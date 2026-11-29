@tool
extends "res://redesign/samples/risk_battle_view.gd"
signal projectile_inspected(target_id: int)
const PressureArt = preload("res://redesign/pressure_projectile_art.gd")
const TOAD_ATLAS = preload("res://assets/art/actor_cohesion_20261005/pressure_toad_atlas_v2.png")
const TOAD_CELL_WIDTH := 887
# Align the atlas poses by their planted feet; inflation must not slide the body.
const TOAD_CHARGED_OFFSET := -40
const TOAD_SOURCE := Rect2(131, 301, 729, 485)
const TOAD_SIZE := Vector2(98, 67)
var pressure_origins: Dictionary = {}
var pressure_launch_distances: Dictionary = {}
var pressure_context := ""
var pressure_canvas_size := Vector2.ZERO
var pressure_region := 0

func sync(state: Dictionary, prediction: Dictionary = {}) -> void:
	var context := str([state.get("encounter_id", -1), state.get("floor", 0), state.get("seed", 0)])
	if context != pressure_context:
		pressure_origins.clear()
		pressure_launch_distances.clear()
		pressure_context = context
	super.sync(state, prediction)
	pressure_region = clampi(int(int(state.get("encounter_id", 0)) / 10000), 0, 4)
	_remember_pressure_launches(state)
	for uid in pressure_origins.keys():
		if not projectiles.any(func(p): return int(p.uid) == int(uid)): pressure_origins.erase(uid)
	if Ranged.is_projectile(_nearest()): target = _nearest()

func _remember_pressure_launches(state: Dictionary) -> void:
	# Existing action records already contain the real launch distance. Recover
	# it after loading, without adding fields to combat state or old saves.
	var missing: Array = []
	for projectile in projectiles:
		if not pressure_launch_distances.has(int(projectile.uid)): missing.append(int(projectile.uid))
	if missing.is_empty(): return
	var history: Array = state.get("history", [])
	for i in range(history.size() - 1, -1, -1):
		var command: Dictionary = history[i]
		if command.get("action", "") == "encounter": break
		for event in command.get("detail", {}).get("advance_events", []):
			if event.get("kind", "") != "projectile_launch": continue
			var uid := int(event.projectile.uid)
			if not missing.has(uid): continue
			pressure_launch_distances[uid] = float(event.projectile.distance)
			missing.erase(uid)
		if missing.is_empty(): break

func pressure_origin(projectile: Dictionary) -> Dictionary:
	if pressure_canvas_size != size:
		pressure_origins.clear()
		pressure_canvas_size = size
	var uid := int(projectile.uid)
	if pressure_origins.has(uid): return pressure_origins[uid]
	var source := int(projectile.get("source", -1))
	var origin := {"front": 48.0, "height": 48.0,
		"launch_distance": maxf(1.0, float(pressure_launch_distances.get(uid, projectile.distance)))}
	if source >= 0 and source < enemies.size():
		var bounds := actor_pick_rect(source)
		var feet := enemy_feet(source)
		# Authored firing poses recoil behind their idle muzzle. The registered
		# radius spans all poses, so returning to idle cannot swallow the slug.
		var factor: float = float(call("actor_factor")) if has_method("actor_factor") else 1.0
		origin.front = maxf(maxf(0.0, feet.x - bounds.position.x), _threat_radius(source) * factor)
		origin.height = maxf(12.0, feet.y - bounds.get_center().y)
	pressure_origins[uid] = origin
	return origin

func enemy_position(index: int) -> Vector2:
	if not Ranged.is_projectile(index): return super.enemy_position(index)
	var projectile := _visual_entity(index)
	if projectile.is_empty(): return player_muzzle()
	var origin := pressure_origin(projectile)
	# The model still starts at the launcher's distance. Place the visual body
	# outside its left silhouette, then converge to the player's impact point.
	var approach := clampf(float(projectile.distance) / minf(PressureArt.APPROACH_METRES, float(origin.launch_distance)), 0.0, 1.0)
	var offset := float(origin.front) + projectile_size(projectile).x * 0.5 + PressureArt.MUZZLE_GAP
	return Vector2(_threat_x(index) - offset * approach,
		lerpf(player_muzzle().y, player_feet().y - float(origin.height), approach)).round()

func projectile_profile(projectile: Dictionary) -> Dictionary:
	var source := int(projectile.get("source", -1))
	return PressureArt.profile(enemies[source] if source >= 0 and source < enemies.size() else {}, pressure_region)

func projectile_size(projectile: Dictionary) -> Vector2:
	var factor: float = float(call("actor_factor")) if has_method("actor_factor") else 1.0
	return PressureArt.display_size(projectile_profile(projectile), factor)

func projectile_pick_rect(projectile: Dictionary) -> Rect2:
	# The small human bullet keeps a full touch target without a floating label.
	var shape := projectile_size(projectile).max(Vector2(48, 48))
	return Rect2(enemy_position(Ranged.target_id(projectile)) - shape * 0.5, shape)

func enemy_head_y(index: int) -> float:
	if str(enemies[index].kind) == "spitter": return enemy_feet(index).y - TOAD_SIZE.y
	return super.enemy_head_y(index)

func toad_frame(enemy: Dictionary) -> int:
	# The model owns the timer. Interruption freezes the same visual preparation.
	return 1 if str(enemy.get("ranged_phase", "prepare")) == "prepare" and int(enemy.get("ranged_left", 2)) <= 1 else 0

func toad_rect(index: int) -> Rect2:
	return actor_rect(index, Rect2((enemy_feet(index) + _actor_offset(index) - Vector2(TOAD_SIZE.x / 2, TOAD_SIZE.y)).round(), TOAD_SIZE))

func _draw_enemy_actor(index: int, foot: Vector2, lift: float, stride: float) -> void:
	if str(enemies[index].kind) != "spitter":
		super._draw_enemy_actor(index, foot, lift, stride)
		return
	var source := TOAD_SOURCE
	source.position.x += (TOAD_CELL_WIDTH + TOAD_CHARGED_OFFSET) * toad_frame(enemies[index])
	draw_texture_rect_region(TOAD_ATLAS, toad_rect(index), source, actor_tint(index))

func _draw_projectiles(canvas: CanvasItem) -> void:
	for projectile in projectiles:
		if int(projectile.hp) <= 0: continue
		var index := Ranged.target_id(projectile)
		var point := enemy_position(index)
		var shape := projectile_size(projectile)
		Pixel.shadow(canvas, Vector2(point.x, player_feet().y), shape.x * 0.65)
		PressureArt.draw(canvas, point, projectile_profile(projectile), shape, index == target, Ranged.arrival(projectile) <= 1)

func _draw_impact(point: Vector2) -> void:
	if Ranged.is_projectile(float_target):
		var projectile := _visual_entity(float_target)
		if not projectile.is_empty():
			PressureArt.impact(self, point, pulse, projectile_profile(projectile), reduced_feedback or fast_forward)
			return
	super._draw_impact(point)

func _get_tooltip(at_position: Vector2) -> String:
	for projectile in projectiles:
		if int(projectile.hp) > 0 and projectile_pick_rect(projectile).has_point(at_position):
			return "발사체 · 도달 %d행동\n가장 가까운 표적이면 다음 공격탄으로 요격합니다.\n발사자를 처치해도 남으며, 플레이어에게 도달하면 패배합니다." % Ranged.arrival(projectile)
	return super._get_tooltip(at_position)

func _gui_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if inspection_enabled and pressed:
		for projectile in projectiles:
			if int(projectile.hp) > 0 and projectile_pick_rect(projectile).has_point(event.position):
				projectile_inspected.emit(Ranged.target_id(projectile))
				accept_event()
				return
	super._gui_input(event)

func _after_advance_tick(events: Array) -> void:
	var cursor := 0
	while cursor < events.size():
		var event: Dictionary = events[cursor]
		cursor += 1
		match str(event.kind):
			"projectile_move":
				# One enemy tick advances all existing projectiles together. Keep
				# launches/recovery and separate ticks as distinct readable beats.
				var moves: Array = [event]
				while cursor < events.size():
					var following: Dictionary = events[cursor]
					if str(following.kind) != "projectile_move" or int(following.get("turn", 0)) != int(event.get("turn", 0)): break
					moves.append(following)
					cursor += 1
				await _play_projectile_moves(moves)
			"projectile_launch":
				projectiles = event.projectiles.duplicate(true) if event.has("projectiles") else [event.projectile.duplicate(true)]
				enemies[int(event.source)].ranged_phase = "waiting"
				enemies[int(event.source)].ranged_left = 0
				pressure_origins.erase(int(event.projectile.uid))
				pressure_launch_distances[int(event.projectile.uid)] = float(event.projectile.distance)
				_projectile_launch_frame(int(event.source),0.0)
				pressure_origin(event.projectile)
				caption = "발사 · 도달 %d행동" % Ranged.arrival(event.projectile)
				_feedback("projectile_launch", event)
				await _animate(0.24, func(t: float): _projectile_launch_frame(int(event.source),t))
				_projectile_launch_frame(int(event.source),-1.0)
			"ranged_prepare", "ranged_recover":
				enemies[int(event.target)].ranged_phase = str(event.phase)
				enemies[int(event.target)].ranged_left = int(event.left)
				visual_events.append(event.duplicate(true))
	_feedback("projectiles_updated", {"projectiles": projectiles.duplicate(true)})

func _play_projectile_moves(moves: Array) -> void:
	caption = "발사체 도달" if moves.any(func(event): return int(event.to) <= 0) else "발사체 접근"
	await _animate(0.28, func(t: float):
		var eased := t * t * (3.0 - 2.0 * t)
		for event in moves:
			var projectile := _visual_entity(int(event.target))
			if not projectile.is_empty(): projectile.distance = lerpf(float(event.from), float(event.to), eased)
	)
	for event in moves: visual_events.append(event.duplicate(true))

func _projectile_launch_frame(_source: int, _progress: float) -> void:
	pass
