extends Control
## A compact, readable combat board. The model resolves every action first; this
## view only presents copied state and never consumes RNG or invokes commands.
signal shot_started(result: Dictionary)
signal shot_impacted(result: Dictionary)
signal enemy_inspected(index: int)
signal reinforcement_inspected(index: int)
const Forecast = preload("res://redesign/forecast.gd")
const Ammo = preload("res://redesign/ammo_visual.gd")
const Content = preload("res://redesign/content.gd")
const Ranged = preload("res://redesign/ranged.gd")
const Art = preload("res://redesign/world_art.gd")
const Pixel = preload("res://redesign/pixel_art.gd")
const ActorMotion = preload("res://redesign/actor_motion.gd")
const MOLD_WRECKAGE = preload("res://assets/art/foundry_concepts_20261022/mold_worker_wreckage_20261110.png")
const EnemyThreat = preload("res://redesign/enemy_threat.gd")
const EnemyStatusIcons = preload("res://redesign/enemy_status_icons.gd")
const FINISH_MAX_ZOOM := 1.25
const FINISH_DURATION := 2.5
const FINISH_IMPACT_HOLD := 0.065
const FINISH_APPROACH := 0.20
const FINISH_RELEASE := 0.72
const BOTTOM_STATUS_HEIGHT := 30.0
var region := 0
var cohesive_actor_art := true
const ActorArtStyle = preload("res://redesign/actor_art_style.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
## 증폭 박자 (2026-11-16): how long an amplified hit shows its plain value before the final number.
const AMPLIFY_SECONDS := 0.11
const NUMBER_MARKS := false
## Short contact beats use the local presentation clock, not the machine's render time.
const HIT_FLASH_MS := 50
const FAST_HIT_TINT := Color(1.45, 1.35, 1.2, 1.0)
const SPARK_SECONDS := 0.16
const SHAKE_STEPS := [1.0, -1.0, 0.5, -0.5]
const SPARK_ANGLES := [180.0, 150.0, 210.0, 130.0, 230.0, 165.0, 195.0]
const BREAK_VELOCITIES := [Vector2(150, -280), Vector2(240, -170), Vector2(60, -340), Vector2(280, -80), Vector2(-50, -250), Vector2(190, -320), Vector2(110, -130)]
const FINISH_NUMBER := Color("f7e3a1")
const READOUT_CHIP := Vector2(36, 28)
const PartIconArt = preload("res://redesign/part_icon_art.gd")
var readout_layer: Node2D
var threat_readouts: Dictionary = {}
var proximity_warning_enabled := false
var proximity_warning: Dictionary = {}
var display_state: Dictionary = {}
var enemies: Array = []
var projectiles: Array = []
var reinforcements: Array = []
var forecast: Dictionary = {}
var target := -1
var caption := ""
# Routine event captions duplicate the HUD. Only training/art previews opt in.
var show_caption := false
var bullet := ""
var bullet_progress := 0.0
var projectile_target := -1
var wreckage_impact := false
var flash := 0.0
var float_text := ""
var float_color := Color.WHITE
var float_target := -1
var damage_popups: Array = []
var hit_hp_before: Dictionary = {}
var damage_anchors: Dictionary = {}
var pulse := 0.0
var readout_shown_at := 0
## Speed-scaled contact clock: holds with hitstop, without stretching the final flash/shake
## through the cinematic slow motion used by falling chunks and actors.
var contact_time := 0.0
var contact_started := -100.0
## Scene-clock seconds for impact effects, and the impact time of the current readouts.
var impact_time := 0.0
var impact_started := -100.0
var shake_at := -100.0
var shake_strength := 0.0
## Finish break (2026-11-17): chunks thrown from each body the finishing shot destroys.
var finish_breaks: Array = []
## Magazine crescendo (2026-11-17): the shot's place in this action and the kills so far.
var volley_index := 0
var volley_size := 0
var volley_kills := 0
## Parts that fired on the current impact; each draws a streak from its chip to the number.
var streak_parts: Array = []
var deployment_flash := 0.0
var new_enemy_indices: Array = []
var fast_forward := false
var speed_scale := 1.0
## 보통 is 0.8 since 2026-11-27, 빠르게 0.55: at or above this the full shake and white hit flash apply.
const NORMAL_SPEED_FLOOR := 0.7
var visual_events: Array = []
var first_shot: Dictionary = {}
var hovered := -1
var preview_targets: Array = []
var inspection_enabled := true
var info_buttons: Array[Button] = []
var reserve_buttons: Array[Button] = []
var chain_targets: Array = []
var compact_lanes := true
var compact_ui := false
var march_phase := 0.0
var impact_attribute := "physical"
var focus_flash := -1
# Retain a defeated threat's last anchor for its impact text until sync finishes.
var _last_threat_x: Dictionary = {}
var _plaque_layout_key := PackedFloat64Array()
var _plaque_lefts: Dictionary = {}
var actor_clock := 0.0
var moving_indices: Array = []
var actor_hit_strength := 0.0
var finish_allowed := false
var finish_consumed := false
var finish_active := false
var finish_progress := 0.0
var finish_focus := Vector2.ZERO
var finish_frame := Rect2()

## The world camera: finish zoom plus the impact shake. Numbers and HP plaques use
## readout_camera() so they never shake (presentation feel 2026-11-17).
func finish_camera() -> Transform2D:
	var shake := shake_offset()
	return readout_camera() if shake == Vector2.ZERO else readout_camera().translated(shake)

func shake_offset() -> Vector2:
	if shake_strength <= 0.0 or fast_forward or not actor_motion_enabled(): return Vector2.ZERO
	var step := floori((contact_time - shake_at) / 0.03)
	if step < 0 or step >= SHAKE_STEPS.size(): return Vector2.ZERO
	return Vector2(roundf(shake_strength * (1.0 if speed_scale >= NORMAL_SPEED_FLOOR else 0.5) * float(SHAKE_STEPS[step])), 0)

func readout_camera() -> Transform2D:
	if not finish_active or fast_forward or not actor_motion_enabled() or finish_frame.size==Vector2.ZERO: return Transform2D.IDENTITY
	var weight:=smoothstep(0.0,FINISH_APPROACH,finish_progress)*(1.0-smoothstep(FINISH_RELEASE,1.0,finish_progress))
	var ceiling:=minf(FINISH_MAX_ZOOM,minf((size.x-16.0)/maxf(1,finish_frame.size.x),(size.y-16.0)/maxf(1,finish_frame.size.y)))
	var zoom:=lerpf(1.0,maxf(1.0,ceiling),weight)
	var center:=size*0.5
	var offset:=center-center.lerp(finish_focus,weight*0.45)*zoom
	# Keep the drawn world covering the viewport and the entire defeated group in shot.
	var lower:Vector2=(size*(1.0-zoom)).max(Vector2(8,8)-finish_frame.position*zoom)
	var upper:Vector2=Vector2.ZERO.min(size-Vector2(8,8)-finish_frame.end*zoom)
	if lower.x<=upper.x: offset.x=clampf(offset.x,lower.x,upper.x)
	else: offset.x=clampf(offset.x,size.x*(1.0-zoom),0)
	if lower.y<=upper.y: offset.y=clampf(offset.y,lower.y,upper.y)
	else: offset.y=clampf(offset.y,size.y*(1.0-zoom),0)
	return Transform2D(Vector2(zoom,0),Vector2(0,zoom),offset.round())

func _frame_finish_targets(entries: Array = []) -> void:
	var points: Array[Vector2]=[]
	var defeated: Array = entries.filter(func(entry): return entry.kill).map(func(entry): return entry.target)
	for item in damage_popup_layout(entries, defeated):
		if not item.entry.kill: continue
		var index:=int(item.entry.target)
		points.append(enemy_position(index))
		var foot:=enemy_feet(index)
		var head:=enemy_head_y(index)
		var area:=Rect2(foot.x-64,head-6,128,foot.y-head+12).merge(item.bounds)
		finish_frame=area if finish_frame.size==Vector2.ZERO else finish_frame.merge(area)
	finish_focus=Vector2.ZERO
	for point in points: finish_focus+=point
	if not points.is_empty(): finish_focus/=points.size()

func visual_clock_scale() -> float:
	return lerpf(0.18,1.0,clampf((finish_progress-FINISH_RELEASE)/(1.0-FINISH_RELEASE),0,1)) if finish_active and not fast_forward else 1.0

func actor_motion_enabled() -> bool:
	return true

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not actor_motion_enabled(): return
	var previous_frame := int(actor_clock * 8.0)
	actor_clock = fmod(actor_clock + delta*visual_clock_scale(), 120.0)
	# Impact effects run on the scene clock: frozen in a hit stop, 0.18× in the finish slow
	# motion, and scaled by the combat speed like every other animation (2026-11-17).
	impact_time += delta * visual_clock_scale() / maxf(speed_scale, 0.01)
	if visual_clock_scale() > 0.0:
		contact_time += delta / maxf(speed_scale, 0.01)
	if int(actor_clock * 8.0) != previous_frame or not finish_breaks.is_empty() or impact_time - impact_started < SPARK_SECONDS: queue_redraw()

@export var minimum_battle_height: float = 264.0
func _ready() -> void:
	custom_minimum_size.y = minimum_battle_height
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	readout_layer = preload("res://redesign/combat_readout_layer.gd").new()
	readout_layer.board = self
	readout_layer.z_index = 10
	add_child(readout_layer)
	resized.connect(_place_info_buttons)
	mouse_exited.connect(func(): hovered = -1; queue_redraw())

func sync(state: Dictionary, prediction: Dictionary = {}) -> void:
	finish_allowed=false
	finish_consumed=false
	finish_active=false
	# Chunks of the last kill keep falling after the action syncs; drop only finished ones.
	finish_breaks = finish_breaks.filter(func(item): return impact_time - float(item.at) < float(item.get("life", 1.0)))
	finish_progress=0.0
	finish_focus=Vector2.ZERO
	finish_frame=Rect2()
	damage_popups.clear()
	shake_strength = 0.0
	contact_started = contact_time - 1.0
	hit_hp_before.clear()
	damage_anchors.clear()
	wreckage_impact = false
	display_state = {"course": state.get("course", false), "floor": state.floor, "gun": state.gun, "outfit": state.get("outfit", "work"), "combat_revision": state.get("combat_revision",0)}
	display_state.fire_zones=state.get("fire_zones",[]).duplicate(true)
	var threat := EnemyThreat.snapshot(state, proximity_warning_enabled)
	threat_readouts = threat.intents
	proximity_warning = threat.proximity
	enemies = state.enemies.duplicate(true)
	projectiles = state.get("projectiles", []).duplicate(true)
	_last_threat_x.clear()
	_plaque_layout_key.clear()
	_plaque_lefts.clear()
	moving_indices.clear()
	actor_hit_strength = 0.0
	reinforcements = state.get("reinforcements", []).duplicate(true)
	forecast = prediction.duplicate(true)
	target = -1 if state.gun == "scatter" else _nearest()
	if not forecast.get("shots", []).is_empty():
		var next: Dictionary = forecast.shots[0]
		if next.has("wreckage_hit"): target = int(next.target)
		elif float(next.get("wreckage_probability", 0.0)) >= 0.999999: target = int(next.targets[0].target)
	caption = ""
	compact_lanes = true
	_rebuild_info_buttons()
	queue_redraw()

func _alive_indices() -> Array:
	var result: Array = []
	for i in range(enemies.size()):
		if int(enemies[i].hp) > 0: result.append(i)
	return result

func _lane(index: int) -> int:
	if index < 0 or index >= enemies.size(): return 0
	return clampi(int(enemies[index].get("lane", index % 4)), 0, 3)

func _rebuild_info_buttons() -> void:
	for button in info_buttons + reserve_buttons:
		remove_child(button)
		button.queue_free()
	info_buttons.clear()
	reserve_buttons.clear()
	for i in _alive_indices():
		var button := Button.new()
		button.name = "enemy_info_%d" % i
		button.flat = true
		for button_state in ["normal", "hover", "pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(button_state, StyleBoxEmpty.new())
		button.tooltip_text = _enemy_text(i)
		button.disabled = not inspection_enabled
		button.pressed.connect(func():
			if inspection_enabled: enemy_inspected.emit(i)
		)
		button.mouse_entered.connect(func(): hovered = i; queue_redraw())
		button.mouse_exited.connect(func(): hovered = -1; queue_redraw())
		button.focus_entered.connect(func(): hovered = i; queue_redraw())
		button.focus_exited.connect(func(): hovered = -1; queue_redraw())
		add_child(button)
		info_buttons.append(button)
	for i in range(reinforcements.size()):
		var button := Button.new()
		button.name = "reserve_info_%d" % i
		button.flat = true
		for button_state in ["normal", "hover", "pressed", "disabled"]:
			button.add_theme_stylebox_override(button_state, StyleBoxEmpty.new())
		button.tooltip_text = "증원 %d · %s\nHP %d · 장갑 %d · 진입 거리 %dm\n%s" % [i + 1, reinforcements[i].name, reinforcements[i].hp, reinforcements[i].def, reinforcements[i].distance, Content.enemy_rule(reinforcements[i],display_state)]
		button.disabled = not inspection_enabled
		button.pressed.connect(func():
			if inspection_enabled: reinforcement_inspected.emit(i)
		)
		add_child(button)
		reserve_buttons.append(button)
	_place_info_buttons()

func _place_info_buttons() -> void:
	for button in info_buttons:
		var index := int(button.name.trim_prefix("enemy_info_"))
		if index >= 0 and index < enemies.size():
			button.position = enemy_plaque(index).position
			button.size = enemy_plaque(index).size
	for i in range(reserve_buttons.size()):
		reserve_buttons[i].position = reinforcement_strip_rect().position + Vector2(144 + i * 28, 0)
		reserve_buttons[i].size = Vector2(26, 28)

func reinforcement_strip_rect() -> Rect2:
	# The bottom status row stays reserved even after the last arrival, so
	# actors and distance labels do not jump when the reserve count changes.
	var width := 148.0 + reinforcements.size() * 28.0
	return Rect2(Vector2(size.x - width - 8, size.y - BOTTOM_STATUS_HEIGHT).round(), Vector2(width, 28))

func _inspection_order() -> Array:
	var order := _alive_indices()
	order.sort_custom(func(a, b): return actor_layer(a) > actor_layer(b))
	return order

func actor_pick_rect(index: int) -> Rect2:
	return Rect2(enemy_position(index) - Vector2(50, 55), Vector2(100, 100))

func _enemy_at(point: Vector2) -> int:
	# Separated HP controls always win over an overlapping body.
	for i in _alive_indices():
		if enemy_plaque(i).has_point(point): return i
	for i in _inspection_order():
		if actor_pick_rect(i).has_point(point): return i
	return -1

func _enemy_text(index: int) -> String:
	var e: Dictionary = status_enemy(index)
	var weakness := " · 전기 약점 +2" if str(e.get("weakness", "")) == "electric" else ""
	var focus := "\n집중 %d/3 · 3회 적중마다 추가 피해 4" % int(e.get("focus_hits", 0)) if str(display_state.get("gun", "")) == "burst" and not Content.WeaponRoles.enabled(display_state) else ""
	return "%s\nHP %d/%d · 장갑 %d · 화상 %d%s\n거리 %dm · 기본 접근 %dm\n%s%s\n누르면 상세 정보를 엽니다" % [e.name, e.hp, e.max_hp, e.def, e.burn, weakness, roundi(e.distance), e.speed, Content.enemy_rule(e,display_state) + "\n" + str(threat_readouts.get(index, {}).get("detail", "")), focus]

func _get_tooltip(at_position: Vector2) -> String:
	var index := _enemy_at(at_position)
	return _enemy_text(index) if index >= 0 and inspection_enabled else ""

func _gui_input(event: InputEvent) -> void:
	if not inspection_enabled: return
	if event is InputEventMouseMotion:
		hovered = _enemy_at(event.position)
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index := _enemy_at(event.position)
		if index >= 0:
			enemy_inspected.emit(index)
			accept_event()

func _nearest() -> int:
	var index := -1
	var distance := INF
	for i in range(enemies.size()):
		if enemies[i].hp > 0 and enemies[i].distance < distance:
			index = i
			distance = enemies[i].distance
	for projectile in projectiles:
		if int(projectile.hp) > 0 and float(projectile.distance) <= distance:
			index = Ranged.target_id(projectile)
			distance = float(projectile.distance)
	return index

func _visual_entity(index: int) -> Dictionary:
	return Ranged.entity({"enemies": enemies, "projectiles": projectiles}, index)

func _actor_hit(index: int) -> float:
	return actor_hit_strength * (1.0 - pulse) if index == float_target else 0.0

func actor_rect(index: int, rect: Rect2) -> Rect2:
	if not actor_motion_enabled(): return rect
	var death := pulse if int(enemies[index].hp) <= 0 else 0.0
	return ActorMotion.enemy_rect(rect, str(enemies[index].kind), actor_clock + index * 0.7, march_phase if moving_indices.has(index) else 0.0, _actor_hit(index), death)

func actor_layer(index: int) -> int:
	return 6 if index == hovered else 5 if index == target else 1 + _lane(index)

func actor_tint(index: int) -> Color:
	# A struck body flashes white for ~3 frames before it recoils (2026-11-17). Dark outline
	# pixels stay dark under the bright modulate, so the silhouette keeps its shape.
	# '빠르게' (speed_scale 0.55): shots come close together and repeated white flashes hurt the eyes
	# (user, 2026-11-17). There the body only brightens warmly.
	if actor_motion_enabled() and not fast_forward and hit_flashing(index):
		return Color(4.0, 4.0, 4.0, 1.0) if speed_scale >= NORMAL_SPEED_FLOOR else FAST_HIT_TINT
	var hit := _actor_hit(index) if index == float_target and actor_motion_enabled() else (0.4 if index == hovered else 0.0)
	return Color(1.0 + hit * 0.3, 1.0 + hit * 0.2, 1.0 + hit * 0.1, 1.0 - pulse if int(enemies[index].hp) <= 0 else 1.0)

func _draw_enemy_actor(index: int, foot: Vector2, lift: float, _stride: float) -> void:
	var kind := str(enemies[index].kind)
	var texture := Pixel.texture(kind)
	if texture == null: return
	var rect := Pixel.sprite_rect(kind, foot - Vector2(0, lift) + _actor_offset(index))
	draw_texture_rect(texture, actor_rect(index, rect), false, actor_tint(index))

func _draw_reinforcement_actor(index: int, rect: Rect2) -> void:
	var art := Pixel.texture(str(reinforcements[index].kind))
	if art == null: return
	var extent := art.get_size()
	var fitted := extent * minf(24.0 / extent.x,22.0 / extent.y)
	draw_texture_rect(art,Rect2(rect.position+(rect.size-fitted)*0.5,fitted),false,Color("869ea8"))

func ground_y() -> float:
	return size.y - 76.0 - BOTTOM_STATUS_HEIGHT

func _threat_order() -> Array:
	var order := _alive_indices()
	for projectile in projectiles:
		if int(projectile.hp) > 0: order.append(Ranged.target_id(projectile))
	order.sort_custom(func(a: int, b: int):
		var a_distance := float(_visual_entity(a).distance)
		var b_distance := float(_visual_entity(b).distance)
		if a_distance != b_distance: return a_distance < b_distance
		# Match model.target_index(): projectiles win ties, then enemy identity.
		if Ranged.is_projectile(a) != Ranged.is_projectile(b): return Ranged.is_projectile(a)
		return a > b if Ranged.is_projectile(a) else a < b
	)
	return order

func _distance_x(distance: float) -> float:
	# One fixed axis: other actors, deaths and deployments never move this anchor.
	# Compress only the distant tail instead of clamping pushed actors at 32m.
	var span := maxf(0.0, size.x - 426.0)
	return 186.0 + minf(maxf(distance, 0.0), 32.0) / 32.0 * span + (80.0 * (1.0 - exp(-(distance - 32.0) / 24.0)) if distance > 32.0 else 0.0)

func _threat_radius(index: int) -> float:
	return 28.0 if Ranged.is_projectile(index) else 75.0

func _threat_x(index: int) -> float:
	var entity := _visual_entity(index)
	if int(entity.get("hp", 0)) > 0:
		_last_threat_x[index] = _distance_x(float(entity.get("distance", 0)))
	return float(_last_threat_x.get(index, _distance_x(float(entity.get("distance", 0)))))

func enemy_feet(index: int) -> Vector2:
	# All bodies share the illustrated walkway. Lane only controls drawing order.
	return Vector2(_threat_x(index), player_feet().y).round()

func enemy_position(index: int) -> Vector2:
	return enemy_feet(index) - Vector2(0, 48)

func _wreckage_rect(index: int) -> Rect2:
	var extent := (MOLD_WRECKAGE.get_size() * clampf(size.y / 270.0, 0.72, 1.0)).round()
	return Rect2((enemy_feet(index) - Vector2(extent.x * 0.5, extent.y)).round(), extent)

func _wreckage_point(index: int) -> Vector2:
	return _wreckage_rect(index).get_center()

func _draw_wreckage() -> void:
	for i in range(enemies.size()):
		if int(enemies[i].get("wreckage", 0)) <= 0: continue
		var rect := _wreckage_rect(i)
		Pixel.shadow(self, enemy_feet(i), rect.size.x - 12.0)
		var opacity:=1.0
		if actor_motion_enabled() and not fast_forward and damage_popups.any(func(entry):return int(entry.target)==i and bool(entry.kill)):
			opacity=lerpf(0.2,1.0,clampf(pulse,0.0,1.0))
		# Cover blocks immediately in the model; its original art emerges while
		# the defeated body fades, before the next input becomes available.
		draw_texture_rect(MOLD_WRECKAGE, rect, false,Color(1,1,1,opacity))

func _draw_wreckage_readouts(canvas: CanvasItem) -> void:
	for i in range(enemies.size()):
		var stacks := int(enemies[i].get("wreckage", 0))
		if stacks <= 0: continue
		var foot := enemy_feet(i)
		var rect := _wreckage_rect(i)
		var plate := Rect2(Vector2(clampf(foot.x - 29, 4, size.x - 62), rect.position.y - 23), Vector2(58, 19))
		canvas.draw_rect(plate, Color("211d1a"))
		canvas.draw_string(FONT, plate.position + Vector2(2, 14), "잔해 %d" % stacks, HORIZONTAL_ALIGNMENT_CENTER, 54, 14, Color("dec39a"))
		if i == target:
			for side in [-1, 1]:
				var corner := foot + Vector2(side * (rect.size.x * 0.5 + 2.0), 3)
				canvas.draw_polyline(PackedVector2Array([corner - Vector2(0, 6), corner, corner - Vector2(side * 7, 0)]), Color("edc47a"), 2, false)

func _apply_wreckage_spawns(stacks: Dictionary) -> void:
	for index in stacks: enemies[int(index)].wreckage = int(stacks[index])

func distance_label_rect(index: int) -> Rect2:
	# One ground-aligned baseline: never follows idle bob, recoil or sprite height.
	var height := ceilf(FONT.get_height(20)) + 4.0
	return Rect2(Vector2(clampf(enemy_feet(index).x - 40, 4, size.x - 84), size.y - height - 2 - BOTTOM_STATUS_HEIGHT).round(), Vector2(80, height))

func _over_plaque(rect: Rect2) -> bool:
	for other in _alive_indices():
		if rect.intersects(enemy_plaque(other)): return true
	return false

func hit_flashing(index: int) -> bool:
	if fast_forward or not actor_motion_enabled() or contact_time - contact_started >= HIT_FLASH_MS / 1000.0: return false
	return damage_popups.any(func(entry): return int(entry.target) == index and int(entry.amount) > 0)

## Warm metal sparks thrown back toward the shooter from the struck body (2026-11-17).
## Deterministic angles; no random stream.
func _draw_hit_sparks(canvas: CanvasItem) -> void:
	if damage_popups.is_empty() or not actor_motion_enabled() or fast_forward: return
	var t := (impact_time - impact_started) / SPARK_SECONDS
	if t >= 1.0 or t < 0.0: return
	var eased := 1.0 - pow(1.0 - t, 2.0)
	for entry in damage_popups:
		if int(entry.amount) <= 0 or str(entry.get("kind", "")) != "shot": continue
		var index := int(entry.target)
		if _visual_entity(index).is_empty(): continue
		var point: Vector2 = damage_anchors.get(index, enemy_position(index)) + Vector2(-10, -4)
		# Steam quality (2026-11-24): one more spark, thrown further and larger at first, so a plain hit
		# reads at desk distance (3 sparks of 4px were lost on a 1080p stage).
		var count := mini(SPARK_ANGLES.size(), 4 + int(entry.get("emphasis", 0)) + int(entry.get("crescendo", 0)))
		for n in range(count):
			var angle := deg_to_rad(float(SPARK_ANGLES[n]))
			var reach := (12.0 + 30.0 * eased) * (1.0 - 0.12 * n)
			var at := point + Vector2(cos(angle), sin(angle)) * reach + Vector2(0, 10.0 * t * t)
			var side := 6.0 if t < 0.35 else 4.0 if t < 0.7 else 2.0
			canvas.draw_rect(Rect2((at - Vector2(side, side) * 0.5).round(), Vector2(side, side)), Color("f4ead0").lerp(Color("edc47a"), t) * Color(1, 1, 1, 1.0 - t))

## The finishing body breaks: stepped metal chunks fly away from the shot, fall and rest on the
## floor, then fade. Fixed velocities, no random stream. On the scene clock (impact_time): in the
## finish they rise slowly through the 0.18× slow motion while the camera holds, then fall as time
## returns and the camera pulls out (user: 파편과 슬로우·확대 싱크, 2026-11-17).
func _draw_finish_breaks(canvas: CanvasItem) -> void:
	if finish_breaks.is_empty() or not actor_motion_enabled() or fast_forward: return
	for item in finish_breaks:
		# Plain kills throw lighter chunks: the finish's dark ramp vanished against the stage.
		var ramp: Array = [Color("2b343a"), Color("6f7f86"), Color("b9b6a2"), Color("a8693f")] if item.get("finish", true) else [Color("6f7f86"), Color("b9b6a2"), Color("e6dcc0"), Color("c98a55")]
		var t := impact_time - float(item.at)
		var life := float(item.get("life", 1.0))
		var gravity := float(item.get("gravity", 900.0))
		if t < 0.0 or t > life: continue
		var fade := 1.0 - smoothstep(life * 0.7, life, t)
		var scale_value: float = item.scale
		for n in range(int(item.get("count", BREAK_VELOCITIES.size()))):
			var velocity: Vector2 = BREAK_VELOCITIES[(n + int(item.seed)) % BREAK_VELOCITIES.size()] * scale_value
			velocity.y *= float(item.get("lift", 1.0))
			var side := roundf((10.0 - (n % 3) * 2.0) * scale_value)
			# Chunks start at the body's edge, so the break reads on the impact frame itself.
			var origin: Vector2 = item.center + velocity.normalized() * 26.0 * scale_value
			var at: Vector2 = origin + Vector2(velocity.x * t, velocity.y * t + 0.5 * gravity * t * t)
			var floor_y: float = float(item.floor) - side
			if at.y > floor_y:
				# Landed: stop where it first touched the floor.
				var land := (-velocity.y + sqrt(maxf(0.0, velocity.y * velocity.y + 2.0 * gravity * (floor_y - origin.y)))) / gravity
				at = Vector2(origin.x + velocity.x * land, floor_y)
			var chunk := Rect2(at.round(), Vector2(side, side))
			canvas.draw_rect(chunk.grow(1), Color(Color("0b1214"), fade))
			canvas.draw_rect(chunk, Color(ramp[n % 3], fade))
			canvas.draw_rect(Rect2(chunk.position, Vector2(side, 2)), Color(ramp[2] if n % 3 != 2 else ramp[3], fade))

func enemy_body_rect(index: int) -> Rect2:
	var kind := str(enemies[index].kind)
	var lift := 18.0 if kind in ["caster", "absorber", "stance"] else 0.0
	return Pixel.sprite_rect(kind, enemy_feet(index) - Vector2(0, lift))

func enemy_head_y(index: int) -> float:
	var kind := str(enemies[index].kind)
	var lift := 18.0 if kind in ["caster", "absorber", "stance"] else 0.0
	return Pixel.sprite_rect(kind, enemy_feet(index) - Vector2(0, lift)).position.y

func enemy_hud_width(_index: int) -> float:
	return minf(160, (size.x - 244.0) / 4.0 - 8)

func status_enemy(index: int) -> Dictionary:
	return preload("res://redesign/faction_combat.gd").view_enemy(enemies,index)

func enemy_status_layout(index: int) -> Dictionary:
	var width := enemy_hud_width(index)
	var hp_right := 31.0 + FONT.get_string_size(str(int(enemies[index].hp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 10.0
	var right := width - 7.0
	var row := 0
	var cells: Array = []
	for entry in EnemyStatusIcons.entries(status_enemy(index)):
		var cell_width := 25.0 + ceilf(FONT.get_string_size(str(entry.value), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x)
		if right - cell_width < (hp_right if row == 0 else 7.0):
			row += 1
			right = width - 7.0
		cells.append({"entry": entry, "x": right - cell_width, "row": row, "width": cell_width})
		right -= cell_width + 8.0
	return {"extra": row * 28.0, "cells": cells}

func _layout_plaques() -> void:
	var order := _alive_indices()
	var key := PackedFloat64Array([size.x])
	for id in order:
		key.append_array(PackedFloat64Array([id, enemy_feet(id).x, _lane(id), enemy_hud_width(id)]))
	if key == _plaque_layout_key: return
	_plaque_layout_key = key
	order.sort_custom(func(a, b):
		if is_equal_approx(enemy_feet(a).x, enemy_feet(b).x): return _lane(a) < _lane(b)
		return enemy_feet(a).x < enemy_feet(b).x
	)
	var lefts: Dictionary = {}
	var edge := 238.0
	for i in order:
		var current_width := enemy_hud_width(i)
		lefts[i] = maxf(edge, enemy_feet(i).x - current_width * 0.5)
		edge = float(lefts[i]) + current_width + 8
	edge = size.x - 8.0
	order.reverse()
	for i in order:
		lefts[i] = minf(float(lefts[i]), edge - enemy_hud_width(i))
		edge = float(lefts[i]) - 8
	_plaque_lefts = lefts

func enemy_plaque(index: int) -> Rect2:
	_layout_plaques()
	var width := enemy_hud_width(index)
	var height := 74.0 + float(enemy_status_layout(index).extra)
	return Rect2(Vector2(float(_plaque_lefts.get(index, 238)), maxf(12, enemy_head_y(index) - height - 12)).round(), Vector2(width, height).floor())

func _draw_backdrop() -> void:
	Pixel.backdrop(self, Rect2(Vector2.ZERO, size), ground_y())

func player_feet() -> Vector2:
	return Vector2(76, ground_y() + 36)

func player_muzzle() -> Vector2:
	return player_feet() + Vector2(68 - roundf(flash * 4), -76)

func _draw_player(player_foot: Vector2) -> void:
	Pixel.shadow(self, player_foot, 64)
	Pixel.sprite(self, "reclaimer", player_foot - Vector2(roundf(flash * 4), 0))

func _draw_fire_zones()->void:
	for zone in display_state.get("fire_zones",[]):
		var from:=roundf(_distance_x(maxf(0,float(zone.center)-float(zone.radius))))
		var to:=roundf(_distance_x(float(zone.center)+float(zone.radius)))
		var foot:=roundf(player_feet().y)
		draw_rect(Rect2(from,foot-3,maxf(6,to-from),4),Color("a55435"))
		for x in range(int(from),int(to)+1,10):
			draw_rect(Rect2(x,foot-7-(x%3)*2,4,7+(x%3)*2),Color("c38748"))
		for tick in range(int(zone.left)):draw_rect(Rect2(from+tick*6,foot+4,4,2),Color("e5b46f"))

func _draw() -> void:
	draw_set_transform_matrix(finish_camera())
	_draw_backdrop()
	_draw_finish_shade()
	_draw_fire_zones()
	_draw_wreckage()
	var muzzle := player_muzzle()
	_draw_player(player_feet())
	# The threshold is painted on the floor instead of a tall UI wall.
	for y in range(int(ground_y()) + 8, int(size.y - BOTTOM_STATUS_HEIGHT) - 18, 8):
		draw_rect(Rect2(170, y, 8, 4), Color("c57a62"))
	if flash > 0:
		_draw_muzzle_flash(muzzle)
	# Fixed depth order; defeated enemies do not reshuffle the surviving sprites.
	var ordered := _alive_indices()
	if not wreckage_impact and float_target >= 0 and float_target < enemies.size() and int(enemies[float_target].hp) <= 0:
		ordered.append(float_target)
	for entry in damage_popups:
		var index:=int(entry.target)
		if entry.kill and index>=0 and index<enemies.size() and not ordered.has(index): ordered.append(index)
	ordered.sort_custom(func(a, b): return actor_layer(a) < actor_layer(b))
	for i in ordered:
		var e: Dictionary = enemies[i]
		var foot := enemy_feet(i)
		var floating := str(e.kind) in ["caster", "absorber", "stance"]
		var defeated := int(e.hp) <= 0
		Pixel.shadow(self, foot, maxf(12.0, (76 if str(e.kind) == "wall" else 64) * (1.0 - pulse if defeated else 1.0)))
		if not defeated: _draw_enemy_ground(i, foot)
		var lift := 18.0 if floating else 0.0
		var stride := roundf(sin(march_phase + i) * 2.0) if march_phase != 0.0 else 0.0
		_draw_enemy_actor(i, foot, lift, stride)
		if defeated: continue
		if new_enemy_indices.has(i) and deployment_flash > 0:
			draw_rect(Rect2(foot - Vector2(48, 116), Vector2(96, 116)), Color(0.47, 0.79, 0.93, deployment_flash * 0.32), false, 2)
	if is_instance_valid(readout_layer): readout_layer.queue_redraw()
	if not reinforcements.is_empty():
		var reserve_rect := reinforcement_strip_rect()
		draw_rect(reserve_rect, Color("101e27"))
		draw_string(FONT, reserve_rect.position + Vector2(10, 21), "후속 %d기" % reinforcements.size(), HORIZONTAL_ALIGNMENT_LEFT, 126, 16, Color("acbbc1"))
		for i in range(reinforcements.size()):
			_draw_reinforcement_actor(i,Rect2(reserve_rect.position+Vector2(145+i*28,2),Vector2(24,24)))
	if not bullet.is_empty() and not _visual_entity(projectile_target).is_empty():
		var to := _wreckage_point(projectile_target) if wreckage_impact else enemy_position(projectile_target)
		_draw_projectile(projectile_origin(),to,bullet_progress)
	if not _visual_entity(float_target).is_empty():
		var point := _wreckage_point(float_target) if wreckage_impact else enemy_position(float_target)
		for secondary in chain_targets:
			if _visual_entity(int(secondary.target)).is_empty(): continue
			var other_point := enemy_position(int(secondary.target))
			_draw_secondary_packet(point,other_point,secondary)
		_draw_impact(point)
		if not is_instance_valid(readout_layer): _draw_damage_readouts()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if show_caption and not caption.is_empty():
		var caption_width := 210.0
		for index in _alive_indices(): caption_width = minf(caption_width, distance_label_rect(index).position.x - 18)
		draw_string(FONT, Vector2(10, size.y - 1), caption, HORIZONTAL_ALIGNMENT_LEFT, maxf(0, caption_width), 12, Color("acbbc1"))

func _draw_enemy_ground(_index: int, _foot: Vector2) -> void:
	pass

func _draw_surface_overlay(_canvas: CanvasItem) -> void:
	pass

func _draw_secondary_packet(from: Vector2, to: Vector2, packet: Dictionary) -> void:
	var kind:=str(packet.get("kind","arc"))
	_draw_secondary_link(player_muzzle() if kind in ["spread","burn_transfer"] else from,to,kind)

func _draw_secondary_link(from: Vector2, to: Vector2, kind: String) -> void:
	var color: Color = Color("dfb674") if kind in ["relay","overflow"] else Ammo.COLORS.arc if kind == "arc" else Color("87c9df")
	draw_line(from, to, Color(color, 1.0-pulse), 2, false)

func _capture_damage_anchors() -> void:
	damage_anchors.clear()
	for index in _alive_indices(): damage_anchors[index] = enemy_position(index)
	for index in range(enemies.size()):
		if int(enemies[index].get("wreckage", 0)) > 0: damage_anchors[index] = _wreckage_point(index)

func _set_damage_popups(result: Dictionary) -> void:
	damage_popups = _damage_entries(result)
	readout_shown_at = Time.get_ticks_msec()
	contact_started = contact_time
	impact_started = impact_time

## The existing number swap follows the rising audio cue's 0.11s landing in real time.
## Keep it independent of hitstop and the final slow motion.
func amplify_elapsed() -> float:
	return (Time.get_ticks_msec() - readout_shown_at) / 1000.0

func amplifying(entry: Dictionary) -> bool:
	# The finish shows its final number at once: a huge plain "2" deflated the climax (2026-11-17).
	if finish_active: return false
	return actor_motion_enabled() and not str(entry.get("base_number", "")).is_empty() and amplify_elapsed() < AMPLIFY_SECONDS

func _damage_entries(result: Dictionary) -> Array:
	var entries: Array = [preload("res://redesign/damage_readout.gd").entry(result)]
	var grouped: Dictionary = {}
	for secondary in result.get("secondary",[]):
		var key := int(secondary.target)
		if not grouped.has(key): grouped[key] = secondary.duplicate(true)
		else:
			var previous: Dictionary = grouped[key]
			var total := int(previous.damage)+int(secondary.damage)
			var blocks := int(previous.get("blocked_hits",0))+int(secondary.get("blocked_hits",0))
			var kind := str(previous.get("kind","arc")) if previous.get("kind","arc")==secondary.get("kind","arc") else "followup"
			grouped[key] = secondary.duplicate(true)
			grouped[key].damage = total
			grouped[key].blocked_hits = blocks
			grouped[key].kind = kind
	for secondary in grouped.values():
		entries.append(preload("res://redesign/damage_readout.gd").entry(secondary,str(secondary.get("kind","arc"))))
	return entries

func damage_popup_layout(entries: Array = [], defeated: Array = []) -> Array:
	var output: Array = []
	for entry in (damage_popups if entries.is_empty() else entries):
		var index := int(entry.target)
		if _visual_entity(index).is_empty(): continue
		# Impact text follows the struck body, independently of the HP-card layout.
		# Retain the impact point through death/reflow and subsequent knockback.
		var point: Vector2 = damage_anchors.get(index,enemy_position(index))
		var width := minf(160.0,size.x-8.0)
		var left := clampf(point.x-width*0.5,4,size.x-width-4)
		var emphasis:=int(entry.get("emphasis",0))
		var available := size.y-8
		# Whole multiples of the font's 16px grid (font audit 2026-11-15); the pop below is a brief
		# animation on top of a grid size.
		var font_size := int([32,48,48,64][emphasis])
		if finish_active and entry.kill: font_size=80
		# Steam quality (2026-11-24): the plain number punches in too (4 → 8), big ones harder (8 → 12).
		var pop_height := 12 if emphasis >= 2 else 8
		if entry.get("activated", false): pop_height += 4
		pop_height += 2 * int(entry.get("crescendo", 0))
		var pop := 0 if not actor_motion_enabled() else int(pop_height * (1.0 - clampf(pulse / 0.25, 0, 1)))
		# 증폭 박자: the amplified number pops harder, when it replaces the plain value.
		if actor_motion_enabled() and not str(entry.get("base_number", "")).is_empty():
			var grown := amplify_elapsed() - AMPLIFY_SECONDS
			pop = 0 if grown < 0 else int((pop_height + 8) * (1.0 - clampf(grown / 0.14, 0, 1)))
		while font_size > 16 and FONT.get_height(font_size+pop)+22 > available: font_size -= 16
		while font_size > 16 and FONT.get_string_size(entry.number,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size+pop).x > width: font_size -= 16
		font_size += pop
		var rise := 0.0 if not actor_motion_enabled() else roundf(4.0*(1.0-pulse)*(1.0-pulse))
		var extra_height := rise + 18.0 + (16.0 if not str(entry.get("ledger", "")).is_empty() else 0.0)
		var top_limit := 4.0
		if entry.get("activated", false) and index >= 0 and index < enemies.size() and int(enemies[index].hp) > 0:
			var plaque := enemy_plaque(index)
			var clear_top := plaque.end.y + 3.0
			var clear_height := size.y - clear_top - 4.0
			if left < plaque.end.x and left + width > plaque.position.x and FONT.get_height(24) + extra_height <= clear_height:
				while font_size - pop > 16 and FONT.get_height(font_size) + extra_height > clear_height: font_size -= 16
				top_limit = maxf(top_limit, clear_top)
		var height := FONT.get_height(font_size) + extra_height
		var bottom_limit := maxf(4.0, size.y - height - 4.0)
		# Stay above the lane badges and the reserve count drawn at the enemies' feet (2026-11-16).
		bottom_limit = maxf(top_limit, minf(bottom_limit, ground_y() - (height - rise) - 2.0))
		var top := clampf(point.y - height * 0.5, top_limit, bottom_limit)
		# 2026-11-16 presentation audit: a plain hit ("3", 32px) centred on the body blended into the
		# sprite. It sits above the head, on the background, instead.
		# Above the head when it clears the HP plaque; on short stages, in front of the body (the side
		# the shot came from).
		if emphasis == 0 and index >= 0 and index < enemies.size() and int(enemies[index].get("wreckage", 0)) <= 0:
			var block := height - rise
			var above := enemy_head_y(index) - 4.0 - block
			var clear := top_limit if int(enemies[index].hp) <= 0 else enemy_plaque(index).end.y + 3.0
			if above >= maxf(top_limit, clear): top = above
			else:
				var body := enemy_body_rect(index)
				var number_w := FONT.get_string_size(str(entry.number), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				if not str(entry.get("label", "")).is_empty(): number_w = maxf(number_w, FONT.get_string_size(fitted_label(str(entry.label), width), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
				left = clampf(body.position.x - 6.0 - number_w * 0.5 - width * 0.5, 4, size.x - width - 4)
		# 2026-11-16 presentation audit: two readouts of one volley never share a spot (a "1" over a
		# "15" read as "115"). Collide on the drawn text, not the 160px slot. A later readout steps
		# above an earlier one, then below, then to the side when the stage is too short.
		var content_w := FONT.get_string_size(str(entry.number), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if not str(entry.get("label", "")).is_empty(): content_w = maxf(content_w, FONT.get_string_size(fitted_label(str(entry.label), width), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
		if not str(entry.get("ledger", "")).is_empty(): content_w = maxf(content_w, FONT.get_string_size(str(entry.ledger), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
		content_w = minf(width, content_w + 8.0)
		# Kept off the HP plaques: when the lane-badge limit pushes a readout up into a plaque
		# (1170×540, 2026-11-16), it steps in front of the struck body instead.
		# Finish (2026-11-17): the finishing number never covers the body that breaks. Above the
		# head when the stage allows, otherwise in front of the body.
		if finish_active and entry.kill and index >= 0 and index < enemies.size():
			var body := enemy_body_rect(index)
			# Decide on the settled block (no pop, no rise) so the number never jumps sides mid-hold.
			var settled := FONT.get_height(80) + 18.0 + (16.0 if not str(entry.get("ledger", "")).is_empty() else 0.0)
			if body.position.y - 6.0 - settled >= top_limit: top = maxf(top_limit, body.position.y - 6.0 - (height - rise))
			else:
				# The widest line decides: the finishing ledger is wider than the number and used to
				# reach into the body on 844×390 (2026-11-17).
				var block_w := FONT.get_string_size(str(entry.number), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				if not str(entry.get("label", "")).is_empty(): block_w = maxf(block_w, FONT.get_string_size(fitted_label(str(entry.label), width), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
				if not str(entry.get("ledger", "")).is_empty(): block_w = maxf(block_w, FONT.get_string_size(str(entry.ledger), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 8.0)
				left = clampf(body.position.x - 8.0 - block_w * 0.5 - width * 0.5, 4, size.x - width - 4)
		elif index >= 0 and index < enemies.size() and int(enemies[index].get("wreckage", 0)) <= 0 and _over_plaque(Rect2(left + (width - content_w) * 0.5, top, content_w, height - rise)):
			left = clampf(enemy_body_rect(index).position.x - 6.0 - content_w * 0.5 - width * 0.5, 4, size.x - width - 4)
		# Part icons beside the number widen what other readouts must avoid.
		var icon_count := mini(2, (entry.get("parts", []) as Array).size())
		if icon_count > 0: content_w = minf(size.x - 8.0, content_w + 2.0 * (icon_count * (READOUT_CHIP.x + 4.0) + 6.0))
		var body_h := height - rise
		var content := func(l: float, t: float) -> Rect2: return Rect2(l + (width - content_w) * 0.5, t, content_w, body_h)
		for attempt in range(6):
			var hit: Rect2 = Rect2()
			for placed in output:
				if content.call(left, top).intersects(placed.content.grow(2)): hit = placed.content; break
			if hit.size == Vector2.ZERO: break
			var above := hit.position.y - body_h - 4.0
			var below := hit.end.y + 4.0
			if above >= top_limit: top = above
			elif below <= bottom_limit: top = below
			else:
				# No vertical room: beside the earlier readout, on the side with more space.
				var right_left := hit.end.x + 4.0 - (width - content_w) * 0.5
				var left_left := hit.position.x - 4.0 - content_w - (width - content_w) * 0.5
				left = clampf(right_left if hit.get_center().x < size.x * 0.5 else left_left, 4, size.x - width - 4)
		var baseline := Vector2(left,top+rise+FONT.get_ascent(font_size))
		var bounds := Rect2(left,top, width, height-rise)
		output.append({"entry":entry,"baseline":baseline.round(),"font_size":font_size,"bounds":bounds,"content":content.call(left, top)})
	return output

## The label under a number at the 16px grid: the parts that fit, in order, keeping 처치 last.
## Never shrinks the font below the grid (font audit 2026-11-15).
static func fitted_label(label: String, width: float, font: Font = null) -> String:
	if font == null: font = FONT
	if font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x <= width: return label
	var parts: Array = Array(label.split(" · "))
	var kill := parts.has("처치")
	parts.erase("처치")
	var kept: Array = []
	for part in parts:
		var trial: Array = kept + [part] + (["처치"] if kill else [])
		if font.get_string_size(" · ".join(trial), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x <= width: kept.append(part)
		else: break
	if kill: kept.append("처치")
	return " · ".join(kept) if not kept.is_empty() else str(parts[0]) if not parts.is_empty() else label

func _draw_damage_readouts(canvas: CanvasItem = null) -> void:
	if canvas == null: canvas = self
	for item in damage_popup_layout():
		var entry: Dictionary = item.entry
		var alpha := 1.0 if not actor_motion_enabled() else clampf((1.0-pulse)/0.24,0,1)
		var color := Color(entry.color,alpha)
		var at: Vector2 = item.baseline
		var width := float(item.bounds.size.x)
		var font_size := int(item.font_size)
		# 2026-11-16: the operator marks beside the number did not read; colour, size and the label
		# carry the enhancement instead.
		if NUMBER_MARKS: preload("res://redesign/impact_style.gd").number_marks(canvas,item,FONT,alpha)
		if finish_active and entry.kill: color = Color(FINISH_NUMBER, alpha)
		var shown := str(entry.number)
		if amplifying(entry):
			shown = str(entry.base_number)
			color = Color("e6e8d4", alpha)
		canvas.draw_string_outline(FONT,at,shown,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,5,Color("11222a",alpha))
		canvas.draw_string(FONT,at+Vector2(2,3),shown,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,Color("11222a",alpha))
		canvas.draw_string(FONT,at,shown,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,color)
		if not str(entry.label).is_empty():
			var label_at := at+Vector2(0,18)
			var label: String = fitted_label(str(entry.label), width)
			var label_size := 16
			canvas.draw_string_outline(FONT,label_at,label,HORIZONTAL_ALIGNMENT_CENTER,width,label_size,3,Color("11222a",alpha))
			canvas.draw_string(FONT,label_at,label,HORIZONTAL_ALIGNMENT_CENTER,width,label_size,Color(entry.get("label_color",entry.color),alpha))
		var ledger := str(entry.get("ledger",""))
		if not ledger.is_empty():
			# Calculation line under the label: base + additions, then multipliers.
			# Pixel font at 16; the line may be wider than the number, centred on it.
			var ledger_size := 16
			var ledger_width := minf(maxf(width, FONT.get_string_size(ledger,HORIZONTAL_ALIGNMENT_LEFT,-1,ledger_size).x+8), size.x-8)
			var ledger_left := clampf(at.x+width*0.5-ledger_width*0.5, 4, size.x-ledger_width-4)
			var ledger_at := Vector2(ledger_left, at.y+18+(16 if not str(entry.label).is_empty() else 0))
			canvas.draw_string_outline(FONT,ledger_at,ledger,HORIZONTAL_ALIGNMENT_CENTER,ledger_width,ledger_size,5,Color("11222a",alpha))
			canvas.draw_string(FONT,ledger_at,ledger,HORIZONTAL_ALIGNMENT_CENTER,ledger_width,ledger_size,Color("f1cf8a",alpha))
		if entry.kill and pulse < 0.45 and actor_motion_enabled():
			var center := Vector2(at.x+width*0.5,at.y-12)
			var spread := 26+roundf(pulse*18)
			for sign_x in [-1,1]:
				canvas.draw_rect(Rect2(center+Vector2(sign_x*spread,-8),Vector2(4,4)),color)
				canvas.draw_rect(Rect2(center+Vector2(sign_x*(spread+4),0),Vector2(6,2)),color)

## 2026-11-16 presentation audit ("원인과 결과가 떨어져 있다"): the chip of each part that fired
## lights, and a pixel streak runs from it to the number, arriving as the number grows.
## Screen space: the strip does not follow the finish camera, the number does.
func _draw_part_streaks(canvas: CanvasItem) -> void:
	if streak_parts.is_empty() or damage_popups.is_empty() or not actor_motion_enabled(): return
	var strip := get_node_or_null("PartStrip") as Control
	if strip == null or not strip.visible: return
	var layout := damage_popup_layout()
	if layout.is_empty(): return
	var item: Dictionary = layout[0]
	var goal: Vector2 = readout_camera() * (Vector2(item.baseline) + Vector2(float(item.bounds.size.x) * 0.5, -float(item.font_size) * 0.35))
	var elapsed := amplify_elapsed()
	var lit := Color("f3cf73")
	var order := 0
	for chip in strip.get_children():
		if not chip.visible or not streak_parts.has(str(chip.get_meta("part", ""))): continue
		var t := (elapsed - order * 0.03) / AMPLIFY_SECONDS
		order += 1
		if t <= 0.0 or t > 2.6: continue
		var chip_rect := Rect2(strip.position + chip.position, chip.size)
		var flash := 1.0 - clampf((t - 1.0) / 1.6, 0, 1)
		canvas.draw_rect(chip_rect.grow(2), Color(lit, 0.9 * flash), false, 2.0)
		canvas.draw_rect(chip_rect, Color(lit, 0.22 * flash))
		var source := chip_rect.get_center()
		var head := clampf(t, 0, 1)
		var tail := clampf(t - 0.45, 0, 1)
		if tail >= 1.0: continue
		var steps := maxi(1, int(source.distance_to(goal) / 6.0))
		for s in range(steps + 1):
			var f := float(s) / steps
			if f < tail or f > head: continue
			var near := (f - tail) / maxf(0.01, head - tail)
			var w := 2.0 if near < 0.5 else 4.0
			canvas.draw_rect(Rect2((source.lerp(goal, f) - Vector2(w, w) * 0.5).round(), Vector2(w, w)), Color(lit, 0.35 + 0.65 * near))

## 2026-11-16 (user: "파츠 아이콘 숫자 옆에 붙이는 것도 진행해 줘"): the icons of the parts that
## fired sit left of the number, in the part strip's chip style, from the moment the streak lands.
## Screen space, because the icon art resets the canvas transform.
func _draw_readout_parts(canvas: CanvasItem) -> void:
	if damage_popups.is_empty(): return
	var motion := actor_motion_enabled()
	var since := amplify_elapsed() - AMPLIFY_SECONDS if motion else 1.0
	if since < 0.0: return
	var alpha := 1.0 if not motion else clampf((1.0 - pulse) / 0.24, 0, 1)
	if alpha < 0.5: return
	var lit := Color("f3cf73")
	var cam := readout_camera()
	for item in damage_popup_layout():
		var entry: Dictionary = item.entry
		var ids: Array = entry.get("parts", [])
		if ids.is_empty(): continue
		var font_size := int(item.font_size)
		var width := float(item.bounds.size.x)
		var at: Vector2 = item.baseline
		var shown := str(entry.base_number) if amplifying(entry) else str(entry.number)
		var text_w := FONT.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var mid_y := at.y - FONT.get_ascent(font_size) * 0.45
		var number_left: Vector2 = cam * Vector2(at.x + (width - text_w) * 0.5, mid_y)
		var number_right: Vector2 = cam * Vector2(at.x + (width + text_w) * 0.5, mid_y)
		var count := mini(2, ids.size())
		var total := count * READOUT_CHIP.x + (count - 1) * 4.0
		var x := number_left.x - 6.0 - total
		if x < 4.0: x = number_right.x + 6.0
		var lift := 0.0 if not motion else roundf(6.0 * (1.0 - clampf(since / 0.12, 0, 1)))
		for n in range(count):
			var chip := Rect2(Vector2(x + n * (READOUT_CHIP.x + 4.0), number_left.y - READOUT_CHIP.y * 0.5 - lift).round(), READOUT_CHIP)
			canvas.draw_rect(chip, Color(0.031, 0.067, 0.067, 0.92))
			canvas.draw_rect(chip, lit, false, 2.0)
			PartIconArt.draw(canvas, str(ids[n]), chip.get_center().floor(), lit, 0.7)
		if ids.size() > count:
			var extra_at := Vector2(x - 4.0 - FONT.get_string_size("+%d" % (ids.size() - count), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, number_left.y + 6.0 - lift)
			canvas.draw_string_outline(FONT, extra_at, "+%d" % (ids.size() - count), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color("11222a"))
			canvas.draw_string(FONT, extra_at, "+%d" % (ids.size() - count), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, lit)

func _draw_projectiles(_canvas: CanvasItem) -> void:
	pass

func crowded_groups() -> Array:
	# Do not displace physical anchors to expose a hidden silhouette. Surface the
	# size of a heavily occluded group; each member still has its own HP control.
	var remaining := _alive_indices()
	var groups: Array = []
	while not remaining.is_empty():
		var members: Array = [remaining.pop_front()]
		var cursor := 0
		while cursor < members.size():
			var body := actor_pick_rect(int(members[cursor]))
			for other in remaining.duplicate():
				var next := actor_pick_rect(int(other))
				var common := body.intersection(next)
				if common.size.x >= minf(body.size.x, next.size.x) * 0.7 and common.size.y > 0:
					members.append(other)
					remaining.erase(other)
			cursor += 1
		if members.size() < 2: continue
		var center := 0.0
		for index in members: center += enemy_feet(int(index)).x
		center /= members.size()
		groups.append({"members": members, "rect": Rect2(clampf(center - 48, 4, size.x - 100), player_feet().y + 12, 96, 22)})
	return groups

func _draw_crowding(canvas: CanvasItem) -> void:
	for group in crowded_groups():
		var rect: Rect2 = group.rect
		_draw_hud_text(rect.position + Vector2(0, 17), "적 %d기 겹침" % group.members.size(), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, Color("b3c1b8"), canvas)

func _draw_enemy_marker(index: int, canvas: CanvasItem) -> void:
	if index != hovered and index != target and not preview_targets.has(index): return
	var foot := enemy_feet(index)
	var color := Color("f2eee3") if index == hovered or preview_targets.has(index) else Color("edc47a")
	for side in [-1, 1]:
		canvas.draw_rect(Rect2(foot + Vector2(side * 50 - 2, -8), Vector2(4, 12)), color)
		canvas.draw_rect(Rect2(foot + Vector2(side * 50 - (10 if side > 0 else 0), 0), Vector2(12, 4)), color)

func _draw_enemy_plaque(index: int, canvas: CanvasItem = null) -> void:
	if canvas == null: canvas = self
	var e: Dictionary = enemies[index]
	var rect := enemy_plaque(index)
	var p := rect.position
	var status_layout := enemy_status_layout(index)
	var baseline := p + Vector2(0, float(status_layout.extra))
	var ink := Color("e5e4d5")
	var accent := Color("dfbd7e")
	# The hit area stays generous, but has no visible panel or enclosing frame.
	_draw_hud_text(baseline + Vector2(7, 24), "HP", HORIZONTAL_ALIGNMENT_LEFT, 23, 13, Color("b3c1b8"), canvas)
	_draw_hud_text(baseline + Vector2(31, 25), str(int(e.hp)), HORIZONTAL_ALIGNMENT_LEFT, 64, 26, ink, canvas)
	var bar := Rect2(baseline + Vector2(7, 33), Vector2(rect.size.x - 14, 8))
	canvas.draw_rect(bar.grow(1), Color("15242b"))
	canvas.draw_rect(bar, Color("354b50"))
	if hit_hp_before.has(index) and int(hit_hp_before[index]) > int(e.hp):
		var old_ratio := clampf(float(hit_hp_before[index])/maxf(1,e.max_hp),0,1)
		canvas.draw_rect(Rect2(bar.position,Vector2(floorf(bar.size.x*old_ratio),8)),Color("edc47a",1.0-pulse))
	canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(e.hp) / maxf(1, e.max_hp), 0, 1), 8)), Color("a0b79b"))
	if str(display_state.get("gun", "")) == "burst" and not Content.WeaponRoles.enabled(display_state):
		for pip in range(3):
			var lit := pip < int(e.get("focus_hits", 0)) or focus_flash == index
			canvas.draw_rect(Rect2(baseline + Vector2(rect.size.x - 30 + pip * 8, 43), Vector2(5, 5)), accent if lit else Color("3b5055"))
	for placement in status_layout.cells:
		var entry: Dictionary = placement.entry
		var cell := baseline + Vector2(float(placement.x), 4.0 - int(placement.row) * 28.0)
		EnemyStatusIcons.draw_icon(canvas, cell, str(entry.icon), 3, true)
		_draw_hud_text(cell + Vector2(25, 18), str(entry.value), HORIZONTAL_ALIGNMENT_LEFT, 42, 18, EnemyStatusIcons.COLORS[entry.icon], canvas)
	var threat: Dictionary = threat_readouts.get(index, {})
	var warning := str(threat.get("text", "")) if inspection_enabled else ""
	if not warning.is_empty():
		_draw_hud_text(baseline + Vector2(7, 68), warning, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 14, 18, EnemyThreat.COLORS.get(threat.get("tone", "quiet"), Color.WHITE), canvas)
	# Only packed neighbours need a short connector; the repeated floor tag is gone.
	if absf(rect.get_center().x - enemy_feet(index).x) > 12:
		canvas.draw_line(Vector2(rect.get_center().x, rect.end.y).round(), Vector2(enemy_feet(index).x, enemy_head_y(index) - 3).round(), Color("dfbd7e") if index == hovered else Color("718e99"), 2 if index == hovered else 1, false)

func _draw_hud_text(position: Vector2, text: String, alignment: int, width: float, font_size: int, color: Color, canvas: CanvasItem = null) -> void:
	font_size = preload("res://redesign/line_skin.gd").hud_step(font_size)
	if canvas == null: canvas = self
	# A narrow dark contour protects glyphs on bright architecture without a box.
	canvas.draw_string(FONT, position + Vector2(1, 2), text, alignment, width, font_size, Color("102028"))
	canvas.draw_string_outline(FONT, position, text, alignment, width, font_size, 2, Color("102028"))
	canvas.draw_string(FONT, position, text, alignment, width, font_size, color)

func _draw_impact(point: Vector2) -> void:
	# Fixed geometry keeps visual effects independent from targeting RNG.
	var color: Color = Ammo.ATTRIBUTE_COLORS.get(impact_attribute, Color("e4bd72"))
	color.a = (1.0 - pulse) * 0.9
	for i in range(7):
		var direction := Vector2.from_angle(float(i) * TAU / 7.0 + 0.25)
		var start := point + direction * (10 + pulse * 24)
		var finish := start + direction * (5 + (1.0 - pulse) * 8)
		if impact_attribute == "electric":
			var middle := start.lerp(finish, 0.5) + direction.orthogonal() * 4
			draw_polyline(PackedVector2Array([start, middle, finish]), color, 2, true)
		elif impact_attribute == "fire":
			draw_colored_polygon(PackedVector2Array([start - direction.orthogonal() * 2, start + direction.orthogonal() * 2, finish]), color)
		else:
			draw_line(start, finish, color, 2, true)

# Presentation adapters can add feedback without resolving a second combat model.
func _actor_offset(_index: int) -> Vector2:
	return Vector2.ZERO

func _damage_font_size() -> int:
	return 25

func _damage_position(point: Vector2) -> Vector2:
	return point + Vector2(-40, -46 - roundf(pulse * 12))

func _draw_muzzle_flash(muzzle: Vector2) -> void:
	draw_rect(Rect2(muzzle-Vector2(2,4),Vector2(14,8)),Color(1,0.83,0.43,flash))
	draw_rect(Rect2(muzzle+Vector2(12,-2),Vector2(6,4)),Color(1,0.96,0.79,flash))

func projectile_origin() -> Vector2:
	return player_muzzle()

func _draw_projectile(origin: Vector2, to: Vector2, progress: float) -> void:
	var point:=origin.lerp(to,progress).round()
	draw_line((point-(to-origin).normalized()*minf(28,origin.distance_to(point))).round(),point,Ammo.COLORS[bullet],4,false)
	draw_rect(Rect2(point-Vector2(3,2),Vector2(6,4)),Color.WHITE)

func _launch_shot(_result: Dictionary) -> void:
	pass

func _prepare_shot(_result: Dictionary) -> void:
	pass

func _hold_impact(_result: Dictionary) -> void:
	pass

func _finish_shot() -> void:
	pass

func _draw_statuses(pos: Vector2, e: Dictionary) -> void:
	var x := pos.x + 28.0
	if int(e.get("barrier_max", 0)) > 0:
		for barrier_index in range(int(e.barrier_max)):
			var c := Color("63dce8") if barrier_index < int(e.get("barrier", 0)) else Color("38515d")
			draw_rect(Rect2(x + barrier_index * 6, pos.y - 26, 4, 8), c)
	if int(e.get("burn", 0)) > 0:
		var flame := Vector2(x + 3, pos.y - 8)
		draw_colored_polygon(PackedVector2Array([flame + Vector2(0, -7), flame + Vector2(5, 0), flame + Vector2(1, 7), flame + Vector2(-4, 3)]), Ammo.ATTRIBUTE_COLORS.fire)
		draw_string(FONT, flame + Vector2(7, 5), str(e.burn), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Ammo.ATTRIBUTE_COLORS.fire)

var _frame_clock: Node

## The frame tick this view's animations wait on; freed with the view (redesign/frame_clock.gd).
func _clock() -> Node:
	if _frame_clock == null or not is_instance_valid(_frame_clock):
		_frame_clock = preload("res://redesign/frame_clock.gd").new()
		_frame_clock.name = "FrameClock"
		add_child(_frame_clock, false, Node.INTERNAL_MODE_BACK)
	return _frame_clock

func _animate(duration: float, callback: Callable) -> void:
	var elapsed := 0.0
	var clock := _clock()
	while elapsed < duration:
		await clock.tick
		elapsed += get_process_delta_time() / maxf(speed_scale, 0.01) * (20.0 if fast_forward else 1.0)
		callback.call(minf(1.0, elapsed / duration))
		queue_redraw()

func _shot_ends_encounter(result: Dictionary) -> bool:
	if not finish_allowed or finish_consumed or not reinforcements.is_empty() or not actor_motion_enabled() or fast_forward: return false
	# Read the already resolved shot, including chained kills. Never reroll or
	# apply damage early: living actors and their HP remain visible until impact.
	var remaining: Dictionary = {int(result.target): int(result.hp)}
	for secondary in result.get("secondary", []): remaining[int(secondary.target)] = int(secondary.hp)
	if not _damage_entries(result).any(func(entry): return entry.kill): return false
	for index in _alive_indices():
		if int(remaining.get(index, enemies[index].hp)) > 0: return false
	# Projectiles are separate threats; don't announce victory while one remains.
	for projectile in projectiles:
		if int(remaining.get(Ranged.target_id(projectile), projectile.hp)) > 0: return false
	return true

func _begin_finish(entries: Array) -> void:
	finish_consumed=true
	finish_active=true
	finish_progress=0.0
	_frame_finish_targets(entries)
	visual_events.append({"kind":"finisher","targets":entries.filter(func(entry): return entry.kill).map(func(entry): return entry.target)})

func _fly_shot(result: Dictionary) -> void:
	if not _shot_ends_encounter(result):
		await _animate(0.19, func(t: float): bullet_progress = t; flash = 1.0 - t)
		return
	# The last fifth of the flight slows down while the camera approaches the
	# lethal target. Damage text/HP/death are still committed only by the impact.
	await _animate(0.19 * 0.8, func(t: float): bullet_progress = t * 0.8; flash = 1.0 - bullet_progress)
	if fast_forward:
		await _animate(0.19 * 0.2, func(t: float): bullet_progress = lerpf(0.8, 1.0, t); flash = 1.0 - bullet_progress)
		return
	_capture_damage_anchors()
	_begin_finish(_damage_entries(result))
	visual_events.append({"kind":"finish_approach","target":int(result.target)})
	await _animate(FINISH_DURATION * FINISH_APPROACH, func(t: float):
		finish_progress = t * FINISH_APPROACH
		bullet_progress = lerpf(0.8, 1.0, t)
		flash = 1.0 - bullet_progress
	)

func _impact_motion(duration: float, callback: Callable) -> void:
	var last_kill:=finish_allowed and not finish_consumed and reinforcements.is_empty() and _alive_indices().is_empty() and not projectiles.any(func(projectile): return int(projectile.hp)>0) and damage_popups.any(func(entry): return entry.kill)
	if not finish_active and (not last_kill or not actor_motion_enabled() or fast_forward):
		await _animate(duration,callback)
		return
	# Damage over time has no bullet flight; retain its on-impact entrance.
	if not finish_active: _begin_finish(damage_popups)
	var start_progress := finish_progress
	# Local presentation time only: simulation, UI input and Engine.time_scale stay intact.
	await _animate(FINISH_IMPACT_HOLD,func(_t:float): callback.call(0.0))
	await _animate(FINISH_DURATION*(1.0-start_progress)-FINISH_IMPACT_HOLD,func(t:float):
		finish_progress=lerpf(start_progress,1.0,t)
		# Read the number, complete death, then pull back. Death no longer waits
		# until the zoom-out to finish fading the target.
		var progress:=lerpf(0.0,0.2,clampf((finish_progress-start_progress)/(0.5-start_progress),0,1)) if finish_progress<0.5 else lerpf(0.2,1.0,clampf((finish_progress-0.5)/(FINISH_RELEASE-0.5),0,1))
		callback.call(progress)
	)
	finish_active=false
	finish_progress=0.0
	finish_focus=Vector2.ZERO
	finish_frame=Rect2()
	queue_redraw()

func _draw_finish_shade() -> void:
	if not finish_active or fast_forward: return
	var strength:=1.0-smoothstep(0.55,1.0,finish_progress)
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.025,0.04,0.05,0.23*strength))
	# Pixel-aligned edges belong to the battlefield; no HUD movement or white flash.
	for edge in [0.0,size.y-6]: draw_rect(Rect2(0,edge,size.x,6),Color(0.02,0.03,0.04,0.6*strength))

func play_action(before: Dictionary, after: Dictionary, results: Array, advance_events: Array, reloading: bool, deployments: Array = []) -> void:
	inspection_enabled = false
	first_shot = {}
	compact_lanes = false
	sync(before)
	finish_allowed=str(after.phase) in ["reward","won"] and after.get("reinforcements",[]).is_empty() and after.enemies.all(func(enemy): return int(enemy.hp)<=0)
	compact_lanes = false
	visual_events.clear()
	volley_size = results.size()
	volley_kills = 0
	var shot_number := 0
	for result in results:
		volley_index = shot_number
		shot_number += 1
		focus_flash = -1
		wreckage_impact = result.has("wreckage_hit")
		projectile_target = int(result.target)
		target = projectile_target
		bullet = str(result.id)
		bullet_progress = 0.0
		caption = "%s 발사" % Ammo.SHORT[bullet]
		shot_started.emit(result)
		visual_events.append({"kind": "shot", "id": bullet, "target": target})
		await _prepare_shot(result)
		flash = 1.0
		_launch_shot(result)
		await _fly_shot(result)
		bullet = ""
		_capture_damage_anchors()
		var enemy := _visual_entity(target)
		hit_hp_before[target] = int(enemy.hp)
		enemy.hp = result.hp
		if wreckage_impact: enemy.wreckage = int(result.wreckage_left)
		enemy.burn = result.get("burn", 0)
		if result.has("fire_zones"):display_state.fire_zones=result.fire_zones.duplicate(true)
		if result.has("slow_left"):enemy.slow_left=result.slow_left;enemy.slow_used=result.slow_used
		enemy.def = int(result.get("armor", enemy.get("def", 0)))
		if result.has("guard_armor"): enemy.guard_armor = int(result.guard_armor)
		if result.has("shell_armor"): enemy.shell_armor = int(result.shell_armor)
		if bool(enemy.get("stance", false)): enemy.stance_def = int(result.get("stance_def", enemy.stance_def))
		enemy.focus_hits = result.get("focus_after", 0)
		enemy.barrier = result.get("barrier", enemy.get("barrier", 0))
		if result.has("exposure_left"): enemy.exposure_left=int(result.exposure_left)
		if result.has("shield_open_left"): enemy.shield_open_left = int(result.shield_open_left)
		if int(result.get("interrupted", 0)) > 0:
			enemy.jammed = int(result.interrupted)
			enemy.disrupted = true
		chain_targets = result.get("secondary", []).duplicate(true)
		for secondary in chain_targets:
			if not hit_hp_before.has(int(secondary.target)): hit_hp_before[int(secondary.target)] = int(_visual_entity(int(secondary.target)).hp)
			_visual_entity(int(secondary.target)).hp = secondary.hp
			if secondary.has("barrier"): _visual_entity(int(secondary.target)).barrier = secondary.barrier
			if secondary.has("exposure_left"): _visual_entity(int(secondary.target)).exposure_left=int(secondary.exposure_left)
			if secondary.has("shield_open_left"): _visual_entity(int(secondary.target)).shield_open_left=int(secondary.shield_open_left)
			if secondary.has("focus_hits"): _visual_entity(int(secondary.target)).focus_hits = secondary.focus_hits
			if secondary.has("burn"): _visual_entity(int(secondary.target)).burn = secondary.burn
			if secondary.has("wreckage_left"): _visual_entity(int(secondary.target)).wreckage = int(secondary.wreckage_left)
			visual_events.append({"kind": "secondary", "target": secondary.target, "damage": secondary.damage, "hp": secondary.hp})
		_apply_wreckage_spawns(result.get("wreckage_spawn", {}))
		float_target = target
		impact_attribute = str(Content.AMMO[str(result.id)].attribute)
		float_text = "막힘" if int(result.get("blocked_hits", 0)) > 0 and result.damage == 0 else ("방어" if result.damage == 0 else "-%d" % result.damage)
		if result.has("exposure_left") and int(result.get("blocked_hits",0))>0 and result.damage==0:
			float_text="차폐 파손" if int(result.barrier)==0 else "차폐 −%d"%int(result.barrier_removed)
		if wreckage_impact: float_text = str(result.text)
		elif result.get("intercept", false): float_text = "요격"
		elif result.hp == 0: float_text += "  처치"
		elif not result.get("prepared_rounds", []).is_empty(): float_text = "다음 패 %d장 예약" % result.prepared_rounds.size()
		elif int(result.get("interrupted", 0)) > 0: float_text += " · 차단"
		elif int(result.get("transferred", 0)) > 0: float_text += " · 화상 이동"
		float_color = Color("63dce8") if int(result.get("blocked_hits", 0)) > 0 else (Color("f0b495") if result.damage == 0 else Color("d7eeae"))
		caption = "%s · %s" % [Ammo.SHORT[result.id], float_text]
		if int(result.get("focus_damage", 0)) > 0: focus_flash = target
		_set_damage_popups(result)
		streak_parts = result.get("part_effects", []).map(func(effect): return str(effect.id))
		# Weight on big hits and kills only: a 2px horizontal shake of the world (2026-11-17).
		var kills := damage_popups.filter(func(entry): return entry.kill).size()
		volley_kills += kills
		var last_shot := volley_size > 1 and volley_index == volley_size - 1 and int(result.get("damage", 0)) > 0
		for entry in damage_popups: entry["crescendo"] = mini(volley_index, 2)
		# Weight rises through the magazine: finish 3px, a second kill in one action 3px, any kill or
		# big hit 2px, the closing shot 1px.
		# Steam quality (2026-11-24): any shot that does damage also lands 1px. The first ten minutes
		# of a run are 3–4 damage 일반탄, which had no weight at all (feel_1920_x2 frames).
		var landed := damage_popups.any(func(entry): return int(entry.get("amount", 0)) > 0 and str(entry.get("kind", "")) == "shot")
		var strength := 3.0 if finish_active else 3.0 if kills > 0 and volley_kills >= 2 else 2.0 if kills > 0 or damage_popups.any(func(entry): return int(entry.get("emphasis", 0)) >= 2) else 1.0 if last_shot or landed else 0.0
		if strength > 0.0:
			shake_at = contact_time; shake_strength = strength
		for entry in damage_popups:
			var index := int(entry.target)
			if not entry.kill or index < 0 or index >= enemies.size(): continue
			var body := enemy_body_rect(index)
			# A finish breaks into seven chunks; any other kill throws three small ones.
			var chunk_scale := clampf(body.size.y / 96.0, 0.7, 1.6) * (1.0 if finish_active else 0.75)
			var gravity := 1500.0 if finish_active else 900.0
			# Short stages (844×390): the highest chunk peaks below the readouts at the top.
			var rise := 340.0 * chunk_scale
			var room := maxf(16.0, body.get_center().y - 26.0 * chunk_scale - 56.0)
			var lift := minf(1.0, sqrt(room / (rise * rise / (2.0 * gravity))))
			finish_breaks.append({"center": body.get_center(), "floor": enemy_feet(index).y, "scale": chunk_scale, "at": impact_time, "seed": index, "count": BREAK_VELOCITIES.size() if finish_active else 3, "life": 1.0 if finish_active else 0.8, "gravity": gravity, "lift": lift, "finish": finish_active})
		shot_impacted.emit(result)
		for effect in result.get("part_effects", []):
			visual_events.append({"kind": "part", "id": effect.id, "label": effect.label, "target": target, "bullet": result.id})
		visual_events.append({"kind": "impact", "target": target, "hp": result.hp, "push": result.push})
		await _hold_impact(result)
		var distance := float(enemy.distance)
		await _impact_motion(0.36, func(t: float): pulse = t; enemy.distance = lerpf(distance, distance + float(result.push), t))
		float_target = -1
		damage_popups.clear()
		streak_parts.clear()
		hit_hp_before.clear()
		chain_targets.clear()
		pulse = 0.0
		focus_flash = -1
		wreckage_impact = false
		_finish_shot()
	await _play_advance(before, after, advance_events, reloading)
	enemies = after.enemies.duplicate(true)
	projectiles = after.get("projectiles", []).duplicate(true)
	reinforcements = after.get("reinforcements", []).duplicate(true)
	compact_lanes = true
	if not deployments.is_empty():
		new_enemy_indices.clear()
		for deployment in deployments: new_enemy_indices.append(int(deployment.target))
		caption = "후속 개체 %d기 투입" % deployments.size()
		visual_events.append({"kind": "deployment", "count": deployments.size(), "targets": new_enemy_indices.duplicate()})
		_rebuild_info_buttons()
		await _animate(0.34, func(t: float): deployment_flash = 1.0 - t)
		new_enemy_indices.clear()
	target = -1 if after.gun == "scatter" else _nearest()
	caption = "행동 완료" if after.phase not in ["reward", "won", "lost"] else ("구역 확보" if after.phase != "lost" else "0m · 충돌")
	queue_redraw()

func _play_advance(_before: Dictionary, after: Dictionary, advance_events: Array, reloading: bool) -> void:
	for event in advance_events:
		if str(event.kind) != "burn": continue
		var burn_target := int(event.target)
		if burn_target < 0 or burn_target >= enemies.size(): continue
		_capture_damage_anchors()
		enemies[burn_target].hp = event.hp
		enemies[burn_target].burn = event.burn
		float_target = burn_target
		damage_popups = [preload("res://redesign/damage_readout.gd").entry(event, "burn")]
		float_text = "화상 -%d" % event.damage
		if int(event.hp) == 0: float_text += "  처치"
		impact_attribute = "fire"
		float_color = Ammo.ATTRIBUTE_COLORS.fire
		caption = "화상 피해"
		visual_events.append({"kind": "burn", "target": burn_target, "damage": event.damage, "hp": event.hp, "burn": event.burn})
		await _impact_motion(0.32, func(t: float): pulse = t)
		float_target = -1
		damage_popups.clear()
		pulse = 0.0
	for event in advance_events:
		var kind := str(event.kind)
		if kind == "wreckage_spawn": _apply_wreckage_spawns(event.stacks)
		if kind == "charge":
			var charge_target := int(event.target)
			if charge_target >= 0 and charge_target < enemies.size(): enemies[charge_target].charge = int(event.charge)
			visual_events.append(event.duplicate(true))
		elif kind in ["pull", "stance"]:
			visual_events.append(event.duplicate(true))
	var starts: Array = enemies.duplicate(true)
	moving_indices.clear()
	for i in range(mini(enemies.size(), after.enemies.size())):
		if float(starts[i].distance) != float(after.enemies[i].distance): moving_indices.append(i)
	caption = "재장전 · 적 접근" if reloading else "적 접근"
	visual_events.append({"kind": "advance"})
	await _animate(0.42, func(t: float):
		march_phase = t * TAU * 2
		for i in range(mini(enemies.size(), after.enemies.size())):
			enemies[i].distance = lerpf(float(starts[i].distance), float(after.enemies[i].distance), t)
	)
	march_phase = 0.0
	moving_indices.clear()
