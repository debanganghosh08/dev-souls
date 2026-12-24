extends "res://tests/test_case.gd"
## The ground cut on worker threads (terrain_job.gd) must be the ground step_build() cuts in one thread: same chunks,
## same vertices, same triangles to stand on. step_workers() stands in for a frame of play.

const VALE := "res://data/areas/vale.json"

var _data: Dictionary = {}
var _nodes: Array[Node] = []


func setup() -> void:
	_data = Terrain.load_data(VALE)


func teardown() -> void:
	for node: Node in _nodes:
		node.free()


func test_the_workers_cut_the_same_ground() -> void:
	var at := Vector3(-120.0, 0.0, 200.0)
	var one: Terrain = _terrain()
	one.begin_build(at)
	while one.step_build() > 0:
		pass
	var many: Terrain = _terrain()
	many.begin_build(at)
	assert_false(many.is_built(), "there is something left for the workers")
	var most: int = 0
	var frames: int = _settle(many)
	assert_true(many.is_built(), "the queue drained and nothing is still in the air (%d frames)" % frames)
	assert_eq(many.built_count(), one.built_count(), "as many chunks as one thread builds")
	var solid: int = 0
	for j: int in 32:
		for i: int in 32:
			var key := Vector2i(i, j)
			assert_eq(many.has_chunk(key), one.has_chunk(key), "chunk %s is there or not, alike" % key)
			if not one.has_chunk(key):
				continue
			most += 1
			assert_true(many.chunk_grid(key) == one.chunk_grid(key), "grid of %s" % key)
			for level: int in one.lod_levels():
				assert_true(_vertices(many, key, level) == _vertices(one, key, level), "LOD%d of %s" % [level, key])
			assert_eq(_faces(many, key).size(), _faces(one, key).size(), "%s is as solid" % key)
			assert_true(_faces(many, key) == _faces(one, key), "and of the same triangles")
			solid += 1 if _faces(one, key).size() > 0 else 0
	assert_true(most > 20 and solid > 3, "the comparison had something to compare (%d chunks, %d solid)" % [most, solid])


func test_what_the_player_has_left_behind_is_not_hung() -> void:
	var t: Terrain = _terrain()
	t.begin_build(Vector3(-400.0, 0.0, -400.0))
	t.step_workers()
	t.update_streaming(Vector3(400.0, 0.0, 400.0))
	_settle(t)
	for j: int in 32:
		for i: int in 32:
			if t.has_chunk(Vector2i(i, j)):
				var c := Vector3(float(i) * 64.0 - t.heightfield.size() * 0.5 + 32.0, 0.0, float(j) * 64.0 - t.heightfield.size() * 0.5 + 32.0)
				assert_true(c.distance_to(Vector3(400.0, 0.0, 400.0)) <= t.free_radius, "chunk %d,%d belongs here" % [i, j])
	assert_true(t.has_chunk(t.chunk_key_at(Vector3(400.0, 0.0, 400.0))), "the ground underfoot is there")


func _settle(t: Terrain) -> int:
	var frames: int = 0
	while not t.is_built() and frames < 20000:
		t.step_workers()
		OS.delay_usec(200)
		frames += 1
	return frames


func _terrain() -> Terrain:
	var t := Terrain.new()
	t.auto_build = false
	t.build_radius = 200.0
	t.free_radius = 264.0
	t.collision_radius = 60.0
	t.lod0_spacing = 4.0
	t.configure(_data, false)
	_nodes.append(t)
	return t


func _vertices(t: Terrain, key: Vector2i, level: int) -> PackedVector3Array:
	var mi: MeshInstance3D = t.chunk_root(key).get_node_or_null("LOD%d" % level) as MeshInstance3D
	return PackedVector3Array() if mi == null else TerrainMesh.vertices(mi.mesh as ArrayMesh)


func _faces(t: Terrain, key: Vector2i) -> PackedVector3Array:
	var body: Node = t.chunk_root(key).get_node_or_null(^"Collision")
	return PackedVector3Array() if body == null else ((body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
