extends "res://tests/test_case.gd"
## W22-A: terrain mesh streaming. Pure node logic driven by hand on the real vale.json heightfield with no
## scene tree: update_streaming(pos) stands in for the player and step_build() for a frame. Chunks are
## sampled at 8 m (8 cells a side) so one costs well under a millisecond; only the determinism test uses
## the live 2 m spacing, because that is the mesh the player actually sees. Every assertion names the
## broken input it would catch.

const VALE := "res://data/areas/vale.json"
const CHUNK := 64.0

var _data: Dictionary = {}
var _half: float = 512.0
var _nodes: Array[Node] = []


func setup() -> void:
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(VALE))
	_data = json.data
	_half = float(_data["size"]) * 0.5


func teardown() -> void:
	for node: Node in _nodes:
		node.free()


func test_begin_build_primes_the_ground_under_the_spawn_before_the_first_frame() -> void:
	var t: Terrain = _terrain(200.0, 264.0)
	var spawn := Vector3(100.0, 5.0, -60.0)
	t.begin_build(spawn)
	var key: Vector2i = t.chunk_key_at(spawn)
	assert_true(t.has_chunk(key), "the spawn chunk exists before any frame ran")
	assert_not_null(t.chunk_root(key).get_node_or_null(^"Collision"), "and it already carries collision")
	for k: Vector2i in _keys_within(spawn, 40.0 + CHUNK * 0.5):
		assert_true(t.has_chunk(k), "chunk %s within collision reach was primed synchronously" % k)
	# Negative control: the prime is the near field only. A chunk inside build_radius but outside collision
	# reach is queued, not built -- building the whole disc here would be the eager load this replaces.
	var far_key: Vector2i = t.chunk_key_at(spawn + Vector3(150.0, 0.0, 0.0))
	assert_false(t.has_chunk(far_key), "a chunk 150 m out waits for the queue")
	assert_true(t.queued_keys().has(far_key), "and is in the queue")
	assert_false(t.is_built(), "the first fill is not finished while the queue holds work")


func test_the_queue_is_nearest_first_and_follows_the_player() -> void:
	var t: Terrain = _terrain(300.0, 364.0, 0.0)
	var origin := Vector3.ZERO
	t.begin_build(origin)
	var order: Array[Vector2i] = t.queued_keys()
	assert_true(order.size() > 20, "there is a queue to order (%d)" % order.size())
	assert_true(_nearest_first(order, origin), "queued chunks are sorted nearest-first from the spawn")
	var last: float = 0.0
	var in_order: bool = true
	for n: int in 12:
		var next: Vector2i = t.queued_keys()[0]
		t.step_build()
		var d: float = _centre(next).distance_to(origin)
		in_order = in_order and t.has_chunk(next) and d >= last - 0.001
		last = d
	assert_true(in_order, "twelve steps built the twelve nearest pending chunks, nearest first")
	# Negative control: the flat row-major queue this replaces starts at the map corner and fails the check.
	var fifo: Array[Vector2i] = []
	for j: int in 4:
		for i: int in 4:
			fifo.append(Vector2i(i, j))
	assert_false(_nearest_first(fifo, origin), "a row-major queue is not nearest-first")
	# Moving the player re-sorts what is pending toward the new position and primes the chunk underfoot
	# even with collision_radius 0 (a radius smaller than a chunk must not leave the player over a hole).
	var there := Vector3(210.0, 0.0, 190.0)
	t.update_streaming(there)
	assert_true(t.has_chunk(t.chunk_key_at(there)), "the chunk under the player exists at once")
	var after: Array[Vector2i] = t.queued_keys()
	assert_true(_nearest_first(after, there), "after the move the queue is nearest-first from the new position")
	assert_eq(after[0], _nearest_missing(t, there), "the head of the queue is the nearest unbuilt chunk")


