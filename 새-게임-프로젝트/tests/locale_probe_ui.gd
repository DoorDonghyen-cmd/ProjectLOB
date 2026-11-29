extends "res://tests/launch_tour.gd"
## English locale probe (2026-11-25, Steam first): can the Korean source text itself be the
## translation key (gettext style)? A few title-screen messages get English in a Translation built
## here; with the locale set to en the title is captured. Labels/buttons set in code translate
## themselves (Control auto-translate); formatted and drawn text would need tr() at the source.

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	var english := Translation.new()
	english.locale = "en"
	for pair in [["새 원정", "New Expedition"], ["설정", "Settings"], ["기록실", "Archive"], ["게임 규칙", "Rules"], ["처음이라면 · 조작 안내", "New here? · How to play"], ["돌아갈 곳의 불을 켜기 위해.", "To light the place we return to."]]:
		english.add_message(pair[0], pair[1])
	TranslationServer.add_translation(english)
	TranslationServer.set_locale("en")
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	await capture("locale_en_title")
	var shown: Array = host.find_children("*", "Button", true, false).filter(func(b): return (b as Button).is_visible_in_tree()).map(func(b): return (b as Button).text)
	print("PROBE button texts (property): ", shown)
	var label_hits: Array = host.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree()).map(func(l): return [(l as Label).text, (l as Label).auto_translate_mode])
	print("PROBE labels: ", label_hits.slice(0, 8))
	TranslationServer.set_locale("ko")
	print("LOCALE PROBE done")
	quit(0)
