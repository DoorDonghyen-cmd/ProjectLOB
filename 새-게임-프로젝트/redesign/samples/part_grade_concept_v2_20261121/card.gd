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
		# No rarity words, ordinal bars, or reserved header-label strip.
		# The card's material and stepped outer silhouette carry the hierarchy.
		if grade==0:
			box(0,0,w,h,"10110f")
		elif grade==1:
			draw_colored_polygon(PackedVector2Array([Vector2(6,0),Vector2(w-6,0),Vector2(w,6),Vector2(w,h-6),Vector2(w-6,h),Vector2(6,h),Vector2(0,h-6),Vector2(0,6)]),Color("10110f"))
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(10,0),Vector2(w-10,0),Vector2(w-10,4),Vector2(w-4,4),Vector2(w-4,10),Vector2(w,10),Vector2(w,h-10),Vector2(w-4,h-10),Vector2(w-4,h-4),Vector2(w-10,h-4),Vector2(w-10,h),Vector2(10,h),Vector2(10,h-4),Vector2(4,h-4),Vector2(4,h-10),Vector2(0,h-10),Vector2(0,10),Vector2(4,10),Vector2(4,4),Vector2(10,4)]),Color("10110f"))
		match grade:
			0:
				# Folded sheet steel: thin edging, quiet flat face, two screws.
				box(2,2,w-4,h-4,"51544c")
				box(3,3,w-6,h-7,"242723")
				box(4,4,w-8,5,"343831")
				box(4,4,w-8,1,"93968a")
				box(5,11,w-10,h-61,"1c201c")
				box(7,h-48,w-14,1,"44483e")
				box(4,h-4,w-8,2,"181a16")
				bolt(7,8,"73786b")
				bolt(w-10,h-11,"73786b")
			1:
				# Copper rails and stepped shoulders are visible at a glance.
				box(6,1,w-12,h-2,"6b4b31")
				box(1,6,w-2,h-12,"6b4b31")
				box(6,2,w-12,4,"c49a63")
				box(2,7,4,h-14,"c49a63")
				box(w-6,7,4,h-14,"87623e")
				box(6,h-6,w-12,4,"493522")
				box(6,6,w-12,h-12,"30291e")
				box(8,8,w-16,5,"4b3826")
				box(8,15,w-16,h-65,"20221c")
				# Cast top saddle: a physical fitting, not a grade symbol.
				box(w*0.5-17,2,34,4,"d0a877")
				box(w*0.5-12,6,24,6,"997246")
				box(w*0.5-7,11,14,4,"6a4e31")
				box(w*0.5-5,6,10,4,"473b2b")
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
				# Interlocked ceramic armor has a much broader, stepped silhouette.
				box(10,1,w-20,h-2,"70695a")
				box(1,10,w-2,h-20,"70695a")
				box(10,2,w-20,5,"e1d6bb")
				box(2,10,7,h-20,"d6cbae")
				box(w-9,10,7,h-20,"a49a82")
				box(10,h-7,w-20,5,"9a8f76")
				box(9,9,w-18,h-18,"27231f")
				box(12,8,w-24,6,"663e35")
				box(14,8,w-28,2,"ad7562")
				box(11,16,w-22,h-66,"1c1e1b")
				box(12,h-48,w-24,2,"a2987e")
				box(11,h-45,w-22,34,"382720")
				# Four substantial stepped caps, unlike the rare's paired clips.
				for x in [4.0,w-22.0]:
					for y in [6.0,h-22.0]:
						box(x,y+3,18,12,"b5aa91")
						box(x+4,y,14,5,"e1d6bb")
						box(x+2,y+6,3,8,"7f7664")
						bolt(x+8,y+7,"897e66")
				# A single sealed top clasp and bottom locking shoe, no 1/2/3 code.
				box(w*0.5-13,1,26,5,"e1d6bb")
				box(w*0.5-9,6,18,12,"baae90")
				box(w*0.5-5,6,10,10,"754439")
				box(w*0.5-3,7,6,6,"a26951")
				box(w-13,47,8,18,"5e372f")
				box(w-11,48,4,14,"985b48")
				box(w-10,52,2,6,"c09872")
				box(w*0.5-16,h-10,32,8,"a39a80")
				box(w*0.5-10,h-9,20,4,"53463a")
				box(w*0.5-7,h-8,14,2,"c8bc9e")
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
