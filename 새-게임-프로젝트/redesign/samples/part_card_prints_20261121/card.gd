@tool
extends Control
## Art-direction study only: actual part sprite/type over separate printed material.
const FONT = preload("res://redesign/combat_pixel_font.tres")
const Art = preload("res://redesign/part_equipment_art.gd")
const Data = preload("res://redesign/content.gd")
@export_enum("A","B") var family: String="A"
@export_range(0,2) var grade := 0
@export var part_id := "lens"
@export var selected := false
static var plates: Dictionary={}

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func plate() -> Texture2D:
	var key := family+"_"+str(grade)
	if not plates.has(key):
		# Direct PNG loading keeps these unapproved materials out of production imports.
		var path := ProjectSettings.globalize_path("res://redesign/samples/part_card_prints_20261121/art/"+key+".png")
		var raw := Image.load_from_file(path)
		if raw!=null: plates[key]=ImageTexture.create_from_image(raw)
	return plates.get(key) as Texture2D

func centered(text: String,y: float,pixels: int,color: Color) -> void:
	var width := FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	draw_string(FONT,Vector2(floor((size.x-width)*0.5),y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,color)

func _draw() -> void:
	var texture := plate()
	if texture!=null: draw_texture_rect(texture,Rect2(Vector2.ZERO,size),false)
	var image := Art.texture(part_id,"card")
	if image!=null:
		var extent := image.get_size()*3.0
		draw_texture_rect(image,Rect2((Vector2(size.x*0.5,58)-extent*0.5).floor(),extent),false)
	var item: Dictionary=Data.PARTS[part_id]
	centered(str(item.name),size.y-21,16,Color("f0e6d0"))
	centered(str(item.value),size.y-5,14,Color("d1c4aa"))
	if selected:
		for x in [0.0,size.x-10.0]:
			for y in [0.0,size.y-10.0]:
				draw_rect(Rect2(x,y if y==0 else y+8,10,2),Color("f3d7a0"))
				draw_rect(Rect2(x if x==0 else x+8,y,2,10),Color("f3d7a0"))
