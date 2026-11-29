extends RefCounted
## Version 2: deterministic, non-crossing branching graphs. Version 1 lives in campaign_content.
const VERSION := 6
const World = preload("res://redesign/world_regions.gd")
const LENGTHS := [8, 9, 9, 9, 10]
static var _density_cache: Dictionary={}

static func generate(region: int, seed_value: int, version: int = VERSION) -> Array:
	if version >= 6: return _place_roles(_generate_graph(region, seed_value, 6), region, 6)
	if version == 5: return _place_roles(generate(region, seed_value, 4), region, 5)
	return _generate_graph(region, seed_value, version)

static func _generate_graph(region: int, seed_value: int, version: int) -> Array:
	var key:="%d/%d/%d"%[region,seed_value,version]
	if version>=4 and _density_cache.has(key):return _density_cache[key].duplicate(true)
	var rooms := generate_v2(region, seed_value, version)
	if version == 2: return rooms
	for room in rooms:
		room.map_version = 3
		room.shortcuts = []
		if room.kind == "bypass":
			room.kind = "event"
			room.event = ["siphon", "archive", "salvage"][posmod(seed_value + int(room.id), 3)]
		if room.get("workshop", false): room.name = "정비 공방"
		elif room.kind == "supply": room.name = "탄약고"
		elif room.kind == "event": room.name = "조우"
	# One optional route per region: skip exactly one ordinary fight on an
	# already connected route. Never skip the opening core or a gate/facility.
	var candidates: Array = []
	for origin in rooms:
		if origin.kind != "combat" or int(origin.floor) < 2: continue
		for middle in rooms:
			if not origin.next.has(middle.id) or middle.kind != "combat" or middle.elite: continue
			for destination in rooms:
				if middle.next.has(destination.id) and destination.kind != "boss":
					candidates.append([origin, destination])
	if not candidates.is_empty():
		var random := RandomNumberGenerator.new()
		random.seed = seed_value + region * 104729 + 84191
		var path: Array = candidates[random.randi_range(0, candidates.size() - 1)]
		_link(path[0], path[1])
		path[0].shortcuts.append(path[1].id)
	if version >= 4:
		_ensure_density(rooms, version)
		for room in rooms:room.map_version=4
		if _density_cache.size()>=32:_density_cache.erase(_density_cache.keys()[0])
		_density_cache[key]=rooms.duplicate(true)
	return rooms

## Version 5 (2026-11-19, docs/direction/place-roles.md): every route passes one 정비 공방 per
## region — the whole floor before the boss is workshops (its supply and encounters go). The
## service floor's workshop becomes a 탄약고, so the region keeps its supply count. Same ids
## and corridors as version 4; older saves keep their maps.
static func _place_roles(rooms: Array, region: int, version: int = 5) -> Array:
	var before_boss: int = (World.LENGTHS[region] if version >= 6 else LENGTHS[region]) - 1
	var service := -1
	for room in rooms:
		if str(room.kind) == "shop": service = int(room.floor)
	for room in rooms:
		room.map_version = version
		if int(room.floor) == before_boss:
			room.kind = "supply"; room.workshop = true; room.elite = false; room.event = ""; room.name = "정비 공방"; room.route = "stairs"
		elif int(room.floor) == service and room.get("workshop", false):
			room.workshop = false; room.name = "탄약고"
	return rooms

