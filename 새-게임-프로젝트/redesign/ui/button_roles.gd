extends RefCounted
## Main-action materials (2026-11-25). Keep the flow/use distinction;
## user-requested steel actions replace the full brass fill.
## - flow: moves the player on (새 원정, 원정 시작, 이동, 지도로 계속, 새 원정, story steps,
##   the gate's 출발) — the dark iron face with the brass edge the user chose for the title
##   (ui/dark_primary.tres).
## - use: gains or spends something in the place (받기, 구매, 강화하기, 개조 적용, 확보) —
##   the shared dark steel PrimaryButton, ivory label and restrained metal edge.
## Combat keeps its own colours (사격 orange, 냉각 teal).
const DarkPrimary = preload("res://redesign/ui/dark_primary.tres")

static func flow(button: Button) -> void:
	if button == null: return
	button.theme = DarkPrimary
	button.theme_type_variation = &""
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.remove_theme_color_override(state)

static func use(button: Button, variation: StringName = &"PrimaryButton") -> void:
	if button == null: return
	button.theme = null
	button.theme_type_variation = variation
