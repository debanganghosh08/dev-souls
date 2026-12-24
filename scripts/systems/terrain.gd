class_name Terrain
extends Node3D
## Turns a Heightfield into chunks you can see and walk on. Every chunk gets one MeshInstance3D per LOD
## level with visibility_range_begin/end set, so Godot picks the level by camera distance per chunk with
## no per-frame script work (4.7 has no runtime mesh-LOD API for generated meshes; rebuilding meshes on
## distance thresholds would cost CPU every time the player walks). Collision exists only for chunks
## within collision_radius of the player: a 1 km^2 trimesh everywhere is memory and Jolt build time for
## ground nobody stands on.
##
## W22-A: the MESH streams by player distance too. A chunk whose centre is within build_radius is queued
## and built nearest-first, one frame's build_budget_ms at a time; one further than free_radius is
## released with its grid and every LOD mesh. The gap between the radii is the hysteresis, so pacing a
## boundary never rebuilds anything. The ground within collision_radius (and always the player's own
## chunk) is built SYNCHRONOUSLY the frame the player's chunk changes -- begin_build, a walk, a teleport,
## a respawn -- so nobody stands over a hole; normally it is already resident and the prime is free.
## Heightfield.height_at is pure, so a released chunk rebuilds vertex-identical.
##
## In play the queue is cut on worker threads (terrain_job.gd, WORKERS at a time) and a frame only hangs what is ready:
## one chunk is 15 ms of arithmetic, which no per-frame budget can hold. step_build() is the same thing in one thread,
## for a loading screen, a tool or a test.

signal build_finished()

const WORLD_LAYER := 1
## Metres between the points of the ground beyond the chunks: the coarsest chunk level has the same.
const FAR_SPACING := 16.0
const Cliff := preload("res://scripts/systems/terrain_cliff.gd")
const Job := preload("res://scripts/systems/terrain_job.gd")
## Chunks being cut at once, and the frame time that hanging finished ones may take (always at least one).
const WORKERS := 3
const HANG_BUDGET_MS := 1.0
## The same behind a loading screen, where nobody counts frames (`hurry`, set by warm_up.gd).
const HURRY_WORKERS := 8
const HURRY_MS := 12.0
## Chunk-centre distance within which steep ground is cut finer, and beyond which it is let go again.
const CLIFF_NEAR := 175.0
const CLIFF_FAR := 260.0
const NO_CHUNK := Vector2i(1 << 30, 1 << 30)

@export_file("*.json") var data_path: String = "res://data/areas/vale.json"
@export var chunk_size: float = 64.0
## Vertex spacing at LOD0 in metres; coarser levels take every 2nd, 4th, 8th vertex of the same grid.
@export var lod0_spacing: float = 2.0
## Camera distance at which LOD0, LOD1, LOD2 end; the last level runs to infinity.
@export var lod_distances: PackedFloat32Array = PackedFloat32Array([128.0, 288.0, 576.0])
@export var lod_fade_margin: float = 6.0
@export var skirt_depth: float = 6.0
## Metres from the player within which chunks carry a ConcavePolygonShape3D. LIMITATION: anything beyond
## it (far creatures, thrown objects) falls through the ground until the player comes near.
@export var collision_radius: float = 110.0
## How often the player node is looked up until it exists. Streaming itself re-checks every frame.
@export var collision_refresh_sec: float = 0.4
## Chunk-centre distance from the player within which a chunk is queued for building. Keep it past the
## last lod_distance plus lod_fade_margin so every LOD transition completes before the ground ends.
@export var build_radius: float = 640.0
## Chunk-centre distance beyond which a resident chunk is released. Clamped to at least build_radius.
@export var free_radius: float = 768.0
@export var build_budget_ms: float = 6.0
@export var auto_build: bool = true

var heightfield: Heightfield
var _holes: Array[Rect2] = []

