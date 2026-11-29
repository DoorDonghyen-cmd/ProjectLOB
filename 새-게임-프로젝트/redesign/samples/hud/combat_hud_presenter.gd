extends RefCounted
## Presentation only: use the existing forecast and command controls; never roll RNG.
const Content=preload("res://redesign/content.gd")
const Model=preload("res://redesign/model.gd")
const HudTheme=preload("res://redesign/samples/hud/combat_hud_theme.tres")
const SmallFont=preload("res://assets/fonts/NeoDunggeunmoPro-Regular.ttf")
const LargeFont=preload("res://assets/fonts/NeoDunggeunmoPro-Regular.ttf")
const HudMaterial=preload("res://redesign/combat_material/skin.gd")
const Tags=preload("res://redesign/tag_build.gd")
const TagChips=preload("res://redesign/tag_chips.gd")
const Forecast=preload("res://redesign/forecast.gd")
const FireControl=preload("res://redesign/fire_heat_trial.gd")
const SpecialFace=preload("res://redesign/special_round_face.gd")
const TEXT=HudMaterial.INK
const MUTED=HudMaterial.MUTED
const GOLD=Color("f3cf73")
const WARNING=Color("ff6f61")
var ui: Control
var previous_focus: Control
var focused_round: int=-1
var observed_model
var observed_stack: Array=[]
var observed_remaining:=0
var observed_turns: int=-1
var previous_scale_mode: int=0
var previous_scale_factor: float=1.0
var previous_scale_size:=Vector2i.ZERO
var scaling_active:=false
var feedback
# Recommend cooling when the volley overheats and cooling can be taken safely.
var cool_lamp:=false

func _init(surface: Control)->void:ui=surface
func n(id: String)->Node:return ui.node(id)

func bind()->void:
 feedback=preload("res://redesign/samples/hud/combat_hud_feedback.gd").new()
 ui.add_child(feedback);feedback.bind(ui)
 previous_scale_mode=ui.get_window().content_scale_mode
 previous_scale_factor=ui.get_window().content_scale_factor
 previous_scale_size=ui.get_window().content_scale_size
 scaling_active=true
 ui.get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 ui.get_window().content_scale_size=Vector2i.ZERO
 ui.tree_exiting.connect(restore_scale)
 n("CancelSelection").pressed.connect(clear_selection)
 n("Menu").pressed.connect(open_menu)
 n("MenuClose").pressed.connect(close_menu)
 n("SelectedDetail").pressed.connect(func():inspect_round(maxi(0,focused_round)))
 # Connect before the source controller: dismiss the menu before its guarded action.
 for id in ["Help","Reset","Pressure","Other"]:n(id).pressed.connect(close_menu)
 for i in range(ui.slot_count):
  n("Inspect%d"%i).pressed.connect(inspect_round.bind(i))
  for prefix in ["Inspect","Select"]:
   var control: Button=n(prefix+str(i))
   for state in ["normal","pressed","disabled"]:control.add_theme_stylebox_override(state,HudTheme.get_stylebox("clear","Panel"))
   control.add_theme_stylebox_override("hover",HudTheme.get_stylebox("focus","Button"))
 n("MenuSurface").add_theme_stylebox_override("panel",HudTheme.get_stylebox("clear","Panel"))
 n("DetailSurface").add_theme_stylebox_override("panel",HudTheme.get_stylebox("clear","Panel"))
 for id in ["Cool","Reload","Fire","EjectApply"]:
  var button: Button=n(id)
  for state in ["normal","hover","pressed","disabled"]:
   button.add_theme_stylebox_override(state,HudTheme.get_stylebox("clear","Panel"))
  for event in ["mouse_entered","mouse_exited","button_down","button_up","focus_entered","focus_exited"]:
   button.connect(event,pixel_key.bind(id))
 var menu_order: Array=["MenuClose","Help","Reset","Pressure","Other","EffectsVolume","CombatMotion"]
 cycle_focus(menu_order)
 cycle_focus(["DetailUp","DetailDown","CloseDetail"])
 ui.resized.connect(apply_safe_area)
 apply_safe_area()

func pixel_key(id: String)->void:
 var button: Button=n(id)
 var art: NinePatchRect=n(id+"Art")
 var down: bool=id=="Fire" and button.is_pressed() and not button.disabled
 art.queue_redraw()
 var required: bool=id=="Reload" and reload_required()
 art.modulate=Color(1.25,1.25,1.25,1) if button.is_hovered() and not button.disabled else Color.WHITE
 # The shared line frame owns modulate on redraw; the lamp tint is independent.
 var cool_lit: bool=id=="Cool" and cool_lamp and not button.disabled
 art.self_modulate=Color(1.65,1.42,1.08,1) if required else Color(0.92,1.5,1.42,1) if cool_lit else Color.WHITE
 if id=="Reload":n("ReloadLight").visible=required
 # Reset offsets rather than position: an early minimum size must not leave a
 # stale right offset when the parent container finishes laying out the key.
 art.offset_left=0;art.offset_right=0
 art.offset_top=0;art.offset_bottom=0
 # Only the primary action's contents depress; hit areas and silhouettes stay put.
 if id=="Fire":
  n("FireName").position.y=2 if down else 0
  n("FireCost").position.y=35 if down else 33

