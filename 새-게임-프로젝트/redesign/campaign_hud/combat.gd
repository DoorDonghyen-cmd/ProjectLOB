extends "res://redesign/samples/hud/combat_weapon_hud.gd"
## Bind the shared HUD to the live campaign. No fixture or comparison save.
const RegionalLayouts = [
 preload("res://redesign/samples/hud/prototype_battle_view.gd"),
 preload("res://redesign/campaign_hud/foundry_view.gd"),
 preload("res://redesign/campaign_hud/garden_view.gd"),
 preload("res://redesign/campaign_hud/noble_view.gd"),
 preload("res://redesign/campaign_hud/central_view.gd"),
 preload("res://redesign/campaign_hud/patrol_view.gd")
]
const Foundry = preload("res://redesign/foundry_workers.gd")
const Readable = preload("res://redesign/ui_readability.gd")
const Ascension = preload("res://redesign/ascension.gd")
var host: Control
var combo_label: Label
const PartStrip = preload("res://redesign/campaign_hud/part_strip.gd")
var part_strip: HBoxContainer
# 정비 도구 (docs/direction/field-tools.md, 2026-11-17): two chips in the magazine row.
const FieldTools = preload("res://redesign/field_tools.gd")
const ToolSlots = preload("res://redesign/campaign_hud/tool_slots.gd")
const TOOL_CUES := {"emergency_magazine": "load", "cooling_spray": "cool", "brake_anchor": "confirm"}
var tool_slots: HBoxContainer