var _chunks: Dictionary = {}  # key -> {root, grid, body}
# Pending builds sorted FARTHEST first from _stream_centre, so pop_back hands out the nearest.
var _queue: Array[Vector2i] = []
var _queued: Dictionary = {}  # key -> true, queue membership
var _per_side: int = 0
var _cells: int = 0
var _build_start_ms: int = 0
var _build_ms: int = -1
var _started: bool = false
var _finished: bool = false
var _player: Node3D
var _refresh_timer: float = 0.0
var _collision_centre: Vector3 = Vector3.ZERO
var _stream_centre: Vector3 = Vector3.ZERO
var _last_player_chunk: Vector2i = NO_CHUNK
var _material: ShaderMaterial
var _collision_chunks: int = 0
var _far: MeshInstance3D = null
# Where the build's CPU time goes, in microseconds: height sampling, LOD mesh building and collision face
# generation per chunk, the whole of _build_chunk, and the frames that built anything. build_ms is the
# wall-clock of the first fill across frames and so includes the idle time the budget leaves; these do
# not, and they keep counting as the player streams. Read through stats().
var _sample_usec: int = 0
var _mesh_usec: int = 0
var _collision_usec: int = 0
var _chunk_usec: int = 0
var _worst_chunk_usec: int = 0
var _free_usec: int = 0
var _build_frames: int = 0
var _built_total: int = 0  # every _build_chunk, rebuilds included
var _freed_total: int = 0
var _rebuilt_total: int = 0  # builds of a key that had been resident before
var _primed_total: int = 0  # synchronous near-field builds after begin_build: each one is a hitch
var _refreshes: int = 0  # streaming passes, one per chunk the player crossed into
var _ever_built: Dictionary = {}
# The one chunk whose cliffs a worker thread is cutting: {key, root, task, out}
var _cutting: Dictionary = {}
# Chunks on worker threads: key -> Job. They are neither queued nor resident.
var _flying: Dictionary = {}
# In play, near chunks still without a body beyond the ring round the player: they get one a frame.
var _bodies_due: Array[Vector2i] = []
var _gently: bool = false
var hurry: bool = false
# Nothing near is left to cut until a chunk comes or the player moves on.
var _cliffs_rest: bool = false


func _ready() -> void:
	configure(load_data(data_path))
	if auto_build:
		begin_build(Vector3.ZERO)


## Everything _ready does short of building, so a test can stream a Terrain.new() with no scene tree.
func configure(data: Dictionary, with_material: bool = true) -> void:
	heightfield = Heightfield.from_dict(data)
	_holes = heightfield.holes()
	if with_material:
		_material = TerrainMaterial.get_material(data.get("material", {}), heightfield.water_level())
	_per_side = maxi(1, roundi(heightfield.size() / maxf(1.0, chunk_size)))
	_cells = maxi(1, roundi(chunk_size / maxf(0.1, lod0_spacing)))
	free_radius = maxf(free_radius, build_radius)


