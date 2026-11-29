extends RefCounted
## Current workshops grow a selected single round. Unmigrated saves retain pairs.
const Campaign = preload("res://redesign/campaign.gd")
const Ammo = preload("res://redesign/content.gd")

static func profile_mark(id: String) -> String:
	var spec: Dictionary = Ammo.AMMO[id]
	if not spec.get("profile",false): return ""
	if Ammo.Growth.level(id, Ammo.AMMO) > 0: return "위력 %d" % int(spec.dmg)
	return "위력 %d" % int(spec.power) + {"power":" · 화력","cool":" · 방열"}.get(str(spec.get("tune","")),"")

static func identity(id: String) -> String:
	var result: String = Ammo.AMMO[id].name
	if Ammo.Growth.level(id, Ammo.AMMO) > 0: result += " · " + Ammo.Growth.label(id, Ammo.AMMO)
	elif Ammo.grade(id) == 1: result += " · 고급"
	var profile := profile_mark(id)
	if not profile.is_empty(): result += " · " + profile
	return result

static func copy(owner):
	var sandbox = Campaign.new()
	sandbox.s = owner.s.duplicate(true)
	sandbox.model.s = owner.model.s.duplicate(true)
	sandbox.profile = owner.profile.duplicate(true)
	return sandbox

static func execute(owner, source: String) -> bool:
	if not owner.model.s.deck.has(source): return false
	return owner.resolve("grow_ammo" if Ammo.Growth.enabled(owner.model.s) else "compress", source)

static func inspect(owner, source: String) -> Dictionary:
	var result := {"valid":false, "source":source, "target":"", "required":2, "reason":"탄환 선택"}
	result.growth = Ammo.Growth.enabled(owner.model.s)
	result.price = owner.ammo_growth_price(source) if result.growth else owner.workshop_work_price()
	if result.growth: result.required = 1
	if not Ammo.AMMO.has(source) or not owner.model.s.deck.has(source): return result
	if result.growth:
		result.target = Ammo.Growth.next_id(source, Ammo.AMMO)
		result.reason = "최대 성장" if result.target.is_empty() else "강화 효과 없음"
		if not owner.workshop_open(): result.reason = "작업 완료"
		var grown = copy(owner)
		grown.s.credits = maxi(int(grown.s.credits), int(result.price))
		result.valid = execute(grown, source)
		if result.valid:
			result.after = grown.model.s.duplicate(true)
			result.reason = ""
		return result
	result.target = Ammo.compressed_id(source)
	if owner.s.resolved and not (owner.has_method("workshop_extra_open") and owner.workshop_extra_open()): result.reason = "작업 완료"
	elif result.target.is_empty(): result.reason = "강화 불가"
	elif owner.model.s.deck.count(source) < 2: result.reason = "같은 성능의 탄환 2발 필요"
	elif owner.model.s.deck.size() <= owner.minimum_deck(): result.reason = "최소 %d발 보유 필요" % owner.minimum_deck()
	else: result.reason = "강화 가능"
	var sandbox = copy(owner)
	# The work itself is judged; the 공방 screen reports a shortfall of credits apart.
	if owner.has_method("workshop_work_price"): sandbox.s.credits = maxi(int(sandbox.s.credits), owner.workshop_work_price())
	result.valid = execute(sandbox, source)
	if result.valid:
		result.after = sandbox.model.s.duplicate(true)
		result.reason = ""
	return result

static func comparison(source: String, target: String, state: Dictionary, count: int, after: int) -> Array:
	if Ammo.Growth.enabled(state):
		var before_stat := Ammo.growth_stat(source, state)
		var after_stat := Ammo.growth_stat(target, state)
		return [[before_stat.label, str(before_stat.value), str(after_stat.value)], ["성장 단계", "%d/%d" % [Ammo.Growth.level(source, Ammo.AMMO), Ammo.Growth.limit(source, Ammo.AMMO)], "%d/%d" % [Ammo.Growth.level(target, Ammo.AMMO), Ammo.Growth.limit(target, Ammo.AMMO)]], ["열", Ammo.heat_label(source, state), Ammo.heat_label(target, state)], ["보유 탄약", "%d발" % count, "%d발" % after if after >= 0 else "—"]]
	var a: Dictionary = Ammo.primary_stat(source,state)
	var b: Dictionary = Ammo.primary_stat(target,state)
	var label := "발당 " + str(a.label)
	var left := str(a.value)
	var right := str(b.value) if a.label == b.label else str(b.label) + " " + str(b.value)
	# Launch pass (2026-11-12): the left column is always "the two rounds together", the right
	# column the one round they become. Plain row names (피해 / 열 / 탄창 칸 / 덱).
	if a.label == "피해" and b.label == "피해":
		label = "피해 · 2발 합"
		left = str(2 * Ammo.damage(source,state) * Ammo.hit_count(source,state))
		right = str(Ammo.damage(target,state) * Ammo.hit_count(target,state))
	elif Ammo.AMMO[source].effect == "burn":
		label = "화상 · 발당"
		left = "%d턴" % Ammo.burn_amount(source,state)
		right = "%d턴" % Ammo.burn_amount(target,state)
	var heat_before := Ammo.heat_label(source,state) + " ×2" if str(Ammo.AMMO[source].effect) == "vent" else "%+d" % (2 * Ammo.heat_delta(source,state))
	return [[label,left,right], ["열 · 2발 합",heat_before,Ammo.heat_label(target,state)], ["탄창 칸","%d칸" % (2*Ammo.slot_cost(source)),"%d칸" % Ammo.slot_cost(target)], ["보유 탄약","%d발" % count,"%d발" % after if after >= 0 else "—"]]