func test_chunks_inside_the_build_radius_exist_and_those_beyond_it_are_never_built() -> void:
	var t: Terrain = _terrain(200.0, 264.0)
	var at := Vector3(-100.0, 0.0, 150.0)
	t.begin_build(at)
	_drain(t)
	assert_true(t.is_built(), "the queue drained")
	var inside: int = 0
	var outside: int = 0
	for j: int in _per_side():
		for i: int in _per_side():
			var key := Vector2i(i, j)
			var d: float = _centre(key).distance_to(at)
			if d <= 200.0:
				inside += 1
				assert_true(t.has_chunk(key), "chunk %s at %.0f m is inside build_radius and resident" % [key, d])
			elif d > 264.0:
				outside += 1
				assert_false(t.has_chunk(key), "chunk %s at %.0f m is beyond free_radius and absent" % [key, d])
	assert_true(inside > 20 and outside > 100, "the check covered both sides (%d in, %d out)" % [inside, outside])
	assert_eq(t.built_count(), inside, "nothing outside build_radius was built from a standing start")
	# Negative control: the eager build had every chunk resident.
	assert_true(t.built_count() < t.chunk_count(), "resident %d of %d" % [t.built_count(), t.chunk_count()])


func test_a_chunk_left_behind_is_released_with_its_grid_and_meshes() -> void:
	var t: Terrain = _terrain(200.0, 264.0)
	var a := Vector3(-400.0, 0.0, 0.0)
	t.begin_build(a)
	_drain(t)
	var key: Vector2i = t.chunk_key_at(a)
	var root: Node3D = t.chunk_root(key)
	assert_not_null(root, "the chunk under A is resident before the player leaves")
	assert_true(t.chunk_grid(key).size() > 0, "it holds a sampled grid")
	assert_true(TerrainMesh.vertices((root.get_node(^"LOD0") as MeshInstance3D).mesh).size() > 0, "and LOD meshes")
	var verts_before: int = int(t.stats()["lod0_vertices"])
	assert_eq(t.get_child_count(), t.built_count(), "every child of the terrain is a resident chunk")
	# Chunk (-288, 32) is 116 m from A and 190 m from B: inside the free radius both times, so it must
	# survive the move as the SAME node, not be freed and rebuilt.
	var kept: Vector2i = t.chunk_key_at(Vector3(-288.0, 0.0, 32.0))
	var kept_root: Node3D = t.chunk_root(kept)
	assert_not_null(kept_root, "the chunk that will be kept is resident from A")
	var b := Vector3(-100.0, 0.0, 0.0)  # 300 m on: the chunk under A is 317 m away, beyond free_radius
	t.update_streaming(b)
	assert_false(t.has_chunk(key), "the chunk under A is no longer resident")
	assert_null(t.chunk_root(key), "its root is gone from the terrain's book")
	assert_true(t.chunk_grid(key).is_empty(), "its grid is dropped")
	assert_null(root.get_parent(), "the root is detached from the terrain")
	assert_true(root.is_queued_for_deletion(), "and queued for deletion with its LOD meshes and body")
	assert_eq(t.get_child_count(), t.built_count(), "no orphan chunk node remains under the terrain")
	var s: Dictionary = t.stats()
	assert_true(int(s["freed"]) >= 1, "stats count the release (%s)" % s["freed"])
	assert_true(int(s["lod0_vertices"]) < verts_before, "resident vertex count fell (%d from %d)" % [s["lod0_vertices"], verts_before])
	_drain(t)
	assert_true(t.has_chunk(t.chunk_key_at(b)), "the ground under B is resident instead")
	# Negative control: the chunk inside free_radius of both positions is the same node as before, still
	# parented -- a free-everything-and-rebuild implementation would pass the checks above and fail this.
	assert_eq(t.chunk_root(kept), kept_root, "the chunk 190 m behind the player was kept, not rebuilt")
	assert_eq(kept_root.get_parent(), t, "and is still parented to the terrain")