func reload_required()->bool:
 return not ui.busy and ui.model.s.phase=="ready" and (ui.model.s.magazine.is_empty() or ui.model.can_recycle()) and not n("Reload").disabled and not ui.model.can_emergency_resupply()

func cycle_focus(names: Array)->void:
 for i in range(names.size()):
  var button: Control=n(names[i])
  button.focus_next=button.get_path_to(n(names[(i+1)%names.size()]))
  button.focus_previous=button.get_path_to(n(names[(i+names.size()-1)%names.size()]))

func restore_scale()->void:
 if not is_instance_valid(ui):return
 # Restoring the Window synchronously resizes this still-attached Control.
 # Stop its resize callback first or it reapplies the combat multiplier to menus.
 scaling_active=false
 if ui.resized.is_connected(apply_safe_area):ui.resized.disconnect(apply_safe_area)
 ui.get_window().content_scale_mode=previous_scale_mode
 ui.get_window().content_scale_factor=previous_scale_factor
 ui.get_window().content_scale_size=previous_scale_size

func apply_safe_area()->void:
 if not scaling_active or not ui.is_inside_tree():return
 var window: Vector2i=DisplayServer.window_get_size()
 # Local to this HUD: retain readable units at small windows, enlarge on dense displays.
 # Steam first (2026-11-24): the same rule as the other screens (ui_readability.gd). The copied
 # 1008×454 left a 1080p monitor at ×1 with actors 50–80px tall; 900×480 gives ×2 (960×540 logical).
 var factor: float=preload("res://redesign/ui_readability.gd").scale_for(window)
 if not is_equal_approx(ui.get_window().content_scale_factor,factor):ui.get_window().content_scale_factor=factor
 if not OS.has_feature("android") or window.x<=0 or window.y<=0:return
 var safe: Rect2i=DisplayServer.get_display_safe_area()
 if safe.size.x<=0 or safe.size.y<=0:return
 var scale:=Vector2(ui.size.x/window.x,ui.size.y/window.y)
 var margins: Dictionary={"left":8+ceili(safe.position.x*scale.x),"right":8+ceili(maxi(0,window.x-safe.end.x)*scale.x),"top":8+ceili(safe.position.y*scale.y),"bottom":8+ceili(maxi(0,window.y-safe.end.y)*scale.y)}
 for edge in margins:
  n("Safe").add_theme_constant_override("margin_"+edge,margins[edge])
  if n("FlowSafe")!=null:n("FlowSafe").add_theme_constant_override("margin_"+edge,margins[edge])

func open_menu()->void:
 if ui.busy or ui.overlay_open or ui.eject_mode:return
 previous_focus=ui.get_viewport().gui_get_focus_owner()
 n("MenuLayer").show();ui.overlay_open=true;n("MenuClose").grab_focus()
func close_menu()->void:
 if not n("MenuLayer").visible:return
 n("MenuLayer").hide()
 ui.overlay_open=n("Detail").visible or (n("JourneyPanel")!=null and n("JourneyPanel").visible)
 if not ui.overlay_open:n("Menu").grab_focus()

func back()->bool:
 if ui.busy:return false
 if n("MenuLayer").visible:close_menu();return true
 if n("Detail").visible:ui.close_detail();return true
 if n("JourneyPanel")!=null and n("JourneyPanel").visible:
  if ui.panel_mode!="flow":ui.cancel_panel();return true
  return false
 if ui.eject_mode or focused_round>=0:clear_selection();return true
 open_menu();return n("MenuLayer").visible

func choose_round(index: int)->void:
 if ui.busy or ui.overlay_open or index<0 or index>=ui.model.s.magazine.size():return
 if index==Model.WeaponRoles.mark(ui.model.s):inspect_round(index);return
 var remaining: int=ui.model.ejection_remaining()
 if ui.model.s.phase=="ready" and remaining>0:
  if ui.eject_selected.has(index):
   ui.eject_selected.erase(index)
   focused_round=-1 if ui.eject_selected.is_empty() else int(ui.eject_selected.back())
  elif ui.eject_selected.size()<remaining:
   ui.eject_selected.append(index);focused_round=index
  ui.eject_mode=not ui.eject_selected.is_empty()
 else:
  # Details remain available after spending this magazine's removal allowance.
  inspect_round(index)
  return
 ui.refresh()

