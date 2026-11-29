extends "res://redesign/model.gd"
## Isolated extra enemy tick. Damage, motion, statuses and RNG use the real model.
var last_pressure_detail:Dictionary={}

func pressure_tick() -> bool:
	if s.get("phase","")!="ready":return false
	var events:=_advance(1,true)
	var deployments:Array=[]
	if s.phase!="lost" and reserve_count()>0:deployments=_deploy_reinforcements(alive_count()==0)
	if s.phase not in ["lost","reward","won"] and target_index()<0 and reserve_count()==0:
		s.phase="reward";s.reward_taken=false
	if s.phase in ["lost","reward","won"]:
		WeaponRoles.clear(s);Gates.begin(s);s.heat=0
		Content.Sustained.reset(s);s.prepared=[];s.legacy_reload_penalty=0
		_release_unfired_field_round()
	Engines.settle(s,Content.active_parts(s))
	last_pressure_detail={"advance_events":events,"deployments":deployments,"phase":s.phase}
	s.message="적 접근" if s.phase=="ready" else "접촉" if s.phase=="lost" else "전투 종료"
	_record("pressure_tick",last_pressure_detail)
	return true
