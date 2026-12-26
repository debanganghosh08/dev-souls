extends RefCounted
## W30. Lowers the player's hood and brings it back: for a hand, a hug and a kiss his face is seen. Whatever is on his head goes out
## of the picture (by its layers, for `visible` is Wardrobe's, which may dress him anew meanwhile), and in its place come his whole
## hair, the hood in a roll round his neck, and the beard, brows and eyes a closed helmet had covered. A model without these
## pieces (tools/build_men_player.py makes them) is left as it is. No class_name.

const MenLook := preload("res://scripts/systems/men_look.gd")
const FACE: Array[String] = ["Skin", "Beard", "Brows", "Lashes", "Eyes"]
const COVERS: Array[String] = ["Hood", "Hair"]
const HELMETS: Array[String] = ["Armour_head", "Fit_head"]
const SHOWN := "Bare_"
const WAS := &"bare_head_was"
const PAINT := &"bare_head_paint"


static func bare_head(model: Node3D, on: bool) -> void:
	if model == null or not is_instance_valid(model):
		return
	var skin: MeshInstance3D = model.find_child("Skin", true, false) as MeshInstance3D
	if skin == null or not MenLook.has_head(model) or skin.get_parent().get_node_or_null(^"Fit_hair") == null:
		return
	var figure: Node = skin.get_parent()
	if on:
		_off(figure, skin) # twice on is once on, over what he wears now
		_on(figure, skin)
	else:
		_off(figure, skin)


static func is_bare(model: Node3D) -> bool:
	return model != null and model.find_child(SHOWN + "hair", true, false) != null


static func _on(figure: Node, skin: MeshInstance3D) -> void:
	for node: Node in figure.get_children():
		var part: MeshInstance3D = node as MeshInstance3D
		if part != null and (COVERS.has(String(part.name)) or HELMETS.any(func(n: String) -> bool: return part.name.begins_with(n))):
			part.set_meta(WAS, part.layers)
			part.layers = 0
	for name: String in FACE:
		var own: MeshInstance3D = figure.get_node_or_null(NodePath(name)) as MeshInstance3D
		if own != null and not own.visible:
			_show(figure, own, name)
	var hair: MeshInstance3D = _show(figure, figure.get_node(^"Fit_hair") as MeshInstance3D, "hair")
	hair.set_surface_override_material(0, MenLook.paint_player(hair, 0))
	var hood: MeshInstance3D = figure.get_node_or_null(^"Hood") as MeshInstance3D
	var fold: MeshInstance3D = figure.get_node_or_null(^"Fit_hood") as MeshInstance3D
	var robe: MeshInstance3D = figure.get_node_or_null(^"Robe") as MeshInstance3D
	if hood != null and fold != null and robe != null and robe.visible: # not over the collar of a suit of plate
		_show(figure, fold, "hood").set_surface_override_material(0, hood.get_active_material(0))
	for s: int in skin.mesh.get_surface_count():
		if skin.mesh.surface_get_material(s).resource_name == "Man_head":
			skin.set_meta(PAINT, [s, skin.get_surface_override_material(s)])
			skin.set_surface_override_material(s, MenLook.paint_player(skin, s, true))


static func _off(figure: Node, skin: MeshInstance3D) -> void:
	for node: Node in figure.get_children():
		if node.name.begins_with(SHOWN):
			figure.remove_child(node)
			node.queue_free()
		elif node.has_meta(WAS):
			(node as MeshInstance3D).layers = int(node.get_meta(WAS))
			node.remove_meta(WAS)
	if skin.has_meta(PAINT):
		var had: Array = skin.get_meta(PAINT)
		skin.set_surface_override_material(int(had[0]), had[1] as Material)
		skin.remove_meta(PAINT)


static func _show(figure: Node, part: MeshInstance3D, name: String) -> MeshInstance3D:
	var made: MeshInstance3D = part.duplicate(0) as MeshInstance3D
	made.name = SHOWN + name
	made.visible = true
	made.layers = 1
	figure.add_child(made)
	return made
