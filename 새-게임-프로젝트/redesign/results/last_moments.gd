extends RefCounted
## 패배 직전 (2026-11-25, deckbuilding review §5): on a contact defeat, which enemy reached the line
## and how its distance changed over the player's last actions, read from the fight's own history
## (advance_events move/pull). Only what happened; no advice on what should have been done.

const TIMED := ["fire", "cool", "reload", "tool"]

## {index, name, steps: [{label, from, to}], last: label of the final action} or {} when the fight
## did not end by an enemy reaching the line (projectile, ammo, a win).
static func contact(state: Dictionary) -> Dictionary:
	if str(state.get("phase", "")) != "lost" or not str(state.get("loss_reason", "")).is_empty(): return {}
	var history: Array = state.get("history", [])
	var actions: Array = []
	for index in range(history.size() - 1, -1, -1):
		var entry: Dictionary = history[index]
		var action := str(entry.get("action", ""))
		if action == "encounter": break
		if action in TIMED: actions.push_front(entry)
		if actions.size() >= 3: break
	if actions.is_empty(): return {}
	var reached := -1
	for event in actions.back().get("detail", {}).get("advance_events", []):
		if str(event.get("kind", "")) in ["move", "pull"] and int(event.get("to", -1)) == 0: reached = int(event.target)
	if reached < 0: return {}
	var enemies: Array = state.get("enemies", [])
	var name := str(enemies[reached].get("name", "적")) if reached < enemies.size() else "적"
	var steps: Array = []
	for entry in actions:
		var from := -1
		var to := -1
		for event in entry.get("detail", {}).get("advance_events", []):
			if not str(event.get("kind", "")) in ["move", "pull"] or int(event.get("target", -1)) != reached: continue
			if from < 0: from = int(event.get("from", -1))
			to = int(event.get("to", -1))
		steps.append({"label": label(entry), "from": from, "to": to})
	# An action in which the enemy did not move keeps the distance of its neighbours.
	for i in range(steps.size() - 1, -1, -1):
		if int(steps[i].to) < 0 and i + 1 < steps.size(): steps[i].to = steps[i + 1].from
		if int(steps[i].from) < 0: steps[i].from = steps[i].to
	return {"index": reached, "name": name, "steps": steps, "last": str(steps.back().label), "from": int(steps.back().from)}

static func label(entry: Dictionary) -> String:
	var detail: Dictionary = entry.get("detail", {})
	match str(entry.get("action", "")):
		"fire":
			var shots: int = detail.get("results", []).size()
			var text := "%d발 사격" % shots if shots > 0 else "사격"
			if not detail.get("forced_cooling", {}).is_empty(): text += " · 과열"
			return text
		"cool": return "냉각"
		"reload": return "탄창 교체"
		"tool": return "정비 도구"
	return str(entry.get("action", ""))

## "길목 도둑 · 12m ▸ 2발 사격 ▸ 8m ▸ 냉각 ▸ 6m ▸ 탄창 교체 ▸ 닿음"
static func line(found: Dictionary) -> String:
	if found.is_empty(): return ""
	var parts: PackedStringArray = []
	var steps: Array = found.steps
	if int(steps[0].from) >= 0: parts.append("%dm" % int(steps[0].from))
	for i in range(steps.size()):
		parts.append(str(steps[i].label))
		var to := int(steps[i].to)
		parts.append("닿음" if to == 0 else "%dm" % to if to >= 0 else "?")
	return "%s · %s" % [str(found.name), " ▸ ".join(parts)]

## Subject particle for a Korean name (이/가).
static func subject(name: String) -> String:
	if name.is_empty(): return "적이"
	var code := name.unicode_at(name.length() - 1)
	if code >= 0xAC00 and code <= 0xD7A3: return name + ("이" if (code - 0xAC00) % 28 != 0 else "가")
	return name + "이(가)"
