extends "res://tests/campaign_magazine_ui.gd"
## Visual-only regression: real production HUD/shop + full ammunition registration.
const Live = preload("res://redesign/live_campaign.gd")
const Art = preload("res://redesign/ammo_art.gd")
const Content = preload("res://redesign/content.gd")
const PreviewScene = preload("res://redesign/samples/ammo_parts_style_20261122/preview.tscn")
const IDS = ["basic","pierce","precise","charge","cool","arc","push","bore","shatter","detonate","chase","bypass","vent","spread","charge_heat","charge_hot","sequence","prepare","disrupt"]
var records: Array = []

func repaint() -> void:
	for item in host.find_children("*","CanvasItem",true,false): item.queue_redraw()
	host.queue_redraw()

func registry() -> void:
	for id in IDS:
		for small in [false,true]:
			var tex := Art.texture(id,small)
			if not check(tex!=null,"registered body "+id): continue
			check(tex.get_size()==(Vector2(12,24) if small else Vector2(14,28)),"native grid "+id)
			var image := tex.get_image()
			var native := Image.new()
			native.load_png_from_buffer(FileAccess.get_file_as_bytes(tex.resource_path))
			var colors: Dictionary={}
			var matches_source := true
			for y in range(image.get_height()):
				for x in range(image.get_width()):
					var color := image.get_pixel(x,y)
					var original := native.get_pixel(x,y)
					if color.a>0:
						colors[color.to_rgba32()]=true
						if color.to_rgba32()!=original.to_rgba32():matches_source=false
					elif original.a>0:matches_source=false
			check(colors.size()<=(16 if small else 20),"imported palette budget "+id)
			check(matches_source,"Godot uses current source pixels "+id)
			var rect := image.get_used_rect()
			check(rect.position.x>0 and rect.position.y>0 and rect.end.x<image.get_width() and rect.end.y<image.get_height(),"uncropped alpha "+id)
			for target in [Rect2(0,0,18,30),Rect2(0,0,22,50),Rect2(14,40,31,57),Rect2(0,0,6,17)]:
				var fitted := Art.fitted_rect(target,tex.get_size())
				check(target.grow(0.5).encloses(fitted),"fitted art stays in current rectangle "+id)
	for id in Content.AMMO:
		check(Art.texture(str(id))!=null,"all current variants resolve to a real body "+str(id))
	var authored := PreviewScene.instantiate()
	for i in range(8):
		var card := authored.get_node("Card%d"%i) as Button
		check(card!=null and card.get_node("CardInfo").ammo_id!="","representative editor card exists")
		check(card.size==Vector2(260,220),"representative card size serialized")
	authored.free()

func board() -> void:
	if is_instance_valid(host): host.free();host=null
	root.size=Vector2i(1170,540)
	var view := PreviewScene.instantiate()
	root.add_child(view)
	for page in range(3):
		for i in range(8):
			var index := page*8+i
			var button := view.get_node("Card%d"%i) as Button
			button.visible=index<IDS.size()
			if button.visible:
				var card := button.get_node("CardInfo")
				card.ammo_id=IDS[index]
				card.state={"gun":"single","floor":0,"course":false,"ammo_cycle":1,"equipped_parts":[]}
		for revised in [false,true]:
			Art.revised=revised
			for item in view.find_children("*","CanvasItem",true,false):item.queue_redraw()
			await settle()
			await capture("cards_%s_%d"%["after" if revised else "before",page])
	# Selected and disabled are driven by existing Button state, without moving it.
	var first := view.get_node("Card0") as Button
	var second := view.get_node("Card1") as Button
	first.get_node("CardInfo").selected_visual=true
	second.disabled=true
	for item in view.find_children("*","CanvasItem",true,false):item.queue_redraw()
	await settle()
	await capture("card_states")
	view.free()

