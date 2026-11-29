extends RefCounted
## Permanent growth changes one exact owned ID, without thinning the deck.
## Content is passed in to keep the static registry free of preload cycles.
const VERSION := 1
const PRICES := [10, 20]
## One owned copy fires only a few times per cycle. These are role-specific
## growth increments, not a multiplier on the entire cartridge's effects.
const DAMAGE_STEP := 2
const RELAY_STEP := 2

static func enabled(state: Dictionary) -> bool:
	return int(state.get("ammo_growth_version", 0)) == VERSION

static func axis(spec: Dictionary) -> String:
	match str(spec.effect):
		"boost": return "factor" if int(spec.get("boost_factor", 1)) > 1 else "effect"
		"burn": return "duration"
		"arc": return "relay"
		"cool", "shatter", "spread", "prepare": return "effect"
		"disrupt": return "slow"
		"detonate": return "detonation"
	return "damage"

static func _limit(spec: Dictionary) -> int:
	if spec.get("temporary", false) or spec.get("retired", false): return 0
	# 탄환 v3 장약 (연타·감속·차단·조준): one growth (the next two attacks) until stage 2 is designed.
	if spec.has("growth_cap"): return int(spec.growth_cap)
	match axis(spec):
		"factor": return clampi(3 - int(spec.get("boost_factor", 1)), 0, 1)
		"detonation": return clampi(2 - int(spec.get("detonate_scale", 1)), 0, 1)
		"duration": return clampi(6 - int(spec.value), 0, 2)
		"slow": return 1 if spec.get("compressed", false) else 2
	if str(spec.effect) == "prepare": return clampi(3 - int(spec.value), 0, 2)
	return 2

static func build(base: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	for id in base:
		var original: Dictionary = base[id]
		for tier in range(1, _limit(original) + 1):
			var spec := original.duplicate(true)
			spec.source = original.get("source", id)
			spec.growth_base = id
			spec.growth_level = tier
			spec.growth_limit = _limit(original)
			spec.growth_axis = axis(original)
			match str(spec.growth_axis):
				"damage": spec.dmg = int(spec.dmg) + DAMAGE_STEP * tier
				"relay": spec.value = int(spec.value) + RELAY_STEP * tier
				"factor": spec.boost_factor = int(spec.boost_factor) + tier
				"detonation": spec.detonate_scale = int(spec.get("detonate_scale", 1)) + tier
				"slow":
					spec.slow_growth = tier
					spec.value = int(spec.value) + tier
				_: spec.value = int(spec.value) + tier
			result[str(id) + "_g%d" % tier] = spec
	return result

static func level(id: String, specs: Dictionary) -> int:
	return int(specs.get(id, {}).get("growth_level", 0))

static func limit(id: String, specs: Dictionary) -> int:
	if not specs.has(id): return 0
	return int(specs[id].get("growth_limit", _limit(specs[id])))

static func next_id(id: String, specs: Dictionary) -> String:
	if not specs.has(id) or level(id, specs) >= limit(id, specs): return ""
	var target := str(specs[id].get("growth_base", id)) + "_g%d" % (level(id, specs) + 1)
	return target if specs.has(target) else ""

static func price(id: String, specs: Dictionary) -> int:
	return PRICES[level(id, specs)] if not next_id(id, specs).is_empty() else 0

static func label(id: String, specs: Dictionary) -> String:
	return "성장 %d/%d" % [level(id, specs), limit(id, specs)]

static func valid(state: Dictionary, specs: Dictionary) -> bool:
	var version: Variant = state.get("ammo_growth_version", 0)
	if not (version is int or version is float) or version != int(version) or version < 0 or version > VERSION: return false
	if enabled(state) and (int(state.get("parts_version", 0)) != 1 or int(state.get("weapon_magazine_version", 0)) != 1): return false
	for key in ["deck", "hand", "draw", "discard", "magazine", "plan", "plan_load_order", "prepared", "held_front", "magazine_loaded"]:
		if not state.get(key, []) is Array: continue # The owning model validates zone types.
		for id in state.get(key, []):
			if id is String and level(id, specs) > 0 and not enabled(state): return false
	return true
