extends SceneTree
## 탄창 코팅 비교판 (2026-11-27): rules on real new-run fights (3 guns × 5 fights × 3 modes), and the
## real preview screen — setup, the coating panel on each fresh magazine, keys 1-3, a fight played
## to its end with the outcome line. Captures coating_*.png. Isolated user data only.
const Preview = preload("res://redesign/samples/coating_trial/preview.gd")
const Trial = preload("res://redesign/samples/coating_trial/model.gd")
const Content = preload("res://redesign/content.gd")
var checks := 0
var failures: Array = []
var output := ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
	return ok

func settle() -> void:
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw

func all_rounds(s: Dictionary) -> Array:
	var rounds: Array = []
	for pile in ["magazine", "draw", "discard", "hand", "prepared", "held_front"]:
		var cards = s.get(pile, null)
		if cards is Array: rounds.append_array(cards)
	return rounds

## Every special card of the run, wherever it is: special piles, hand, planned slots, and the bodies
## of placed cards still in the round piles (card_ledger).
func specials_total(s: Dictionary) -> int:
	var total := 0
	for pile in ["special_draw", "special_discard", "special_hand"]: total += s.get(pile, []).size()
	total += s.get("load_slots", []).filter(func(c): return not str(c).is_empty()).size()
	return total + s.get("card_ledger", []).size()