func clear_selection()->void:
 if ui.busy or ui.overlay_open:return
 focused_round=-1;ui.eject_mode=false;ui.eject_selected.clear();ui.refresh()

func remove_selected()->void:
 if ui.busy or ui.overlay_open or not ui.eject_mode or ui.eject_selected.is_empty():return
 focused_round=-1
 ui.apply_ejection()

func pointer_input(event: InputEvent)->void:
 if ui.busy or ui.overlay_open or (not ui.eject_mode and focused_round<0):return
 var point: Vector2
 if event is InputEventScreenTouch and event.pressed:point=event.position
 elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:point=event.position
 else:return
 # Include disabled buttons: a tap on disabled Fire must not clear selection
 # during _input and then reach a newly enabled Fire in the same input event.
 for button in ui.find_children("*","BaseButton",true,false):
  if not button.is_visible_in_tree():continue
  var local: Vector2=button.get_global_transform_with_canvas().affine_inverse()*point
  if Rect2(Vector2.ZERO,button.size).has_point(local):return
 clear_selection()

func inspect_round(index: int)->void:
 if ui.busy or ui.overlay_open or index<0 or index>=ui.model.s.magazine.size():return
 var id: String=ui.model.s.magazine[index]
 var spec: Dictionary=Content.AMMO[id]
 if index==Model.WeaponRoles.mark(ui.model.s):
  ui.show_detail(spec.name+" · 봉인탄 ×3","이번 탄창의 이 한 발만 직접 피해 ×3.\n빼내기 불가 · 발사하면 탄창 교체 잠금 해제.\n냉각은 사용할 수 있습니다.\n화상·전격 전이·기폭 효과는 강화하지 않습니다.")
  return
 # Launch pass (2026-11-12): the same numbers as the card (gun bonus included), then the
 # round's own effect. Penetration and slots only when they differ from the usual 0 and 1.
 var stat: Dictionary=Content.primary_stat(id,ui.model.s)
 var numbers:="%d번째 탄 · %s %s · 열 %s"%[index+1,stat.label,stat.value,Content.heat_label(id,ui.model.s)]
 if Content.penetration(id,ui.model.s)>0:numbers+=" · 관통 %d"%Content.penetration(id,ui.model.s)
 if Content.slot_cost(id)>1:numbers+=" · 탄창 %d칸"%Content.slot_cost(id)
 ui.show_detail(spec.name,numbers+"\n\n"+preload("res://redesign/readability.gd").description(id,ui.model.s))

func help_body(title: String,body: String)->String:
 body=body.replace("−","-")
 if title not in ["총기별 탄창 운용","탄창과 선택"]:return body
 return "탄환 선택 → 위쪽의 빼내기 버튼\n같은 탄·빈 곳을 누르면 선택 취소\n탄환 정보는 선택 후 상세에서 확인\n\n"+body.replace("상단 버튼으로 총기와 전투를 바꿔 비교합니다.","메뉴에서 총기와 전투를 바꿔 비교합니다.")

## 32 when the label's text fits its box, otherwise 16 (font audit 2026-11-15: the 24 used
## here mixed one- and two-pixel strokes). The width comes from the parent and the label's
## offsets, so it is right before the label itself has been laid out.
static func grid_size(label: Label)->int:
 var parent:=label.get_parent() as Control
 var width:=(parent.size.x if parent!=null else label.size.x)*(label.anchor_right-label.anchor_left)-label.offset_left+label.offset_right
 var font:=label.get_theme_font("font")
 return 32 if width<=0.0 or font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,32).x<=width else 16

## Hand value (font audit follow-up 2026-11-15): "5×3" did not fit a card at 32 and fell to 16
## beside 32-size neighbours. The per-hit number keeps the card's 32; the hit count follows it
## at 16 in a small label of the same colour. Call after the value's colour is set.
static func show_value(label: Label,text: String)->void:
 var hits:=""
 var cut:=text.find("×")
 if cut>0 and text.left(cut).is_valid_int():
  hits=text.substr(cut);text=text.left(cut)
 label.text=text
 label.add_theme_font_size_override("font_size",grid_size(label))
 var face:=label.get_parent()
 var tail: Label=face.get_node_or_null("Hits") as Label
 if tail==null:
  tail=Label.new();tail.name="Hits";tail.mouse_filter=Control.MOUSE_FILTER_IGNORE
  tail.add_theme_font_override("font",LargeFont);tail.add_theme_font_size_override("font_size",16)
  face.add_child(tail)
 tail.text=hits
 tail.visible=label.visible and not hits.is_empty()
 tail.add_theme_color_override("font_color",label.get_theme_color("font_color"))
 tail.add_theme_color_override("font_shadow_color",label.get_theme_color("font_shadow_color"))
 for key in ["shadow_offset_x","shadow_offset_y"]:tail.add_theme_constant_override(key,label.get_theme_constant(key))
 var size:=label.get_theme_font_size("font_size")
 var font:=label.get_theme_font("font")
 # Bottom of the 16 line on the baseline of the large number.
 var middle:=(label.offset_top+label.offset_bottom)*0.5
 var baseline:=middle-font.get_height(size)*0.5+font.get_ascent(size)
 tail.position=Vector2(label.offset_left+font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x+2,baseline-font.get_ascent(16))

