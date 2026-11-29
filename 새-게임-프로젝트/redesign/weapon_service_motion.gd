extends RefCounted
## Presentation stages, independent of the resolver's reload/cooling action cost.
const WINDOWS := {
	"single":Vector3(0.22,0.43,0.84), "burst":Vector3(0.16,0.36,0.80),
	"scatter":Vector3(0.27,0.46,0.86), "heavy":Vector3(0.30,0.57,0.90),
	"amplifier":Vector3(0.32,0.49,0.90), "rewinder":Vector3(0.22,0.60,0.90),
	"deadbolt":Vector3(0.34,0.55,0.90),
}

static func opening(gun: String, progress: float) -> float:
	var window: Vector3=WINDOWS.get(gun,WINDOWS.single)
	if progress<window.x: return smoothstep(0.0,window.x,progress)
	if progress<window.y: return 1.0
	return 1.0-smoothstep(window.y,window.z,progress)

static func tilt(gun: String, progress: float) -> float:
	if progress<0.0: return 0.0
	var window: Vector3=WINDOWS.get(gun,WINDOWS.single)
	return deg_to_rad((1.0 if gun=="heavy" else 2.0)*sin(clampf(progress/window.z,0.0,1.0)*TAU))

static func part_transform(gun: String, weapon: Dictionary, amount: float) -> Transform2D:
	if gun=="amplifier" or weapon.has("hinge"):
		var cut: Rect2=weapon.part
		var hinge: Vector2=weapon.get("hinge",Vector2(cut.position.x,cut.end.y))
		var rotation:=Transform2D(deg_to_rad(36.0*amount),hinge)
		rotation.origin-=rotation.basis_xform(hinge)
		return rotation
	var release: Vector2=weapon.release*amount
	if gun=="rewinder": release=Vector2(-95.0*smoothstep(0.0,0.45,amount),205.0*smoothstep(0.25,1.0,amount))
	return Transform2D(0.0,release)