func _ready()->void:
 drag=preload("res://redesign/samples/fire_heat/drag.gd").new(self)
 var parent: Node=board.get_parent()
 var at: int=board.get_index()
 parent.remove_child(board);board.free()
 board=host._new_battle_view()
 board.projectile_inspected.disconnect(host._combat_projectile_details)
 board.set_script(RegionalLayouts[int(host.campaign.s.region)])
 board.name="Battle"
 board.minimum_battle_height=80.0
 board.custom_minimum_size=Vector2(0,80)
 board.size_flags_vertical=Control.SIZE_EXPAND_FILL
 board.character_reference_height=300.0
 board.proximity_warning_enabled=true
 parent.add_child(board);parent.move_child(board,at)
 board.enemy_inspected.connect(inspect_enemy)
 board.reinforcement_inspected.connect(inspect_reinforcement)
 board.projectile_inspected.connect(inspect_projectile)
 # 2026-11-14: equipped parts in a row under the stage (part_strip.gd).
 part_strip=PartStrip.new();part_strip.name="PartStrip"
 board.add_child(part_strip)
 part_strip.part_pressed.connect(show_part)
 board.resized.connect(place_part_strip)
 part_strip.resized.connect(place_part_strip)
 tool_slots=ToolSlots.new();tool_slots.name="ToolSlots"
 # Top bar, before the gun name: the magazine row also carries the combo line and could not spare
 # the width on 1008×454 / 844×390 (ember_pursuit_ui, 2026-11-17).
 var top_header: Node=node("Weapon").get_parent()
 top_header.add_child(tool_slots);top_header.move_child(tool_slots,node("Weapon").get_index())
 tool_slots.tool_pressed.connect(open_tool)
 resized.connect(fit_console)
 slot_count=maxi(9,model.capacity())
 for i in range(9,slot_count):
  var slot: Node=node("Round8").duplicate()
  rename_slot(slot,i)
  node("Round8").get_parent().add_child(slot)
 combo_label=Label.new();combo_label.name="ComboLine";combo_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
 combo_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;combo_label.clip_text=true
 combo_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;combo_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
 combo_label.add_theme_font_size_override("font_size",16);combo_label.add_theme_color_override("font_color",Color("f3cf73"))
 combo_label.visible=false
 node("MagazineTitle").get_parent().add_child(combo_label)
 # 2026-11-14: the larger heat readout leaves less room; a tap shows the whole line.
 combo_label.mouse_filter=Control.MOUSE_FILTER_STOP
 combo_label.gui_input.connect(func(event: InputEvent):
  var tapped: bool=(event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
  if tapped and not combo_label.text.is_empty() and not node("Detail").visible:
   show_detail("탄창 효과" if combo_label.text.begins_with("탄창 효과") else "이번 사격",combo_label.text.trim_prefix("탄창 효과").strip_edges()))
 hud=Hud.new(self);hud.bind()
 node("Fire").pressed.connect(fire)
 node("Reload").pressed.connect(reload_magazine)
 node("Cool").pressed.connect(cool)
 node("EjectToggle").pressed.connect(toggle_ejection)
 node("EjectApply").pressed.connect(apply_ejection)
 for i in range(slot_count):node("Select%d"%i).pressed.connect(select_ejection.bind(i))
 node("Help").pressed.connect(show_help)
 node("BudgetLess").pressed.connect(func():select_budget(current_budget()-1))
 node("BudgetMore").pressed.connect(func():select_budget(current_budget()+1))
 node("Reset").pressed.connect(show_help)
 node("Pressure").pressed.connect(show_route)
 node("Other").pressed.connect(func():host._to_menu.call_deferred())
 var export_button: Button=node("CombatLogExport")
 export_button.pressed.connect(host._export_combat_log.bind(export_button))
 node("Bag").pressed.connect(show_deck)
 node("Parts").pressed.connect(show_parts)
 node("CloseDetail").pressed.connect(close_detail)
 node("DetailUp").pressed.connect(func():node("DetailScroll").scroll_vertical-=160)
 node("DetailDown").pressed.connect(func():node("DetailScroll").scroll_vertical+=160)
 board.set_route_background(int(host.campaign.s.region),int(host.campaign.s.floor),int(host.campaign.region_info().floors),int(host.campaign.s.get("map_version",1)))
 save_ok=host.save_error.is_empty()
 refresh()
 # 첫 전투 안내 (2026-11-24): the first fight of a first run points at the real HUD, step by step.
 var FirstSteps=preload("res://redesign/campaign_hud/first_steps.gd")
 # 특수탄 손패 장전: the guide waits for the first loading to finish (start_first_steps).
 first_steps_waiting=FirstSteps.wanted(self) and Model.SpecialHand.pending(model.s)
 if not first_steps_waiting and FirstSteps.wanted(self):
  # Its own canvas layer: the stage draws above the HUD's base canvas.
  var layer:=CanvasLayer.new();layer.name="FirstStepsLayer";layer.layer=40
  add_child(layer);layer.add_child(FirstSteps.new(self))
 # 보스 등장 (2026-11-25): a gate fight opens with the boss's name and one line (boss_intro.gd).
 var BossIntro=preload("res://redesign/campaign_hud/boss_intro.gd")
 if BossIntro.wanted(self):
  var intro_layer:=CanvasLayer.new();intro_layer.name="BossIntroLayer";intro_layer.layer=35
  add_child(intro_layer);intro_layer.add_child(BossIntro.new(self))

func rename_slot(item: Node,index: int)->void:
 if str(item.name).ends_with("8"):item.name=str(item.name).trim_suffix("8")+str(index)
 for child in item.get_children():rename_slot(child,index)

func persist()->void:
 # Campaign.save normalizes out-of-combat storage. Keep the resolved combat
 # snapshot alive until shots/cooling finish, while saving the terminal result now.
 var resolved: Dictionary=model.s.duplicate(true)
 host._persist()
 model.s=resolved
 save_ok=host.save_error.is_empty()

func lock_actions()->void:
 host.busy=true
 super.lock_actions()

func refresh()->void:
 if not busy:host.busy=false
 if host.campaign.s.phase!="combat":
  host.redraw.call_deferred()
  return
 super.refresh()
 _offer_hand_loading.call_deferred()
 fit_console()
 if part_strip!=null:
  part_strip.compact=board.has_method("compact") and board.compact()
  part_strip.sync(model.s,last_prediction,busy or eject_mode or model.s.phase!="ready")
  place_part_strip()
 if tool_slots!=null:
  tool_slots.compact=board.has_method("compact") and board.compact()
  tool_slots.sync(model.s,busy or eject_mode or model.s.phase!="ready")
 node("Title").text="%s · %s"%[host.campaign.region_info().name,host.campaign.node().name]
 # 승천 (docs/direction/ascension-endgame.md): the level after the place name.
 if Ascension.enabled(host.campaign.s) and int(host.campaign.s.difficulty) > 0: node("Title").text += " · " + Ascension.label(int(host.campaign.s.difficulty))
 var shield_test := str(model.s.enemies[0].get("shield_trial", "")) if not model.s.enemies.is_empty() else ""
 if not shield_test.is_empty(): node("Title").text = "수석 시종 · A 철갑 약점" if shield_test == Model.Noble.PIERCE_WEAK else "수석 시종 · B 철갑 전용"
 node("StatusNote").text="자동 저장됨" if save_ok else "저장 실패 · 지금 플레이는 계속됩니다"
 node("Pressure").text="원정 현황"
 node("Other").text="타이틀로 나가기"
 node("Reset").hide()
 # Deck-building revision: name what the auto-loaded magazine forms (boost pairs,
 # magazine-composition parts) beside the magazine count. Hidden while ejecting.
 var combo_line: String=""
 if not busy and not eject_mode and not last_prediction.get("shots", []).is_empty():
  var shot: Dictionary = last_prediction.shots[0]
  if shot.has("wreckage_hit") or float(shot.get("wreckage_probability", 0.0)) > 0.0: combo_line = Forecast.note(last_prediction, 0)
  elif shot.has("shield_rule") and int(shot.get("blocked_hits", 0)) > 0: combo_line = Forecast.note(last_prediction, 0)
  elif Model.ConditionalParts.enabled(model.s):
   var part_preview := foundry_shot_line(last_prediction)
   if part_preview.is_empty(): part_preview = part_preview_line(last_prediction.shots)
   if not part_preview.is_empty(): combo_line = part_preview
 if not busy and not eject_mode and combo_line.is_empty() and opens_foundry_armor_after_swap():
  combo_line = "탄창 교체 후 주조 감독 장갑 개방"
 if combo_line.is_empty() and Model.MagazineBuild.enabled(model.s) and model.s.phase=="ready" and not eject_mode:
  combo_line=Model.MagazineBuild.combo_line(model.s)
 # First fights (launch pass 2026-11-12): when nothing else uses the line, one sentence on the
 # next decision. 설정 → 상황 도움말 turns it off; it stops by itself after three wins.
 var coaching:=false
 if combo_line.is_empty() and coach_enabled():
  combo_line=coach_line()
  coaching=not combo_line.is_empty()
 if combo_label!=null:
  combo_label.text=combo_line
  combo_label.visible=not combo_line.is_empty()
  combo_label.tooltip_text=combo_line
  combo_label.add_theme_color_override("font_color",Color("bff3f1") if coaching else Color("f3cf73"))
 node("BudgetRow").visible=Trial.range_enabled(model.s)
 node("BudgetValue").text="한 번에 쏠 발수 · %d발"%current_budget()
 node("BudgetLess").disabled=current_budget()<=1
 node("BudgetMore").disabled=current_budget()>=maximum_budget()
 hud.cycle_focus((["MenuClose","BudgetLess","BudgetMore"] if Trial.range_enabled(model.s) else ["MenuClose"])+["CombatLogExport","Help","Pressure","Other","EffectsVolume","CombatMotion"])

## A tool chip: a confirm for the plain tools, the bag picker for the 비상 탄창. A tool that would do
## nothing now only explains itself.
func open_tool(slot: int)->void:
 if busy or overlay_open or eject_mode:return
 var tools: Array=model.s.get("tools",[])
 if slot<0 or slot>=tools.size():return
 var id:=str(tools[slot])
 if not FieldTools.usable(model.s,id,Content):
  show_detail(FieldTools.name_of(id),FieldTools.text_of(id)+"\n"+tool_blocked_reason(id))
  return
 if id=="emergency_magazine":
  open_emergency_picker(slot)
  return
 host._confirmation(FieldTools.name_of(id),FieldTools.text_of(id)+("\n1회용" if FieldTools.text_of(id).contains("적 행동") else "\n적 행동 없음 · 1회용"),"ToolConfirm","사용","취소",func():use_tool(slot,[]))

func tool_blocked_reason(id: String)->String:
 match id:
  "emergency_magazine":return "가방에 아직 쓰지 않은 특수탄이 없습니다."
  "cooling_spray":return "열이 0이라 쓸 필요가 없습니다."
  "brake_anchor":return "밀어낼 적이 없습니다."
 return "지금은 쓸 수 없습니다."

## 비상 탄창: pick up to two unused special rounds from the bag; they lead the magazine in the
## picked order.
func open_emergency_picker(slot: int)->void:
 var column: VBoxContainer=host._dialog(FieldTools.name_of("emergency_magazine"),true)
 var dialog: Control=column.get_meta("dialog")
 dialog.name="EmergencyMagazinePicker"
 var note:=Label.new();note.name="PickerNote"
 # One line: on 844×390 the forecast below must stay on screen (2026-11-18).
 note.text="고른 순서대로 탄창 맨 앞에 · 넘치면 맨 뒤 탄은 가방으로"
 note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 column.add_child(note)
 var picked: Array=[]
 var status:=Label.new();status.name="PickerStatus"
 # 2026-11-18 (field_tools_measure): placed blindly the 비상 탄창 lost enemy actions in 6 of 12 fights
 # by overheating sooner; judged it won all 12. The next volley before and after, as for 빼내기.
 var forecast:=Label.new();forecast.name="PickerForecast"
 forecast.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 var grid:=HFlowContainer.new();grid.name="PickerRounds"
 grid.add_theme_constant_override("h_separation",8);grid.add_theme_constant_override("v_separation",8)
 column.add_child(grid);column.add_child(status);column.add_child(forecast)
 var buttons: Array=[]
 var update:=func():
  status.text="고른 탄 %d / %d"%[picked.size(),FieldTools.PICKS]
  for b in buttons:
   var at:=picked.find(int(b.get_meta("position")))
   b.button_pressed=at>=0
   b.text=str(b.get_meta("label"))+("  [%d]"%(at+1) if at>=0 else "")
  var confirm:=dialog.find_child("DialogConfirm",true,false) as Button
  if confirm!=null:confirm.disabled=picked.is_empty()
  forecast.text=emergency_forecast(slot,picked)
 for position in FieldTools.special_positions(model.s,Content):
  var id:=str(model.s[FieldTools.pick_zone(model.s)][position])
  var b:=Button.new();b.name="PickRound%d"%position;b.toggle_mode=true
  b.custom_minimum_size=Vector2(132,48)
  b.set_meta("position",position);b.set_meta("label",str(Content.AMMO[id].name))
  b.pressed.connect(func():
   var at:=picked.find(position)
   if at>=0:picked.remove_at(at)
   elif picked.size()<FieldTools.PICKS:picked.append(position)
   update.call())
  buttons.append(b);grid.add_child(b)
 dialog.ask("탄창 앞에 넣기","취소",func():use_tool(slot,picked.duplicate()))
 update.call()

## The next volley now and with the picked rounds in front: rounds, damage, peak heat, and the
## enemy actions a forced cooling would cost.
func emergency_forecast(slot: int,picks: Array)->String:
 var describe:=func(prediction: Dictionary)->String:
  if prediction.is_empty():return "-"
  var shots: Array=prediction.get("shots",[])
  var damage:=0
  for shot in shots:damage+=int(shot.get("damage",0))
  var heat: Dictionary=prediction.get("heat",{})
  var line:="%d발 · 피해 %d · 최고 열 %d / %d"%[shots.size(),damage,int(heat.get("peak_max",model.s.heat)),Content.heat_limit(model.s)]
  if int(heat.get("forced_cost_max",0))>0:line+=" · 과열 냉각 적 %d행동"%int(heat.forced_cost_max)
  return line
 var now: String=describe.call(last_prediction)
 # Always two lines: the common window sizes itself to its first content (common/window.gd).
 if picks.is_empty():return "다음 사격 · 지금 %s\n넣은 뒤 · 탄을 고르면 보입니다"%now
 var projected=Model.new();projected.s=Model.simulation_state(model.s)
 if not projected.use_tool(slot,picks):return "다음 사격 · 지금 %s\n넣은 뒤 · 넣을 수 없습니다"%now
 return "다음 사격 · 지금 %s\n넣은 뒤 %s"%[now,describe.call(Forecast.analyze(projected.s,true))]

func use_tool(slot: int,picks: Array)->void:
 if busy or overlay_open:return
 var tools: Array=model.s.get("tools",[])
 var id:=str(tools[slot]) if slot>=0 and slot<tools.size() else ""
 if not model.use_tool(slot,picks):return
 receipt=str(model.s.message)
 if hud!=null and hud.feedback!=null:hud.feedback.sound.play(str(TOOL_CUES.get(id,"confirm")))
 persist();refresh()

func part_preview_line(shots: Array) -> String:
 var fire_line := ""
 var igniter_line := ""
 for i in range(shots.size()):
  var shot: Dictionary = shots[i]
  var multiplier := Forecast.conditional_note(shot)
  if not multiplier.is_empty(): return "%d번째 발 · %s" % [i + 1, multiplier]
  if igniter_line.is_empty() and int(shot.get("damage", 0)) > 0:
   for effect in shot.get("part_effects", []):
    if effect.id == "igniter": igniter_line = "%d번째 발 · 점화 약실 %s" % [i + 1, effect.label]
  if not fire_line.is_empty(): continue
  var fire_combo := Forecast.fire_combo_note(shot)
  if not fire_combo.is_empty(): fire_line = "%d번째 발 · %s" % [i + 1, fire_combo]
 return fire_line if not fire_line.is_empty() else igniter_line

func foundry_shot_line(prediction: Dictionary) -> String:
 if prediction.get("random", false) or prediction.get("phase", "") == "lost": return ""
 var target: int = model.s.enemies.find_custom(func(enemy):
  return enemy.get("species", "") == Foundry.BOSS and int(enemy.get("foundry_version", 0)) == 3 and int(enemy.hp) > 0 and bool(enemy.recovering))
 if target < 0: return ""
 var hits_boss := false
 for shot in prediction.shots:
  if int(shot.get("target", -1)) != target or int(shot.get("damage", 0)) <= 0: continue
  hits_boss = true
  for effect in shot.get("part_effects", []):
   if effect.id == "opening": return "주조 감독 개방 · %s" % effect.label
 return "장갑 개방 · 주조 감독 타격" if hits_boss else "장갑 개방 · 보스 타격 없음"

func opens_foundry_armor_after_swap() -> bool:
 if node("Reload").disabled or model.can_emergency_resupply() or not swap_preview.get("valid", false) or not swap_preview.get("ready", false):return false
 if Hud.pressure_due_after(swap_preview): return false
 var enemies: Array = model.s.enemies
 var after: Array = swap_preview.enemies
 for i in range(mini(enemies.size(), after.size())):
  var boss: Dictionary = enemies[i]
  if boss.get("species", "") != Foundry.BOSS or int(boss.get("foundry_version", 0)) != 3:continue
  if int(boss.hp) > 0 and int(boss.def) > 0 and int(after[i].hp) > 0 and bool(after[i].recovering) and int(after[i].def) == 0:return true
 return false

## The gun's one-line rule in the build window and help. 리와인더 names its 되감기 사격 in runs
## that have it (launch_balance.gd).
func weapon_hint()->String:
 if Model.WeaponRoles.kind(model.s)=="rewinder" and Model.LaunchBalance.enabled(model.s):
  return "탄창마다 첫 냉각 때 남은 탄 순서를 뒤집고, 되감은 직후 첫 공격탄 ×%d"%Model.LaunchBalance.REWIND_FACTOR
 # 파츠 등급 v3 runs read the tuned attack bonus (리벳 +2, 스플린터 +3 …), as the equipment screen does.
 if int(model.s.get("parts_version",0))>=1:return preload("res://redesign/gun_balance_v3.gd").identity(str(model.s.gun),super.weapon_hint())
 return super.weapon_hint()

func coach_enabled()->bool:
 var prefs: Dictionary=host.preferences.data
 if not bool(prefs.get("hints",true)) or bool(prefs.get("coached",false)):return false
 if int(host.campaign.profile.get("ascension",0))>0 or int(host.campaign.s.clears)>=3:
  # A player who has won three fights (or a whole climb) no longer needs the line.
  host.preferences.set_value("coached",true)
  return false
 return true

func coach_line()->String:
 if model.s.phase!="ready" or eject_mode or busy:return ""
 if model.s.magazine.is_empty():return ""
 if cool_preview.get("lethal",false):return ""
 var heat: Dictionary=last_prediction.get("heat",{})
 if float(heat.get("forced_probability",0))>0:
  var safe: int=-1 if last_prediction.get("random",false) else hud.safe_rounds(last_prediction.get("shots",[]),Content.heat_limit(model.s))
  if safe>0 and safe<last_prediction.get("shots",[]).size():return "과열 예상 · 안전 발수 %d발"%safe
  if safe==0:return "이대로 쏘면 과열 · 먼저 냉각하세요(적 1행동)"
  return "이대로 쏘면 과열 · 발수를 줄이거나 먼저 냉각하세요"
 if int(model.s.heat)*2>=Content.heat_limit(model.s):return "고열 · 냉각 적 1행동"
 if Trial.range_enabled(model.s):return ""
 return "사격을 누르면 탄창 앞쪽 탄부터 나갑니다"

## Launch pass (2026-11-12): 위로/아래로 only when the text is longer than the window.
func show_detail(title: String,body: String)->void:
 super.show_detail(title,body)
 node("DetailUp").hide();node("DetailDown").hide()
 var surface: Control=node("DetailSurface")
 if surface!=null:
  surface.anchor_top=0.08;surface.anchor_bottom=0.92;surface.offset_top=0;surface.offset_bottom=0
 sync_detail_scroll.call_deferred()

func sync_detail_scroll()->void:
 await get_tree().process_frame
 await get_tree().process_frame
 if not is_inside_tree() or not node("Detail").visible:return
 var bar: VScrollBar=node("DetailScroll").get_v_scroll_bar()
 var needed: bool=bar.max_value>bar.page+1.0
 node("DetailUp").visible=needed;node("DetailDown").visible=needed
 # 2026-11-14: a 3~4 line detail no longer covers the battle. The panel shrinks to its
 # content, centred; long text keeps the full panel and its scroll buttons.
 var surface: Control=node("DetailSurface")
 if needed or surface==null:return
 var margin: MarginContainer=surface.get_node("DetailMargin")
 var height: float=margin.get_theme_constant("margin_top")+margin.get_theme_constant("margin_bottom")
 height+=node("DetailTitle").get_combined_minimum_size().y+node("DetailBody").get_combined_minimum_size().y+node("CloseDetail").get_combined_minimum_size().y
 height+=2*node("DetailTitle").get_parent().get_theme_constant("separation")+12.0
 var full: float=surface.get_parent().size.y*0.84
 if height>=full:return
 surface.anchor_top=0.5;surface.anchor_bottom=0.5
 surface.offset_top=-ceilf(height/2.0);surface.offset_bottom=ceilf(height/2.0)

func show_help()->void:
 # Launch pass (2026-11-12): what each action costs, then the rules that change a decision.
 var lines: PackedStringArray=[weapon_hint(),""]
 if Trial.range_enabled(model.s):lines.append("발수 선택 · 첫 탄에서 오른쪽으로 끌고 사격")
 lines.append("빼내기 · 탄을 눌러 고르고 빼내기(탄창당 2발, 적 행동 없음)")
 lines.append("")
 lines.append("사격 · 적 1행동")
 lines.append("냉각 · 적 1행동 · 열 0 · 남은 탄 유지")
 lines.append("탄창 교체 · 적 %d행동 · 남은 탄은 예비 뒤로 · 열 그대로"%model.reload_cost())
 lines.append("과열 · 강제 냉각 적 %d행동"%model.forced_cooling_cost())
 if Content.Sustained.enabled(model.s):lines.append("연속 사격 · 공격탄을 이어 쏘면 3번째부터 열 +1, 5번째부터 +2. 냉각하면 처음부터")
 lines.append("")
 if Model.MixCombo.enabled(model.s):lines.append("교차 사격 · 직전 공격탄과 다른 종류를 쏘면 타격당 +1, 계속 바꾸면 최대 +3")
 if Model.Salvage.enabled(model.s):lines.append("회수 · 마지막으로 쓰러뜨린 적이 자기 약점 탄을 보상에 남깁니다")
 lines.append("탄약 · 쓴 탄과 빼낸 탄은 다음 전투에 모두 돌아옵니다")
 # PC keys (2026-11-24): only where a keyboard is the main input.
 if not DisplayServer.is_touchscreen_available():
  lines.append("")
  lines.append("키보드 · Space 사격 · C 냉각 · R 탄창 교체" + (" · 1~9 또는 Q/E 발수" if Trial.range_enabled(model.s) else "") + " · Esc 메뉴")
 # 게임패드 (2026-11-25): whenever a pad is connected, touch screen or not (Steam Deck has both).
 if not Input.get_connected_joypads().is_empty():
  lines.append("")
  lines.append("게임패드 · X/RT 사격 · Y 냉각 · LT 탄창 교체" + (" · LB/RB 발수" if Trial.range_enabled(model.s) else "") + " · A 선택 · B 메뉴")
 show_detail("전투 도움말","\n".join(lines))

func show_route()->void:
 show_detail("원정 현황",("%s\n" % Ascension.title(int(host.campaign.s.difficulty)) if Ascension.enabled(host.campaign.s) and int(host.campaign.s.difficulty) > 0 else "")+"%s · %d / %d층\n현재 · %s\n승리 %d회 · %d Cr\n\n전투 후 정산 → 지도. 관문에서 개조·재정비 후 다음 구역으로 이동."%[host.campaign.region_info().name,host.campaign.s.floor,host.campaign.region_info().floors,host.campaign.node().name,host.campaign.s.clears,host.campaign.s.credits])

func show_deck()->void:
 var counts: Dictionary={}
 for id in model.s.deck:counts[id]=int(counts.get(id,0))+1
 var lines: PackedStringArray=["탄창 %d발 · 예비 %d발 · 사용 %d발"%[model.s.magazine.size(),model.s.draw.size()+model.s.hand.size(),Model.Reserve.spent(model.s)]]
 if Model.Reserve.recycling(model.s):lines.append("다시 섞기 %d회 · 공격탄을 다 쓰면 사용탄을 섞어 재장전"%int(model.s.get("recycles",0)))
 # Same-name rounds of different strength (일반탄 피해 3 / 4) read apart by their main number.
 for id in counts:
  var stat: Dictionary=Content.primary_stat(id,model.s)
  lines.append("%s · %s %s ×%d"%[Content.AMMO[id].name,stat.label,stat.value,counts[id]])
 lines.append("쓴 탄과 빼낸 탄은 다음 전투에 모두 돌아옵니다")
 show_detail("보유 탄약","\n".join(lines))

## Part row (2026-11-14): in the battle view's bottom status row (30px), left of the reinforcements.
func place_part_strip()->void:
 if part_strip==null or not is_instance_valid(board):return
 # The first refresh runs before layout; decide compact chips from the stage's real height.
 var compact_stage: bool=board.has_method("compact") and board.compact()
 if compact_stage!=part_strip.compact:
  part_strip.compact=compact_stage
  part_strip.sync(model.s,last_prediction,busy or eject_mode or model.s.phase!="ready")
 part_strip.size=part_strip.get_combined_minimum_size()
 part_strip.position=Vector2(8,board.size.y-30.0+floorf((30.0-part_strip.size.y)*0.5)).round()

## Heat readout (2026-11-14, user: "냉각 표시가 ... 조금 더 크게"). It stays right-aligned above the
## cooling key and grows toward the centre; the magazine line keeps whatever width is left.
func fit_console()->void:
 var gauge: Control=node("HeatGauge")
 if gauge==null:return
 var wide:=size.x>=1000.0
 gauge.custom_minimum_size=Vector2(clampf(size.x*0.26,220.0,340.0),28) if wide else Vector2(132,22)
 var cells: Control=node("HeatCells")
 cells.set_anchors_preset(Control.PRESET_FULL_RECT)
 cells.offset_left=14;cells.offset_right=-14
 cells.offset_top=8 if wide else 6;cells.offset_bottom=-10 if wide else -8
 # 16, not 20/18: the gauge number had the only odd-size strokes on the HUD (font audit 2026-11-15).
 var font_size:=16
 node("HeatLabel").add_theme_font_size_override("font_size",font_size)
 node("HeatLabel").custom_minimum_size.x=104 if wide else 92
 node("HeatWarning").add_theme_font_size_override("font_size",font_size)
 node("HeatGroup").custom_minimum_size.x=0

func show_part(id: String)->void:
 if busy or overlay_open:return
 if id.is_empty() or not Content.PARTS.has(id):
  show_parts()
  return
 var lines: PackedStringArray=[]
 var value:=Model.Engines.value(model.s,id)
 var type := str(preload("res://redesign/part_slots.gd").name_of(id))
 var grade := " · 희귀" if Content.collectible_drives(model.s) and Content.DRIVE_PARTS.has(id) else ""
 lines.append("[%s]%s"%[type,grade]+("" if value.is_empty() else " · "+value))
 lines.append(preload("res://redesign/part_feedback.gd").readiness(last_prediction,id))
 var progress:=Model.Engines.progress(model.s,id)
 if not progress.is_empty():lines.append(progress)
 lines.append(Content.part_spec(id,model.s).text)
 show_detail(str(Content.PARTS[id].name),"\n".join(lines))

func show_parts()->void:
 var lines: PackedStringArray=[weapon_hint()]
 var tags:=Model.TagBuild.enabled(model.s)
 if tags:
  lines.append("태그 시험판 · 장전된 탄창 태그 %d종"%Model.TagBuild.magazine_tags(model.s))
  # Legend for the card chips (tag_chips.gd).
  var legend: PackedStringArray=[]
  for tag in Model.TagBuild.SHORT:legend.append("%s %s"%[Model.TagBuild.SHORT[tag],tag])
  lines.append("탄 카드 위 글자 · "+" / ".join(legend))
  var read: Array=Model.TagBuild.read_tags(model.s,Content.active_parts(model.s))
  lines.append("채워진 칸 · 장착 파츠가 읽는 태그"+(" ("+"·".join(read)+")" if not read.is_empty() else " (없음)"))
 # Growth structure v2: the gun's built-in drive, its current value and what grows it.
 var drive:=str(Content.innate_engine(model.s))
 if not drive.is_empty():
  lines.append("[내장 구동] %s · %s"%[str(Content.PARTS[drive].name),Model.Engines.value(model.s,drive)])
  var drive_progress:=Model.Engines.progress(model.s,drive)
  if not drive_progress.is_empty():lines.append(drive_progress)
 for id in Content.equipped_parts(model.s):
  var value:=Model.Engines.value(model.s,id)
  var type := str(preload("res://redesign/part_slots.gd").name_of(id))
  var grade := " · 희귀" if Content.collectible_drives(model.s) and Content.DRIVE_PARTS.has(id) else ""
  lines.append("[%s] "%type+str(Content.PARTS[id].name)+grade+("" if value.is_empty() else " · "+value))
  var progress:=Model.Engines.progress(model.s,id)
  if not progress.is_empty():lines.append(progress)
  # Tag growth parts: kills recorded this climb.
  if tags and Model.TagBuild.PARTS.has(id) and str(Model.TagBuild.PARTS[id].kind)=="growth":
   var spec: Dictionary=Model.TagBuild.PARTS[id]
   lines.append("기록 %d처치 · %s 탄 +%d"%[Model.TagBuild.growth(model.s,id),spec.tag,mini(int(spec.limit),Model.TagBuild.growth(model.s,id)/int(spec.step))])
  lines.append(Content.part_spec(id,model.s).text)
 if Content.equipped_parts(model.s).is_empty():lines.append("장착 파츠 없음 · 정예·보스 보상/상점에서 획득" if Model.GrowthV2.enabled(model.s) else "첫 승리 뒤 성장 코어를 선택합니다.")
 show_detail("총기와 빌드","\n".join(lines))

func inspect_enemy(index: int)->void:
 if busy or overlay_open or index<0 or index>=model.s.enemies.size():return
 var e: Dictionary=Model.Factions.view_enemy(model.s.enemies,index)
 var lines: PackedStringArray=["HP %d / %d · 거리 %dm"%[e.hp,e.max_hp,int(e.get("distance",0))]]
 var threat: Dictionary=preload("res://redesign/enemy_threat.gd").analyze(model.s).get(index,{})
 if not str(threat.get("detail","")).is_empty():lines.append(str(threat.get("detail","")))
 var rule: String=Content.enemy_rule(e,model.s)
 for entry in preload("res://redesign/enemy_status_icons.gd").entries(e):
  if not rule.contains(str(entry.text)) and not lines.has(str(entry.text)):lines.append(entry.text)
 lines.append(rule)
 var applied: Array = Ascension.applied_lines(model.s, e)
 if not applied.is_empty(): lines.append("승천 · " + " · ".join(applied))
 # 2026-11-15: wrap Korean at spaces, not between syllables (ui_readability.keep_words).
 show_detail(e.name,Readable.keep_words("\n".join(lines)))

func inspect_reinforcement(index: int)->void:
 if busy or overlay_open or index<0 or index>=model.s.reinforcements.size():return
 var e: Dictionary=model.s.reinforcements[index]
 show_detail("증원 · "+e.name,Readable.keep_words("HP %d · 장갑 %d\n전열이 2기 이하가 되면 빈 자리에 투입됩니다.\n%s"%[e.hp,e.def,Content.enemy_rule(e,model.s)]))

func inspect_projectile(index: int)->void:
 if busy or overlay_open:return
 var p: Dictionary=model.target_entity(index)
 if p.is_empty():return
 show_detail("발사체","도달까지 %d행동 · HP %d\n가장 가까우면 공격탄으로 요격.\n발사자 처치 후에도 유지. 냉각·교체 중에도 이동.\n도달 시 패배."%[preload("res://redesign/ranged.gd").arrival(p),p.hp])

# 특수탄 손패 장전 (docs/direction/special-hand-loading.md, 1단계, 2026-11-27): a fresh magazine of
# a hand-loading run opens the loading panel (hand_loading.gd); the fight waits; 완료 shows the placed
# specials first and fills the other slots with basic rounds left to right. Other runs: nothing here.
const HandLoading=preload("res://redesign/campaign_hud/hand_loading.gd")
var hand_layer: CanvasLayer
var hand_filling:=false
var first_steps_waiting:=false

func hand_loading_open()->bool:
 return hand_layer!=null and is_instance_valid(hand_layer)

func _offer_hand_loading()->void:
 if not is_inside_tree() or busy or host.busy or hand_loading_open() or hand_filling:return
 if not Model.SpecialHand.pending(model.s) or model.s.phase!="ready":return
 if node("MenuLayer")!=null and node("MenuLayer").visible:return
 overlay_open=true
 _show_magazine_cards(false)
 hand_layer=CanvasLayer.new();hand_layer.name="HandLoadingLayer";hand_layer.layer=36
 add_child(hand_layer)
 var panel=HandLoading.new(self)
 panel.finished.connect(_hand_finished)
 hand_layer.add_child(panel)

func _hand_finished(and_fire: bool)->void:
 var placed: Array=[]
 for id in model.s.magazine:placed.append(not Model.SpecialHand.is_basic(str(id)))
 if hand_loading_open():hand_layer.queue_free()
 hand_layer=null
 overlay_open=false
 host._persist()
 refresh()
 await _fill_magazine(placed)
 if not is_inside_tree():return
 # The first fight's guide reads the loaded magazine first: no shot behind it.
 var guide: bool=first_steps_waiting
 if guide:start_first_steps()
 if and_fire and not guide:fire()

## 완료: placed specials show at once; basic rounds appear in the other slots left to right.
func _fill_magazine(placed: Array)->void:
 var instant: bool=str(host.preferences.data.get("motion","normal"))=="instant"
 var step: float=0.07*maxf(0.3,float(host.preferences.motion_scale()))
 hand_filling=true
 for i in range(placed.size()):
  var card:=node("Round%d"%i) as CanvasItem
  if card!=null:card.modulate.a=1.0 if placed[i] or instant else 0.0
 _show_magazine_cards(true)
 if not instant:
  host.feedback.play("confirm")
  for i in range(placed.size()):
   if placed[i]:continue
   var card:=node("Round%d"%i) as CanvasItem
   if card==null:continue
   await get_tree().create_timer(step).timeout
   if not is_instance_valid(card):break
   card.modulate.a=1.0
   host.feedback.play("load")
 for i in range(placed.size()):
  var card:=node("Round%d"%i) as CanvasItem
  if card!=null and is_instance_valid(card):card.modulate.a=1.0
 hand_filling=false

func _show_magazine_cards(shown: bool)->void:
 var row:=node("RoundRow") as CanvasItem
 if row!=null:row.modulate.a=1.0 if shown else 0.0

func start_first_steps()->void:
 first_steps_waiting=false
 var FirstSteps=preload("res://redesign/campaign_hud/first_steps.gd")
 if not FirstSteps.wanted(self):return
 var layer:=CanvasLayer.new();layer.name="FirstStepsLayer";layer.layer=40
 add_child(layer);layer.add_child(FirstSteps.new(self))

## The fight's actions wait for the loading and its fill.
func fire()->void:
 if hand_loading_open() or hand_filling:return
 await super.fire()

func cool()->void:
 if hand_loading_open() or hand_filling:return
 await super.cool()

func reload_magazine()->void:
 if hand_loading_open() or hand_filling:return
 await super.reload_magazine()