static func load_data(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Terrain: %s missing" % path)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		push_error("Terrain: %s is not a JSON object" % path)
		return {}
	return json.data


## Builds the ground within collision_radius of `centre` right now and queues the rest of the build
## radius nearest-first.
func begin_build(centre: Vector3) -> void:
	if _started:
		return
	_started = true
	_build_start_ms = Time.get_ticks_msec()
	_last_player_chunk = _chunk_key(centre)
	_collision_centre = Vector3(centre.x, 0.0, centre.z)
	_stream_centre = _collision_centre
	_build_far()
	_prime()
	_enqueue_around()
	_open_far()
	_build_frames += 1
	_check_finished()


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_refresh_timer -= delta
		if _refresh_timer <= 0.0:
			_refresh_timer = collision_refresh_sec
			_player = get_tree().get_first_node_in_group(&"player") as Node3D
	_gently = true
	if _player != null:
		update_streaming(_player.global_position)
	_gently = false
	step_workers()
	_step_bodies()
	step_cliffs()


func _exit_tree() -> void:
	if not _cutting.is_empty():
		WorkerThreadPool.wait_for_task_completion(_cutting["task"])
		_cutting = {}
	for key: Vector2i in _flying:
		(_flying[key] as Job).wait()
	_flying.clear()


## One frame of play: hangs the chunks the workers have finished and hands out the next ones. Returns how many it hung.
func step_workers() -> int:
	var n: int = 0
	var deadline: int = Time.get_ticks_usec() + int((HURRY_MS if hurry else HANG_BUDGET_MS) * 1000.0)
	for key: Vector2i in _flying.keys():
		if n > 0 and Time.get_ticks_usec() >= deadline:
			break
		if (_flying[key] as Job).done():
			_land(key)
			n += 1
	while _flying.size() < (HURRY_WORKERS if hurry else WORKERS) and not _queue.is_empty():
		var key: Vector2i = _queue.pop_back()
		_queued.erase(key)
		var job: Job = _job(key)
		_flying[key] = job
		job.start()
	if n > 0:
		_build_frames += 1
		_open_far()
		_check_finished()
	return n


# Takes a chunk off its worker, waiting if it must, and hangs it unless the player has left it behind meanwhile.
func _land(key: Vector2i) -> void:
	var job: Job = _flying[key]
	_flying.erase(key)
	job.wait()
	if not _chunks.has(key) and _chunk_centre(key).distance_to(_stream_centre) <= free_radius:
		_hang(job)


# In play the collision of a chunk the player is only nearing can wait its turn.
func _step_bodies() -> void:
	while not _bodies_due.is_empty():
		var key: Vector2i = _bodies_due.pop_back()
		if _chunks.has(key) and _chunks[key]["body"] == null and _is_near(key):
			_add_collision(key)
			return


## Hands the nearest steep chunk to a worker thread, or hangs up what the worker has finished: one chunk at a time, so
## no more than one core is ever busy with it. Returns false when there is nothing left to do.
func step_cliffs() -> bool:
	if _cliffs_rest:
		return false
	if not _cutting.is_empty():
		if not WorkerThreadPool.is_task_completed(_cutting["task"]):
			return true
		WorkerThreadPool.wait_for_task_completion(_cutting["task"])
		var made: Array = _cutting["out"]
		var chunk: Dictionary = _chunks.get(_cutting["key"], {})
		if not chunk.is_empty() and chunk["root"] == _cutting["root"]:
			chunk["cliff"] = not made.is_empty()
			if not made.is_empty():
				var near: MeshInstance3D = (chunk["root"] as Node).get_child(0) as MeshInstance3D
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
				mesh.surface_set_material(0, _material)
				chunk["plain"] = near.mesh
				near.mesh = mesh
		_cutting = {}
		return true
	var best := NO_CHUNK
	var nearest: float = CLIFF_NEAR
	for key: Vector2i in _chunks:
		var far: float = _chunk_centre(key).distance_to(_stream_centre)
		var chunk: Dictionary = _chunks[key]
		if far < nearest and not chunk.has("cliff"):
			nearest = far
			best = key
		elif far > CLIFF_FAR and chunk.has("plain"):
			((chunk["root"] as Node).get_child(0) as MeshInstance3D).mesh = chunk["plain"]
			chunk.erase("plain")
			chunk.erase("cliff")
	if best == NO_CHUNK or _material == null:
		_cliffs_rest = true
		return false
	var out: Array = []
	var task: int = WorkerThreadPool.add_task(_cut_cliff.bind(_chunks[best]["grid"], _chunk_origin(best), out), false, "cliffs")
	_cutting = {"key": best, "root": _chunks[best]["root"], "task": task, "out": out}
	return true


# On a worker thread: reads nothing that the main thread writes.
func _cut_cliff(grid: PackedFloat32Array, origin: Vector2, out: Array) -> void:
	var steep: PackedFloat32Array = Cliff.steepness(grid, _cells, lod0_spacing)
	if Cliff.has_cliff(steep):
		out.append_array(Cliff.arrays(grid, _cells, lod0_spacing, skirt_depth, origin + Vector2.ONE * heightfield.size() * 0.5,
				1.0 / maxf(1.0, heightfield.size()), origin, _holes, steep))


## Everything near is cut before this returns: for a loading screen or a picture.
func settle_cliffs() -> void:
	while step_cliffs():
		OS.delay_msec(1)


## Streams toward `centre` (the player). Cheap unless `centre` has crossed into another chunk; then it
## primes any missing ground within collision_radius at once, moves collision, releases every resident
## chunk beyond free_radius and queues the missing ones inside build_radius, nearest first.
func update_streaming(centre: Vector3) -> void:
	if heightfield == null:
		return
	var key: Vector2i = _chunk_key(centre)
	if key == _last_player_chunk:
		return
	_last_player_chunk = key
	_collision_centre = Vector3(centre.x, 0.0, centre.z)
	_stream_centre = _collision_centre
	_refreshes += 1
	_cliffs_rest = false
	_primed_total += _prime()
	_update_collision()
	_release_far()
	_enqueue_around()
	_open_far()


## One frame's slice of the queue: at least one chunk, then more while build_budget_ms lasts (D-018: the
## budget bounds the hitch, not the load). Returns how many were built. _process calls it; tests drive it.
func step_build() -> int:
	if _queue.is_empty():
		return 0
	var deadline: int = Time.get_ticks_usec() + int(build_budget_ms * 1000.0)
	var n: int = 0
	while not _queue.is_empty() and (n == 0 or Time.get_ticks_usec() < deadline):
		var key: Vector2i = _queue.pop_back()
		_queued.erase(key)
		_build_chunk(key)
		n += 1
	_build_frames += 1
	_open_far()
	_check_finished()
	return n


func _check_finished() -> void:
	if _finished or not _queue.is_empty() or not _flying.is_empty():
		return
	_finished = true
	_build_ms = Time.get_ticks_msec() - _build_start_ms
	build_finished.emit()


# Synchronous near field: every missing chunk that needs collision is built now. Returns how many.
func _prime() -> int:
	var n: int = 0
	for key: Vector2i in _keys_within(_near_radius()):
		if not _chunks.has(key):
			if _flying.has(key):
				_land(key)
				continue
			if _queued.erase(key):
				_queue.erase(key)
			_build_chunk(key)
			n += 1
	return n


func _enqueue_around() -> void:
	for key: Vector2i in _keys_within(build_radius):
		if not _chunks.has(key) and not _queued.has(key) and not _flying.has(key):
			_queue.append(key)
			_queued[key] = true
	var c: Vector3 = _stream_centre
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chunk_centre(a).distance_squared_to(c) > _chunk_centre(b).distance_squared_to(c))


