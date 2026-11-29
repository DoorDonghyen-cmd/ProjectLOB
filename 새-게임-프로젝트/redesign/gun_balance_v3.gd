extends RefCounted
## 총기별 밸런스 (2026-11-22, docs/history/design/growth-grades-v3-process-2026-11-19.md §18; user: "모든 총기 하나 하나의 밸런스를
## 다 맞출 수 있어?" → "진행해 줘"). New runs (파츠 등급 v3) read each gun's shared values through
## Content.weapon_spec, with these overrides on top. Target: 40~70% completion per gun at 난도 0 under the
## careful policy (7 guns × 15 seeds). Older runs keep the authored values.
const TABLE := {
	"single": {"bonus": 2},
	"burst": {"heat_limit": 12},
	"scatter": {"bonus": 3, "capacity": 6},
	"heavy": {"bonus": 1},
	"amplifier": {"capacity": 4, "bonus": 3},
	"rewinder": {"heat_limit": 12},
	"deadbolt": {"bonus": -1},
}

static func apply(state: Dictionary, spec: Dictionary) -> Dictionary:
	if int(state.get("parts_version", 0)) < 1: return spec
	var gun := str(state.get("gun", ""))
	if not TABLE.has(gun): return spec
	var tuned := spec.duplicate()
	tuned.merge(TABLE[gun], true)
	tuned.identity = identity(gun, str(spec.get("identity", "")))
	if gun == "single": tuned.text = str(spec.get("text", "")).replace("공격탄 피해 +1", "공격탄 피해 +2")
	if gun == "scatter": tuned.text = str(spec.get("text", "")).replace("탄창 5칸", "탄창 %d칸" % int(TABLE.scatter.capacity))
	return tuned

## The gun's one-line identity with its tuned attack bonus (리벳's own line names it already).
static func identity(gun: String, base: String) -> String:
	if gun == "single": return base.replace("공격탄 피해 +1", "공격탄 피해 +%d" % int(TABLE.single.bonus))
	if TABLE.get(gun, {}).has("bonus"):
		var bonus := int(TABLE[gun].bonus)
		return base + " · 공격탄 %s%d" % ["+" if bonus >= 0 else "−", absi(bonus)]
	return base
