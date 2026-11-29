extends Control
## A small shared vocabulary for the overhead HUD and its tap-to-read legend.
const GLYPHS := {
	"march": ["0010010","0100100","1001000","0100100","0010010","0000000","0000000"],
	"armor": ["1111111", "1000001", "1011101", "1011101", "0111110", "0011100", "0001000"],
	"weak_electric": ["0001100", "0011000", "0110000", "1111110", "0001100", "0011000", "0110000"],
	"barrier": ["0011100", "0100010", "1001001", "1011101", "1001001", "0100010", "0011100"],
	"burn": ["0001000", "0011000", "0011010", "0111110", "1111111", "1101011", "0111110"],
	"charge": ["0111110", "1100011", "1001001", "1011101", "1001001", "1100011", "0111110"],
	"jam": ["1000001", "0100010", "0010100", "0001000", "0010100", "0100010", "1000001"],
	"stance": ["0010000", "0111110", "1110000", "0000000", "0000111", "0111110", "0000100"],
	"aim": ["0001000", "0011100", "0100010", "1101011", "0100010", "0011100", "0001000"],
	"wait": ["1111111", "0100010", "0010100", "0001000", "0010100", "0100010", "1111111"],
	"leap": ["0011100", "0100010", "1000001", "1000001", "1010000", "1100000", "1110000"],
	"link": ["0110000","1001000","1001010","0110110","0011001","0001001","0000110"],
	"brood_call": ["0000010", "0001001", "0000101", "1110101", "1001001", "1110010", "0100000"],
	"brood_call_blocked": ["0000101", "0000010", "0000101", "1110000", "1001000", "1110000", "0100000"],
}
const COLORS := {"march":Color("cfb67e"), "armor": Color("9abdc7"), "weak_electric": Color("d9c87d"), "barrier": Color("93b8cd"), "burn": Color("e3a074"), "charge": Color("cfb67e"), "jam": Color("bca5b5"), "stance": Color("a9b7b2"), "aim": Color("e2b57b"), "wait": Color("9dadb0"), "leap": Color("cfb67e"),
	"brood_call": Color("f3cf73"), "brood_call_blocked": Color("e5a8bb"), "link":Color("c8b080")}

