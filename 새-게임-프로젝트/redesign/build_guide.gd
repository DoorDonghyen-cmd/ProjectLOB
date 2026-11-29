extends RefCounted
## Public build relationships; suggestions are not an automatic loadout choice.
const Ammo = preload("res://redesign/content.gd")
const Ember = preload("res://redesign/conditional_parts.gd")
const Engines = preload("res://redesign/damage_engines.gd")
const FAMILIES := {
	"third_striker":"발사 순서",
	"resonator":"연타 배율",
	"tally":"원정 성장",
	"volley_drive":"화력 성장", "thermal_drive":"화력 성장", "siege_drive":"화력 성장",
	"lens": "탄환 연계",
	"coil": "탄환 연계",
	"inferno": "탄환 연계",
	"igniter": "탄환 연계",
	"tag_burning_mult": "탄환 연계",
	"tag_control_mult": "탄환 연계",
	"tag_hot_mult": "열 관리",
	"capacitor": "탄환 연계",
	"arc_splitter": "탄환 연계",
	"rammer": "탄환 연계",
	"momentum": "탄환 연계",
	"sequencer": "탄환 연계",
	"duplex": "탄환 연계",
	"breaker": "탄환 연계",
	"executioner": "탄환 연계",
	"opening": "발사 순서",
	"afterburner": "발사 순서",
	"triad": "발사 순서",
	"ordinary_chain": "발사 순서",
	"radiator": "열 관리",
	"reclaimer": "열 관리",
	"ember_core": "열 관리",
	"chain_sink": "열 관리",
	"loader": "탄창 운용",
	"reserve": "탄창 운용",
	"indexer": "탄창 운용",
	"cooling_breech": "탄창 운용",
	"supply": "압축·탄창",
	"field_press": "압축·탄창",
	"overbore": "압축·탄창",
	"compression_sink": "압축·탄창",
}
const LINKS := {
	"cooling_breech": ["prepare", "bore"], "chain_sink": ["sequence", "charge", "precise"], "indexer": ["prepare"], "supply": ["sequence", "prepare", "charge"],
	"radiator": ["charge_hot", "precise", "bore"], "reclaimer": ["chase", "precise", "arc"], "ember_core": ["bore", "vent", "precise"],
	"coil": ["bore", "detonate", "spread"], "inferno": ["bore", "push", "detonate", "spread"], "igniter": ["bore", "precise", "detonate", "spread"],
	"capacitor": ["arc"], "arc_splitter": ["arc"], "rammer": ["push"], "momentum": ["push", "bore"],
	"sequencer": ["charge", "precise"], "duplex": ["precise"], "breaker": ["precise"],
	"opening": ["precise"], "afterburner": ["precise"], "executioner": ["precise", "chase"]
}

static func family(id: String) -> String:
	return str(FAMILIES.get(id, "빌드"))

