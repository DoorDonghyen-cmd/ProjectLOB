extends RefCounted
## Six-region-only packs. Reuses the recovered machines, not garden creature art.
const World = preload("res://redesign/world_regions.gd")
const Chief = preload("res://redesign/slum_chieftain.gd")
const Challenges = preload("res://redesign/residential_challenges.gd")
const MACHINES := {
	"wall": ["patrol_guard", "차단 경비기"],
	"runner": ["patrol_hound", "순찰견"],
	"evader": ["patrol_strider", "장각 순찰기"],
	"caster": ["patrol_watcher", "부유 감시기"],
	"absorber": ["patrol_absorber", "흡수 경비기"],
	"stance": ["patrol_artillery", "전개 포대"]
}

static func rows(node: Dictionary, fallback: Array) -> Array:
	if int(node.get("map_version", 1)) < World.VERSION: return fallback
	if int(node.region) == 0 and node.kind == "boss":
		return [["wall", 26, 1, 1, 34, {"species":Chief.ID, "name":"철판 대장", "rank":"boss", "rush_phase":0}],
			["runner",5,0,2,38], ["spitter",6,0,0,42], ["runner",5,0,2,44]]
	if int(node.region) != 5: return fallback
	var result: Array
	if node.kind == "boss":
		result = [["spitter",64,Challenges.BOSS_ARMOR,0,42,{"species":Challenges.BOSS,"name":"폐쇄 당직","rank":"boss","guard_armor":Challenges.BOSS_ARMOR,"ranged_phase":"guard","ranged_left":2}],
			["wall",13,2,1,38], ["runner",10,0,2,44], ["evader",12,0,2,48],
			["caster",14,1,1,48], ["runner",10,0,2,46]]
	elif node.get("elite", false):
		result = [["stance",30,4,1,38,{"rank":"elite"}], ["runner",11,0,2,40],
			["wall",16,2,1,44], ["caster",14,1,1,48], ["evader",12,0,2,46]]
	elif int(node.floor) < 4:
		result = [["wall",15,2,1,38], ["runner",10,0,2,40], ["evader",12,0,2,44], ["caster",14,1,1,48]]
	else:
		result = [["absorber",17,1,1,38], ["runner",11,0,2,40], ["wall",18,2,1,44],
			["caster",15,1,1,48], ["evader",13,0,2,46]]
	for row in result:
		if row.size() < 6: row.append({})
		if row[5].get("species", "") == Challenges.BOSS: continue
		var identity: Array = MACHINES[str(row[0])]
		row[5].species = identity[0]
		row[5].name = identity[1]
	return result
