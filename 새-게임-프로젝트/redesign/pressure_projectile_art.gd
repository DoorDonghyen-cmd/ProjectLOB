extends RefCounted
## Visual families follow the launcher's materials. No combat-state fields.
const PROFILES := {
	"slum": {"texture": preload("res://assets/art/enemy_projectiles_20261119_v2/slum_desktop.png"), "compact_texture": preload("res://assets/art/enemy_projectiles_20261119_v2/slum_compact.png"), "size": Vector2(20, 8), "compact_size": Vector2(14, 6), "trail": "streak", "color": Color("b1a385")},
	"foundry": {"texture": preload("res://assets/art/pressure_projectile_20261119/pressure_slug.png"), "compact_texture": preload("res://assets/art/pressure_projectile_20261119/pressure_slug.png"), "size": Vector2(36, 20), "compact_size": Vector2(18, 10), "trail": "steam", "color": Color("d2bea0")},
	"garden": {"texture": preload("res://assets/art/enemy_projectiles_20261119_v2/garden_desktop.png"), "compact_texture": preload("res://assets/art/enemy_projectiles_20261119_v2/garden_compact.png"), "size": Vector2(28, 18), "compact_size": Vector2(20, 12), "trail": "drops", "color": Color("9eb6b9")},
	"noble": {"texture": preload("res://assets/art/enemy_projectiles_20261119_v2/noble_desktop.png"), "compact_texture": preload("res://assets/art/enemy_projectiles_20261119_v2/noble_compact.png"), "size": Vector2(24, 12), "compact_size": Vector2(16, 8), "trail": "streak", "color": Color("c9c5ae")},
	"central": {"texture": preload("res://assets/art/enemy_projectiles_20261119_v2/central_desktop.png"), "compact_texture": preload("res://assets/art/enemy_projectiles_20261119_v2/central_compact.png"), "size": Vector2(32, 16), "compact_size": Vector2(22, 12), "trail": "exhaust", "color": Color("a9aaa0")},
}
const SPECIES := {
	"slum_gunner": "slum", "closure_watch": "foundry",
	"pressure_worker": "foundry", "foundry_overseer": "foundry",
	"pressure_toad": "garden", "waterway_mother": "garden",
	"house_pressure": "noble", "cupronickel_marquis": "noble",
	"guard_artillery": "central", "guard_captain": "central", "tower_ruler": "central",
}
const REGIONS := ["slum", "foundry", "garden", "noble", "central"]
const MUZZLE_GAP := 4.0
const APPROACH_METRES := 12.0

static func profile(source: Dictionary, region: int) -> Dictionary:
	var id: String = SPECIES.get(str(source.get("species", "")), REGIONS[clampi(region, 0, 4)])
	# Old samples have no region/species; their authored spitter is the toad.
	if source.get("species", "") == "" and source.get("kind", "") == "spitter": id = "garden"
	var result: Dictionary = PROFILES[id].duplicate()
	result["id"] = id
	return result

static func display_size(profile_data: Dictionary, actor_scale: float) -> Vector2:
	# Two authored display grids, no fractional texture stretch between them.
	return profile_data.compact_size if actor_scale < 0.85 else profile_data.size

static func display_texture(profile_data: Dictionary, shape: Vector2) -> Texture2D:
	return profile_data.compact_texture if shape == profile_data.compact_size else profile_data.texture

static func draw(canvas: CanvasItem, point: Vector2, profile_data: Dictionary, shape: Vector2, selected: bool, urgent: bool) -> void:
	var wake := shape.x * 0.5 + 3
	var tint: Color = profile_data.color
	match str(profile_data.trail):
		"streak":
			canvas.draw_rect(Rect2((point + Vector2(wake, -1)).round(), Vector2(8, 2)), Color(tint, 0.42))
			canvas.draw_rect(Rect2((point + Vector2(wake + 11, -1)).round(), Vector2(3, 2)), Color(tint, 0.20))
		"drops":
			for i in range(3):
				canvas.draw_rect(Rect2((point + Vector2(wake + i * 6, [-3, 2, -1][i])).round(), Vector2(2, 2)), Color(tint, 0.65 - i * 0.16))
		_:
			for i in range(3):
				var height := 4 if profile_data.trail == "exhaust" else 2
				canvas.draw_rect(Rect2((point + Vector2(wake + i * 7, -height * 0.5)).round(), Vector2(4, height)), Color(tint, 0.34 - i * 0.08))
	canvas.draw_texture_rect(display_texture(profile_data, shape), Rect2((point - shape * 0.5).round(), shape), false)
	if selected or urgent:
		var color := Color("d77e65") if urgent else Color("e6d8b7")
		var half := (shape * 0.5 + Vector2(4, 4)).round()
		for side in [-1, 1]:
			var edge := point + Vector2(side * half.x, -half.y)
			canvas.draw_rect(Rect2(edge, Vector2(2, half.y * 2)), color)
			for vertical in [-1, 1]:
				canvas.draw_rect(Rect2(point + Vector2(side * half.x - (3 if side > 0 else 0), vertical * half.y), Vector2(5, 2)), color)

static func impact(canvas: CanvasItem, point: Vector2, progress: float, profile_data: Dictionary, reduced: bool) -> void:
	var tint: Color = profile_data.color
	var count := 4 if reduced else 6
	for i in range(count):
		var direction := Vector2.from_angle((i + 0.25) * TAU / count)
		var offset := direction * (4.0 + progress * 19.0) + Vector2(0, progress * progress * 9)
		var shape := Vector2(2, 3) if profile_data.id == "garden" else Vector2(4, 2)
		canvas.draw_rect(Rect2((point + offset).round(), shape), Color(tint, 1.0 - progress))
	if progress < 0.22:
		canvas.draw_rect(Rect2((point - Vector2(3, 3)).round(), Vector2(6, 6)), Color(tint, 0.85))
