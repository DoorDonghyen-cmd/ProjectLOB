extends RefCounted
## Presentation-only gait sampled from the real advance replay, with fixed feet.
const SETS := {
	"runner": preload("res://assets/art/patrol_motion_20261120/hound_frames.tres"),
	"evader": preload("res://assets/art/patrol_motion_20261120/strider_frames.tres"),
	"wall": preload("res://assets/art/patrol_motion_20261120/guard_frames.tres"),
	"stance": preload("res://assets/art/patrol_motion_20261120/artillery_frames.tres")
}
const CELLS := {"runner":Vector2(96,72),"evader":Vector2(80,80),"wall":Vector2(80,80),"stance":Vector2(112,72)}
# Union of the five registered poses: HUD and impact positions do not chase feet.
const BOUNDS := {"runner":Rect2(14,21,68,51),"evader":Rect2(19,26,48,54),"wall":Rect2(12,26,54,54),"stance":Rect2(19,26,75,46)}

static func grounded(kind: String) -> bool:
	return SETS.has(kind)

static func frame(kind: String, progress: float = -1.0) -> AtlasTexture:
	var frames: SpriteFrames = SETS[kind]
	if progress < 0.0: return frames.get_frame_texture("idle",0) as AtlasTexture
	var total := 0.0
	for i in range(frames.get_frame_count("walk")):
		total += frames.get_frame_duration("walk",i)
	var time := clampf(progress,0.0,0.99999)*total
	for i in range(frames.get_frame_count("walk")):
		time -= frames.get_frame_duration("walk",i)
		if time < 0.0: return frames.get_frame_texture("walk",i) as AtlasTexture
	return frames.get_frame_texture("walk",0) as AtlasTexture

static func canvas_rect(kind: String, foot: Vector2, factor: float) -> Rect2:
	var cell: Vector2 = CELLS[kind]
	return Rect2((foot-Vector2(cell.x*0.5,cell.y)*2.0*factor).round(),(cell*2.0*factor).round())

static func visible_rect(kind: String, foot: Vector2, factor: float) -> Rect2:
	var canvas := canvas_rect(kind,foot,factor)
	var bounds: Rect2 = BOUNDS[kind]
	return Rect2((canvas.position+bounds.position*2.0*factor).round(),(bounds.size*2.0*factor).round())
