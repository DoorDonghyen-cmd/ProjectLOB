"""Bind the sustained command to existing intent, status and movement feedback."""
from pathlib import Path
import json,shutil
repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_final_command_20261123'
frozen=study/'frozen_project'
proof=study/'ui_patches.json'
if proof.exists():raise SystemExit('Preserve installed UI bindings.')
patches={
 'redesign/central_guard.gd':[
 ('static func march_remaining(enemy: Dictionary) -> int:', '''static func march_window(enemy: Dictionary) -> int:
	return 3 if final_variant_for_qa in [10,11,12] else period(enemy)

static func march_remaining(enemy: Dictionary) -> int:'''),
 ('\tif rally(enemy) and enemy.command_order=="shield": return', '''	if march_step(enemy)>0 and march_remaining(enemy)>0:
		return ("진군 +%dm" % march_step(enemy) if show_distance else "진군")+" · %d행동" % march_remaining(enemy)
	if rally(enemy) and enemy.command_order=="shield": return'''),
 ('\tif rally(enemy): return "전진과 재집결을', '''	if march_step(enemy)>0:
		return "첫 전진 %d행동 뒤 · 이동형 전체 %dm 추가 접근.\\n진군 %d행동: 행동당 접근 +%dm. 이후 %d행동은 기본 속도.\\n지휘관 차단 중 진군이 멎고, 처치하면 끝납니다.\\n재집결: 전열 1기 %dm 추가 접근 · 남은 본체 차폐 +1회. 파괴된 차폐는 복구하지 않습니다.\\n두 명령은 %d행동마다 교대합니다.\\n%s" % [RULER_FIRST_ORDER,advance_step(enemy),march_window(enemy),march_step(enemy),period(enemy)-march_window(enemy),rally_step(enemy),period(enemy),intent(enemy)]
	if rally(enemy): return "전진과 재집결을''')],
 'redesign/faction_combat.gd':[
 ('\tif bonus==0: return enemy\n\tvar shown := enemy.duplicate()\n\tshown.def = int(enemy.def)+bonus\n\tshown.faction_support_bonus = bonus',
 '''	var haste: int=int(load("res://redesign/central_guard.gd").march_bonus(enemies,target))
	if bonus==0 and haste==0: return enemy
	var shown := enemy.duplicate()
	if bonus>0:
		shown.def = int(enemy.def)+bonus
		shown.faction_support_bonus = bonus
	if haste>0:shown.command_haste=haste''')],
 'redesign/enemy_status_icons.gd':[
 ('const GLYPHS := {','const GLYPHS := {\n\t"march": ["0010010","0100100","1001000","0100100","0010010","0000000","0000000"],'),
 ('const COLORS := {','const COLORS := {"march":Color("cfb67e"), '),
 ('\tif int(enemy.get("burn", 0)) > 0: result.append', '''	if int(enemy.get("command_haste",0))>0:
		result.append({"icon":"march","value":"진군","text":"진군 · 행동당 추가 접근 %dm. 지휘관 차단 중 멈추며 처치하면 끝납니다. 감속은 추가 접근에도 적용됩니다." % int(enemy.command_haste)})
	if int(enemy.get("burn", 0)) > 0: result.append''')],
 'redesign/central_battle_view.gd':[
 ('func _play_pull(event:Dictionary) -> void:', '''func _command_caption(source: int, order: String) -> String:
	if source>=0 and source<enemies.size() and Guard.march_step(enemies[source])>0 and order=="advance":return "진군 시작 · %d행동" % Guard.march_window(enemies[source])
	var rally := Guard.rally_step(enemies[source]) if source>=0 and source<enemies.size() else Guard.RALLY_ADVANCE
	var advance := Guard.advance_step(enemies[source]) if source>=0 and source<enemies.size() else Guard.ADVANCE
	return "재집결 · 전열 한 기 +%dm" % rally if order=="rally" else "전진 지시 · 이동형 +%dm" % advance if order=="advance" else "차폐 지시 · 본체와 전열 1기"

func _play_pull(event:Dictionary) -> void:'''),
 ('caption="재집결 · 전열 한 기 +4m" if issued_order=="rally" else "전진 지시 · 이동형 +2m"', 'caption=_command_caption(source,issued_order)'),
 ('caption=_command_caption(source,issued_order) if issued_order=="advance" else "차폐 지시 · 본체와 전열 1기"', 'caption=_command_caption(issuing,issued_order)')]
}
for rel,replacements in patches.items():
 p=frozen/rel;original=p.read_text(encoding='utf-8');candidate=original
 for old,new in replacements:
  expected=2 if rel.endswith('central_battle_view.gd') and old.startswith('caption="재집결') else 1
  assert candidate.count(old)==expected,(rel,old,candidate.count(old))
  candidate=candidate.replace(old,new)
 backup=study/'pre_ui_sources'/rel;backup.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,backup)
 p.write_text(candidate,encoding='utf-8',newline='\n')
proof.write_text(json.dumps({'patches':patches,'scope':'derived status copy only; existing glyph grid, palette and HUD layout; source intent and real command captions; no damage/movement parameter changes'},ensure_ascii=False,indent=2),encoding='utf-8')
print('Bound command intent, per-unit march badge and existing command cue.')
