extends SceneTree
const Data = preload("res://redesign/content.gd")
const Live = preload("res://redesign/live_campaign.gd")
const Art = preload("res://redesign/part_equipment_art.gd")
const OldArt = preload("res://redesign/part_icon_art.gd")
const Style = preload("res://redesign/ui/part_grade_style.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
var checks := 0
var failures: Array = []
var output := ""
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures.append(label); printerr(label)

func isolated() -> bool:
	return OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/part_redesign_20261120/")

class Catalog extends Control:
	var ids: Array = []
	var state: Dictionary = {}
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,size),Color("141610"))
		draw_string(FONT,Vector2(20,32),"파츠 52종 · 실물형 장비" if Art.enabled else "기존 파츠 · 비교",HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color("e6dcc2"))
		for i in range(ids.size()):
			var id: String = ids[i]
			var p := Vector2(16+(i%8)*156,52+(i/8)*141)
			var r := Rect2(p,Vector2(148,133))
			var grade := Data.part_grade(id,state)
			if Art.enabled: Style.draw_surface(self,r,grade)
			else: draw_rect(r,Color("242827"))
			Style.draw_frame(self,r,grade)
			OldArt.draw(self,id,p+Vector2(74,43),Color("c4aa87"),1.0)
			draw_string(FONT,p+Vector2(6,96),str(Data.PARTS[id].name),HORIZONTAL_ALIGNMENT_CENTER,136,16,Color("e6dcc2"))
			draw_string(FONT,p+Vector2(6,121),Data.part_grade_name(id,state),HORIZONTAL_ALIGNMENT_CENTER,136,14,Style.color(grade))

func run() -> void:
	if not isolated(): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	var ids: Array = Data.PARTS.keys().filter(func(id): return id!="none")
	check(ids.size()==52,"all 52 current and legacy part identities enumerated")
	var fingerprints: Dictionary = {}
	for id in ids:
		for kind in ["card","badge"]:
			var texture := Art.texture(id,kind)
			check(texture!=null,"registered "+str(id)+"/"+kind)
			if texture==null: continue
			var image := texture.get_image()
			check(image.get_size()==(Art.CARD_SIZE if kind=="card" else Vector2i(32,24)),"native grid "+str(id)+"/"+kind)
			var bounds := image.get_used_rect()
			check(bounds.has_area() and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<image.get_width() and bounds.end.y<image.get_height(),"uncropped alpha bounds "+str(id)+"/"+kind)
			var binary := true
			for y in range(image.get_height()):
				for x in range(image.get_width()):
					var alpha := image.get_pixel(x,y).a8
					if alpha not in [0,255]: binary=false
			check(binary,"clean transparent pixel edge "+str(id)+"/"+kind)
			if kind=="card":
				var fingerprint := image.get_data().hex_encode().sha256_text()
				check(not fingerprints.has(fingerprint),"unique identity art "+str(id))
				fingerprints[fingerprint]=id
	var c := Live.new()
	c.start("single",17,0,"balanced",6,"work",true)
	var before := c.model.serialized_state()
	root.size=Vector2i(1280,1060)
	for revised in [false,true]:
		Art.enabled=revised
		var catalog := Catalog.new()
		catalog.ids=ids;catalog.state=c.model.s;catalog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(catalog)
		for frame in range(5): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("catalog_%s.png" % ("after" if revised else "before")))
		catalog.free()
		check(c.model.serialized_state()==before,"all art renders without touching model/draw state")
	Art.enabled=true
	FileAccess.open(output.path_join("rules.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"ids":ids,"unique_art":fingerprints.size()},"  "))
	print("PART DESIGN RULES checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