static func entries(enemy: Dictionary) -> Array:
	var result: Array = []
	if preload("res://redesign/slum_chieftain.gd").active(enemy):
		var phase := int(enemy.get("rush_phase",0))
		result.append({"icon":"wait" if phase==3 else "leap","value":["접근","준비","돌진","회복"][phase],"text":preload("res://redesign/slum_chieftain.gd").rule(enemy)})
	if str(enemy.get("weakness", "")) == "electric": result.append({"icon": "weak_electric", "value": "약점", "text": "전기 약점 · 전기 피해 +2"})
	if int(enemy.get("def", 0)) > 0:
		var armor_text := "장갑 %d · 관통 수치로 무시" % int(enemy.def)
		if preload("res://redesign/faction_combat.gd").active(enemy):
			armor_text = "장갑 %d · 직접 피해 −%d%% · 관통으로 무시" % [int(enemy.def),mini(80,int(enemy.def)*10)]
			if int(enemy.get("faction_support_bonus",0))>0: armor_text += " · 지원 +2 포함"
		result.append({"icon":"armor","value":str(int(enemy.def)),"text":armor_text})
	if preload("res://redesign/faction_combat.gd").supporter(enemy):
		result.append({"icon":"link","value":"지원 %d" % int(enemy.support_left) if enemy.has("support_left") else "방호","text":preload("res://redesign/faction_combat.gd").detail(enemy)})
	if int(enemy.get("barrier", 0)) > 0: result.append({"icon": "barrier", "value": str(int(enemy.barrier)), "text": "보호 %d · 타격을 막는 보호막" % int(enemy.barrier)})
	if int(enemy.get("command_haste",0))>0:
		result.append({"icon":"march","value":"","text":"진군 · 행동당 추가 접근 %dm. 지휘관 차단 중 멈추며 처치하면 끝납니다. 감속은 추가 접근에도 적용됩니다." % int(enemy.command_haste)})
	if int(enemy.get("burn", 0)) > 0: result.append({"icon": "burn", "value": "%d행동" % int(enemy.burn), "text": "화상 %d행동 · 적 행동 직전에 HP 피해 · 보호막 무시" % int(enemy.burn)})
	if preload("res://redesign/garden_hunters.gd").pursuer(enemy):
		result.append({"icon":"leap","value":"%d행동" % int(enemy.pursuit_left),"text":preload("res://redesign/garden_hunters.gd").pursuit_intent(enemy)})
	if preload("res://redesign/garden_hunters.gd").active(enemy):
		var leaping: bool=enemy.get("garden_leaping",false)
		var exposed := preload("res://redesign/faction_combat.gd").direct_percent(enemy)>100 and not leaping
		result.append({"icon":"wait" if enemy.recovering and not leaping else "leap","value":"도약" if leaping else "노출" if exposed else "휴식" if enemy.recovering else "%d행동" % int(enemy.leap_left),"text":"숨고르기 · 직접 피해 +25%" if exposed else preload("res://redesign/garden_hunters.gd").intent(enemy)})
	if preload("res://redesign/foundry_workers.gd").winding(enemy):
		var recovering := bool(enemy.get("recovering",false))
		result.append({"icon":"wait" if recovering else "charge","value":"정지" if recovering else "%d행동" % (int(enemy.windup_max)-int(enemy.windup)),"text":preload("res://redesign/foundry_workers.gd").intent(enemy)})
	if int(enemy.get("charge_max", 0)) > 0:
		var remaining := int(enemy.charge_max) - int(enemy.get("charge",0))
		var resonance := str(enemy.get("species","")) == "resonant_eavesback"
		result.append({"icon":"charge","value":"%d행동" % remaining,"text":("%s까지 %d행동 · 다른 적 %dm 추가 접근" % ["공명" if resonance else "독려",remaining,int(enemy.get("charge_pull",2))])})
	if preload("res://redesign/central_guard.gd").leader(enemy):
		result.append({"icon":"charge" if enemy.command_order=="advance" or preload("res://redesign/central_guard.gd").rally(enemy) else "barrier","value":"%d행동" % (preload("res://redesign/central_guard.gd").march_remaining(enemy) if preload("res://redesign/central_guard.gd").march_step(enemy)>0 and preload("res://redesign/central_guard.gd").march_remaining(enemy)>0 else int(enemy.command_left)),"text":preload("res://redesign/central_guard.gd").intent(enemy)})
	if int(enemy.get("jammed", 0)) > 0: result.append({"icon": "jam", "value": str(int(enemy.jammed)), "text": "특수 행동 차단 %d행동" % int(enemy.jammed)})
	if bool(enemy.get("stance", false)):
		var guard := str(enemy.get("species","")) == "slum_plate"
		result.append({"icon":"stance", "value":("닫힘" if enemy.get("stance_closed",true) else "개방") if guard else "", "text":"장갑이 적 행동마다 열리고 닫힘"})
	if str(enemy.kind) == "spitter":
		if preload("res://redesign/ranged.gd").is_gatekeeper(enemy):
			var phase := str(enemy.ranged_phase)
			var gate_icon := "stance" if phase == "guard" else "aim" if phase == "prepare" else "wait"
			result.append({"icon":gate_icon,"value":"%d행동" % int(enemy.ranged_left) if phase != "waiting" else "개방","text":preload("res://redesign/ranged.gd").intent(enemy)})
			return result
		var preparing := str(enemy.get("ranged_phase", "prepare")) == "prepare"
		var value := "%d행동" % int(enemy.get("ranged_left", 2)) if preparing or str(enemy.get("ranged_phase", "")) == "recover" else ""
		result.append({"icon": "aim" if preparing else "wait", "value": value, "text": preload("res://redesign/ranged.gd").intent(enemy)})
	return result

static func draw_icon(canvas: CanvasItem, position: Vector2, id: String, pixel: int = 2, shadow: bool = false) -> void:
	var rows: Array = GLYPHS.get(id, GLYPHS.armor)
	if shadow:
		for y in range(rows.size()):
			for x in range(7):
				if rows[y][x] == "1": canvas.draw_rect(Rect2(position.round() + Vector2(x, y) * pixel + Vector2(1, 2), Vector2.ONE * pixel), Color("102028"))
	for y in range(rows.size()):
		for x in range(7):
			if rows[y][x] == "1": canvas.draw_rect(Rect2(position.round() + Vector2(x, y) * pixel, Vector2.ONE * pixel), COLORS.get(id, Color.WHITE))

var icon_id := "armor"
func _draw() -> void:
	draw_icon(self, (size - Vector2(14, 14)) * 0.5, icon_id)