static func hide_value_tail(face: Node)->void:
 var tail:=face.get_node_or_null("Hits") as Label
 if tail!=null:tail.visible=false

func action(id: String,title: String,cost: String,danger: bool=false)->void:
 var button: Button=n(id)
 button.text=""
 button.tooltip_text=title+" · "+cost
 # Godot 4.7 has native accessibility names even when labels are child nodes.
 button.accessibility_name=button.tooltip_text
 n(id+"Name").text=title;n(id+"Cost").text=cost
 if id=="Fire":n(id+"Name").add_theme_font_size_override("font_size",grid_size(n(id+"Name")))
 if n(id+"Hardware")!=null:n(id+"Hardware").modulate=Color("647570") if button.disabled else Color.WHITE
 n(id+"Name").modulate=Color.WHITE;n(id+"Cost").modulate=Color.WHITE
 n(id+"Name").add_theme_color_override("font_color",Color("1c0903") if id=="Fire" else Color("f2dcaa") if id=="Reload" else Color("bff3f1") if id=="Cool" else TEXT)
 n(id+"Cost").add_theme_color_override("font_color",Color("1c0903") if id=="Fire" else WARNING if danger else GOLD if id=="Reload" and reload_required() else MUTED)
 button.modulate=Color.WHITE
 if button.disabled:
  n(id+"Name").add_theme_color_override("font_color",HudMaterial.DIM);n(id+"Cost").add_theme_color_override("font_color",HudMaterial.DIM)
 pixel_key(id)

## Rounds of the predicted volley fired before the first one that reaches the heat limit.
## "여유 N": heat that can still be added without reaching the limit. "과열 +N": how far past the
## last safe value the volley goes (10/10 is 과열 +1, as reaching the limit overheats).
## 2026-11-22 (user: "여유 7 … 시각적으로 확 인지가 되지 않아"): the label names what the number counts
## toward ("과열까지 N", "과열 직전") and its colour steps with the margin (heat_tone).
static func heat_readout(value: int,limit: int,overheats: bool=false)->String:
 if overheats or value>=limit:return "과열 +%d"%maxi(1,value-limit+1)
 var margin:=maxi(0,limit-1-value)
 return "과열 직전" if margin==0 else "과열까지 %d"%margin

## Calm (room left) → amber (2 or less) → red (no room or overheating).
static func heat_tone(value: int,limit: int,overheats: bool=false)->Color:
 var margin:=limit-1-value
 if overheats or margin<=0:return Color("ff5a4a")
 if margin<=2:return Color("ffb347")
 return Color("8fd6c4")

func safe_rounds(shots: Array,limit: int)->int:
 for i in range(shots.size()):
  var shot: Dictionary=shots[i]
  if bool(shot.get("overheated",false)) or int(shot.get("heat_after",shot.get("heat_max",0)))>=limit:return i
 return shots.size()

static func pressure_due_after(preview: Dictionary) -> bool:
 if not preview.get("valid", false) or not preview.get("ready", false): return false
 return preview.get("projectiles", []).any(func(shell): return int(shell.hp) > 0 and Model.Ranged.arrival(shell) <= 1)

func cooling_opens_armor() -> bool:
 if n("Cool").disabled or ui.eject_mode or not ui.cool_preview.get("valid", false) or not ui.cool_preview.get("ready", false): return false
 var target: int = ui.model.target_index()
 var after: Array = ui.cool_preview.enemies
 if target < 0 or target >= after.size(): return false
 var enemy: Dictionary = ui.model.s.enemies[target]
 return (enemy.get("species", "") == "slum_plate" and bool(enemy.get("stance_closed", false)) and int(enemy.def) > 0
  and int(after[target].hp) > 0 and not bool(after[target].get("stance_closed", true)))

