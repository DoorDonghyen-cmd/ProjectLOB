extends RefCounted
## Gamepad press and back (2026-11-25, Steam Deck readiness). Godot's default ui_accept and
## ui_cancel are keyboard only (Enter/Space, Escape), so a pad could move focus but press nothing
## and leave nothing. At start A joins ui_accept and B joins ui_cancel, for every pad (device −1).
## Y (ui_select) and the d-pad/left stick (ui_up/down/left/right) are already pad-bound.

const BINDINGS := [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]

static func ensure() -> void:
	for pair in BINDINGS:
		var action := str(pair[0])
		if not InputMap.has_action(action): continue
		var bound := InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == int(pair[1]))
		if bound: continue
		var event := InputEventJoypadButton.new()
		event.button_index = int(pair[1])
		event.device = -1
		InputMap.action_add_event(action, event)