func test_pacing_a_boundary_does_not_rebuild_or_free_anything() -> void:
	# The chunk centred on world (160, 32): 163 m from A, inside build_radius; 222 m from B, inside the gap
	# between build_radius and free_radius. Walking A -> B -> A ... must leave it alone. The key is derived
	# from the live size (it was hard-coded against a 1024 m world once and rotted when W22-C made it 2048).
	var t: Terrain = _terrain(200.0, 264.0)
	var a := Vector3.ZERO
	var b := Vector3(-60.0, 0.0, 0.0)
	var band_centre := Vector3(160.0, 0.0, 32.0)
	var key: Vector2i = t.chunk_key_at(band_centre)
	assert_true(_centre(key).is_equal_approx(band_centre), "chunk %s is centred on %s in a %.0f m world" % [key, band_centre, _half * 2.0])
	var d_b: float = _centre(key).distance_to(b)
	assert_true(_centre(key).distance_to(a) <= 200.0 and d_b > 200.0 and d_b <= 264.0,
			"the test chunk sits in the hysteresis band from B (%.1f m)" % d_b)
	t.begin_build(a)
	_drain(t)
	assert_true(t.has_chunk(key), "built from A")
	# The first visit to B legitimately builds new ground on the far side; after one full cycle the set
	# is settled and must stay settled.
	for n: int in 2:
		t.update_streaming(b if n == 0 else a)
		_drain(t)
	var settled: int = int(t.stats()["built_total"])
	for n: int in 12:
		t.update_streaming(b if n % 2 == 0 else a)
		_drain(t)
		assert_true(t.has_chunk(key), "pass %d: the band chunk stays resident" % n)
	var s: Dictionary = t.stats()
	assert_eq(int(s["freed"]), 0, "nothing was freed while pacing 60 m across the build edge")
	assert_eq(int(s["built_total"]), settled, "nothing was rebuilt while pacing")
	# Negative control: the same walk with no gap (free_radius == build_radius) thrashes the band chunk,
	# freeing it on every visit to B and rebuilding it on every return to A.
	var zero: Terrain = _terrain(200.0, 200.0)
	zero.begin_build(a)
	_drain(zero)
	for n: int in 2:
		zero.update_streaming(b if n == 0 else a)
		_drain(zero)
	var zero_settled: int = int(zero.stats()["built_total"])
	for n: int in 12:
		zero.update_streaming(b if n % 2 == 0 else a)
		_drain(zero)
	assert_true(int(zero.stats()["freed"]) >= 6, "without a gap chunks are freed on every visit to B (%s)" % zero.stats()["freed"])
	assert_true(int(zero.stats()["built_total"]) >= zero_settled + 6, "and rebuilt on every return to A")


func test_a_released_chunk_rebuilds_vertex_identical() -> void:
	# Live 2 m spacing: the mesh the player sees. Small radii keep it to a few dozen 35 x 35 chunks.
	var t: Terrain = _terrain(100.0, 132.0, 40.0, 2.0)
	var a := Vector3(-200.0, 0.0, -200.0)
	t.begin_build(a)
	_drain(t)
	var key: Vector2i = t.chunk_key_at(a)
	var grid: PackedFloat32Array = t.chunk_grid(key).duplicate()
	var lods: Array[PackedVector3Array] = []
	for level: int in t.lod_levels():
		lods.append(_lod_vertices(t, key, level).duplicate())
	var neighbour: PackedFloat32Array = t.chunk_grid(key + Vector2i.RIGHT).duplicate()
	assert_eq(grid.size(), 35 * 35, "the first build sampled a 33-cell grid with its one-cell border")
	assert_true(lods[0].size() > 0 and lods[t.lod_levels() - 1].size() > 0, "and cut every LOD")
	assert_true(grid != neighbour, "the neighbour's grid differs, so the equalities below are not vacuous")
	t.update_streaming(Vector3(200.0, 0.0, 200.0))
	assert_false(t.has_chunk(key), "the chunk was released 565 m away")
	t.update_streaming(a)
	_drain(t)
	assert_true(t.has_chunk(key), "and rebuilt on return")
	assert_true(t.chunk_grid(key) == grid, "the rebuilt grid is identical, float for float")
	for level: int in t.lod_levels():
		assert_true(_lod_vertices(t, key, level) == lods[level], "LOD%d vertices are identical" % level)
	assert_true(int(t.stats()["rebuilt"]) >= 1, "stats count it as a rebuild")