func _release_far() -> void:
	var t0: int = Time.get_ticks_usec()
	var far: Array[Vector2i] = []
	for key: Vector2i in _chunks:
		if _chunk_centre(key).distance_to(_stream_centre) > free_radius:
			far.append(key)
	for key: Vector2i in far:
		_free_chunk(key)
	var keep: Array[Vector2i] = []
	for key: Vector2i in _queue:
		if _chunk_centre(key).distance_to(_stream_centre) <= free_radius:
			keep.append(key)
		else:
			_queued.erase(key)
	_queue = keep
	_free_usec += Time.get_ticks_usec() - t0


# Releases a chunk: the root (its LOD MeshInstance3Ds, their ArrayMeshes and any collision body) is
# detached at once so a rebuild never collides on its name, and freed at the end of the frame; the sampled
# grid's only reference is the entry erased here. The shared ShaderMaterial is deliberately kept.
func _free_chunk(key: Vector2i) -> void:
	var chunk: Dictionary = _chunks[key]
	if chunk["body"] != null:
		_collision_chunks -= 1
	var root: Node3D = chunk["root"]
	remove_child(root)
	root.queue_free()
	_chunks.erase(key)
	_freed_total += 1


# In-bounds chunk keys whose centre lies within `radius` of _stream_centre, plus the chunk under it
# whatever the radius: the ground underfoot is never a matter of tuning.
func _keys_within(radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c: Vector2i = _chunk_key(_stream_centre)
	var reach: int = ceili(radius / chunk_size) + 1
	for j: int in range(maxi(0, c.y - reach), mini(_per_side, c.y + reach + 1)):
		for i: int in range(maxi(0, c.x - reach), mini(_per_side, c.x + reach + 1)):
			var key := Vector2i(i, j)
			if key == c or _chunk_centre(key).distance_to(_stream_centre) <= radius:
				out.append(key)
	return out


# Beyond the streamed chunks the land still has to be there: without it the ridge and the islands were cut off
# at build_radius and what grows on them hung in the sky. One mesh of the whole area, FAR_SPACING between
# points, no collision and no shadow; the shader hides it where the chunks stand.
func _build_far() -> void:
	if _material == null or heightfield.size() <= build_radius * 2.0:
		return
	var origin: Vector2 = Vector2.ONE * heightfield.size() * -0.5
	var cells: int = ceili(heightfield.size() / FAR_SPACING)
	var grid: PackedFloat32Array = TerrainMesh.sample_grid(heightfield, origin, cells, FAR_SPACING)
	_far = MeshInstance3D.new()
	_far.name = "Far"
	_far.mesh = TerrainMesh.build_lod(grid, cells, 1, FAR_SPACING, 0.0, Vector2.ZERO, 1.0 / heightfield.size())
	_far.mesh.surface_set_material(0, _material)
	_far.position = Vector3(origin.x, 0.0, origin.y)
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_far)