static func connection(id: String, state: Dictionary) -> String:
	if id == Ember.PART and Ember.enabled(state): return "화상 적에게 첫 특수 공격탄 ×%d · 추천: 관통·연타탄" % Ember.FACTOR
	if id == Ember.CONTROL and Ember.expanded(state): return "차단탄에 멈춘 적에게 첫 적중 ×2 · 추천: 관통·연타탄"
	if id == Ember.HEAT and Ember.expanded(state): return "발사 직전 열 %d 이상 필요" % Ammo.hot_threshold(state)
	if id == "tag_fire_add" and Ember.fire_combo_enabled(state): return preload("res://redesign/part_choice.gd").fit(id, state)
	if id == "resonator": return "연타탄 강화 · 추천 파츠: 복열 노리쇠"
	if id == "tally": return "연타탄 처치 시 연타 피해 성장"
	if Ammo.Roles.builds(state):
		match id:
			"inferno":return "화상 피해 +%d · 불길 %d행동 · 냉각이나 교체 중에도 불길이 피해를 줍니다"%[Ammo.Roles.burn_growth(state,[id]),Ammo.Roles.fire_duration([id],state)]
			"momentum":return "차단탄 경직이 길어지고 충격이 더 멀리 밉니다"
			"rammer":return "차단탄으로 멈춘 적을 주력 탄으로 쏘면 타격마다 +2"
			"capacitor":return "전격 전이 피해 +1 · 구동핵이 피해를 넘기는 적 +1기"
			"arc_splitter":return "전격이 한 기 더 전이" if Ammo.PartsV3.relieved(state, id) else "전격이 한 기 더 전이 · 대신 모든 직접 피해 −1"
			"coil":return "화상 지속 +1행동 · 추천: 기폭탄"
	if id == "third_striker": return "지원탄도 한 발로 셉니다 · 주력 탄을 세 번째로 쏘면 " + preload("res://redesign/samples/opening_build/third_striker_trial.gd").multiplier_label(state)
	if int(state.get("focus_build_version",0)) == 1:
		if id == "opening": return "탄창 첫 발 ×2 · 앞의 지원탄을 빼내면 주력 탄이 먼저 나갑니다"
		if id == "afterburner": return "증폭이나 배율을 받은 마지막 단타 ×3"
	if Engines.IDS.has(id):
		if Ammo.collectible_drives(state) and not Ammo.equipped_parts(state).has(id):
			return Engines.growth_rule(state, id)
		return Engines.progress(state, id)
	var counts: Dictionary = {}
	for round_id in state.get("deck", []):
		var source := Ammo.source_id(str(round_id))
		counts[source] = int(counts.get(source, 0)) + 1
	var uses_heat := Ammo.uses_hot_effect(state)
	if id == "ordinary_chain":
		var kinds: Array = []
		for round_id in state.get("deck", []):
			var family := Ammo.source_id(str(round_id))
			if not kinds.has(family): kinds.append(family)
		return "보유 탄종 %d가지 · 마지막 공격탄이 앞선 다른 탄종마다 +2" % kinds.size()
	if id == "compression_sink":
		var compressed: int = state.get("deck", []).filter(func(round_id): return Ammo.is_upgraded(str(round_id))).size()
		return "강화탄 %d장 보유" % compressed
	if id == "overbore":
		var heavy: int = state.get("deck", []).filter(func(round_id): return Ammo.is_heavy_attack(str(round_id))).size()
		return "2칸 공격탄 %d장 보유" % heavy if heavy > 0 else "2칸 공격탄 필요"
	if id == "lens":
		var piercing: int = state.get("deck", []).filter(func(round_id): return int(Ammo.AMMO[round_id].pen) > 0).size()
		return "관통이 있는 탄 %d장 보유" % piercing if piercing > 0 else "관통탄 필요 · 관통·우회탄 등"
	if id == "cooling_breech": return "탄창 −1칸 · 냉각 후 사격 강화"
	if id == "chain_sink": return "탄창 %d칸 · 세 번째 발이 쏘이기 전에 열을 내려 줍니다" % Ammo.capacity(state)
	if id == "indexer": return "예약탄이 빼 두는 탄 +1발" if counts.has("prepare") else "예약탄 필요"
	if id == "supply": return "탄창 +1칸 · 열 한계는 그대로입니다"
	if id == "radiator": return "열 한계 상승 · 고열 발동 기준도 상승" if uses_heat else "열 한계 상승"
	if id == "reclaimer": return "적을 처치한 탄의 열 −2 · 탄 하나에 한 번"
	if id == "ember_core":
		var candidate := state.duplicate(false)
		candidate.equipped_parts = Ammo.equipped_parts(state)
		if not candidate.equipped_parts.has(id): candidate.equipped_parts.append(id)
		return "발사 직전 열 %d 이상: 타격당 추가 피해" % Ammo.hot_threshold(candidate)
	if id == "triad": return "보유 탄종 %d가지 · 한 탄창에 서로 다른 특수탄 4종을 담으면 효과" % counts.size()
	if id == "field_press":
		var pairs := 0
		for source in Ammo.COMPRESSIONS:
			pairs += int(state.get("deck", []).count(source)) / 2
		return "전투 중 강화할 수 있는 탄 %d쌍" % pairs
	if id == "reserve": return "탄창마다 빼낼 수 있는 탄 +1발"
	if id == "afterburner" and Ammo.revised_combat(state): return "증폭이나 배율을 받은 마지막 단타 ×2 · 연타탄은 제외"
	# Tag parts (tag_build.gd): name what in the deck carries the tag the part reads.
	var Tags = preload("res://redesign/tag_build.gd")
	if Tags.PARTS.has(id):
		var spec: Dictionary = Tags.PARTS[id]
		if spec.has("tag"):
			var carriers: PackedStringArray = []
			for source in counts:
				var sample := str(state.get("deck", []).filter(func(round_id): return Ammo.source_id(str(round_id)) == source)[0])
				if Tags.has_tag(state, sample, str(spec.tag)) and Ammo.is_attack(sample): carriers.append("%s %d" % [Ammo.AMMO[sample].name, counts[source]])
			return "%s 태그 공격탄 · %s" % [spec.tag, " / ".join(carriers)] if not carriers.is_empty() else "%s 태그 공격탄을 먼저 확보하세요" % spec.tag
		if str(spec.kind) == "variety": return "장전 탄창 태그 %d종 · 4종부터 발동" % Tags.magazine_tags(state)
		if str(spec.kind) == "copy":
			var left := ""
			for value in Ammo.equipped_parts(state):
				if str(value) == id: break
				if Tags.PARTS.has(str(value)) and str(Tags.PARTS[str(value)].kind) != "copy": left = str(value)
			return "복제 대상 · " + str(Ammo.PARTS[left].name) if not left.is_empty() else "왼쪽에 태그 파츠를 먼저 장착하세요"
		return "조건이 맞으면 특수 공격탄 피해가 곱해집니다"
	if not LINKS.has(id): return "어떤 탄에도 적용됩니다"
	var found: PackedStringArray = []
	for source in LINKS[id]:
		if int(counts.get(source, 0)) > 0: found.append("%s %d장" % [Ammo.AMMO[source].name, counts[source]])
	if not found.is_empty(): return "추천 탄 · " + " / ".join(found)
	var names: PackedStringArray = []
	for source in LINKS[id]: names.append(str(Ammo.AMMO[source].name))
	return "추천 탄 · " + "·".join(names)