func render()->void:
 var model=ui.model
 var state: Dictionary=model.s
 var active: bool=state.phase=="ready"
 var stack: Array=state.magazine
 var changed_flags: Array=Model.SpecialHand.changed_flags(state) if Model.SpecialHand.enabled(state) else []
 if observed_model!=model or observed_stack!=stack or observed_turns!=int(state.turns):focused_round=-1
 observed_model=model;observed_stack=stack.duplicate();observed_turns=int(state.turns)
 observed_remaining=Model.Reserve.remaining(state)
 var prediction: Dictionary=ui.last_prediction
 var shots: Array=prediction.get("shots",[])
 var fire_combos: Dictionary={}
 if Model.ConditionalParts.fire_combo_enabled(state) and Content.has_part(state,Tags.SHARED_FIRE):
  fire_combos=Forecast.fire_combo_slots(ui.eject_preview.get("magazine",stack) if ui.eject_mode else stack,shots)
 var heat: Dictionary=prediction.get("heat",{})
 var fire_text: String=n("Fire").text
 var reload_text: String=n("Reload").text
 var cool_danger: bool=ui.cool_preview.get("lethal",false)
 var cool_risk: String="피격 위험" if ui.cool_preview.get("reason","")=="projectile" else "접촉 위험"
 var cool_pressure := pressure_due_after(ui.cool_preview)
 var lost_chance: float=float(prediction.get("lost_probability",1.0 if prediction.get("phase","")=="lost" else 0.0))
 var overheats: bool=float(heat.get("forced_probability",0))>0
 var random: bool=bool(prediction.get("random",false))
 var peak:=int(heat.get("peak_max",state.heat))
 var limit:=Content.heat_limit(state)
 n("SaveWarning").visible=not ui.save_ok
 n("Weapon").text=Content.weapon_spec(state).name
 n("Weapon").tooltip_text=ui.weapon_hint()
 n("MagazineTitle").text="선택 %d / %d"%[ui.eject_selected.size(),model.ejection_remaining()] if ui.eject_mode else "탄창 %d / %d"%[stack.size(),model.capacity()]
 if active and stack.is_empty():n("MagazineTitle").text="빈 탄창"
 n("MagazineTitle").add_theme_color_override("font_color",GOLD if active and stack.is_empty() else TEXT)
 var selected: int=ui.eject_selected.size()
 var eject_loss: bool=ui.eject_preview.get("phase","")=="lost"
 n("EjectToggle").text="빼내면 패배" if eject_loss else "%d발 빼내기"%selected if selected>0 else "빼내기 · %d"%model.ejection_remaining()
 n("EjectToggle").disabled=ui.busy or not active or selected==0
 n("EjectToggle").tooltip_text="%d발 빼내기 · 탄약 소진으로 패배"%selected if eject_loss else "선택한 탄은 이번 전투에서 소모됩니다" if selected>0 else "탄환을 먼저 선택하세요 · 탄창당 2발까지" if model.ejection_remaining()>0 else "이 탄창의 빼내기를 모두 사용했습니다"
 if selected>0 and not eject_loss and Model.Reserve.recycling(state):
  n("EjectToggle").tooltip_text="선택한 탄을 탄창 뒤로 옮깁니다" if str(state.gun)=="single" and Model.GrowthV2.enabled(state) else "사용함으로 보낸 탄은 다음 섞기에 포함됩니다"
 n("EjectToggle").add_theme_color_override("font_color",WARNING if eject_loss else TEXT)
 n("EjectToggle").accessibility_name=n("EjectToggle").text+" · "+n("EjectToggle").tooltip_text
 n("SelectedDetail").visible=not stack.is_empty()
 n("SelectedDetail").text="%d번 상세"%(maxi(0,focused_round)+1)
 n("CancelSelection").visible=selected>0
 n("CancelSelection").disabled=ui.busy
 n("SelectedDetail").disabled=ui.busy
 n("SelectedDetail").tooltip_text=Content.AMMO[stack[maxi(0,focused_round)]].name if n("SelectedDetail").visible else ""
 n("SelectedDetail").accessibility_name=n("SelectedDetail").text+" · "+n("SelectedDetail").tooltip_text
 n("Fire").visible=true
 n("EjectApply").visible=false
 n("Parts").text="빌드"
 n("Bag").text="남은 %d발"%Model.Reserve.remaining(state)
 # 2026-11-14 (user chose "남는 여유만"): one number — heat still free after this volley. The cells
 # show current (filled) and after-volley (dashed) heat; overheating starts at the limit.
 var after: int=peak if active and not shots.is_empty() and not random else int(state.heat)
 n("HeatLabel").text=heat_readout(after,limit,overheats)
 n("HeatLabel").add_theme_color_override("font_color",heat_tone(after,limit,overheats))
 n("HeatPreview").max_value=limit
 n("HeatPreview").value=peak if active and not shots.is_empty() else state.heat
 n("HeatPreview").modulate=WARNING if overheats else Color.WHITE
 # The readout now says 과열 +N itself; the separate "!" only doubled it (2026-11-14).
 n("HeatWarning").visible=false
 n("HeatCells").display(int(state.heat),limit,peak if active and not shots.is_empty() else int(state.heat),overheats or int(state.heat)>=limit)
 n("HeatBar").modulate=WARNING if int(state.heat)*2>=limit else Color.WHITE
 n("HeatGroup").tooltip_text="열 %d / %d · 붉은 테두리 칸까지 차면 과열\n채운 칸: 현재 열 · 옅은 노란 칸: 이번 사격으로 오를 열 · 빈 칸: 더 쌓을 수 있는 열"%[state.heat,limit]
 var chains: bool=state.gun=="amplifier" and not FireControl.spike_single_shot(state)
 var shot_title: String="연쇄 사격" if chains else "%d발 사격"%mini(Model.MagazineTrial.pulse(state),stack.size())
 if prediction.get("phase","") in ["won","reward"] and not random and not FireControl.spike_single_shot(state):shot_title="%d발로 마무리"%shots.size()
 if fire_text.contains("강행"):shot_title="강행 사격"
 var has_fire_budget:=ui.has_method("current_budget") and FireControl.range_enabled(state)
 if has_fire_budget:
  var selected_count: int=ui.current_budget()
  shot_title=("최대 %d발 사격" if random or shots.size()!=selected_count else "%d발 사격")%selected_count
 if stack.is_empty():shot_title="빈 탄창"
 var turns_max:=int(heat.get("turns_max",prediction.get("turns",1)))
 var turns_min:=int(heat.get("turns_min",turns_max))
 var shot_cost: String="전투 마무리" if turns_max==0 and not shots.is_empty() else "적 %d행동"%turns_max if turns_min==turns_max else "적 최대 %d행동"%turns_max
 var intercepts: bool = not random and shots.any(func(shot): return bool(shot.get("intercept", false)))
 if overheats:
  # 2026-11-14: say how many rounds stay under the limit, so the warning leads to the choice
  # the game is about (fewer rounds or cool first) instead of only "· 과열".
  var safe:=safe_rounds(shots,limit) if not random else -1
  if safe>=shots.size():safe=-1
  if cool_danger:
   shot_cost="요격 · 과열" if intercepts else shot_cost+" · 과열"
  else:
   shot_cost=("과열 · %d발까지 안전"%safe) if safe>0 else ("과열 · 먼저 냉각" if safe==0 else shot_cost+" · 과열")
 elif intercepts and turns_max > 0:
  shot_cost = "요격 · " + shot_cost
 if lost_chance>0:
  var hazard := "발사체 피격" if prediction.get("loss_reason","")=="projectile" else "도달 위험"
  shot_cost=hazard+" · 패배 "+ui.chance_text(lost_chance)
 if active and stack.is_empty() and lost_chance<=0:
  var reserve: int=state.draw.size()+state.hand.size()+state.get("held_front",[]).size()
  shot_cost="다시 섞기 가능" if model.can_recycle() else "비상 보급 가능" if model.can_emergency_resupply() else "예비 %d발"%reserve
 if not active:shot_title="전투 종료";shot_cost="메뉴에서 다음 선택"
 action("Fire",shot_title,shot_cost,lost_chance>0 or overheats)
 var emergency: bool=model.can_emergency_resupply()
 var swap_danger:=reload_text.contains("위험")
 # 승천 7 (ascension.gd): the extra action is named on the key.
 var Ascension = preload("res://redesign/ascension.gd")
 var supply_extra: int = Ascension.emergency_extra(Ascension.level_of(state)) if emergency else 0
 var reload_cost_text: String = "적 %d행동"%(model.emergency_cost() if emergency else model.reload_cost()) + (" · 승천 +%d"%supply_extra if supply_extra > 0 else "")
 var swap_pressure := pressure_due_after(ui.swap_preview)
 if swap_danger: reload_cost_text = "피격 위험" if reload_text.contains("피격") else "접촉 위험"
 elif swap_pressure: reload_cost_text = "발사체 임박"
 action("Reload","다시 섞기" if model.can_recycle() else "비상 보급" if emergency else "재장전 필요" if reload_required() else "탄창 교체", reload_cost_text, swap_danger or swap_pressure)
 if Model.WeaponRoles.locked(state):
  n("Reload").disabled=true
  action("Reload","교체 잠김","봉인탄 먼저")
 var reverse: bool = Model.WeaponRoles.can_reverse(state, Content.anchor)
 var opens_armor := cooling_opens_armor()
 var prepares_intercept: bool = not ui.eject_mode and ui.cool_preview.get("intercept_ready", false)
 cool_lamp = active and not cool_danger and (prepares_intercept or (not cool_pressure and (opens_armor or (overheats and int(state.heat) > 0))))
 var cool_cost := "열 필요" if reverse else ""
 if not n("Cool").disabled: cool_cost = "장갑 개방" if opens_armor else "적 1행동"
 if cool_danger: cool_cost = cool_risk
 elif prepares_intercept: cool_cost = "요격 준비"
 elif cool_pressure: cool_cost = "발사체 임박"
 action("Cool", "냉각·되감기" if reverse else "냉각", cool_cost, cool_danger or (cool_pressure and not prepares_intercept))
 action("EjectApply","%d발 빼내기"%ui.eject_selected.size(),"탄약 소진으로 패배" if ui.eject_preview.get("phase","")=="lost" else "이번 전투에서 소모",true)
 for i in range(ui.slot_count):
  var occupied:=i<stack.size()
  var removed: bool=ui.eject_mode and ui.eject_selected.has(i)
  var at: int=i-ui.eject_selected.filter(func(index):return index<i).size() if ui.eject_mode else i
  var firing: bool=occupied and not removed and at<shots.size() and float(shots[at].get("used_probability",1))>0
  if has_fire_budget:firing=active and occupied and not removed and at<ui.current_budget()
  var slot: Control=n("Round%d"%i)
  slot.modulate=Color.WHITE
  slot.add_theme_stylebox_override("panel",HudTheme.get_stylebox("clear","Panel"))
  var carrier: NinePatchRect=n("RoundArt%d"%i)
  carrier.set("face","empty" if not occupied else "removed" if removed else "firing" if firing else "normal")
  for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:carrier.set_patch_margin(side,12 if occupied else 8)
  carrier.modulate=Color(0.4,0.4,0.4,1) if not occupied else Color.WHITE
  # The scene reserves 8px above resting cards; the hit target stays fixed.
  n("Face%d"%i).offset_top=0 if firing or removed else 8
  n("Face%d"%i).offset_bottom=-8 if firing or removed else 0
  n("RoundOutline%d"%i).add_theme_stylebox_override("panel",HudTheme.get_stylebox("clear","Panel"))
  n("EmptyMark%d"%i).visible=false;n("EmptyRail%d"%i).visible=false
  n("Inspect%d"%i).visible=false
  n("Select%d"%i).visible=occupied
  n("Select%d"%i).disabled=ui.busy or (ui.eject_mode and not removed and selected>=model.ejection_remaining())
  n("Select%d"%i).set_pressed_no_signal(removed)
  n("Name%d"%i).visible=occupied
  n("Name%d"%i).modulate=Color.WHITE
  n("Name%d"%i).add_theme_color_override("font_color",TEXT)
  n("Role%d"%i).visible=false;n("Gain%d"%i).visible=false
  n("Value%d"%i).visible=occupied;n("Cost%d"%i).visible=occupied
  n("Value%d"%i).modulate=Color.WHITE
  n("Value%d"%i).add_theme_font_override("font",LargeFont)
  n("Value%d"%i).add_theme_color_override("font_color",GOLD)
  if occupied:
   var base: Dictionary=Content.primary_stat(stack[i],state)
   show_value(n("Value%d"%i),str(base.value).replace("−","-"))
   n("Cost%d"%i).text="열 "+Content.heat_label(stack[i],state).replace("−","-")
  else:hide_value_tail(n("Face%d"%i))
  n("Index%d"%i).visible=removed or firing
  n("Index%d"%i).text="제외" if removed else str(at+1)
  n("Index%d"%i).add_theme_color_override("font_color",Color("021015"))
  n("Icon%d"%i).modulate=Color.WHITE
  # 특수탄의 카드 얼굴 (special_round_face.gd): family band, stripe, lit art well and gem.
  var neighbour_changed: bool=occupied and i<changed_flags.size() and bool(changed_flags[i])
  SpecialFace.sync_mark(n("Face%d"%i),str(stack[i]) if occupied else "",1 if neighbour_changed else 0)
  n("Select%d"%i).tooltip_text=Content.AMMO[stack[i]].name if occupied else "빈칸"
  if neighbour_changed:n("Select%d"%i).tooltip_text+=" · 성장한 특수탄의 확장 칸 · 탄창을 떠나면 일반탄"
  n("Select%d"%i).accessibility_name="%d번째 탄 · %s%s"%[i+1,n("Select%d"%i).tooltip_text," · 빼내기 선택됨" if removed else ""]
  n("Seal%d"%i).visible=occupied and i==Model.WeaponRoles.mark(state)
  if n("Seal%d"%i).visible:
   n("Select%d"%i).tooltip_text+=" · 봉인탄 ×3 · 빼내기 불가"
   n("Select%d"%i).accessibility_name+=" · 봉인탄 ×3 · 빼내기 불가"
  # Tag build runs (2026-11-11): chips and the boosted number (sync_tag_card), tags in the tooltip.
  var fire_combo: Dictionary=fire_combos.get(at,{}) if not removed else {}
  var tagged: bool=sync_tag_card(i,str(stack[i]) if occupied else "",bool(fire_combo.get("certain",false)))
  if tagged:
   var hint: String=" · ".join(Tags.ammo_connections(state,str(stack[i])))
   if Tags.enabled(state):hint="태그 "+"·".join(Tags.tags(state,str(stack[i])))
   n("Select%d"%i).tooltip_text+=" · "+hint
   n("Select%d"%i).accessibility_name+=" · "+hint
  if not fire_combo.is_empty():
   n("Select%d"%i).tooltip_text+=" · "+str(fire_combo.label)
   n("Select%d"%i).accessibility_name+=" · "+str(fire_combo.label)
 for button in ui.find_children("*","Button",true,false):
  var frame=button.get_node_or_null(str(button.name)+"Frame")
  if frame!=null and frame.has_method("sync"):frame.sync()
 n("Menu").disabled=ui.busy or ui.eject_mode
 feedback.sync_phase()
 sync_focus()

