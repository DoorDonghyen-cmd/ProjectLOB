extends RefCounted

const FORMAT_VERSION := 1

static func enemy_rows(enemies: Array) -> Array:
	var rows: Array = []
	for enemy in enemies:
		rows.append({"species": enemy.get("species", ""), "name": enemy.get("name", ""),
			"hp": enemy.hp, "max_hp": enemy.max_hp, "armor": enemy.def, "distance": enemy.distance,
			"barrier": enemy.get("barrier", 0)})
	return rows

static func final_command_details(state: Dictionary) -> Dictionary:
	for enemy in state.get("enemies",[])+state.get("reinforcements",[]):
		if int(enemy.get("final_command_version",0))!=1:continue
		var commands=load("res://redesign/central_guard.gd")
		return {"version":1,"first":commands.RULER_FIRST_ORDER,"period":commands.period(enemy),"advance":commands.advance_step(enemy),"march":commands.march_step(enemy),"window":commands.march_window(enemy),"rally":commands.rally_step(enemy)}
	return {}

static func rule_set(run: Dictionary, state: Dictionary) -> Dictionary:
	var rules: Dictionary={"map": run.get("map_version",1), "region_id": run.region, "roster": run.get("roster_version", 0), "combat": state.get("combat_revision", 0), "recycle": state.get("recycle_version", 0), "ammo_supply": state.get("ammo_supply_version",0), "engine_transfer": state.get("engine_transfer_version",0)}
	var command: Dictionary=final_command_details(state)
	if not command.is_empty():rules.final_command=command
	return rules

static func add_encounter_details(node: Dictionary, state: Dictionary) -> void:
	var entry: Dictionary = state.history.back().detail
	if state.has("ammo_supply_version"): entry.ammo_supply_version=int(state.ammo_supply_version)
	if state.has("engine_transfer_version"): entry.engine_transfer_version=int(state.engine_transfer_version)
	var command: Dictionary=final_command_details(state)
	if not command.is_empty():entry.final_command=command
	entry.merge({"region": preload("res://redesign/world_regions.gd").ordinal(int(node.region),int(node.get("map_version",1))) + 1, "floor": node.floor, "name": node.name,
		"rank": "boss" if node.kind == "boss" else "elite" if node.get("elite", false) else "normal",
		"deck": state.deck.duplicate(), "parts": state.equipped_parts.duplicate(),
		"mastery": state.get("mastery", {}).duplicate(true), "part_upgrades": state.get("shop_upgraded_parts", []).duplicate(),
		"opening": enemy_rows(state.enemies), "reinforcements": enemy_rows(state.reinforcements)})

static func snapshot(run: Dictionary, state: Dictionary) -> String:
	return JSON.stringify({"format": "orvask_combat_log", "version": FORMAT_VERSION,
		"exported_utc": Time.get_datetime_string_from_system(true) + "Z",
		"game_version": ProjectSettings.get_setting("application/config/version", ""),
		"rules": rule_set(run,state),
		"run": {"seed": run.seed, "difficulty": run.difficulty, "ascension": bool(run.get("ascension_version", 0)),
			"weapon": run.gun, "outfit": state.outfit, "phase": run.phase,
			"region": preload("res://redesign/world_regions.gd").ordinal(int(run.region),int(run.get("map_version",1))) + 1, "floor": run.floor, "node": run.node},
		"combat": {"phase": state.phase, "loss_reason": state.get("loss_reason", ""),
			"turns": state.turns, "shots": state.shots, "reloads": state.reloads, "heat": state.heat,
			"emergency_uses": state.get("emergency_uses", 0),
			"recycles": state.get("recycles", 0), "spent": preload("res://redesign/ammo_reserve.gd").spent(state),
			"magazine": state.magazine, "deck": state.deck, "parts": state.equipped_parts,
			"enemies": enemy_rows(state.enemies), "reinforcements": enemy_rows(state.reinforcements)},
		"actions": state.history}) + "\n"

static func write(path: String, payload: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	if not file.store_string(payload): return file.get_error() if file.get_error() != OK else ERR_FILE_CANT_WRITE
	file.flush()
	return file.get_error()
