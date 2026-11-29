extends RefCounted
## Telegraph → rush → recovery. Predict and commit share this movement function.
const ID := "slum_chieftain"
const STEPS := [1, 0, 4, 0]

static func active(enemy: Dictionary) -> bool:
	return str(enemy.get("species", "")) == ID

static func movement(enemy: Dictionary) -> int:
	var phase := int(enemy.get("rush_phase", 0))
	enemy.rush_phase = (phase + 1) % STEPS.size()
	return int(STEPS[phase])

static func rule(enemy: Dictionary) -> String:
	match int(enemy.get("rush_phase", 0)):
		1: return "돌진 준비 · 다음 행동은 제자리"
		2: return "다음 행동 돌진 · 이후 한 행동 회복"
		3: return "회복 중 · 다음 행동은 제자리"
	return "접근 → 준비 → 돌진 → 회복"
