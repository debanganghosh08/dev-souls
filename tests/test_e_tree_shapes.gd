extends "res://tests/test_case.gd"
## Every kind of tree is grown in several shapes: a patch of forest wears one, a small stand mixes them, the woods seen
## from far off agree with the near ones, and all of it shares one set of meshes.

const Far := preload("res://scripts/systems/forest_far.gd")


func _wood(seed_value: int, mixed: bool) -> Forest:
	var forest := Forest.new()
	forest.auto_build = false
	forest.count = 240
	forest.radius = 90.0
	forest.seed_value = seed_value
	forest.mix_shapes = mixed
	forest.archetype_mix = {"fir": 3.0, "dead": 1.0}
	forest.rebuild()
	return forest


func _meshes(node: Node, prefix: String) -> Dictionary:
	var out: Dictionary = {}
	for child: Node in node.get_children():
		if child is MultiMeshInstance3D and String(child.name).begins_with(prefix):
			out[(child as MultiMeshInstance3D).multimesh.mesh] = true
	return out


func test_a_wood_shows_every_shape_and_costs_no_more_draws() -> void:
	var forest: Forest = _wood(5, false)
	assert_eq(_meshes(forest, "Trunk0_fir").size(), 3, "three firs")
	assert_true(_meshes(forest, "Trunk0_dead").size() >= 3, "and of the five dead ones most, in so small a wood")
	for key: Vector2i in forest.chunk_keys():
		var rows: Dictionary = forest.grounded_chunk(key)
		var kinds: Dictionary = {}
		for group: Dictionary in forest.groups_of(key, rows["positions"], rows["archetypes"]):
			assert_false(kinds.has([group["kind"], group["cell"]]), "one shape to a patch")
			kinds[[group["kind"], group["cell"]]] = true
	forest.free()


func test_a_stand_mixes_its_shapes_and_shares_the_meshes() -> void:
	var wood: Forest = _wood(5, false)
	var stand: Forest = _wood(77, true)
	var shared: Dictionary = {}
	for tree: Dictionary in wood._trees["dead"]:
		shared[tree["lod0"]["trunk"]] = true
	assert_eq(shared.size(), 5, "five dead trees")
	for mesh: Mesh in _meshes(stand, "Trunk0_dead"):
		assert_true(shared.has(mesh), "a stand with a seed of its own grows no trees of its own")
	var most: int = 0
	for key: Vector2i in stand.chunk_keys():
		var rows: Dictionary = stand.grounded_chunk(key)
		var seen: Dictionary = {}
		for group: Dictionary in stand.groups_of(key, rows["positions"], rows["archetypes"]):
			if group["kind"] == "dead":
				seen[group["shape"]] = true
		most = maxi(most, seen.size())
	assert_true(most >= 3, "dead trees side by side differ (%d shapes in one chunk)" % most)
	wood.free()
	stand.free()


func test_the_far_woods_keep_each_trees_shape() -> void:
	var forest: Forest = _wood(5, false)
	var far: Node3D = Far.new()
	far.begin(forest, Vector3.ZERO)
	while not far.work(50.0):
		pass
	for key: Vector2i in forest.planned_chunk_keys():
		var rows: Dictionary = forest.grounded_chunk(key)
		for group: Dictionary in forest.groups_of(key, rows["positions"], rows["archetypes"]):
			if group["kind"] == "fir":
				var node: Node = far.get_node_or_null("Far_fir%d_%d_%d" % [group["shape"], key.x, key.y])
				assert_not_null(node, "the far wood draws the same fir in the same chunk")
				if node != null:
					assert_eq((node as MultiMeshInstance3D).multimesh.mesh, forest.far_crown("fir", group["shape"]), "with its own crown")
	far.free()
	forest.free()


func test_a_burnt_stand_is_charred_and_no_other() -> void:
	var sites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sites/vale_cinder.json"))
	var stand: Node3D = (load("res://scenes/props/tree_stand.tscn") as PackedScene).instantiate()
	for site: Dictionary in sites["sites"]:
		for prop: Dictionary in site.get("props", []):
			if String(prop["scene"]).ends_with("tree_stand.tscn"):
				for key: String in prop["set"]:
					stand.set(key, prop["set"][key])
	stand.call("build")
	var trunks: int = 0
	for child: Node in (stand.call("forest") as Forest).get_children():
		if String(child.name).begins_with("Trunk"):
			var node := child as MultiMeshInstance3D
			var grown := node.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
			var worn := node.material_override as StandardMaterial3D
			assert_not_null(worn, "%s is charred" % child.name)
			if worn != null:
				trunks += 1
				assert_true(worn.albedo_color.get_luminance() < grown.albedo_color.get_luminance() * 0.3, "black where the others are brown")
	assert_true(trunks > 0, "there are burnt trees")
	stand.free()