## 특수탄 손패 (장전 방식 C) on one real fight: 8 cards in their own pile, the magazine starts
## basic-only, 3 dealt, two planned into empty slots, 완료 puts them in and keeps basics elsewhere,
## neighbour cards change the right neighbours; nothing is created or lost.
func check_hand_rules(m, tag: String, neighbor: bool) -> void:
	check(m.s.magazine.all(func(id): return Trial.is_plain_basic(str(id))), tag + " magazine loads basic rounds only")
	check(specials_total(m.s) == 8, tag + " the 8 special cards form the special pile (%d)" % specials_total(m.s))
	check(m.hand_pending() and not m.coat_pending(), tag + " a hand, not a coating, is offered")
	var hand: Array = m.deal_hand()
	check(hand.size() == 3 and m.load_slots().size() == m.s.magazine.size(), tag + " three cards and an empty magazine of slots")
	var before: Array = m.s.magazine.duplicate()
	var first := str(hand[0])
	check(m.place_card(0, 3), tag + " a card is planned into slot 4")
	check(m.s.magazine == before, tag + " planning changes nothing in the fight")
	check(m.unplace_card(3) and m.s.special_hand.size() == 3, tag + " a planned card comes back")
	m.place_card(m.s.special_hand.find(first), 3)
	check(m.place_card(0, 1), tag + " a second card is planned")
	check(not m.place_card(0, 5), tag + " two cards per magazine")
	var preview: Array = m.loading_preview()
	check(m.complete_loading(), tag + " 완료 loads the magazine")
	check(not m.hand_pending(), tag + " one hand per magazine")
	check(str(m.s.magazine[3]) == Trial.card_body(first, str(before[3])), tag + " the card's round sits in slot 4")
	for i in range(m.s.magazine.size()):
		if i in [1, 3]: continue
		var expected := str(preview[i].round)
		if str(m.s.magazine[i]) != expected:
			check(false, tag + " slot %d holds the previewed round" % (i + 1)); break
	if neighbor and Trial.NEIGHBOR_CARDS.has(first):
		var effects: Array = Trial.NEIGHBOR_CARDS[first].effects
		for effect in effects:
			var j: int = 3 + int(effect.side)
			if j == 1: continue
			var changed := str(m.s.magazine[j])
			if effect.has("source"): check(Content.source_id(changed) == str(effect.source), tag + " %s changes slot %d to %s (%s)" % [first, j + 1, effect.source, changed])
			else: check(changed.ends_with("_g1"), tag + " %s raises slot %d (%s)" % [first, j + 1, changed])
	check(specials_total(m.s) == 8, tag + " no special card created or lost by the hand")
	for step in range(150):
		if m.s.phase != "ready": break
		if m.hand_pending(): m.deal_hand(); m.auto_place(); m.complete_loading(); continue
		m.s.fire_heat_trial.rounds = 99
		if not m.fire(): m.reload_magazine()
		if specials_total(m.s) != 8:
			check(false, tag + " special cards conserved through play (step %d: %d)" % [step, specials_total(m.s)])
			break
		if m.hand_pending() and not all_rounds(m.s).all(func(id): return Trial.is_plain_basic(str(id))):
			check(false, tag + " a fresh magazine starts with basic rounds only, nothing left changed (step %d)" % step)
			break
	check(m.s.phase in ["reward", "won", "lost"], tag + " fight ends (%s)" % m.s.phase)
	check(m.s.get("hand_log", []).size() >= 2, tag + " hands were played")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/coating_trial_20261127/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	# Rules on the real fights.
	for gun in Preview.GUN_IDS:
		for fight in range(Preview.FIGHTS.size()):
			for mode in range(Preview.MODES.size()):
				var c = Preview.build_fight(gun, fight, mode)
				var tag := "%s/%s/%s" % [gun, Preview.FIGHTS[fight].label, Preview.MODES[mode].name]
				if not check(c != null and c.model.s.phase == "ready", tag + " starts ready"): continue
				var m = c.model
				var coat: int = int(Preview.MODES[mode].coat)
				check(m.coat_pending() == (coat > 0), tag + " offers a coating only in coating modes")
				if bool(Preview.MODES[mode].basics): check(m.s.deck.all(func(id): return Trial.is_plain_basic(str(id))), tag + " bag is all basic rounds")
				if bool(Preview.MODES[mode].get("hand", false)):
					check_hand_rules(m, tag, str(Preview.MODES[mode].get("pile", "")) == "neighbor")
					continue
				check(not m.hand_pending(), tag + " no special hand outside its mode")
				if coat == 0: continue
				var offer: Array = m.coat_offer()
				check(offer.size() == 3 and offer[0] != offer[1] and offer[1] != offer[2] and offer[0] != offer[2], tag + " three different coatings")
				var size_before := all_rounds(m.s).size()
				var basics_before: int = m.s.magazine.filter(func(id): return Trial.is_plain_basic(str(id))).size()
				var done: int = m.apply_coating(str(offer[0]))
				check(done == mini(coat, basics_before), tag + " coats the first %d basic rounds (%d)" % [coat, done])
				check(not m.coat_pending(), tag + " one coating per magazine")
				# Play it out: coat each fresh magazine with the first offer, fire the full volley.
				for step in range(120):
					if m.s.phase != "ready": break
					if m.coat_pending(): m.apply_coating(str(m.coat_offer()[0])); continue
					m.s.fire_heat_trial.rounds = 99
					if not m.fire(): m.reload_magazine()
					check(all_rounds(m.s).size() <= size_before, tag + " never creates rounds")
				check(m.s.phase in ["reward", "won", "lost"], tag + " fight ends (%s)" % m.s.phase)
				check(m.s.get("coat_ledger", []).all(func(e): return m.s.magazine.has(str(e.id))), tag + " no coating outlives its magazine")
				check(int(m.s.get("coat_log", []).size()) >= 1 and int(m.s.get("coat_log", []).size()) <= int(m.s.reloads) + 1, tag + " at most one coating per magazine played")
	# Coated rounds go back as basic rounds: fire one coated round, then swap.
	var c2 = Preview.build_fight("single", 0, 1)
	var m2 = c2.model
	var deck_counts := {}
	for id in all_rounds(m2.s): deck_counts[id] = int(deck_counts.get(id, 0)) + 1
	m2.apply_coating("pierce")
	check(str(m2.s.magazine[0]).begins_with("pierce"), "front basic round became 철갑")
	m2.s.fire_heat_trial.rounds = 1
	m2.fire()
	check(not m2.s.discard.any(func(id): return str(id).begins_with("pierce")), "a fired coated round returns as a basic round")
	m2.reload_magazine()
	check(not all_rounds(m2.s).any(func(id): return str(id).begins_with("pierce")), "a swap strips every coating")
	var after_counts := {}
	for id in all_rounds(m2.s): after_counts[id] = int(after_counts.get(id, 0)) + 1
	check(after_counts == deck_counts, "the bag is the same rounds after coating, firing and swapping")
	check(m2.coat_pending(), "the new magazine offers a coating")
	# Tier is kept where the attribute has tiers.
	check(Trial.coated_id("basic_p3", "pierce") == "pierce_p3" and Trial.coated_id("basic_p2", "precise") == "precise_p2" and Trial.coated_id("basic_p3", "arc") == "arc", "coating keeps the power tier where the attribute round has one")
	# The real preview screen.
	root.size = Vector2i(1920, 1080)
	var view = load("res://redesign/samples/coating_trial/preview.tscn").instantiate()
	root.add_child(view)
	await settle()
	check(view.find_child("CoatingSetup", true, false) != null, "setup screen shown")
	root.get_texture().get_image().save_png(output.path_join("coating_setup.png"))
	view.selected_mode = 1; view.selected_fight = 3
	view.start_trial()
	await settle(); await settle()
	var panel: Node = view.find_child("CoatingPanel", true, false)
	check(panel != null and (panel as Control).is_visible_in_tree(), "the first magazine opens the coating panel")
	root.get_texture().get_image().save_png(output.path_join("coating_panel.png"))
	var buttons: Array = [] if panel == null else panel.find_children("Coat_*", "Button", true, false)
	check(buttons.size() == 3, "three coating cards")
	var shots_before: int = int(view.model.s.shots)
	for pressed in [true, false]:
		var space := InputEventKey.new(); space.keycode = KEY_F; space.pressed = pressed
		Input.parse_input_event(space); await process_frame
	check(int(view.model.s.shots) == shots_before, "fight keys do nothing behind the panel")
	view.campaign_hud.node("Fire").pressed.emit()
	await settle()
	check(int(view.model.s.shots) == shots_before and view.find_child("CoatingPanel", true, false) != null, "the fire button outside the panel waits for the coating")
	var coat_root := view.find_child("CoatingPanel", true, false) as Control
	var panel_rect := (coat_root.get_child(0) as Control).get_rect()
	check(panel_rect.position.y > coat_root.size.y * 0.5, "the panel sits low, leaving the stage in view")
	check(coat_root.find_children("Coat_*", "Button", true, false).all(func(b): return (b as Button).get_line_count() <= 4 if b.has_method("get_line_count") else true), "coating cards stay short")
	for pressed in [true, false]:
		var two := InputEventKey.new(); two.keycode = KEY_2; two.pressed = pressed
		Input.parse_input_event(two); await process_frame
	await settle()
	check(view.find_child("CoatingPanel", true, false) == null, "key 2 picks a coating and closes the panel")
	check(view.model.s.get("coat_log", []).size() == 1, "the pick is recorded")
	check(view.model.s.magazine.any(func(id): return not Trial.is_plain_basic(str(id))), "the magazine shows coated rounds")
	root.get_texture().get_image().save_png(output.path_join("coating_after.png"))
	# Swap: the new magazine asks again.
	view.campaign_hud.node("Reload").pressed.emit()
	var waited := Time.get_ticks_msec()
	while (view.busy or view.campaign_hud.busy) and Time.get_ticks_msec() - waited < 15000: await process_frame
	await settle(); await settle()
	check(view.find_child("CoatingPanel", true, false) != null or view.model.s.phase != "ready", "a swapped magazine opens the panel again")
	# Play to the end on the model and return to setup with the outcome.
	var m = view.model
	for step in range(150):
		if m.s.phase != "ready": break
		if m.coat_pending(): m.apply_coating(str(m.coat_offer()[0])); continue
		m.s.fire_heat_trial.rounds = 99
		if not m.fire(): m.reload_magazine()
	view.campaign.sync_combat()
	view.redraw()
	await settle()
	var outcome := view.find_child("TrialOutcome", true, false) as Label
	check(outcome != null and outcome.text.contains("코팅:") and outcome.text.contains("사격"), "outcome line with the coatings picked")
	root.get_texture().get_image().save_png(output.path_join("coating_outcome.png"))
	# 특수탄 손패 (장전 방식 C) on the real screen: an empty magazine of slots with the hand; key 1 puts
	# card 1 in the first empty slot, a card + slot click puts another, a click on a placed card takes it
	# back, Space fills the rest with basic rounds and fires.
	view.selected_mode = Preview.MODES.size() - 1; view.selected_fight = 2
	view.start_trial()
	await settle(); await settle()
	var hand_panel := view.find_child("HandPanel", true, false) as Control
	check(hand_panel != null and hand_panel.is_visible_in_tree(), "the special hand opens on the first magazine")
	var hud = view.campaign_hud
	if hand_panel != null:
		var stage_rect: Rect2 = hud.board.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hud.board.size)
		var hand_rect: Rect2 = hand_panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hand_panel.size)
		check(hand_rect.position.y >= stage_rect.position.y + stage_rect.size.y * 0.5, "the hand sits low, the enemies stay in view")
		check(view.find_children("Slot_*", "Button", true, false).size() == view.model.s.magazine.size(), "one load slot per magazine slot")
		check(is_equal_approx((hud.node("RoundRow") as CanvasItem).modulate.a, 0.0), "the magazine row is empty while loading")
		root.get_texture().get_image().save_png(output.path_join("hand_panel.png"))
		var dealt: Array = view.model.s.special_hand.duplicate()
		var magazine_before: Array = view.model.s.magazine.duplicate()
		for pressed in [true, false]:
			var k := InputEventKey.new(); k.keycode = KEY_1; k.pressed = pressed
			Input.parse_input_event(k); await process_frame
		await settle()
		check(str(view.model.load_slots()[0]) == str(dealt[0]), "key 1 puts card 1 in the first empty slot")
		var shots_now: int = int(view.model.s.shots)
		hud.node("Fire").pressed.emit(); await settle()
		check(int(view.model.s.shots) == shots_now, "the fire button waits while loading")
		hud.pick_hand(0)
		await settle()
		(view.find_child("Slot_4", true, false) as Button).pressed.emit()
		await settle()
		check(not str(view.model.load_slots()[4]).is_empty(), "a card then a slot click plans the card there")
		(view.find_child("Slot_4", true, false) as Button).pressed.emit()
		await settle()
		check(str(view.model.load_slots()[4]).is_empty() and view.model.s.special_hand.size() == 2, "a click on a planned card takes it back")
		(view.find_child("Slot_4", true, false) as Button).pressed.emit()
		await settle()
		check(not str(view.model.load_slots()[4]).is_empty(), "the taken-back card is picked: the next slot click plans it")
		root.get_texture().get_image().save_png(output.path_join("hand_planned.png"))
		for pressed in [true, false]:
			var space := InputEventKey.new(); space.keycode = KEY_SPACE; space.pressed = pressed
			Input.parse_input_event(space); await process_frame
		waited = Time.get_ticks_msec()
		await process_frame
		while (view.busy or hud.busy or hud.filling or int(view.model.s.shots) == shots_now) and Time.get_ticks_msec() - waited < 15000: await process_frame
		while (view.busy or hud.busy) and Time.get_ticks_msec() - waited < 15000: await process_frame
		await settle()
		check(view.find_child("HandPanel", true, false) == null, "Space completes the loading")
		check(int(view.model.s.shots) > shots_now, "Space also fires")
		check(is_equal_approx((hud.node("RoundRow") as CanvasItem).modulate.a, 1.0) and range(view.model.s.magazine.size()).all(func(i): return is_equal_approx((hud.node("Round%d" % i) as CanvasItem).modulate.a, 1.0)), "after 완료 the basic rounds fill the magazine")
		check(view.model.s.get("hand_log", []).size() == 2, "both planned cards went in")
		check(magazine_before.size() > 0, "the magazine was loaded")
		root.get_texture().get_image().save_png(output.path_join("hand_after.png"))
	print("COATING TRIAL UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