## How far from the stream centre the chunks stand without a gap: to the nearest one still queued, or to the
## last ring of build_radius. The far ground begins there.
func covered_radius() -> float:
	var reach: float = build_radius
	if not _queue.is_empty():
		reach = minf(reach, _chunk_centre(_queue.back()).distance_to(_stream_centre))
	for key: Vector2i in _flying:
		reach = minf(reach, _chunk_centre(key).distance_to(_stream_centre))
	return maxf(1.0, reach - chunk_size * 0.72)


func _open_far() -> void:
	if _far != null:
		_far.set_instance_shader_parameter(&"far_hole", Vector3(_stream_centre.x, _stream_centre.z, covered_radius()))


func _near_radius() -> float:
	return collision_radius + chunk_size * 0.5


func _chunk_origin(key: Vector2i) -> Vector2:
	var half: float = heightfield.size() * 0.5
	return Vector2(float(key.x) * chunk_size - half, float(key.y) * chunk_size - half)


func _chunk_centre(key: Vector2i) -> Vector3:
	var o: Vector2 = _chunk_origin(key) + Vector2.ONE * chunk_size * 0.5
	return Vector3(o.x, 0.0, o.y)


func _chunk_key(world: Vector3) -> Vector2i:
	var half: float = heightfield.size() * 0.5
	return Vector2i(floori((world.x + half) / chunk_size), floori((world.z + half) / chunk_size))


func _job(key: Vector2i) -> Job:
	return Job.new(key, _chunk_origin(key), heightfield, _cells, lod0_spacing, skirt_depth, _holes, lod_levels(), _is_near(key))


func _build_chunk(key: Vector2i) -> void:
	var job: Job = _job(key)
	job.run()
	_hang(job)


# The part of building a chunk that nodes and servers need: main thread only.
func _hang(job: Job) -> void:
	var t0: int = Time.get_ticks_usec()
	var key: Vector2i = job.key
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [key.x, key.y]
	root.position = Vector3(job.origin.x, 0.0, job.origin.y)
	for mi: MeshInstance3D in TerrainMesh.lod_nodes(job.levels, lod_distances, lod_fade_margin, _material):
		root.add_child(mi)
	add_child(root)
	_chunks[key] = {"root": root, "grid": job.grid, "body": null}
	_cliffs_rest = false
	_sample_usec += job.sample_usec
	_mesh_usec += job.mesh_usec + Time.get_ticks_usec() - t0
	if _is_near(key):
		_add_collision(key, job.faces)
	var cost: int = job.sample_usec + job.mesh_usec + Time.get_ticks_usec() - t0
	_chunk_usec += cost
	_worst_chunk_usec = maxi(_worst_chunk_usec, cost)
	_built_total += 1
	if _ever_built.has(key):
		_rebuilt_total += 1
	else:
		_ever_built[key] = true


func _is_near(key: Vector2i) -> bool:
	return _chunk_centre(key).distance_to(_collision_centre) <= _near_radius()


