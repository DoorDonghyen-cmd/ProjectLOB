extends Node2D
## Contacts are registered on existing brass joints; no floating HUD/timer.
const CONTACTS := {
	"cupronickel_marquis:0":[Vector2(0.576,0.122),Vector2(0.672,0.170),Vector2(0.820,0.227)],
	"cupronickel_marquis:1":[Vector2(0.576,0.117),Vector2(0.716,0.161),Vector2(0.880,0.221)],
	"cupronickel_marquis:2":[Vector2(0.529,0.130),Vector2(0.661,0.188),Vector2(0.843,0.318)],
	"chief_servant:0":[Vector2(0.327,0.253)],
	"chief_servant:1":[Vector2(0.428,0.229)],
	"chief_servant:2":[Vector2(0.450,0.281)],
	"tower_ruler":[Vector2(0.412,0.147),Vector2(0.584,0.119),Vector2(0.698,0.219)],
	"guard_captain":[Vector2(0.451,0.105),Vector2(0.546,0.314),Vector2(0.758,0.115)],
}
var species:=""
var extent:=Vector2.ZERO
var pixel:=1.0
var stage:=""
var progress:=0.0
var pending_signal:=false
var order:=""
var pose_index:=0

func contact_points() -> Array:
	return CONTACTS.get(species+":"+str(pose_index),CONTACTS.get(species,[]))

func clear() -> void:
	stage="";pending_signal=false;visible=false

func configure(id: String, body_extent: Vector2, source_pixel: float, motion: Dictionary, pending: bool, tactic: String, frame: int=0) -> void:
	species=id;extent=body_extent;pixel=source_pixel
	pose_index=frame
	stage=str(motion.get("stage",""));progress=float(motion.get("progress",0.0));pending_signal=pending;order=tactic
	visible=not contact_points().is_empty() and (pending_signal or not stage.is_empty())
	if visible:queue_redraw()

func _draw() -> void:
	var contacts:=contact_points()
	if contacts.is_empty():return
	var strength:=0.55 if pending_signal else 0.0
	if stage in ["lock","command_prepare"]:strength=0.4+0.6*progress
	elif stage in ["lock_hold","command_release"]:strength=1.0
	elif stage in ["lock_settle","command_recover"]:strength=1.0-progress
	elif stage=="open":strength=1.0-progress
	if order=="empty":strength*=0.25
	var color:=Color("c5b98f") if order=="shield" else Color("d2ab68")
	color.a=strength
	for i in range(contacts.size()):
		if stage in ["lock","command_prepare"] and float(i)/contacts.size()>progress:continue
		if stage.is_empty() and i>0:continue
		var point: Vector2=(contacts[i]*extent/pixel).round()*pixel
		draw_rect(Rect2(point-Vector2(2,1)*pixel,Vector2(4,2)*pixel),Color("453a2c",strength))
		draw_rect(Rect2(point-Vector2(1,1)*pixel,Vector2(2,1)*pixel),color)
		if stage in ["lock_hold","command_release"]:
			draw_rect(Rect2(point+Vector2(-1,1)*pixel,Vector2(1,2)*pixel),Color(color,0.7*strength))

static func command_rect(base: Rect2, motion: Dictionary) -> Rect2:
	var result:=base
	var p:=float(motion.get("progress",0.0))
	var sink:=3.0*p if str(motion.stage)=="command_prepare" else 3.0*(1.0-p) if str(motion.stage)=="command_recover" else 3.0
	result.position.y+=roundf(sink);result.size.y-=roundf(sink)
	return result

static func plate_vertex(point: Vector2, body_extent: Vector2, motion: Dictionary) -> Vector2:
	if motion.is_empty():return point
	var uv:=point/body_extent
	var weight:=smoothstep(0.38,0.70,uv.x)*(1.0-smoothstep(0.30,0.50,uv.y))
	var p:=float(motion.get("progress",0.0))
	var step:=sin(p*PI) if str(motion.stage)=="lock" else (1.0-p)*0.5 if str(motion.stage)=="lock_settle" else 0.0
	return point+Vector2(roundf(3.0*step*weight),roundf(step*weight))
