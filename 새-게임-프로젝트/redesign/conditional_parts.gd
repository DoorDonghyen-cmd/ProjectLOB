extends RefCounted

const PART := "tag_burning_mult"
const CONTROL := "tag_control_mult"
const HEAT := "tag_hot_mult"
const VERSION := 5
const FACTOR := 2
const LABEL := "잔불 ×%d" % FACTOR
const CONTROL_PERCENT := 200
const HEAT_PERCENT := 150
const LABELS := {PART: LABEL, CONTROL: "경직 ×2", HEAT: "고열 ×1.5"}

static func enabled(state: Dictionary) -> bool:
	return int(state.get("ember_pursuit_version", 0)) >= 1 and int(state.get("tag_build_version", 0)) == 0

static func expanded(state: Dictionary) -> bool:
	return enabled(state) and int(state.get("ember_pursuit_version", 0)) >= 2

static func introduction(state: Dictionary) -> bool:
	return enabled(state) and int(state.get("ember_pursuit_version", 0)) >= 3

static func shared_ammo_enabled(state: Dictionary) -> bool:
	return enabled(state) and int(state.get("ember_pursuit_version", 0)) >= 4

static func fire_combo_enabled(state: Dictionary) -> bool:
	return enabled(state) and int(state.get("ember_pursuit_version", 0)) >= 5

static func ready(target: Dictionary) -> bool:
	return int(target.get("burn", 0)) > 0 and not bool(target.get("ember_pursuit_used", false))

static func clear_if_cold(target: Dictionary) -> void:
	if int(target.get("burn", 0)) == 0: target.erase("ember_pursuit_used")

static func matched(state: Dictionary, parts: Array, target: Dictionary, heat_before: int, threshold: int, limit: int) -> Dictionary:
	var effects := {}
	if not enabled(state): return effects
	# 파츠 등급 v3 ★ (part_tuning.gd star): 잔불·경직 ×2 → ×2.5, 고열 ×1.5 → ×1.75.
	var Tuning = preload("res://redesign/part_tuning.gd")
	if parts.has(PART) and ready(target): effects[PART] = FACTOR * 100 + 50 * Tuning.star(state, PART)
	if expanded(state):
		if parts.has(CONTROL) and not target.get("control_pursuit_used", false) and (int(target.get("slow_left", 0)) > 0 or int(target.get("jammed", 0)) > 0):
			effects[CONTROL] = CONTROL_PERCENT + 50 * Tuning.star(state, CONTROL)
		if parts.has(HEAT) and heat_before >= threshold and int(state.heat) < limit: effects[HEAT] = HEAT_PERCENT + 25 * Tuning.star(state, HEAT)
	return effects

## Label of a part at this run's value (★ included), e.g. "잔불 ×2.5".
static func label(state: Dictionary, id: String) -> String:
	var Tuning = preload("res://redesign/part_tuning.gd")
	var base: int = int({PART: FACTOR * 100, CONTROL: CONTROL_PERCENT, HEAT: HEAT_PERCENT}.get(id, 100))
	var percent: int = base + (25 if id == HEAT else 50) * Tuning.star(state, id)
	return "%s ×%s" % [str(LABELS.get(id, "")).get_slice(" ×", 0), ("%.2f" % (percent / 100.0)).rstrip("0").rstrip(".")]

static func multiplier(effects: Dictionary) -> float:
	var factor := 1.0
	for percent in effects.values(): factor *= int(percent) / 100.0
	return factor

static func description(effects: Dictionary) -> String:
	var labels: PackedStringArray = []
	for id in effects:
		if not LABELS.has(id): continue
		# The label follows the applied percent (a ★ part reads ×2.5 / ×1.75).
		var base := str(LABELS[id]).get_slice(" ×", 0)
		labels.append("%s ×%s" % [base, ("%.2f" % (int(effects[id]) / 100.0)).rstrip("0").rstrip(".")])
	return " · ".join(labels)