func test_resident_count_stays_bounded_crossing_the_map() -> void:
	var t: Terrain = _terrain(200.0, 264.0)
	var pos := Vector3(-480.0, 0.0, 0.0)  # a chunk centre; 64 m steps cross one chunk each
	t.begin_build(pos)
	_drain(t)
	var worst: int = 0
	while pos.x <= 480.0:
		t.update_streaming(pos)
		assert_true(t.has_chunk(t.chunk_key_at(pos)), "x=%.0f: the ground underfoot exists before this frame's build" % pos.x)
		_drain(t)
		var resident: int = t.built_count()
		var low: int = _keys_within(pos, 200.0).size()
		var high: int = _keys_within(pos, 264.0).size()
		assert_true(resident >= low, "x=%.0f: everything inside build_radius is resident (%d >= %d)" % [pos.x, resident, low])
		assert_true(resident <= high, "x=%.0f: nothing beyond free_radius is resident (%d <= %d)" % [pos.x, resident, high])
		worst = maxi(worst, resident)
		pos.x += CHUNK
	# Negative control: the eager build this replaces kept all 256 resident.
	assert_true(worst < t.chunk_count(), "resident never reached every chunk (worst %d of %d)" % [worst, t.chunk_count()])
	var s: Dictionary = t.stats()
	assert_true(int(s["freed"]) > 0, "chunks were freed behind the player (%s)" % s["freed"])
	assert_true(int(s["built_total"]) > worst, "more were built over the crossing than are resident at once")
	assert_eq(int(s["built_total"]) - int(s["freed"]), t.built_count(), "built_total - freed is the resident count")


func test_a_teleport_primes_the_ground_underfoot_in_the_same_call() -> void:
	var t: Terrain = _terrain(200.0, 264.0, 110.0)  # the live collision radius
	t.begin_build(Vector3(-400.0, 0.0, -400.0))
	_drain(t)
	var there := Vector3(300.0, 20.0, 250.0)
	var key: Vector2i = t.chunk_key_at(there)
	assert_false(t.has_chunk(key), "negative control: nothing is resident where the player lands")
	t.update_streaming(there)
	assert_true(t.has_chunk(key), "the landing chunk exists before any step_build")
	assert_not_null(t.chunk_root(key).get_node_or_null(^"Collision"), "with collision, so the player does not fall through")
	for k: Vector2i in _keys_within(there, 110.0 + CHUNK * 0.5):
		assert_true(t.has_chunk(k) and t.chunk_root(k).get_node_or_null(^"Collision") != null,
				"every chunk within collision reach of the landing is solid (%s)" % k)
	assert_true(int(t.stats()["primed"]) > 0, "stats count the synchronous builds as primes")
	assert_true(t.queued_keys().size() > 0, "the rest of the build radius waits for the frames")
	assert_false(t.has_chunk(t.chunk_key_at(there + Vector3(190.0, 0.0, 0.0))), "a chunk 190 m out is not built synchronously")


