extends "res://tests/place_roles_ui.gd"
## Same current UI/commands; restore only the pre-task workbench actor presentation.
var original_actor:GDScript

func mount(c) -> void:
	await super.mount(c)
	var view=host.find_child("WorkbenchScreen",true,false)
	if view==null:return
	if original_actor==null:
		original_actor=GDScript.new()
		original_actor.source_code=FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/indoor_cohesion_20261125/baseline/redesign/workbench/actor.gd"))
		check(original_actor.reload()==OK,"saved original workbench actor compiles")
	var actor=view.get_node("Room/Actor")
	var pose=actor.profile
	actor.set_script(original_actor)
	actor.profile=pose
	var material_before:=ShaderMaterial.new()
	material_before.shader=load("res://redesign/monster_alpha_cutout.gdshader")
	material_before.set_shader_parameter("shadow_lift",0.65)
	actor.material=material_before;actor.queue_redraw()
	await settle()
