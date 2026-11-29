@tool
extends Control
## Isolated visual proposal. No production style, part data, or input is changed.
const FONT = preload("res://redesign/combat_pixel_font.tres")
const Art = preload("res://redesign/part_equipment_art.gd")
const Data = preload("res://redesign/content.gd")
const Current = preload("res://redesign/ui/part_grade_style.gd")
@export_range(0,2) var grade := 0
@export var part_id := "magazine_tail"
@export var selected := false
@export var current_frame := false
const NAMES := ["일반","희귀","에픽"]
const METAL := [Color("92958a"),Color("bb8955"),Color("d6cbae")]

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func box(x: float,y: float,w: float,h: float,c: String) -> void:
	draw_rect(Rect2(x,y,w,h),Color(c))

func bolt(x: float,y: float,c: String) -> void:
	box(x-1,y-1,5,5,"121310")
	box(x,y,3,3,c)
	box(x+1,y+1,2,1,"4a473c")

func text_center(text: String,y: float,pixels: int,color: Color) -> void:
	var width := FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	draw_string(FONT,Vector2(floor((size.x-width)*0.5),y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,color)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if current_frame:
		Current.draw_surface(self,Rect2(Vector2.ZERO,size),grade)
		Current.draw_frame(self,Rect2(Vector2.ZERO,size),grade)
	else:
		box(0,0,w,h,"10110f")
		match grade:
			0:
				# Folded sheet steel: thin edging, quiet flat face, two screws.
				box(2,2,w-4,h-4,"51544c")
				box(3,3,w-6,h-7,"242723")
				box(4,4,w-8,17,"343831")
				box(4,4,w-8,1,"93968a")
				box(5,23,w-10,h-73,"1c201c")
				box(7,h-48,w-14,1,"44483e")
				box(4,h-4,w-8,2,"181a16")
				bolt(7,9,"73786b")
				bolt(w-10,h-11,"73786b")
			1:
				# Copper rails and stepped shoulders are visible at a glance.
				box(5,1,w-10,h-2,"6b4b31")
				box(1,5,w-2,h-10,"6b4b31")
				box(5,2,w-10,3,"c49a63")
				box(2,6,3,h-12,"c49a63")
				box(w-5,6,3,h-12,"87623e")
				box(5,h-5,w-10,3,"493522")
				box(6,6,w-12,h-12,"30291e")
				box(8,7,w-16,15,"5d432d")
				box(8,24,w-16,h-74,"20221c")
				box(8,h-48,w-16,2,"9d754a")
				box(8,h-45,w-16,37,"28251d")
				for y in [30.0,h-60.0]:
					box(1,y,6,14,"ac814f")
					box(2,y,4,2,"d0a877")
					box(w-7,y,6,14,"947049")
					bolt(3,y+5,"c6a171")
					bolt(w-6,y+5,"b18b59")
				box(13,h-7,w-26,2,"b18b59")
			2:
				# Ceramic armored case: broad light frame, recessed red enamel.
				box(8,1,w-16,h-2,"70695a")
				box(1,8,w-2,h-16,"70695a")
				box(8,2,w-16,4,"e1d6bb")
				box(2,8,5,h-16,"d6cbae")
				box(w-7,8,5,h-16,"a49a82")
				box(8,h-6,w-16,4,"9a8f76")
				box(7,7,w-14,h-14,"27231f")
				box(9,8,w-18,16,"663e35")
				box(10,8,w-20,2,"ad7562")
				box(9,26,w-18,h-76,"1c1e1b")
				box(10,h-48,w-20,2,"a2987e")
				box(9,h-45,w-18,34,"382720")
				# Four substantial stepped caps, unlike the rare's paired clips.
				for x in [2.0,w-16.0]:
					for y in [6.0,h-18.0]:
						box(x,y,14,10,"b5aa91")
						box(x+2,y,12,3,"e1d6bb")
						bolt(x+5,y+4,"897e66")
				box(w-13,47,8,18,"5e372f")
				box(w-11,48,4,14,"985b48")
				box(w-10,52,2,6,"c09872")
				box(w*0.5-14,h-8,28,6,"a39a80")
				for i in range(3): box(w*0.5-9+i*7,h-7,4,3,"53463a")
		var label_color := Color("c1c3b5") if grade==0 else Color("ead2a8") if grade==1 else Color("f0e4c9")
		var label_width := FONT.get_string_size(NAMES[grade],HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		draw_string(FONT,Vector2(floor(w*0.5-label_width*0.5-8),18 if grade<2 else 20),NAMES[grade],HORIZONTAL_ALIGNMENT_LEFT,-1,12,label_color)
		for i in range(grade+1): box(w-29+i*6,12 if grade<2 else 14,3,4,"909486" if grade==0 else "d3ae73" if grade==1 else "dfc58f")
	# Use the current weapon-matched icon at its existing integer scales.
	var small := h<140
	var image := Art.texture(part_id,"badge" if small else "card")
	if image != null:
		var extent := image.get_size()*(2.0 if small else 3.0)
		var center := Vector2(w*0.5,48 if small else 56)
		draw_texture_rect(image,Rect2((center-extent*0.5).floor(),extent),false)
	var spec: Dictionary=Data.PARTS[part_id]
	text_center(str(spec.name),h-(34 if current_frame else 28),16,Color("e4ddca"))
	var value := str(spec.value)
	if part_id=="siege_drive": value="단타 ×2"
	if current_frame: value=NAMES[grade]+" · "+value
	text_center(value,h-(14 if current_frame else 12),14,METAL[grade])
	if selected:
		# Selection is independent of rarity: same outer gold corners on all.
		for x in [0.0,w-12.0]:
			for y in [0.0,h-12.0]:
				box(x,y if y==0 else y+10,12,2,"e4bd75")
				box(x if x==0 else x+10,y,2,12,"e4bd75")