func new_combat() -> Live:
	var c := Live.new()
	c.draw_seed_for_replay=func()->String:return "71122"
	c.start("single",17,0,"balanced",Campaign.Content.RouteMap.VERSION,"work",true)
	c.advance_departure(true)
	check(c.enter(int(c.choices()[0].id)),"new production encounter enters")
	check(c.s.phase=="combat","production combat state")
	return c

func bounds() -> Array:
	var result: Array=[]
	for id in ["Battle","Fire","Cool","Reload","MagazineHousing","HeatGroup","Round0","Select0","Icon0","Name0","Value0"]:
		var node: Control=host.campaign_hud.node(id)
		result.append([id,node.get_global_rect()])
	return result

func live_contexts() -> void:
	for extent in [Vector2i(1280,800),Vector2i(1170,540),Vector2i(844,390)]:
		root.size=extent
		var c := new_combat()
		var previous_bounds: Array=[]
		var previous_state := ""
		for revised in [false,true]:
			Art.revised=revised
			await mount(c)
			host.save_enabled=false
			host.preferences.data.guide_seen=true
			await settle()
			var before := c.model.serialized_state()
			var geometry := bounds()
			if revised:
				check(before==previous_state,"same combat state and draws across visual switch")
				check(geometry==previous_bounds,"HUD/card/art/input geometry unchanged")
			else:previous_state=before;previous_bounds=geometry
			await capture("combat_%s_%dx%d"%["after" if revised else "before",extent.x,extent.y])
			check(c.model.serialized_state()==before,"rendering preserves combat state")
			records.append({"file":"combat_%s_%dx%d.png"%["after" if revised else "before",extent.x,extent.y],"revised":revised,"magazine":c.model.s.magazine.duplicate()})
		var expected := Model.new()
		check(expected.restore_state(JSON.parse_string(c.model.serialized_state())),"current combat copies into the real resolver")
		check(expected.eject_magazine_rounds([1]),"real resolver accepts the selected ejection")
		await tap("Select1")
		await tap("EjectToggle")
		check(c.model.s.magazine==expected.s.magazine and c.model.s.draw==expected.s.draw and c.model.s.discard==expected.s.discard
			and c.model.s.heat==expected.s.heat and c.model.s.turns==expected.s.turns
			and c.model.ejection_remaining()==expected.ejection_remaining(),"actual touch matches current ejection rules, piles and quota")
		await capture("ejected_%dx%d"%[extent.x,extent.y])
		var prior: int=c.model.s.magazine.size()
		await tap("Fire")
		check(c.model.s.magazine.size()<prior,"actual touch consumes fired ammunition")
		if c.s.phase=="combat":
			await tap("Reload")
			check(not c.model.s.magazine.is_empty(),"actual reload fills the preserved magazine")
			await capture("reloaded_%dx%d"%[extent.x,extent.y])
	for extent in [Vector2i(1170,540),Vector2i(844,390)]:
		root.size=extent
		var c := Live.new()
		if not check(c.restore("res://tests/fixtures/faction_patrol_shop.json"),"earned shop restores"):continue
		var previous_state := ""
		for revised in [false,true]:
			Art.revised=revised
			await mount(c)
			host.save_enabled=false
			var before := c.model.serialized_state()
			if revised:check(previous_state==before,"same shop inventory model")
			else:previous_state=before
			await capture("shop_%s_%dx%d"%["after" if revised else "before",extent.x,extent.y])
			check(c.model.serialized_state()==before,"shop artwork preserves owned ammunition")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/ammo_parts_style_20261122/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch=true
	root.content_scale_size=Vector2i.ZERO
	registry()
	await board()
	await live_contexts()
	Art.revised=true
	if is_instance_valid(host):host.queue_free()
	var catalog: Array=[]
	for id in IDS:catalog.append({"id":id,"name":Content.AMMO[id].name,"source":Content.source_id(id)})
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"records":records,"catalog":catalog},"  "))
	print("AMMO PARTS STYLE UI COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
