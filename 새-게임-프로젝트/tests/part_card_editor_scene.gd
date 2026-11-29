extends SceneTree
const Data = preload("res://redesign/content.gd")
const Style = preload("res://redesign/ui/part_grade_style.gd")
var checks := 0
var failures: Array=[]
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures.append(label);printerr(label)
func _initialize() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/part_cards_release_20261121/"): quit(2);return
	var reward: Control=load("res://redesign/rewards/screen.tscn").instantiate()
	var offers := reward.find_child("Offers",true,false)
	for sample in offers.get_children():
		check(sample.get_node_or_null("GradeFrame")!=null,"authored reward grade face before ready")
		check(sample.custom_minimum_size==Vector2(128,148),"authored reward footprint unchanged")
		check(sample.get_node("Caption").offset_top==90 and sample.get_node("Meta").offset_top==116,"authored reward text offsets unchanged")
	reward.free()
	var mount: Control=load("res://redesign/build/part_mount.tscn").instantiate()
	for i in range(1,6):
		var slot := mount.find_child("Slot%d"%i,true,false)
		check(slot!=null and slot.get_node("GradeFrame").grade==Data.part_grade(slot.sample_part,{"parts_version":1}),"editor sample grade agrees with current data "+str(i))
	mount.free()
	for grade in range(3):
		for kind in ["panel","footer"]:
			check(Style.PrintSkin.box(grade,kind,false).texture!=null,"printed slice imported "+str(grade)+kind)
	FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join("scenes.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures},"  "))
	print("PART CARD EDITOR SCENES checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
