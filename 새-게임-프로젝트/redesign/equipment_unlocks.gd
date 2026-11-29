extends RefCounted

const Content = preload("res://redesign/content.gd")
const WEAPON_GOALS := {
	"amplifier": "1구역 관문에서 승리하세요.",
	"heavy": "장갑이 열린 주조 감독에게 직접 피해를 주고 그 전투에서 승리하세요.",
	"rewinder": "정상 제어실에서 공급을 복구하세요.",
}
const OUTFIT_ORDER := ["heatworker", "hoist", "recovery", "expedition"]

static func initialize(profile: Dictionary) -> void:
	if not profile.has("equipment"): profile.equipment = {"weapons": [], "outfits": []}

static func weapon_owned(profile: Dictionary, id: String) -> bool:
	return Content.GUNS.has(id) and (not WEAPON_GOALS.has(id) or profile.get("equipment", {}).get("weapons", []).has(id))

static func outfit_owned(profile: Dictionary, id: String) -> bool:
	return Content.OUTFITS.has(id) and (not OUTFIT_ORDER.has(id) or profile.get("equipment", {}).get("outfits", []).has(id))

static func grant(profile: Dictionary, id: String) -> bool:
	if not WEAPON_GOALS.has(id) and not OUTFIT_ORDER.has(id): return false
	initialize(profile)
	var category := "weapons" if WEAPON_GOALS.has(id) else "outfits"
	var owned: Array = profile.equipment[category]
	if owned.has(id): return false
	owned.append(id)
	return true

static func next_outfit(profile: Dictionary) -> String:
	for id in OUTFIT_ORDER:
		if not outfit_owned(profile, id): return id
	return ""

static func wins_needed(profile: Dictionary, id: String) -> int:
	var needed := 0
	for item in OUTFIT_ORDER:
		if not outfit_owned(profile, item): needed += 1
		if item == id: return needed
	return 0

static func item_name(id: String) -> String:
	if Content.GUNS.has(id): return str(Content.GUNS[id].name)
	return str(Content.OUTFITS.get(id, {}).get("name", ""))

static func award_text(ids: Array) -> String:
	if ids.is_empty(): return ""
	var names := PackedStringArray()
	for id in ids: names.append(item_name(str(id)))
	return "장비 해금 · " + " · ".join(names)

static func migrate_legacy(profile: Dictionary, run: Dictionary) -> void:
	if profile.has("equipment"): return
	initialize(profile)
	var gun := str(run.get("gun", ""))
	var outfit := str(run.get("outfit", "work"))
	if WEAPON_GOALS.has(gun): grant(profile, gun)
	if OUTFIT_ORDER.has(outfit): grant(profile, outfit)
	for id in WEAPON_GOALS:
		var recorded: bool = profile.get("ascension_clear", {}).has(id)
		for key: String in profile.get("ascension_best", {}):
			if key.get_slice(":", 0) == id: recorded = true
		if recorded: grant(profile, id)
	if int(profile.get("best_region", 0)) >= 1 or profile.get("lore", []).any(func(id): return int(id) == 4): grant(profile, "amplifier")
	if bool(run.get("restoration_done", false)): grant(profile, "rewinder")
	for i in mini(int(profile.get("wins", 0)), OUTFIT_ORDER.size()):
		var id := next_outfit(profile)
		if not id.is_empty(): grant(profile, id)

static func valid(profile: Dictionary, run: Dictionary) -> bool:
	if profile.has("equipment"):
		var equipment = profile.equipment
		if not equipment is Dictionary or equipment.size() != 2: return false
		if not valid_ids(equipment.get("weapons"), WEAPON_GOALS.keys()) or not valid_ids(equipment.get("outfits"), OUTFIT_ORDER): return false
	if not run.has("equipment_awards"): return true
	if not profile.has("equipment"): return false
	return valid_ids(run.equipment_awards, profile.equipment.weapons + profile.equipment.outfits)

static func valid_ids(value: Variant, allowed: Array) -> bool:
	if not value is Array: return false
	var unique := {}
	for id in value:
		if not id is String or not allowed.has(id) or unique.has(id): return false
		unique[id] = true
	return true