## Tag chips in the card's top strip (filled when a part reads the tag) and the card number
## raised by unconditional tag parts, in green. Also called while the magazine animates
## (combat_hud_feedback.gd show_round). Returns whether the round shows tags.
func sync_tag_card(i: int,id: String,fire_combo: bool=false)->bool:
 var state: Dictionary=ui.model.s
 var face: Control=n("Face%d"%i)
 var trial: bool=Tags.enabled(state)
 var own: Array=Tags.tags(state,id) if trial and not id.is_empty() else []
 if not trial:
  if not Tags.fire_combo_note(state,id).is_empty():own.append("화염")
  if not Tags.shared_note(state,id).is_empty():own.append("단타")
 var chips: Control=face.get_node_or_null("Tags")
 if chips==null and (trial or not own.is_empty()):
  chips=TagChips.new();chips.name="Tags";chips.position=Vector2(6,2);face.add_child(chips)
 if chips==null:return false
 chips.visible=not own.is_empty()
 if not chips.visible:return false
 var lit: Array=Tags.read_tags(state,Content.active_parts(state)) if trial else ["단타"]
 if not trial and fire_combo:lit.append("화염")
 chips.set_tags(own,lit)
 var boost: Dictionary=Tags.card_bonus(state,id,Content.active_parts(state))
 if int(boost.add)!=0 or int(boost.percent)!=100:
  var direct_damage:=str(Content.primary_stat(id,state).label)=="피해"
  if trial or direct_damage:n("Value%d"%i).add_theme_color_override("font_color",Tags.BOOSTED)
  if direct_damage:
   var per_hit:=(Content.damage(id,state)+int(boost.add))*int(boost.percent)/100
   show_value(n("Value%d"%i),str(per_hit)+("×%d"%Content.hit_count(id,state) if str(Content.AMMO[id].effect)=="double" else ""))
  elif trial and face.get_node_or_null("Hits")!=null:(face.get_node("Hits") as Label).add_theme_color_override("font_color",Tags.BOOSTED)
 return true

