extends RefCounted
## 정비 도구 — one-use combat tools (docs/direction/field-tools.md). 2026-11-17, user: "권장안대로
## 첫 3종부터 진행해 줘". Two carry slots; using a tool costs no enemy action. New runs only
## (`tools_version`); older saves keep their rules and carry no tools.
const VERSION := 1
const SLOTS := 2
const ANCHOR_PUSH := 2
const PICKS := 2
const TOOLS := {
	"emergency_magazine": {"name": "비상 탄창", "text": "가방에서 아직 쓰지 않은 특수탄 2발을 골라 탄창 맨 앞에 넣는다. 탄창이 가득 차면 맨 뒤 탄이 가방으로 돌아간다."},
	"cooling_spray": {"name": "냉각 분사기", "text": "적 행동 없이 냉각한다(열 0)."},
	"brake_anchor": {"name": "제동 앵커", "text": "모든 적과 발사체를 2m 뒤로 민다."},
}
## Elite and boss wins hand out one of these, in this order of the seeded draw.
const POOL := ["emergency_magazine", "cooling_spray", "brake_anchor"]
## Map-shop prices (2026-11-18, user: "아이템은 어떻게 습득하고, 구매 가능한지부터"). The weakest
## in the measured climbs is the cheapest. Ascension price rules apply on top (campaign.charge).
const PRICES := {"emergency_magazine": 14, "cooling_spray": 12, "brake_anchor": 10}
## Every new run starts with one, to teach the slots.
const START := ["emergency_magazine"]

static func enabled(state: Dictionary) -> bool:
	return int(state.get("tools_version", 0)) >= VERSION

static func name_of(id: String) -> String:
	return str(TOOLS.get(id, {}).get("name", id))

static func text_of(id: String) -> String:
	return str(TOOLS.get(id, {}).get("text", ""))

static func valid_list(list: Variant) -> bool:
	if not list is Array or list.size() > SLOTS: return false
	for id in list:
		if not id is String or not TOOLS.has(id): return false
	return true

## Campaign-level check: absent before the version, a valid list after it.
static func valid(state: Dictionary) -> bool:
	if not enabled(state): return not state.has("tools") or (state.tools is Array and state.tools.is_empty())
	if int(state.tools_version) != VERSION or not valid_list(state.get("tools")): return false
	var offer: Variant = state.get("tool_offer", "")
	if not (offer is String and (offer == "" or TOOLS.has(offer))): return false
	var stock: Variant = state.get("tool_stock", {})
	if not stock is Dictionary: return false
	if stock.is_empty(): return true
	return stock.get("id") is String and TOOLS.has(stock.id) and (stock.get("price") is int or stock.get("price") is float) 		and int(stock.price) >= 0 and int(stock.price) <= 200 and stock.get("sold") is bool

## A round the 비상 탄창 can fetch: not 일반탄, not a temporary field round, and not a round with a
## fixed place (첫 발 고정 / 마지막 발 고정) — a magazine holds one of each, at its end, and the save
## check rejects a second (found 2026-11-17 on a ratchet fight).
static func special(id: String, content) -> bool:
	return content.source_id(id) != "basic" and not content.is_temporary(id) and content.anchor(id) not in ["first", "last"]

## Positions in the remaining bag (`draw`) the 비상 탄창 may pick.
static func special_positions(model_s: Dictionary, content) -> Array:
	var found: Array = []
	var zone: Array = model_s.get(pick_zone(model_s), [])
	for i in range(zone.size()):
		if special(str(zone[i]), content): found.append(i)
	return found

## Where the 비상 탄창 picks from: the bag's draw pile, or the special pile in a hand-loading run
## (special_hand.gd: the bag holds basic rounds only there).
static func pick_zone(model_s: Dictionary) -> String:
	return "special_draw" if int(model_s.get("special_hand_version", 0)) >= 1 else "draw"

