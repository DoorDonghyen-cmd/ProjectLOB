extends SceneTree
## Technical export only: alpha cutout, uniform sizing and fixed chassis/feet registration.
## New poses are image-generated; no parts are procedurally redrawn here.
const ROOT := "res://assets/art/patrol_motion_20261120/"
const SPECS := {
	"hound":{"kind":"runner","cell":Vector2i(96,72),"height":51,"source":Rect2i(61,243,1152,875),"idle":Vector2i(67,51),"weights":[1.0,1.0,1.0,1.0]},
	"strider":{"kind":"evader","cell":Vector2i(80,80),"height":54,"source":Rect2i(237,105,756,1076),"idle":Vector2i(38,54),"weights":[1.1,0.9,1.1,0.9]},
	"guard":{"kind":"wall","cell":Vector2i(80,80),"height":54,"source":Rect2i(172,139,921,1038),"idle":Vector2i(48,54),"weights":[1.4,0.6,1.4,0.6]},
	"artillery":{"kind":"stance","cell":Vector2i(112,72),"height":46,"source":Rect2i(62,330,1155,712),"idle":Vector2i(75,46),"weights":[1.2,0.8,1.2,0.8]}
}

func cutout(image: Image) -> void:
	image.convert(Image.FORMAT_RGBA8)
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var c:=image.get_pixel(x,y)
			c.a=1.0 if c.a>=0.8 else 0.0
			image.set_pixel(x,y,c)

func save_frames(id: String, cell: Vector2i, weights: Array) -> void:
	var lines:=PackedStringArray([
		"[gd_resource type=\"SpriteFrames\" load_steps=7 format=3]",
		"[ext_resource type=\"Texture2D\" path=\"res://assets/art/patrol_motion_20261120/%s.png\" id=\"1\"]"%id])
	for index in range(5):
		lines.append("[sub_resource type=\"AtlasTexture\" id=\"Frame_%d\"]"%index)
		lines.append("atlas = ExtResource(\"1\")")
		lines.append("region = Rect2(%d, 0, %d, %d)"%[index*cell.x,cell.x,cell.y])
		lines.append("filter_clip = true")
	lines.append("[resource]")
	lines.append("animations = [{\"frames\": [{\"duration\": 1.0, \"texture\": SubResource(\"Frame_0\")}], \"loop\": true, \"name\": &\"idle\", \"speed\": 1.0}, {\"frames\": [")
	for index in range(4):
		lines.append("{\"duration\": %s, \"texture\": SubResource(\"Frame_%d\")}%s"%[float(weights[index]),index+1,"," if index<3 else ""])
	lines.append("], \"loop\": true, \"name\": &\"walk\", \"speed\": 10.0}]")
	FileAccess.open(ROOT+id+"_frames.tres",FileAccess.WRITE).store_string("\n".join(lines)+"\n")

func _initialize() -> void:
	var manifest: Dictionary={}
	for id in SPECS:
		var spec: Dictionary=SPECS[id]
		var path:=ProjectSettings.globalize_path("res://../docs/art/source-backups/patrol_motion_20261120/"+str(id)+".png")
		var source:=Image.load_from_file(path)
		cutout(source)
		var quarter:=Vector2i(source.get_width()/2,source.get_height()/2)
		var poses: Array[Image]=[]
		var bounds: Array[Rect2i]=[]
		var max_height:=0
		for index in range(4):
			var image: Image=source.get_region(Rect2i(Vector2i(index%2,index/2)*quarter,quarter))
			var used:=image.get_used_rect()
			assert(used.has_area())
			poses.append(image);bounds.append(used)
			max_height=maxi(max_height,used.size.y)
		var ratio:=float(spec.height)/max_height
		var cell: Vector2i=spec.cell
		var anchor:=Vector2i(cell.x/2,cell.y)
		var atlas:=Image.create(cell.x*5,cell.y,false,Image.FORMAT_RGBA8)
		var original:=Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/actor_cohesion_20261005/"+str(spec.kind)+"_grouped_v2.png"))
		cutout(original)
		var idle: Image=original.get_region(spec.source)
		idle.resize(spec.idle.x,spec.idle.y,Image.INTERPOLATE_NEAREST)
		atlas.blit_rect(idle,Rect2i(Vector2i.ZERO,idle.get_size()),anchor-Vector2i(idle.get_width()/2,idle.get_height()))
		var frame_bounds: Array=[]
		frame_bounds.append(atlas.get_region(Rect2i(Vector2i.ZERO,cell)).get_used_rect())
		for index in range(4):
			var used: Rect2i=bounds[index]
			var trim: Image=poses[index].get_region(used)
			var extent:=Vector2i(roundi(used.size.x*ratio),roundi(used.size.y*ratio))
			trim.resize(extent.x,extent.y,Image.INTERPOLATE_NEAREST)
			# Keep the sheet's registered chassis X; centering a swinging leg's
			# varying bounding box would make the body lurch sideways each frame.
			var offset:=anchor+Vector2i(roundi((used.position.x-quarter.x*0.5)*ratio),-extent.y)
			assert(Rect2i(Vector2i.ZERO,cell).encloses(Rect2i(offset,extent)),"walk frame clipped: "+str(id))
			atlas.blit_rect(trim,Rect2i(Vector2i.ZERO,extent),Vector2i((index+1)*cell.x,0)+offset)
			frame_bounds.append(Rect2i(offset,extent))
		assert(atlas.save_png(ROOT+str(id)+".png")==OK)
		save_frames(str(id),cell,spec.weights)
		manifest[id]={"kind":spec.kind,"cell":[cell.x,cell.y],"anchor":[anchor.x,anchor.y],"scale":2,"weights":spec.weights,"height":spec.height,"source_size":[source.get_width(),source.get_height()],"source_cells":[quarter.x,quarter.y],"uniform_scale":ratio,"bounds":frame_bounds.map(func(r):return [r.position.x,r.position.y,r.size.x,r.size.y])}
		print("BAKE %s native=%s poses=1+4 scale=%f bounds=%s" % [id,cell,ratio,frame_bounds])
	FileAccess.open(ROOT+"registration.json",FileAccess.WRITE).store_string(JSON.stringify(manifest,"  "))
	quit()
