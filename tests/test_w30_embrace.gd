extends "res://tests/test_case.gd"
## W30: what a man does in an embrace (bare_head.gd, men_lids.gd, romance/poses.gd): the hood down and up again, eyes shut,
## face and palm known. Without the built glbs (assets/ is git-ignored) there is nothing to check.

const MenLook := preload("res://scripts/systems/men_look.gd")
const BareHead := preload("res://scripts/systems/bare_head.gd")
const Poses := preload("res://scripts/systems/romance/poses.gd")
const Lids := preload("res://scripts/systems/men_lids.gd")
const CHARACTERS := "res://assets/models/characters/%s.glb"
const PLAYER := "wanderer"

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _raw(body: String) -> Node:
	if not ResourceLoader.exists(CHARACTERS % body):
		return null
	var made: Node = (load(CHARACTERS % body) as PackedScene).instantiate()
	_nodes.append(made)
	return made


func _part(model: Node, name: String) -> MeshInstance3D:
	return model.find_child(name, true, false) as MeshInstance3D


func _head_of(figure: Node) -> Dictionary:
	var out: Dictionary = {}
	for node: Node in figure.get_children():
		var part: MeshInstance3D = node as MeshInstance3D
		if part != null:
			out[String(part.name)] = [part.visible, part.layers, part.get_surface_override_material(0)]
	return out


func _seen(figure: Node, name: String) -> bool:
	var part: MeshInstance3D = figure.get_node_or_null(NodePath(name)) as MeshInstance3D
	return part != null and part.visible and part.layers != 0


func test_the_hood_goes_down_and_comes_back() -> void:
	var model: Node3D = _raw(PLAYER) as Node3D
	if model == null or not MenLook.has_head(model):
		return
	var figure: Node = _part(model, "Skin").get_parent()
	HumanLook.dress(figure, {}, "w30_bare")
	var before: Dictionary = _head_of(figure)
	BareHead.bare_head(model, true)
	BareHead.bare_head(model, true)
	assert_true(BareHead.is_bare(model), "his head is bare")
	assert_false(_seen(figure, "Hood"), "the hood is off")
	assert_false(_seen(figure, "Hair"), "and the hair trimmed for it")
	for name: String in ["Bare_hair", "Bare_hood", "Beard", "Eyes", "Lashes", "Skin"]:
		assert_true(_seen(figure, name), "%s is seen" % name)
	assert_not_null((figure.get_node(^"Bare_hood") as MeshInstance3D).get_surface_override_material(0), "the folded hood is of its own cloth")
	BareHead.bare_head(model, false)
	BareHead.bare_head(model, false)
	assert_eq(_head_of(figure), before, "all is as it was, and nothing is left over")


## A closed helmet put on before, taken off meanwhile, and another put on: afterwards he wears what Wardrobe last gave him.
func test_a_helmet_comes_off_for_it_too() -> void:
	var model: Node3D = _raw(PLAYER) as Node3D
	if model == null or not MenLook.has_head(model):
		return
	var figure: Node = _part(model, "Skin").get_parent()
	HumanLook.dress(figure, {}, "w30_bare")
	var helmet: MeshInstance3D = figure.get_node(^"Fit_head_iron").duplicate() as MeshInstance3D
	helmet.name = "Armour_head"
	helmet.visible = true
	figure.add_child(helmet)
	for name: String in ["Hood", "Hair", "Beard", "Eyes"]:
		(figure.get_node(NodePath(name)) as Node3D).visible = false
	BareHead.bare_head(model, true)
	assert_false(_seen(figure, "Armour_head"), "the helmet is off")
	for name: String in ["Bare_Beard", "Bare_Eyes", "Bare_hair"]:
		assert_true(_seen(figure, name), "%s is seen instead" % name)
	helmet.free()
	for name: String in ["Hood", "Hair", "Beard", "Eyes"]:
		(figure.get_node(NodePath(name)) as Node3D).visible = true
	BareHead.bare_head(model, false)
	for name: String in ["Hood", "Hair", "Beard", "Eyes"]:
		assert_true(_seen(figure, name), "%s is back, as he now wears it" % name)
	assert_false(BareHead.is_bare(model), "nothing of the bare head is left")


## What poses.gd builds on: the face of a figure at rest looks ahead (not up), and the joints it takes for knuckles lie apart.
func test_a_pose_knows_the_face_and_the_palm() -> void:
	for body: String in [PLAYER, "folk_man", "folk_w_slim"] as Array[String]:
		var model: Node3D = _raw(body) as Node3D
		if model == null:
			continue
		var bones: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var frame := Transform3D.IDENTITY
		var up: Node = bones
		while up is Node3D:
			frame = (up as Node3D).transform * frame
			up = up.get_parent()
		var pose: SkeletonModifier3D = Poses.on(bones, bones, "kiss", true)
		assert_true(bool(pose.call(&"whole")), "%s has every bone of a pose" % body)
		var face: Vector3 = pose.call(&"_face", bones, frame)
		assert_true(face.z > 0.9 and absf(face.y) < 0.2, "%s looks ahead (%s)" % [body, face])
		var named: Dictionary = pose.get(&"_b")
		for side: String in ["L", "R"]:
			var a: Vector3 = frame * bones.get_bone_global_rest(int(named["Index2" + side])).origin
			var b: Vector3 = frame * bones.get_bone_global_rest(int(named["Pinky2" + side])).origin
			assert_true(a.distance_to(b) > 0.03, "%s: a palm has a breadth" % body)


func test_his_eyes_close_and_open() -> void:
	for body: String in MenLook.BODIES + ([PLAYER] as Array[String]):
		var model: Node = _raw(body)
		if model == null or not MenLook.has_head(model):
			continue
		var skin: MeshInstance3D = _part(model, "Skin")
		var at: int = skin.find_blend_shape_by_name(Lids.SHUT)
		assert_true(at >= 0, "%s can close his eyes" % body)
		if at >= 0:
			Lids.close(skin.get_parent(), 1.0)
			assert_eq(skin.get_blend_shape_value(at), 1.0, "%s: closed" % body)
			Lids.close(skin.get_parent(), 0.0)
			assert_eq(skin.get_blend_shape_value(at), 0.0, "%s: open" % body)
