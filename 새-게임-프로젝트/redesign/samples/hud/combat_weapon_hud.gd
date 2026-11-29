extends "res://redesign/samples/combat_weapon_magazine.gd"
const Hud=preload("res://redesign/samples/hud/combat_hud_presenter.gd")
const Trial=preload("res://redesign/fire_heat_trial.gd")
var hud
var drag
func _ready()->void:
 drag=preload("res://redesign/samples/fire_heat/drag.gd").new(self)
 hud=Hud.new(self);hud.bind()
 super._ready()
func refresh()->void:
 super.refresh()
 if hud!=null:hud.render()
func lock_actions()->void:
 super.lock_actions()
 if hud!=null:hud.lock()
func close_detail()->void:
 super.close_detail()
 if hud!=null:hud.sync_focus()
func show_detail(title: String,body: String)->void:
 super.show_detail(title,hud.help_body(title,body))
func select_ejection(index: int)->void:
 if drag!=null and drag.suppress_tap():return
 hud.choose_round(index)
func toggle_ejection()->void: hud.remove_selected()
func _input(event: InputEvent)->void:
 if drag!=null and model!=null and not model.s.is_empty() and drag.handle(event):get_viewport().set_input_as_handled();return
 if hud!=null:hud.pointer_input(event)
 # PC keys before the GUI: Space would otherwise press whichever HUD button has the focus.
 if event is InputEventKey and pc_key(event as InputEventKey):get_viewport().set_input_as_handled()
 elif (event is InputEventJoypadButton or event is InputEventJoypadMotion) and pad_input(event):get_viewport().set_input_as_handled()
func _process(delta: float)->void:
 if drag!=null:drag.tick(delta)
func _notification(what: int)->void:
 if what==NOTIFICATION_APPLICATION_FOCUS_OUT and drag!=null:drag.cancel()
func maximum_budget()->int:
 if Trial.spike_single_shot(model.s):return 1
 var normal: int=Model.MagazineTrial.WEAPON_PULSES[model.s.gun]+Model.Roles.pulse_bonus(model.s)
 if model.s.gun=="heavy":normal+=1
 return maxi(1,mini(normal,model.s.magazine.size()))
func current_budget()->int:
 var selected:=Trial.budget(model.s)
 return mini(selected,maximum_budget()) if selected>0 else maximum_budget()
func select_budget(amount: int,save: bool=true)->void:
 if busy or not Trial.range_enabled(model.s) or model.s.phase!="ready":return
 eject_mode=false;eject_selected.clear();hud.focused_round=-1
 model.s.fire_heat_trial.rounds=clampi(amount,1,maximum_budget())
 refresh()
 if save:persist()
## PC keys (2026-11-24, Steam first): Space or F fires, C cools, R swaps the magazine, 1–9 pick the
## rounds of the next volley and Q/E step them. Each key presses the same on-screen button, so the
## rules, locks and sounds stay the button's. Under the menu, a detail or a panel the keys are left to
## the GUI (Space presses the focused menu item, as before).
const KEY_ACTIONS:={KEY_SPACE:"Fire",KEY_F:"Fire",KEY_C:"Cool",KEY_R:"Reload"}
func pc_key(event: InputEventKey)->bool:
 if not event.pressed or event.echo or busy or overlay_open or hud==null or model==null or model.s.is_empty():return false
 if n_visible("MenuLayer") or n_visible("Detail") or n_visible("JourneyPanel"):return false
 var key: int=event.physical_keycode
 if KEY_ACTIONS.has(key):return press_action(str(KEY_ACTIONS[key]))
 var budget:=-1
 if key>=KEY_1 and key<=KEY_9:budget=key-KEY_0
 elif key==KEY_Q:budget=current_budget()-1
 elif key==KEY_E:budget=current_budget()+1
 if budget<=0 or not Trial.range_enabled(model.s) or model.s.phase!="ready":return false
 select_budget(clampi(budget,1,maximum_budget()))
 return true
## 게임패드 (2026-11-25, Steam Deck): X or RT fires, Y cools, LT changes the magazine, LB/RB step the
## rounds of the next volley, B or Start goes back / opens the menu like Esc. A presses the focused
## control (pad_input.gd). Director mapping before a human pad test; the same guards as the keys.
const PAD_ACTIONS:={JOY_BUTTON_X:"Fire",JOY_BUTTON_Y:"Cool"}
var pad_triggers:={}
func shortcut_ready()->bool:
 if busy or overlay_open or hud==null or model==null or model.s.is_empty():return false
 return not (n_visible("MenuLayer") or n_visible("Detail") or n_visible("JourneyPanel"))
func step_budget(delta: int)->bool:
 if not Trial.range_enabled(model.s) or model.s.phase!="ready":return false
 select_budget(clampi(current_budget()+delta,1,maximum_budget()))
 return true
func pad_input(event: InputEvent)->bool:
 if event is InputEventJoypadMotion:
  var motion:=event as InputEventJoypadMotion
  if motion.axis!=JOY_AXIS_TRIGGER_LEFT and motion.axis!=JOY_AXIS_TRIGGER_RIGHT:return false
  # One action per pull: a trigger fires on crossing 0.6 and re-arms below 0.3.
  var was: bool=pad_triggers.get(motion.axis,false)
  if motion.axis_value<0.3:pad_triggers[motion.axis]=false
  if motion.axis_value<0.6 or was:return false
  pad_triggers[motion.axis]=true
  if not shortcut_ready():return false
  return press_action("Reload" if motion.axis==JOY_AXIS_TRIGGER_LEFT else "Fire")
 var pad:=event as InputEventJoypadButton
 if not pad.pressed:return false
 if pad.button_index==JOY_BUTTON_B or pad.button_index==JOY_BUTTON_START:return hud!=null and model!=null and not model.s.is_empty() and hud.back()
 if not shortcut_ready():return false
 if PAD_ACTIONS.has(pad.button_index):return press_action(str(PAD_ACTIONS[pad.button_index]))
 if pad.button_index==JOY_BUTTON_LEFT_SHOULDER:return step_budget(-1)
 if pad.button_index==JOY_BUTTON_RIGHT_SHOULDER:return step_budget(1)
 return false
func _unhandled_key_input(event: InputEvent)->void:
 if event.is_action_pressed("ui_cancel") and hud.back():get_viewport().set_input_as_handled()
func n_visible(id: String)->bool:
 var item:=node(id) as CanvasItem
 return item!=null and item.is_visible_in_tree()
func press_action(id: String)->bool:
 var button:=node(id) as Button
 if button==null or button.disabled or not button.is_visible_in_tree():return false
 button.pressed.emit()
 return true