func lock()->void:
 feedback.begin_action()
 focused_round=-1;n("SelectedDetail").hide()
 n("Menu").disabled=true
 for i in range(ui.slot_count):n("Inspect%d"%i).disabled=true
 for id in ["Fire","Reload","Cool","EjectApply"]:
  if n(id+"Hardware")!=null:n(id+"Hardware").modulate=Color("647570")
  # Child Labels do not inherit Button's disabled font. Fire's dark active ink
  # disappears when its orange key switches to the disabled dark face.
  for suffix in ["Name","Cost"]:
   n(id+suffix).modulate=Color.WHITE
   n(id+suffix).add_theme_color_override("font_color",HudMaterial.DIM)
  pixel_key(id)

func sync_focus()->void:
 if n("MenuLayer").visible:ui.overlay_open=true;return
 var focus: Control=ui.get_viewport().gui_get_focus_owner()
 var flow: Control=n("JourneyPanel")
 if flow!=null and flow.visible:
  ui.overlay_open=true
  if focus==null or not flow.is_ancestor_of(focus) or not focus.is_visible_in_tree():
   if n("RewardRow").visible:n("RewardPick0").grab_focus()
   elif n("JourneyConfirm").visible and not n("JourneyConfirm").disabled:n("JourneyConfirm").grab_focus()
   elif n("JourneyCancel").visible and not n("JourneyCancel").disabled:n("JourneyCancel").grab_focus()
 elif n("Detail").visible:
  if focus==null or not n("Detail").is_ancestor_of(focus):n("CloseDetail").grab_focus()
 elif focus==null or not focus.is_visible_in_tree():
  if n("SelectedDetail").visible:n("SelectedDetail").grab_focus()
  elif ui.eject_mode:n("EjectToggle").grab_focus()
  elif not n("Fire").disabled:n("Fire").grab_focus()
  else:n("Menu").grab_focus()