# Frozen algorithm: existing v2 saves must regenerate their original graph.
static func generate_v2(region: int, seed_value: int, version: int = 2) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + (region + 1) * 739391
	var floors: int = World.LENGTHS[region] if version >= 6 else LENGTHS[region]
	var result: Array = []
	var rows: Array = []
	var service_floor := random.randi_range(4, 5)
	for floor_number in range(1, floors + 1):
		var lanes: Array = [0, 1, 2, 3]
		if floor_number == floors: lanes = [1]
		elif floor_number > 1 and floor_number != service_floor and random.randf() < 0.45:
			lanes.erase(random.randi_range(0, 3))
		var kinds: Array = []
		if floor_number == floors: kinds = ["boss"]
		elif floor_number == 1 or (region == 0 and floor_number == 2): kinds = ["combat", "combat", "combat", "combat"]
		elif floor_number == service_floor: kinds = ["shop", "workshop", "shop", "supply"]
		elif floor_number == floors - 1: kinds = ["workshop", "bypass", "supply", "event"]
		elif region == 0 and floor_number == 3: kinds = ["combat", "combat", "supply", "event"]
		else: kinds = ["combat", "elite", "event", "combat"]
		_shuffle(kinds, random)
		var row: Array = []
		for i in range(lanes.size()):
			var lane: int = lanes[i]
			var role := str(kinds[i])
			var kind := "combat" if role == "elite" else ("supply" if role == "workshop" else role)
			var event_kind: String = ["siphon", "archive", "salvage"][random.randi_range(0, 2)] if kind == "event" else ""
			var risky := kind == "combat" and role != "elite" and floor_number > 2 and random.randf() < 0.3
			var label: String = {"combat": "순찰 구역", "elite": "강화 경비 구역", "shop": "생존자 상점", "workshop": "정비 작업대", "supply": "보급 보관소", "event": "잔류 신호", "bypass": "빈 연결 통로", "boss": "구역 관문"}[role]
			var item := {"id": region * 10000 + floor_number * 100 + lane + 1, "region": region, "floor": floor_number, "lane": lane, "kind": kind, "name": label, "route": "duct" if risky else "stairs", "event": event_kind, "elite": role == "elite", "workshop": role == "workshop", "next": [], "map_version": 2}
			row.append(item)
			result.append(item)
		rows.append(row)
	for index in range(rows.size() - 1):
		var from: Array = rows[index]
		var to: Array = rows[index + 1]
		# Monotonic nearest-neighbour links ensure every room is reachable and has an exit.
		for item in from: _link(item, _nearest(item, to))
		for target in to: _link(_nearest(target, from), target)
		# Extra adjacent links fork/merge paths without crossing another corridor.
		var candidates: Array = []
		for item in from:
			for target in to:
				if absi(int(item.lane) - int(target.lane)) <= 1: candidates.append([item, target])
		_shuffle(candidates, random)
		var added := 0
		for pair in candidates:
			if pair[0].next.has(pair[1].id): continue
			var crosses := false
			for item in from:
				for target in to:
					if item.next.has(target.id) and (int(pair[0].lane) - int(item.lane)) * (int(pair[1].lane) - int(target.lane)) < 0: crosses = true
			if not crosses and (added < 2 or random.randf() < 0.35):
				_link(pair[0], pair[1])
				added += 1
	return result

static func _nearest(item: Dictionary, candidates: Array) -> Dictionary:
	var best: Dictionary = candidates[0]
	for candidate in candidates:
		if absi(int(item.lane) - int(candidate.lane)) < absi(int(item.lane) - int(best.lane)): best = candidate
	return best

static func _link(from: Dictionary, to: Dictionary) -> void:
	if not from.next.has(to.id): from.next.append(to.id)

static func _shuffle(values: Array, random: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := random.randi_range(0, i)
		var value = values[i]
		values[i] = values[j]
		values[j] = value

# Repair only optional event rooms on deficient paths. Facilities, every edge,
# the one-room shortcut and the frozen v2/v3 graphs retain their identities.
static func _density_violation(rooms: Array, shortcuts: bool, version: int = 4)->Array:
	var states: Dictionary={}
	for room in rooms:
		var cost:=1 if room.kind=="combat" else 0
		var value:={"min":999,"path":[],"rest":0,"rest_path":[]}
		if int(room.floor)==1:value={"min":cost,"path":[room],"rest":0,"rest_path":[]}
		for prior in rooms:
			if not prior.next.has(room.id) or (not shortcuts and prior.get("shortcuts",[]).has(room.id)):continue
			var before: Dictionary=states[prior.id]
			if int(before.min)+cost<int(value.min):value.min=int(before.min)+cost;value.path=before.path+[room]
			var rest:=0 if room.kind in ["combat","boss"] else int(before.rest)+1
			if rest>int(value.rest):value.rest=rest;value.rest_path=before.rest_path+[room]
		if int(value.rest)>=3:return value.rest_path
		states[room.id]=value
	var final: Dictionary=states[rooms.back().id]
	return final.path if int(final.min)<(3 if shortcuts or version>=6 else 4) else []

static func _ensure_density(rooms: Array, version: int = 4)->void:
	for unused in range(rooms.size()):
		var path:=_density_violation(rooms,false,version)
		if path.is_empty():path=_density_violation(rooms,true,version)
		if path.is_empty():return
		var candidates: Array=path.filter(func(room):return room.kind=="event" and not room.get("workshop",false) and int(room.floor)<(World.LENGTHS[int(room.region)] if version>=6 else LENGTHS[int(room.region)])-1)
		if candidates.is_empty() and version>=6:
			# A seven-floor district may have no disposable encounter left. Remove
			# its optional skip instead of deleting the shop or pre-gate workshop.
			var removed := false
			for room in path:
				for target in room.get("shortcuts",[]).duplicate():
					if path.any(func(n):return int(n.id)==int(target)):
						room.next.erase(target)
						room.shortcuts.erase(target)
						removed = true
			if removed: continue
		assert(not candidates.is_empty(),"A route must retain enough optional rooms for density repair")
		if candidates.is_empty():return
		var room: Dictionary=candidates[candidates.size()/2]
		room.kind="combat";room.name="순찰 구역";room.event="";room.route="stairs"
