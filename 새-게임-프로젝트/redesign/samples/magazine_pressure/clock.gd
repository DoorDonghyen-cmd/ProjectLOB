extends RefCounted
## Decision-time pressure only; command costs remain in the real resolver.
const INTERVAL:=3.0
var enabled:=true
var stage:="planning"
var remaining:=INTERVAL
var waiting_seconds:=0.0
var planning_seconds:=0.0
var paused_seconds:=0.0
var idle_ticks:=0

func advance(delta:float,blocked:bool) -> bool:
	if stage=="ended":return false
	delta=maxf(0.0,delta)
	if blocked:paused_seconds+=delta;return false
	if stage=="planning":planning_seconds+=delta;return false
	waiting_seconds+=delta
	if not enabled:return false
	remaining-=delta
	if remaining>0.000001:return false
	# A window stall is never a burst of unavoidable contact ticks.
	remaining=INTERVAL
	return true

func fired() -> void:
	if stage=="planning":stage="active"

func reloaded(ready:bool) -> void:
	if ready:stage="planning";remaining=INTERVAL

func stop() -> void:stage="ended"

func snapshot() -> Dictionary:
	return {"version":1,"enabled":enabled,"stage":stage,"remaining":remaining,"waiting":waiting_seconds,"planning":planning_seconds,"paused":paused_seconds,"idle_ticks":idle_ticks}

func restore(data:Dictionary) -> bool:
	if data.get("version")!=1 or not data.get("enabled") is bool or data.get("stage") not in ["planning","active","ended"]:return false
	for key in ["remaining","waiting","planning","paused","idle_ticks"]:
		if not (data.get(key) is int or data.get(key) is float) or not is_finite(float(data[key])) or float(data[key])<0.0:return false
	if float(data.remaining)>INTERVAL or float(data.idle_ticks)!=floorf(float(data.idle_ticks)):return false
	enabled=data.enabled;stage=data.stage;remaining=data.remaining
	waiting_seconds=data.waiting;planning_seconds=data.planning;paused_seconds=data.paused;idle_ticks=int(data.idle_ticks)
	return true
