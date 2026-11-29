extends RefCounted
## One-action alternatives from the visible magazine only. Never simulate reloads
## or read a next magazine. A fixed heuristic, not a human/optimal-play model.
const Model=preload("res://redesign/model.gd")
const Commands=preload("res://redesign/central_guard.gd")

static func apply(m, action: Dictionary) -> bool:
	match action.kind:
		"fire":m.s.fire_heat_trial.rounds=int(action.rounds);return m.fire()
		"cool":return m.cool_magazine()
		"eject":return m.eject_magazine_rounds(action.indices)
	return false

static func margin(m) -> float:
	var nearest:=99.0
	for i in range(m.s.enemies.size()):
		var enemy: Dictionary=m.s.enemies[i]
		if int(enemy.hp)<=0 or int(enemy.speed)==0:continue
		var speed: int=int(enemy.speed)+Commands.march_bonus(m.s.enemies,i)
		if int(enemy.get("slow_left",0))>0:speed=maxi(1,ceili(speed*0.5))
		nearest=minf(nearest,float(enemy.distance)/maxi(1,speed))
	return nearest

static func score(before: Dictionary, after, visible: int) -> float:
	if after.s.phase=="lost":return -1000000.0
	if after.s.phase in ["reward","won"]:return 1000000.0
	var value: float=8.0*minf(8.0,margin(after))-3.0*(int(after.s.turns)-int(before.turns))-0.4*(int(after.s.shots)-int(before.shots))
	for i in range(mini(visible,after.s.enemies.size())):
		var old: Dictionary=before.enemies[i];var now: Dictionary=after.s.enemies[i]
		if int(old.hp)<=0:continue
		var leader: bool=old.get("species","")==Commands.RULER
		value+=(int(old.hp)-int(now.hp))*(1.6 if leader else 1.0)
		value+=8.0*(int(old.get("barrier",0))-int(now.get("barrier",0)))
		if int(now.hp)==0:value+=18.0 if leader else 8.0
		value+=float(maxi(0,int(now.get("jammed",0))-int(old.get("jammed",0))))*(12.0 if leader else 2.0)
	return value

static func choose(m, fallback: Dictionary) -> Dictionary:
	if fallback.kind not in ["fire","cool"] or m.s.magazine.is_empty():return fallback
	var leaders: Array=m.s.enemies.filter(func(e):return Commands.final_command(e) and int(e.hp)>0)
	if leaders.is_empty():return fallback
	var due: bool=leaders.any(func(e):return e.command_order=="shield" or int(e.command_left)<=1)
	if not due and margin(m)>5.0:return fallback
	var best: Dictionary=fallback.duplicate(true);var best_value:=-10000000.0
	var edits: Array=[-1]
	if m.ejection_remaining()>0:
		for index in range(m.s.magazine.size()):edits.append(index)
	var capacity: int=mini(m.s.magazine.size(),int(Model.MagazineTrial.WEAPON_PULSES[m.s.gun])+Model.Roles.pulse_bonus(m.s))
	if Model.FireHeatTrial.spike_single_shot(m.s):capacity=1
	for edit in edits:
		var edited:=Model.new();edited.s=Model.simulation_state(m.s)
		if edit>=0:
			if not edited.eject_magazine_rounds([edit]) or edited.s.magazine==m.s.magazine:continue
		var actions: Array=[]
		for amount in range(1,mini(capacity,edited.s.magazine.size())+1):actions.append({"kind":"fire","rounds":amount})
		if int(edited.s.heat)>0:actions.append({"kind":"cool"})
		for action in actions:
			var probe:=Model.new();probe.s=Model.simulation_state(edited.s)
			if not apply(probe,action):continue
			var value: float=score(m.s,probe,m.s.enemies.size())-(0.1 if edit>=0 else 0.0)
			if value>best_value:
				best_value=value
				best={"kind":"eject","indices":[edit],"reason":"visible current-card order before command"} if edit>=0 else action.duplicate()
	return best