## Whether `id` would do something now. Tools are used while the magazine is ready to fire.
static func usable(model_s: Dictionary, id: String, content) -> bool:
	if not enabled(model_s) or str(model_s.get("phase", "")) != "ready" or not model_s.get("tools", []).has(id): return false
	match id:
		"emergency_magazine": return not special_positions(model_s, content).is_empty()
		"cooling_spray": return int(model_s.get("heat", 0)) > 0
		"brake_anchor": return model_s.get("enemies", []).any(func(e): return int(e.hp) > 0) or model_s.get("projectiles", []).any(func(p): return int(p.hp) > 0)
	return false

## Applies the tool to the combat state. `picks` are bag positions for the 비상 탄창. Returns the
## record detail, or {} when the use is rejected (nothing changes then).
static func apply(model_s: Dictionary, slot: int, picks: Array, content, weapon_roles) -> Dictionary:
	if slot < 0 or slot >= model_s.get("tools", []).size(): return {}
	var id := str(model_s.tools[slot])
	if not usable(model_s, id, content): return {}
	var detail := {"tool": id, "slot": slot}
	match id:
		"emergency_magazine":
			var allowed := special_positions(model_s, content)
			if picks.is_empty() or picks.size() > PICKS: return {}
			var positions: Array[int] = []
			for pick in picks:
				if not (pick is int or pick is float) or not allowed.has(int(pick)) or positions.has(int(pick)): return {}
				positions.append(int(pick))
			# The picked order is the firing order at the front.
			var source: Array = model_s.get(pick_zone(model_s), [])
			var fetched: Array = positions.map(func(i): return str(source[i]))
			var sorted := positions.duplicate()
			sorted.sort()
			for i in range(sorted.size() - 1, -1, -1): source.remove_at(sorted[i])
			var magazine: Array = model_s.magazine
			var front := 1 if not magazine.is_empty() and content.anchor(str(magazine[0])) == "first" else 0
			for i in range(fetched.size()): magazine.insert(front + i, fetched[i])
			var mark := int(weapon_roles.mark(model_s))
			if mark >= front: model_s.weapon_role_trial.mark = mark + fetched.size()
			# Over capacity: the rearmost free round goes back to the bag, to be drawn next.
			var returned: Array = []
			while content.slots_used(magazine) > content.capacity(model_s):
				var drop := -1
				for i in range(magazine.size() - 1, -1, -1):
					if i < front + fetched.size(): break
					if content.anchor(str(magazine[i])) in ["first", "last"] or i == int(weapon_roles.mark(model_s)): continue
					drop = i
					break
				if drop < 0: break
				returned.push_front(str(magazine[drop]))
				magazine.remove_at(drop)
				var marked := int(weapon_roles.mark(model_s))
				if marked > drop: model_s.weapon_role_trial.mark = marked - 1
			if content.slots_used(magazine) > content.capacity(model_s): return {}
			model_s.draw = returned + model_s.draw
			detail.fetched = fetched
			detail.positions = positions
			detail.returned = returned
			detail.magazine = magazine.duplicate()
		"cooling_spray":
			detail.heat_before = int(model_s.heat)
			model_s.heat = 0
			content.Sustained.reset(model_s)
		"brake_anchor":
			var moved: Array = []
			for i in range(model_s.enemies.size()):
				var enemy: Dictionary = model_s.enemies[i]
				if int(enemy.hp) <= 0: continue
				enemy.distance = int(enemy.distance) + ANCHOR_PUSH
				moved.append(i)
			for projectile in model_s.get("projectiles", []):
				if int(projectile.hp) > 0: projectile.distance = int(projectile.distance) + ANCHOR_PUSH
			detail.moved = moved
	model_s.tools.remove_at(slot)
	return detail

## The tool an elite or boss win hands out: a seeded draw, stable for the same run and place.
## Tools already held are skipped while another kind remains (2026-11-18: in the measured climbs,
## 12 of 21 runs ended holding two 제동 앵커 and could not take the next reward).
static func reward_for(seed_value: int, node_id: int, held: Array = []) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, node_id, "field_tools"])
	var pool: Array = POOL.filter(func(id): return not held.has(id))
	if pool.is_empty(): pool = POOL.duplicate()
	return str(pool[rng.randi_range(0, pool.size() - 1)])
