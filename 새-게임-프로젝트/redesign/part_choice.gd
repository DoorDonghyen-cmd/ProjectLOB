extends RefCounted
## Read-only choice information from the current run; no state writes.
const Ammo=preload("res://redesign/content.gd")
const Engines=preload("res://redesign/damage_engines.gd")
const Tags=preload("res://redesign/tag_build.gd")
const Conditional=preload("res://redesign/conditional_parts.gd")
static func effect(id: String,state: Dictionary)->String:
 if not Engines.IDS.has(id):return str(Ammo.part_spec(id,state).get("upside",""))
 var value:=Engines.value(state,id)
 match id:
  "volley_drive":return value.replace("타격 +","타격당 +")+" · 처치 뒤 남은 타격 이어감"
  "siege_drive":return value+(" · 넘친 피해 %d%% 전달"%Engines.SIEGE_OVERFLOW_PERCENT if Ammo.collectible_drives(state) else " · 처치 뒤 넘친 피해 이어감")
  "thermal_drive":
   var burn:=Ammo.Roles.burn_growth(state,[id])
   return value+" · 열 한계 충격파"+(" · 화상 피해 +%d"%burn if burn>0 else "")
 return value
static func family_count(state: Dictionary,family: String)->int:
 return state.get("deck",[]).filter(func(id):return Ammo.source_id(str(id))==family).size()
static func fit(id: String,state: Dictionary)->String:
 match id:
  Tags.SHARED_FIRE:
   if Conditional.fire_combo_enabled(state):
    var missing: PackedStringArray=[]
    if family_count(state,"bore")==0:missing.append("소이")
    if family_count(state,"detonate")==0:missing.append("기폭탄")
    return "%s 필요"%"·".join(missing) if not missing.is_empty() else "소이·기폭탄 보유"
  Tags.SHARED_SINGLE:
   if Conditional.shared_ammo_enabled(state):
    var count: int=state.get("deck",[]).filter(func(round_id):return Tags.shared_match(state,str(round_id))).size()
    return "적용 탄환 %d장"%count
  "inferno":
   var count:=family_count(state,"bore")
   return "소이 %d장 · 기폭탄 %d장"%[count,family_count(state,"detonate")] if count>0 else "불길 생성에 소이 필요"
  "momentum":return "차단탄 %d장 · 충격 %d장"%[family_count(state,"disrupt"),family_count(state,"push")]
  "arc_splitter":return "전격 %d장 · 전격 전이만 강화"%family_count(state,"arc")
 return ""
static func deltas(before: Dictionary,after: Dictionary)->PackedStringArray:
 var lines: PackedStringArray=[]
 var a:=Ammo.equipped_parts(before);var b:=Ammo.equipped_parts(after)
 if family_count(before,"bore")>0:
  var burn_a:=Ammo.burn_damage(before);var burn_b:=Ammo.burn_damage(after)
  if burn_a!=burn_b:lines.append("화상 피해 / 행동  %d → %d"%[burn_a,burn_b])
  if Ammo.Roles.enabled(before):
   var ground_a:=burn_a+(2 if a.has("coil") else 0);var ground_b:=burn_b+(2 if b.has("coil") else 0)
   if ground_a!=ground_b:lines.append("불길 피해 / 행동  %d → %d"%[ground_a,ground_b])
   if Ammo.Roles.fire_duration(a)!=Ammo.Roles.fire_duration(b):lines.append("불길 지속  %d → %d행동"%[Ammo.Roles.fire_duration(a),Ammo.Roles.fire_duration(b)])
   if Ammo.Roles.fire_radius(before,a)!=Ammo.Roles.fire_radius(after,b):lines.append("불길 범위  앞뒤 %d → %dm"%[Ammo.Roles.fire_radius(before,a),Ammo.Roles.fire_radius(after,b)])
 var removed: Array=a.filter(func(id):return Engines.IDS.has(id) and not b.has(id))
 if not removed.is_empty():
  var id: String=removed[0]
  if int(before.get("parts_version", 0)) >= 1: lines.append("★%d/2 보존 · 다시 장착하면 복구" % (Engines.level(before,id) / 4))  # 파츠 등급 v3
  else: lines.append("성장 %d/%d 기록 보존 · 다시 장착하면 복구"%[Engines.level(before,id),Engines.Growth.limit(before)])
 return lines
