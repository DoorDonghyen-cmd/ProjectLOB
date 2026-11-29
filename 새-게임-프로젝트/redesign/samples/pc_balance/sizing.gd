extends RefCounted
## Candidate composition only. The real resolver never reads this profile.
static func actor_factor(view:Control) -> float:
	var window:=view.get_window()
	if window==null:return 0.8125
	# Reference G work outfit's native 95.64px at HERO_SCALE .09. Aim at 14.5%
	# of window height, separately from the UI's integer font enlargement.
	var relative:=float(window.size.y)*0.145/(95.64*window.content_scale_factor)
	return clampf(roundf(relative*32.0)/32.0,0.8,1.25)

static func compact_console(window:Window) -> bool:
	return float(window.size.y)/window.content_scale_factor<600.0
