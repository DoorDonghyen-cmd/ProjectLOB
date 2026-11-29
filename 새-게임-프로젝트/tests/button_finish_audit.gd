extends "res://tests/art_finish_review.gd"
## Native production controls, not inferred from authored minimum sizes alone.
var button_inventory:Array=[]

func photo(label:String) -> void:
	await super.photo(label)
	var buttons:Array=[]
	for node in host.find_children("*","Button",true,false):
		var b:=node as Button
		if not b.is_visible_in_tree():continue
		var t:Transform2D=b.get_viewport().get_final_transform()*b.get_global_transform_with_canvas()
		var rect:Rect2=t*Rect2(Vector2.ZERO,b.size)
		if not Rect2(Vector2.ZERO,Vector2(root.size)).intersects(rect):continue
		var style:=b.get_theme_stylebox("normal")
		buttons.append({"path":str(host.get_path_to(b)),"name":str(b.name),"text":b.text,"rect":[rect.position.x,rect.position.y,rect.size.x,rect.size.y],"logical_size":[b.size.x,b.size.y],"minimum":[b.custom_minimum_size.x,b.custom_minimum_size.y],"combined_minimum":[b.get_combined_minimum_size().x,b.get_combined_minimum_size().y],"flags":[b.size_flags_horizontal,b.size_flags_vertical],"parent":b.get_parent().get_class(),"variation":str(b.theme_type_variation),"theme":b.theme.resource_path if b.theme!=null else "inherited","script":b.get_script().resource_path if b.get_script()!=null else "","disabled":b.disabled,"font":b.get_theme_font_size("font_size"),"face":str(style.bg_color) if style is StyleBoxFlat else style.get_class()})
	button_inventory.append({"screen":label,"window":[root.size.x,root.size.y],"buttons":buttons})
	FileAccess.open(output.path_join("buttons.json"),FileAccess.WRITE).store_string(JSON.stringify(button_inventory,"\t"))
