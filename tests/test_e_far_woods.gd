extends "res://tests/test_case.gd"
## The Rim Woods and the woods seen from far off: a plan that is the same every time, trees that stand on the
## ground the level allows, and far crowns that begin where the streamed forest ends.

const Ring := preload("res://scripts/systems/forest_ring.gd")
const Far := preload("res://scripts/systems/forest_far.gd")
const GROVES := "res://data/forest/vale_groves.json"
const MIX := {"fir": 5.0, "pine": 4.0, "dead": 1.5}

var _forest: Forest
var _far: Node3D


func setup() -> void:
	_forest = Forest.new()
	_forest.auto_build = false
	_forest.archetype_mix = MIX
	_forest.count = 80
	_forest.radius = 120.0
	_forest.groves_path = ""
	_forest.stream_build_radius = 60.0
	_forest.stream_free_radius = 90.0
	_forest.cull_distance = 220.0
	_forest.height_sampler = func(x: float, _z: float) -> float: return x * 0.1
	_forest.placement_filter = func(x: float, _z: float) -> bool: return x < 50.0
	_forest.rebuild()
	_far = Far.new()
	_far.call(&"begin", _forest, Vector3.ZERO)
	while not _far.call(&"work", 50.0):
		pass


func teardown() -> void:
	_far.free()
	_forest.free()


func test_the_rim_woods_are_planned_the_same_every_time_and_inside_their_ring() -> void:
	var a: Dictionary = Ring.plan_all(GROVES, 20261024, MIX)
	var at: PackedVector3Array = a["positions"]
	assert_eq(hash(a), hash(Ring.plan_all(GROVES, 20261024, MIX)), "one seed, one wood")
	assert_true(at.size() > 1500 and at.size() < 6000, "a hillside of trees, not a hedge and not a wall (%d)" % at.size())
	for p: Vector3 in at:
		var d: float = Vector2(p.x, p.z).length()
		if d < 398.0 or d > 512.0:
			assert_true(false, "a tree %.0f m out is off its ring" % d)
			break
	for key: String in ["archetypes", "yaws", "scales"]:
		assert_eq(a[key].size(), at.size(), "%s has a row for every tree" % key)


func test_no_ring_asks_for_no_trees() -> void:
	assert_eq((Ring.plan_all("", 1, MIX)["positions"] as PackedVector3Array).size(), 0, "no file")
	assert_eq((Ring.plan({"inner": 10.0, "outer": 5.0}, 1, MIX)["positions"] as PackedVector3Array).size(), 0, "a ring inside out")
	assert_eq((Ring.plan({"inner": 5.0, "outer": 90.0}, 1, {})["positions"] as PackedVector3Array).size(), 0, "nothing to plant")


func test_far_crowns_stand_where_the_trees_do_and_begin_where_the_forest_ends() -> void:
	var crowned: int = 0
	for key: Vector2i in _forest.planned_chunk_keys():
		for kind: String in _forest.grounded_chunk(key)["archetypes"]:
			crowned += 1 if _forest.far_crown(kind).get_surface_count() > 0 else 0
	assert_true(crowned > 20, "the test wood has trees with crowns (%d)" % crowned)
	assert_eq(int(_far.call(&"trees")), crowned, "every crowned tree the level allows is seen from afar, resident or not")
	for node: Node in _far.get_children():
		var m := node as MultiMeshInstance3D
		assert_true(m.visibility_range_begin > 180.0 and m.visibility_range_begin <= _forest.cull_distance, "%s starts at the edge of the streamed wood (%.0f m)" % [m.name, m.visibility_range_begin])
		assert_eq(m.visibility_range_end, 0.0, "and never ends")
		assert_eq(m.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadows from out there")


func test_streaming_a_chunk_still_grows_what_the_plan_says() -> void:
	_forest.settle(Vector3.ZERO)
	for key: Vector2i in _forest.chunk_keys():
		assert_eq(_forest.chunk_tree_count(key), (_forest.grounded_chunk(key)["positions"] as PackedVector3Array).size(), "chunk %s" % key)
