extends SceneTree
## Probe (2026-11-29, 관문 탄창 확장): does a bigger magazine get fired, or does heat stop it? A 1구역
## v3 fight per gun with 0 / 1 / 2 탄창 확장 levels: the first magazine is auto-loaded and fired at full
## volleys; logs slots, rounds fired before the first reload or overheat stop, actions used and peak heat.
const Preview = preload("res://redesign/samples/ammo_v3_trial/preview.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const Content = preload("res://redesign/content.gd")

func _initialize() -> void:
	for gun in ["single", "burst", "amplifier", "deadbolt"]:
		for level in [0, 1, 2]:
			var c = Preview.build_fight(gun, 0, 0)
			if c == null: continue
			var m = c.model
			m.s.gate_mods = {"magazine": level} if level > 0 else {}
			for e in m.s.enemies:
				e.hp = 999; e.max_hp = 999
			# The opening magazine is basic rounds; reload once so the first loaded hand counts.
			if SpecialHand.pending(m.s):
				SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s)
			var reloads := int(m.s.get("reloads", 0))
			var slots: int = m.capacity()
			var loaded: int = m.s.magazine.size()
			var fired := 0
			var actions := 0
			var peak := 0
			var overheated := false
			for step in range(30):
				if m.s.phase != "ready" or m.s.magazine.is_empty() or int(m.s.get("reloads", 0)) != reloads: break
				m.s.fire_heat_trial.rounds = 64
				if not m.fire(): break
				actions += 1
				var detail: Dictionary = m.s.history.back().detail
				fired += detail.get("results", []).size()
				peak = maxi(peak, int(detail.get("heat_peak", 0)))
				if bool(detail.get("overheated", false)) or not detail.get("forced_reload", {}).is_empty(): overheated = true; break
			print("HEAT %s magazine+%d slots=%d loaded=%d fired=%d actions=%d peak=%d/%d overheated=%s" % [gun, level, slots, loaded, fired, actions, peak, Content.heat_limit(m.s), str(overheated)])
	quit(0)
