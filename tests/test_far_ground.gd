extends "res://tests/test_case.gd"
## The land beyond the streamed chunks (Terrain._build_far): one coarse mesh of the whole area that is out of
## sight exactly where chunks stand, so the ridge and the other islands never end in mid-air.

const AREA := "res://data/areas/vale.json"

var _terrain: Terrain


func _start() -> void:
	teardown()
	_terrain = Terrain.new()
	_terrain.build_radius = 260.0
	_terrain.free_radius = 320.0
	_terrain.configure(Terrain.load_data(AREA))


func teardown() -> void:
	if _terrain != null:
		_terrain.free()
		_terrain = null


func _far() -> MeshInstance3D:
	return _terrain.get_node_or_null(^"Far") as MeshInstance3D


func _hole() -> Vector3:
	return _far().get_instance_shader_parameter(&"far_hole")


## True when every point of the circle's rim and inside it lies on a chunk that is there.
func _covered(centre: Vector3, radius: float) -> bool:
	for ring: int in 6:
		for i: int in 48:
			var p: Vector3 = centre + Vector3(radius * float(ring + 1) / 6.0, 0.0, 0.0).rotated(Vector3.UP, TAU * float(i) / 48.0)
			if not _terrain.has_chunk(_terrain.chunk_key_at(p)):
				return false
	return true


func test_the_far_ground_covers_the_whole_area_and_lies_on_the_land() -> void:
	_start()
	_terrain.begin_build(Vector3.ZERO)
	assert_not_null(_far(), "there is a far ground")
	var box: AABB = _far().mesh.get_aabb()
	assert_true(box.size.x >= 2047.0 and box.size.z >= 2047.0, "as wide as the area (%s)" % str(box.size))
	assert_eq(_far().cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "it casts nothing")
	var worst: float = 0.0
	for v: Vector3 in TerrainMesh.vertices(_far().mesh as ArrayMesh):
		worst = maxf(worst, absf(v.y - _terrain.height_at(v.x + _far().position.x, v.z + _far().position.z)))
	assert_true(worst < 0.02, "every point of it is on the ground (%.3f m off)" % worst)


func test_it_opens_only_where_chunks_stand() -> void:
	_start()
	_terrain.begin_build(Vector3.ZERO)
	var early: float = _hole().z
	assert_true(early > 50.0 and early < 200.0, "while the queue is long the hole is small (%.0f m)" % early)
	assert_true(_covered(Vector3.ZERO, early), "and has a chunk everywhere in it")
	while not _terrain.queued_keys().is_empty():
		_terrain.step_build()
	assert_true(_hole().z > early and _hole().z < _terrain.build_radius, "it opens as they are built (%.0f m)" % _hole().z)
	assert_true(_covered(Vector3.ZERO, _hole().z), "never past the last of them")
	assert_false(_covered(Vector3.ZERO, _hole().z + 120.0), "beyond it there are none: the far ground is all there is")


func test_it_moves_with_the_player() -> void:
	_start()
	_terrain.begin_build(Vector3.ZERO)
	_terrain.update_streaming(Vector3(480.0, 0.0, 300.0))
	assert_true(Vector2(_hole().x, _hole().y).distance_to(Vector2(480.0, 300.0)) < 1.0, "the hole is round the player (%s)" % str(_hole()))
	assert_true(_covered(Vector3(480.0, 0.0, 300.0), _hole().z), "and is filled at once, before the queue has run")