func _update_collision() -> void:
	_bodies_due.clear()
	for key: Vector2i in _chunks:
		var near: bool = _is_near(key)
		var chunk: Dictionary = _chunks[key]
		if near and chunk["body"] == null:
			if _gently and maxi(absi(key.x - _last_player_chunk.x), absi(key.y - _last_player_chunk.y)) > 1:
				_bodies_due.append(key)
			else:
				_add_collision(key)
		elif not near and chunk["body"] != null:
			(chunk["body"] as Node).queue_free()
			chunk["body"] = null
			_collision_chunks -= 1


func _add_collision(key: Vector2i, faces := PackedVector3Array()) -> void:
	var t0: int = Time.get_ticks_usec()
	var chunk: Dictionary = _chunks[key]
	if faces.is_empty():
		faces = TerrainMesh.collision_faces(chunk["grid"], _cells, lod0_spacing, _chunk_origin(key), _holes)
	var body: StaticBody3D = TerrainMesh.body_of(faces, WORLD_LAYER)
	(chunk["root"] as Node3D).add_child(body)
	chunk["body"] = body
	_collision_chunks += 1
	_collision_usec += Time.get_ticks_usec() - t0


# --- queries ---------------------------------------------------------------------------------------------

func height_at(x: float, z: float) -> float:
	return heightfield.height_at(x, z)


func chunk_count() -> int:
	return _per_side * _per_side


## Resident chunks.
func built_count() -> int:
	return _chunks.size()


## True once the first fill has drained and nothing is pending for the player's current position.
func is_built() -> bool:
	return _finished and _queue.is_empty() and _flying.is_empty()


func collision_chunk_count() -> int:
	return _collision_chunks


func lod_levels() -> int:
	return lod_distances.size() + 1


func chunk_key_at(world: Vector3) -> Vector2i:
	return _chunk_key(world)


func has_chunk(key: Vector2i) -> bool:
	return _chunks.has(key)


## The chunk root (LOD%d MeshInstance3Ds and, when near, a "Collision" body under it); null once released.
func chunk_root(key: Vector2i) -> Node3D:
	return _chunks[key]["root"] if _chunks.has(key) else null


## The sampled height grid of a resident chunk; empty once released.
func chunk_grid(key: Vector2i) -> PackedFloat32Array:
	return _chunks[key]["grid"] if _chunks.has(key) else PackedFloat32Array()


## Pending chunk keys, nearest to the player first.
func queued_keys() -> Array[Vector2i]:
	var out: Array[Vector2i] = _queue.duplicate()
	out.reverse()
	return out


## Geometric normal of the first LOD0 triangle of any built chunk: probes assert its y is positive.
func first_face_normal() -> Vector3:
	for key: Vector2i in _chunks:
		var mi: MeshInstance3D = (_chunks[key]["root"] as Node3D).get_node_or_null(^"LOD0") as MeshInstance3D
		if mi != null:
			return TerrainMesh.first_face_normal(mi.mesh as ArrayMesh)
	return Vector3.ZERO


## "built"/"resident" are the chunks alive now; "built_total" counts every build, rebuilds included, so
## built_total - freed == resident. Costs are CPU microsecond sums (see the counters above).
func stats() -> Dictionary:
	return {"chunks": chunk_count(), "built": _chunks.size(), "resident": _chunks.size(), "built_total": _built_total,
		"freed": _freed_total, "rebuilt": _rebuilt_total, "primed": _primed_total, "queued": _queue.size() + _flying.size(),
		"refreshes": _refreshes, "finished": _finished, "build_ms": _build_ms, "collision_chunks": _collision_chunks,
		"lod_levels": lod_levels(), "chunk_size": chunk_size, "build_radius": build_radius, "free_radius": free_radius,
		"lod0_vertices": (_cells + 1) * (_cells + 1) * _chunks.size(), "build_frames": _build_frames,
		"build_cpu_ms": float(_chunk_usec) / 1000.0, "sample_ms": float(_sample_usec) / 1000.0,
		"mesh_ms": float(_mesh_usec) / 1000.0, "collision_ms": float(_collision_usec) / 1000.0,
		"chunk_mean_ms": float(_chunk_usec) / 1000.0 / float(maxi(1, _built_total)),
		"chunk_worst_ms": float(_worst_chunk_usec) / 1000.0, "free_ms": float(_free_usec) / 1000.0}