func test_stats_report_what_they_claim() -> void:
	var fresh := Terrain.new()
	_nodes.append(fresh)
	var zero: Dictionary = fresh.stats()
	for key: String in ["built", "resident", "built_total", "freed", "rebuilt", "primed", "queued", "refreshes",
			"collision_chunks", "build_cpu_ms", "chunk_mean_ms", "chunk_worst_ms", "free_ms"]:
		assert_true(zero.has(key) and is_zero_approx(float(zero[key])), "%s exists and starts at zero" % key)
	var t: Terrain = _terrain(200.0, 264.0)
	t.begin_build(Vector3(-400.0, 0.0, 0.0))
	var at_spawn: int = t.built_count()
	var steps: int = _drain(t)
	var s: Dictionary = t.stats()
	assert_eq(int(s["built_total"]), at_spawn + steps, "built_total is the spawn prime plus one chunk per budget-0 step")
	assert_eq(int(s["primed"]), 0, "the spawn prime is not counted as a streaming hitch")
	assert_eq(int(s["build_frames"]), steps + 1, "one frame per step plus the synchronous one")
	assert_eq(int(s["queued"]), 0, "nothing pending after the drain")
	assert_true(bool(s["finished"]) and t.is_built(), "the first fill is finished")
	assert_true(float(s["chunk_mean_ms"]) > 0.0, "a chunk costs time (%s ms)" % s["chunk_mean_ms"])
	assert_true(float(s["chunk_worst_ms"]) >= float(s["chunk_mean_ms"]), "the worst chunk is no cheaper than the mean")
	assert_true(absf(float(s["chunk_mean_ms"]) * float(s["built_total"]) - float(s["build_cpu_ms"])) < 0.01,
			"mean times count is the CPU total")
	t.update_streaming(Vector3(100.0, 0.0, 0.0))
	var s2: Dictionary = t.stats()
	assert_eq(int(s2["refreshes"]), 1, "one streaming pass for one chunk crossing")
	assert_true(int(s2["primed"]) > 0, "the teleport primed ground synchronously")
	assert_true(int(s2["freed"]) > 0, "chunks behind were freed")
	assert_eq(int(s2["resident"]), t.built_count(), "resident is the live count")
	assert_eq(int(s2["built_total"]) - int(s2["freed"]), int(s2["resident"]), "built_total - freed == resident")
	# Negative control: a stat that merely echoed the build counter would fail this once anything was freed.
	assert_ne(int(s2["resident"]), int(s2["built_total"]), "resident is not the build counter")
	assert_true(float(s2["free_ms"]) >= 0.0, "freeing was timed")
	assert_false(t.is_built(), "is_built is false again while the new position has pending chunks")
	_drain(t)
	assert_true(t.is_built(), "and true once they are built")


# --- helpers ---------------------------------------------------------------------------------------------

func _terrain(build_r: float, free_r: float, collision_r: float = 40.0, spacing: float = 8.0) -> Terrain:
	var t := Terrain.new()
	t.auto_build = false
	t.chunk_size = CHUNK
	t.lod0_spacing = spacing
	t.build_radius = build_r
	t.free_radius = free_r
	t.collision_radius = collision_r
	t.build_budget_ms = 0.0  # exactly one chunk per step_build, so a step is a countable unit
	t.configure(_data, false)
	_nodes.append(t)
	return t


## Runs step_build until the queue is empty; returns the steps taken (one chunk each at budget 0).
func _drain(t: Terrain) -> int:
	var steps: int = 0
	while t.step_build() > 0 and steps < 4096:
		steps += 1
	return steps


func _per_side() -> int:
	return roundi(float(_data["size"]) / CHUNK)


func _centre(key: Vector2i) -> Vector3:
	return Vector3(float(key.x) * CHUNK - _half + CHUNK * 0.5, 0.0, float(key.y) * CHUNK - _half + CHUNK * 0.5)


func _keys_within(centre: Vector3, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var flat := Vector3(centre.x, 0.0, centre.z)
	for j: int in _per_side():
		for i: int in _per_side():
			if _centre(Vector2i(i, j)).distance_to(flat) <= radius:
				out.append(Vector2i(i, j))
	return out


func _nearest_first(keys: Array[Vector2i], from: Vector3) -> bool:
	var last: float = -1.0
	for key: Vector2i in keys:
		var d: float = _centre(key).distance_to(from)
		if d < last - 0.001:
			return false
		last = d
	return true


func _nearest_missing(t: Terrain, from: Vector3) -> Vector2i:
	var best := Terrain.NO_CHUNK
	var best_d: float = INF
	for j: int in _per_side():
		for i: int in _per_side():
			var key := Vector2i(i, j)
			var d: float = _centre(key).distance_to(from)
			if not t.has_chunk(key) and d < best_d:
				best_d = d
				best = key
	return best


func _lod_vertices(t: Terrain, key: Vector2i, level: int) -> PackedVector3Array:
	var mi: MeshInstance3D = t.chunk_root(key).get_node("LOD%d" % level) as MeshInstance3D
	return TerrainMesh.vertices(mi.mesh as ArrayMesh)
