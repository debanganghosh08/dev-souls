extends "res://tests/test_case.gd"
## The beasts in their coats (tools/build_beasts.py, coat_look.gd) and the hay they are fed on.

const CoatLook := preload("res://scripts/systems/coat_look.gd")
const Hay := preload("res://scripts/systems/structures/kit_hay.gd")
const BEASTS: Array[String] = ["wolf", "rat", "bat", "giant_spider", "boss_weaver"]

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func test_every_beast_that_has_hair_wears_it() -> void:
	var kinds: Dictionary = EnemyTable.read("res://data/enemies.json")["kinds"]
	for id: String in BEASTS:
		var look: Dictionary = kinds[id]["look"]
		assert_true(CoatLook.is_coat(str(look["model"])), "%s wears a coat" % id)
		if not ResourceLoader.exists("res://assets/models/" + str(look["model"])):
			continue
		var model: Node3D = CastLook.build(look, id)
		_nodes.append(model)
		var clips: PackedStringArray = CastLook.player_of(model).get_animation_list()
		for use: String in kinds[id]["clips"]:
			assert_true(_has(clips, str(kinds[id]["clips"][use])), "%s can %s (%s)" % [id, use, kinds[id]["clips"][use]])
		for move: Dictionary in kinds[id]["moves"]:
			assert_true(_has(clips, str(move["clip"])), "%s can %s" % [id, move["id"]])
		var fur: MeshInstance3D = model.find_children("Fur", "MeshInstance3D", true, false)[0] as MeshInstance3D
		assert_eq(fur.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "hair casts no shadow of its own")
		assert_true(fur.visibility_range_end > 0.0, "and is let go when it cannot be seen")
		assert_not_null(fur.skin, "it moves with the body")
		var shells: int = 0
		var pass_: Material = fur.material_override
		while pass_ != null:
			shells += 1
			pass_ = pass_.next_pass
		assert_eq(shells, CoatLook.SHELLS, "%s's coat is %d hairs deep" % [id, CoatLook.SHELLS])


func test_the_deer_is_dressed_and_can_burn_away() -> void:
	var deer: Node = (load("res://scenes/creatures/deer.tscn") as PackedScene).instantiate()
	_nodes.append(deer)
	var model: Node = deer.get_node_or_null(^"Body/Model")
	if model == null or model.find_children("*", "MeshInstance3D", true, false).is_empty():
		return
	assert_true(CoatLook.is_coat(model.scene_file_path), "the deer has the new body")
	CoatLook.dress(model, {}, "creature")
	for part: Node in model.find_children("*", "MeshInstance3D", true, false):
		assert_true(CoatLook.is_dressed(part as GeometryInstance3D), "%s fades by its own shader" % part.name)


func test_a_haystack_is_hay_and_thins_out_far_off() -> void:
	var mesh: ArrayMesh = Hay.stack(1.1, 1.8, 1.8, "test")
	assert_eq(mesh.surface_get_material(0), Hay.material(), "it is made of hay")
	var box: AABB = mesh.get_aabb()
	assert_true(box.position.y < -1.7, "its foot goes down into the ground")
	assert_true(box.end.y > 1.75 and box.end.y < 2.3, "it stands as tall as asked (%.2f)" % box.end.y)
	assert_true(box.size.x < 1.1 * 3.6, "and does not sprawl (%.2f)" % box.size.x)


func _has(clips: PackedStringArray, want: String) -> bool:
	if want == "":
		return true
	for clip: String in clips:
		if clip == want or clip.ends_with("|" + want):
			return true
	return false
