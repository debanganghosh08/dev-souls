class_name Forest
extends Node3D
## Places a clustered conifer forest from TreeGen meshes. One mesh per archetype (not per tree), drawn
## through MultiMeshInstance3D nodes grouped into spatial chunks: per chunk and archetype one trunk
## multimesh, one full-detail card multimesh (near) and one reduced card multimesh (far). Per-instance
## scale and yaw hide the repetition. Everything is driven by one RNG seeded from seed_value, so a given
## seed always builds the same forest: save files only have to store the seed, and a bug report with a seed
## reproduces the exact layout the player saw.
##
## Streaming (W22-B). The plan has two halves. The CANDIDATES (plan_layout / plan_band / plan_grove) are one
## seeded RNG pass each and stay whole: the spacing rule inside them is sequential, so cutting that pass
## into chunks would move every tree in the Vale. The candidates are then bucketed into chunk_size squares,
## and everything expensive happens per chunk and only when the chunk is near: GROUNDING (terrain height,
## slope, river, ridge, keep-out -- the placement_filter and height_sampler) and the three multimeshes.
## A chunk is built once the stream centre is within stream_build_radius of its square and freed once it is
## farther than stream_free_radius; grounding is a pure function of position, so a chunk freed and rebuilt
## holds the same trees in the same places (chunk_fingerprint, checked in tests/test_w22_stream.gd).
## stream_build_radius 0 builds every chunk at once and never frees, which is what every level did before
## W22 and what treetest.tscn and the forest tests still do.

const Ring := preload("res://scripts/systems/forest_ring.gd")
const WORLD_LAYER := 1
const MIN_SPACING := 1.6
## Edge of the buckets the trees are indexed into, for asking which are near a point.
const INDEX_BUCKET := 32.0
const PLACE_ATTEMPTS := 12
const FAR := Vector3(INF, INF, INF)
## G-TREES detail levels. Near (limbs and small sprays, ~5k triangles) ends at lod1_distance or this cap,
## whichever is nearer; far (a pole and crossed cards) starts this fraction of the way to cull_distance, and
## never less than FAR_MIN_BAND beyond near. Mid is the costly band in a dense wood (thousands of trees).
const NEAR_RANGE_CAP := 40.0
## A chunk holding more trees of one archetype than this is drawn as four quarters (see _build_chunk).
const SPLIT_ABOVE := 36
## How many different trees each kind is grown as (one when not named). A patch of forest (a chunk, or a quarter of a
## crowded one) wears one of them, so the variety costs no draws; `mix_shapes` deals them out tree by tree instead.
const SHAPES := {"fir": 3, "pine": 3, "dead": 5}
## The trees are grown from this and not from seed_value, so every wood in the world shares one set of meshes and an
## island's stand streams in without growing its own.
const MESH_SEED := 20261024
const FAR_RANGE_FRACTION := 0.32
const FAR_MIN_BAND := 30.0
const LOD_HYSTERESIS := 3.0

## Fired after a rebuild, update or settle that built or freed at least one chunk. The level re-feeds the
## grass its cluster points (the resident trees) from this.
signal residency_changed()

const Job := preload("res://scripts/systems/side_job.gd")
const Turn := preload("res://scripts/systems/frame_turn.gd")
const NOWHERE := Vector2i(1 << 30, 1 << 30)

@export var archetype_mix: Dictionary = {"fir": 6.0, "pine": 3.0, "dead": 1.0}
@export var count: int = 200
@export var radius: float = 60.0
@export var clearing_radius: float = 8.0
@export var seed_value: int = 1
## Deal the shapes tree by tree: for a small stand, where one draw more per shape is nothing.
@export var mix_shapes: bool = false
@export var lod1_distance: float = 45.0
@export var cull_distance: float = 140.0
## How many trees carry a StaticBody3D at once. The bodies are a POOL: they are made once and moved onto
## whichever trees are near the player, so this is the number of solid trees in reach and not the number of
## solid trees in the Vale. Sized against the densest wood -- see collider_reach.
@export var collider_count: int = 40
## Trees within this many metres of the player are the ones that get the pool. At 11,600 trees the Vale has
## woods holding about one tree per 10 m2, so 30 m is roughly 280 trees: the pool covers a dense wood at
## this reach and no further. The pool is only re-dealt once the player has moved collider_step, so at a
## sprint the solid shell still reaches some 20 m ahead of them.
@export var collider_reach: float = 30.0
## How far the player moves before the pool is re-dealt.
@export var collider_step: float = 8.0
## Where the pool sits before anything is tracked -- one frame in the real game, the whole run in a headless
## probe with no player. Pick somewhere with trees: Thornwood's centre was tried and it is a 36 m clearing,
## so the pool found nothing to be solid and dealt nothing at all.
@export var collider_anchors: PackedVector2Array = PackedVector2Array()
## Edge length of the square chunks that visibility ranges (LOD and culling) are evaluated per.
@export var chunk_size: float = 40.0
## Off when a level sets height_sampler / placement_filter first and calls rebuild() itself.
@export var auto_build: bool = true
@export_group("Streaming")
## Chunks whose square comes within this many metres of the stream centre are grounded and built. 0 builds
## every chunk in rebuild() and never frees one.
@export var stream_build_radius: float = 0.0
## A built chunk is freed once its square is farther than this. Keep it above stream_build_radius plus a
## chunk's diagonal so a chunk is never wanted and unwanted in the same step.
@export var stream_free_radius: float = 0.0
## How far the centre moves before the chunks are checked again.
@export var stream_step: float = 8.0
## Milliseconds of chunk building per update. At least one pending chunk is built per update regardless.
@export var stream_budget_ms: float = 4.0
@export_group("Band")
## A corridor of trees along a polyline, on top of the radial wood: the owner asked for a forest area with
## a road through it and dense trees down both sides. Points are world XZ; leave it empty and the forest is
## exactly what it was.
@export var band_points: PackedVector2Array = PackedVector2Array()
## Trees reach from band_gap to band_half either side of the line, so the road itself stays walkable.
@export var band_gap: float = 5.0
@export var band_half: float = 26.0
@export var band_count: int = 0
@export_group("Grove")
## A dense wood in one place, on top of the thinned radial forest: the owner asked for a forest of
## thousands with something hidden inside it, and a wood you can lose a village in has to be far denser
## than the scatter that covers the whole valley. A clearing is left at its heart for whatever stands
## there, and the trees crowd hardest just inside the outer edge, which is what makes it read as a wall of
## wood from outside and a room from within.
@export var grove_centre: Vector2 = Vector2.ZERO
@export var grove_radius: float = 0.0
@export var grove_clearing: float = 0.0
@export var grove_count: int = 0
## More woods, as data. One wood is four exports; the owner asked for the Vale's open quarters to be filled,
## and five woods would be twenty. Each row is {"name", "centre": [x, z], "radius", "clearing", "count"},
## and the name is there so a failure can say which wood it came from.
@export_file("*.json") var groves_path: String = ""
## One tree far bigger than the rest, this far along the band (0 start, 1 end), at this scale: the landmark
## the owner asked for. Scale 0 leaves it out.
@export_range(0.0, 1.0) var landmark_at: float = 0.5
@export var landmark_scale: float = 0.0

## Optional world-space ground: (x, z) -> y. When valid, trees stand on it instead of this node's XZ plane.
var height_sampler: Callable = Callable()
## Optional (x, z) -> bool in world space; trees failing it are dropped, so tree_count() can be below count.
var placement_filter: Callable = Callable()

# The resident trees as one layout (positions, archetypes, yaws, scales), rebuilt from the resident chunks
# in chunk-key order whenever residency changes, so positions() and layout_hash() read the same whatever
# order the chunks were built in.
var _layout: Dictionary = {}
# The candidate plan (every tree the RNG asked for, local XZ, y 0) and its chunk buckets.
var _plan: Dictionary = {}
var _chunk_plan: Dictionary = {}
var _trees: Dictionary = {}
static var _mesh_cache: Dictionary = {}
# Vertex counts of each archetype's first shape, which stands for the others ({"trunk", "cards", "cards1"}), read
# once: surface_get_arrays copies the whole surface, which is nothing per build and a hitch per freed tree.
var _verts: Dictionary = {}
var _chunk_nodes: Dictionary = {}
var _chunk_rows: Dictionary = {}
var _chunk_prints: Dictionary = {}
var _chunk_counts: Dictionary = {}
var _chunk_node_counts: Dictionary = {}
var _pending: Array[Vector2i] = []
var _last_centre: Vector3 = FAR
var _rows_dirty: bool = false
# What a worker thread is busy with in play: the next chunk, or the flat rows after the last one.
var _grow_job: Job = null
var _growing: Vector2i = NOWHERE
var _flat_job: Job = null
var _mismatches: int = 0
var _builds: int = 0
var _frees: int = 0
var _plan_usec: int = 0
var _mesh_usec: int = 0
var _ground_usec: int = 0
var _build_usec: int = 0
# The collider pool and what it needs to deal itself out again: the trees' own data, a bucket index to ask
# which are near a point, the bodies themselves, and where the pool was last dealt.
var _bodies: Array[StaticBody3D] = []
var _body_shapes: Array[CylinderShape3D] = []
var _tree_index: Dictionary = {}
var _tree_rows: Array[Dictionary] = []
var _dealt_at: Vector3 = FAR
var _dealt: int = 0
var _tracked: Node3D = null
var _stats: Dictionary = {}
var _built: Array[Node] = []


func _ready() -> void:
	if auto_build:
		rebuild()


func _process(_delta: float) -> void:
	if _tracked == null or not is_instance_valid(_tracked):
		return
	_play(_tracked.global_position)
	deal(_tracked.global_position)


func _exit_tree() -> void:
	_drop_jobs()


# update() for a running game. A chunk of trees is 5 to 20 ms, most of it arithmetic (grounding, sorting, the flat
# rows the colliders and the grass read), and that happens on a worker thread, one chunk at a time; a frame only hangs
# one finished chunk, and only when nothing else is being put into the world in it.
func _play(centre: Vector3) -> void:
	if _last_centre == FAR or _last_centre.distance_squared_to(centre) >= stream_step * stream_step:
		_last_centre = centre
		_rescan(centre)
		_pending.erase(_growing)
	if _grow_job != null:
		if _grow_job.done() and Turn.take():
			var made: Dictionary = _grow_job.take()
			_grow_job = null
			if chunk_distance(_growing, maxf(1.0, chunk_size), Vector2(centre.x - position.x, centre.z - position.z)) <= maxf(stream_free_radius, stream_build_radius):
				_build_chunk(_growing, made)
			_growing = NOWHERE
	elif not _pending.is_empty():
		_growing = _pending.pop_front()
		_grow_job = Job.begin(_prepare.bind(_growing, global_position))
	elif _flat_job != null:
		if _flat_job.done():
			var flat: Dictionary = _flat_job.take()
			_flat_job = null
			_take_flat(flat)
	elif _rows_dirty:
		_rows_dirty = false
		_flat_job = Job.begin(_flatten.bind(_resident_rows()))


# Nothing may be in the air while the chunks are changed in one go.
func _drop_jobs() -> void:
	if _grow_job != null:
		_grow_job.take()
		_grow_job = null
		_pending.push_front(_growing)
		_growing = NOWHERE
	if _flat_job != null:
		_flat_job.take()
		_flat_job = null
		_rows_dirty = true


## Plans the candidates, builds the per-archetype meshes and the chunk buckets, then either builds every
## chunk (stream_build_radius 0) or leaves them for settle() / update().
func rebuild() -> void:
	_drop_jobs()
	for key: Vector2i in _chunk_nodes.keys():
		_free_chunk(key)
	var in_tree: bool = is_inside_tree()
	for node: Node in _built:
		remove_child(node)
		if in_tree:
			node.queue_free()
		else:
			node.free()
	_built.clear()
	_bodies.clear()
	_body_shapes.clear()
	_chunk_prints.clear()
	_chunk_counts.clear()
	_chunk_node_counts.clear()
	_pending.clear()
	_mismatches = 0
	_builds = 0
	_frees = 0
	_ground_usec = 0
	_build_usec = 0
	_last_centre = FAR
	var started: int = Time.get_ticks_usec()
	var plan: Dictionary = plan_layout(count, radius, clearing_radius, seed_value, archetype_mix)
	merge_layout(plan, plan_band(band_points, band_gap, band_half, band_count, seed_value + 7919,
			archetype_mix, landmark_at, landmark_scale))
	merge_layout(plan, plan_grove(grove_centre, grove_radius, grove_clearing, grove_count,
			seed_value + 104729, archetype_mix))
	var extra: Array = groves_of(groves_path)
	for i: int in extra.size():
		var g: Dictionary = extra[i]
		merge_layout(plan, plan_grove(_vec(g.get("centre")), float(g.get("radius", 0.0)),
				float(g.get("clearing", 0.0)), int(g.get("count", 0)),
				seed_value + 104729 + (i + 1) * 7717, archetype_mix))
	merge_layout(plan, Ring.plan_all(groves_path, seed_value, archetype_mix))
	_plan = plan
	_chunk_plan = bucket_plan(plan, chunk_size)
	_plan_usec = Time.get_ticks_usec() - started
	_stats = {"per_archetype": {}, "trunk_vertices": 0, "card_vertices": 0, "card_vertices_lod1": 0,
		"multimeshes": 0, "colliders": 0}
	started = Time.get_ticks_usec()
	_trees.clear()
	var names: PackedStringArray = plan["archetypes"]
	for archetype: String in names:
		if _trees.has(archetype):
			continue
		var shapes: Array[Dictionary] = []
		for shape: int in int(SHAPES.get(archetype, 1)):
			shapes.append(_tree_meshes(archetype, hash(archetype) ^ (MESH_SEED + shape * 7919)))
		_trees[archetype] = shapes
	_mesh_usec = Time.get_ticks_usec() - started
	_verts.clear()
	for archetype: String in _trees:
		var lod0: Dictionary = _trees[archetype][0]["lod0"]
		var lod1: Dictionary = _trees[archetype][0]["lod1"]
		_verts[archetype] = {"trunk": _vertex_count(lod0["trunk"]), "cards": _vertex_count(lod0["cards"]),
			"cards1": _vertex_count(lod1["cards"])}
	_rows_dirty = true
	if stream_build_radius <= 0.0:
		settle(Vector3.ZERO)
	else:
		_after_change()


## One streaming step at `centre` (world): frees chunks beyond the free radius, builds those inside the
## build radius nearest first and within the budget. Returns true when anything changed.
func update(centre: Vector3) -> bool:
	_drop_jobs()
	var moved: bool = _last_centre == FAR or _last_centre.distance_squared_to(centre) >= stream_step * stream_step
	var changed: bool = false
	if moved:
		_last_centre = centre
		changed = _rescan(centre)
	var started: int = Time.get_ticks_usec()
	var built: int = 0
	while not _pending.is_empty():
		if built > 0 and float(Time.get_ticks_usec() - started) / 1000.0 > stream_budget_ms:
			break
		_build_chunk(_pending.pop_front())
		built += 1
		changed = true
	if changed:
		_after_change()
	return changed


## Everything inside the build radius of `centre` built, everything beyond the free radius gone, nothing
## pending. With stream_build_radius 0 this builds every chunk.
func settle(centre: Vector3) -> void:
	_drop_jobs()
	_last_centre = centre
	_rescan(centre)
	while not _pending.is_empty():
		_build_chunk(_pending.pop_front())
	_after_change()


## Resident trees.
func tree_count() -> int:
	return (_layout.get("positions", PackedVector3Array()) as PackedVector3Array).size()


## Trees in every chunk built at least once since rebuild(): the forest's content rather than the view's.
## After a sweep that visits every chunk this is what tree_count() was before streaming.
func total_trees() -> int:
	var n: int = 0
	for key: Vector2i in _chunk_counts:
		n += int(_chunk_counts[key])
	return n


## Candidates the RNG asked for, before grounding.
func planned_count() -> int:
	return (_plan.get("positions", PackedVector3Array()) as PackedVector3Array).size()


func resident_chunks() -> int:
	return _chunk_rows.size()


## Grounded trees in a resident chunk; 0 when it is not resident.
func chunk_tree_count(key: Vector2i) -> int:
	return (_chunk_rows[key] as Array).size() if _chunk_rows.has(key) else 0


func chunk_keys() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Vector2i in _chunk_rows:
		out.append(key)
	out.sort()
	return out


func planned_chunk_keys() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Vector2i in _chunk_plan:
		out.append(key)
	out.sort()
	return out


## Digest of a resident chunk's grounded trees (positions, archetypes, yaws, scales); 0 when not resident.
func chunk_fingerprint(key: Vector2i) -> int:
	if not _chunk_rows.has(key):
		return 0
	return _rows_fingerprint(_chunk_rows[key])


## Counters plus the streaming bookkeeping: `resident_chunks`, `ever_trees` (every chunk built at least
## once), `nodes` (resident multimeshes and bodies), `mismatches` (rebuilds that did not reproduce their
## first build) and the load-time split in milliseconds: plan (candidates), mesh (TreeGen), ground, build.
func stats() -> Dictionary:
	var out: Dictionary = _stats.duplicate(true)
	out["resident_chunks"] = _chunk_rows.size()
	out["planned_chunks"] = _chunk_plan.size()
	out["ever_trees"] = total_trees()
	out["ever_chunks"] = _chunk_counts.size()
	# Two nodes per pool body (the body and its shape); multimeshes are one node each.
	out["nodes"] = int(_stats.get("multimeshes", 0)) + _bodies.size() * 2
	var ever_nodes: int = _bodies.size() * 2
	for key: Vector2i in _chunk_node_counts:
		ever_nodes += int(_chunk_node_counts[key])
	out["ever_nodes"] = ever_nodes
	out["mismatches"] = _mismatches
	out["builds"] = _builds
	out["frees"] = _frees
	out["pending"] = _pending.size()
	out["plan_ms"] = float(_plan_usec) / 1000.0
	out["mesh_ms"] = float(_mesh_usec) / 1000.0
	out["ground_ms"] = float(_ground_usec) / 1000.0
	out["build_ms"] = float(_build_usec) / 1000.0
	return out


## Resident tree positions, local to this node, in chunk-key order.
func positions() -> PackedVector3Array:
	return _layout.get("positions", PackedVector3Array())


## Fingerprint of the resident layout, read in chunk-key order so it does not depend on build order.
func layout_hash() -> int:
	return hash([_layout.get("positions", PackedVector3Array()), _layout.get("archetypes", PackedStringArray()),
		_layout.get("yaws", PackedFloat32Array()), _layout.get("scales", PackedFloat32Array())])


## Pure, scene-free placement so tests can check it directly. Trees gather around a handful of cluster
## centres with density falling off from each centre (a uniform scatter reads as wallpaper, clumps read as
## woodland), never inside clearing_radius of the origin and never on top of each other.
static func plan_layout(tree_count: int, forest_radius: float, clearing: float, seed_v: int, mix: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n: int = maxi(0, tree_count)
	var outer: float = maxf(clearing + 1.0, forest_radius)
	var cluster_n: int = clampi(n / 25, 3, 12)
	var cluster_r: float = outer * 0.45
	var centres := PackedVector2Array()
	for c: int in cluster_n:
		var d: float = rng.randf_range(clearing + cluster_r * 0.3, outer - cluster_r * 0.3)
		centres.append(Vector2.from_angle(rng.randf_range(0.0, TAU)) * d)
	var weights: Array[float] = []
	var names: Array[String] = []
	for key: Variant in mix.keys():
		if float(mix[key]) > 0.0:
			names.append(str(key))
			weights.append(float(mix[key]))
	var positions := PackedVector3Array()
	var archetypes := PackedStringArray()
	var yaws := PackedFloat32Array()
	var scales := PackedFloat32Array()
	for i: int in n:
		var pos: Vector2 = Vector2.ZERO
		var ok: bool = false
		for attempt: int in PLACE_ATTEMPTS:
			var c: Vector2 = centres[rng.randi_range(0, cluster_n - 1)]
			var cand: Vector2 = c + Vector2.from_angle(rng.randf_range(0.0, TAU)) * cluster_r * pow(rng.randf(), 0.65)
			var d: float = cand.length()
			if d < clearing or d > outer or _too_close(cand, positions):
				continue
			pos = cand
			ok = true
			break
		if not ok:
			pos = Vector2.from_angle(rng.randf_range(0.0, TAU)) * rng.randf_range(clearing, outer)
		positions.append(Vector3(pos.x, 0.0, pos.y))
		archetypes.append(_weighted(names, weights, rng))
		yaws.append(rng.randf_range(0.0, TAU))
		scales.append(rng.randf_range(0.8, 1.25))
	return {"positions": positions, "archetypes": archetypes, "yaws": yaws, "scales": scales, "clusters": centres}


## Trees scattered along a polyline rather than round a centre: a random point on the line, pushed out
## sideways between `gap` and `half`, which is what a road through a wood looks like. Same shape as
## plan_layout returns, so merge_layout can pour one into the other.
static func plan_band(points: PackedVector2Array, gap: float, half: float, tree_count: int, seed_v: int,
		mix: Dictionary, landmark_t: float = 0.5, landmark_scale: float = 0.0) -> Dictionary:
	var positions := PackedVector3Array()
	var archetypes := PackedStringArray()
	var yaws := PackedFloat32Array()
	var scales := PackedFloat32Array()
	var out: Dictionary = {"positions": positions, "archetypes": archetypes, "yaws": yaws, "scales": scales}
	if points.size() < 2 or tree_count <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var names: Array[String] = []
	var weights: Array[float] = []
	for key: Variant in mix.keys():
		if float(mix[key]) > 0.0:
			names.append(str(key))
			weights.append(float(mix[key]))
	if names.is_empty():
		return out
	var reach: float = maxf(gap + 0.5, half)
	for i: int in tree_count:
		var t: float = rng.randf()
		var spot: Vector2 = point_on(points, t)
		var side: float = 1.0 if rng.randf() < 0.5 else -1.0
		# Crowded near the road and thinning outward: the power biases the draw toward the gap.
		var push: float = lerpf(gap, reach, pow(rng.randf(), 0.7))
		var cand: Vector2 = spot + heading_at(points, t).orthogonal() * push * side
		if _too_close(cand, positions):
			continue
		positions.append(Vector3(cand.x, 0.0, cand.y))
		archetypes.append(_weighted(names, weights, rng))
		yaws.append(rng.randf_range(0.0, TAU))
		scales.append(rng.randf_range(0.85, 1.3))
	if landmark_scale > 0.0:
		var lt: float = clampf(landmark_t, 0.0, 1.0)
		var where: Vector2 = point_on(points, lt) + heading_at(points, lt).orthogonal() * (reach * 0.55)
		positions.append(Vector3(where.x, 0.0, where.y))
		archetypes.append(names[0])
		yaws.append(rng.randf_range(0.0, TAU))
		scales.append(landmark_scale)
	return {"positions": positions, "archetypes": archetypes, "yaws": yaws, "scales": scales}


## The woods listed in `path`, or an empty array when there is no file or it is the wrong shape. A wood
## with no name is dropped: an unnamed row is almost always a typo, and a silent one would be a wood that
## nobody could find a mistake in.
static func groves_of(path: String) -> Array:
	var out: Array = []
	if path == "" or not FileAccess.file_exists(path):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("Forest: %s is not a JSON object" % path)
		return out
	for row: Variant in (data as Dictionary).get("groves", []):
		if row is Dictionary and str((row as Dictionary).get("name", "")) != "":
			out.append(row)
	return out


static func _vec(raw: Variant) -> Vector2:
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2(float((raw as Array)[0]), float((raw as Array)[1]))
	return Vector2.ZERO


## A dense ring of wood round a clearing. Density rises toward the outer edge so the wood closes behind
## you: from inside the clearing it is a wall, and from outside there is no clearing at all.
static func plan_grove(centre: Vector2, radius: float, clearing: float, tree_count: int, seed_v: int,
		mix: Dictionary) -> Dictionary:
	var positions := PackedVector3Array()
	var archetypes := PackedStringArray()
	var yaws := PackedFloat32Array()
	var scales := PackedFloat32Array()
	var out: Dictionary = {"positions": positions, "archetypes": archetypes, "yaws": yaws, "scales": scales}
	if radius <= 0.0 or tree_count <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var names: Array[String] = []
	var weights: Array[float] = []
	for key: Variant in mix.keys():
		if float(mix[key]) > 0.0:
			names.append(str(key))
			weights.append(float(mix[key]))
	if names.is_empty():
		return out
	var inner: float = maxf(0.0, clearing)
	# A wood asks for thousands of candidates and _too_close walks every tree placed so far, which is
	# quadratic and would cost seconds of load time here. Same rule, read out of 1.6 m buckets.
	var grid: Dictionary = {}
	for i: int in tree_count:
		# sqrt spreads evenly by area; the extra power crowds the outer edge, which is what makes the wood
		# a wall from outside and a room from within.
		var t: float = pow(rng.randf(), 0.55)
		var r: float = lerpf(inner, radius, sqrt(t))
		var a: float = rng.randf_range(0.0, TAU)
		var cand: Vector2 = centre + Vector2(cos(a), sin(a)) * r
		if _crowded(cand, grid):
			continue
		_mark(cand, grid)
		positions.append(Vector3(cand.x, 0.0, cand.y))
		archetypes.append(_weighted(names, weights, rng))
		yaws.append(rng.randf_range(0.0, TAU))
		scales.append(rng.randf_range(0.8, 1.2))
	return out


## Pours `extra` into `into`, in place. Both carry the four parallel arrays.
static func merge_layout(into: Dictionary, extra: Dictionary) -> void:
	if (extra.get("positions", PackedVector3Array()) as PackedVector3Array).is_empty():
		return
	for key: String in ["positions", "archetypes", "yaws", "scales"]:
		var merged: Variant = into[key]
		for item: Variant in extra[key]:
			merged.append(item)
		into[key] = merged


## Candidate indices of a plan, bucketed by the chunk_size square their local XZ falls in. Pure: the same
## plan and size always give the same buckets, in the same order within each bucket.
static func bucket_plan(plan: Dictionary, size: float) -> Dictionary:
	var out: Dictionary = {}
	var cell: float = maxf(1.0, size)
	var positions: PackedVector3Array = plan.get("positions", PackedVector3Array())
	for i: int in positions.size():
		var key := Vector2i(int(floor(positions[i].x / cell)), int(floor(positions[i].z / cell)))
		if not out.has(key):
			out[key] = PackedInt32Array()
		# Read, append, write back: a packed array read out of a Dictionary is a copy (see _crowded).
		var bucket: PackedInt32Array = out[key]
		bucket.append(i)
		out[key] = bucket
	return out


## Distance from a local XZ point to the nearest point of a chunk's square (0 inside it).
static func chunk_distance(key: Vector2i, size: float, at: Vector2) -> float:
	var lo := Vector2(float(key.x) * size, float(key.y) * size)
	var hi := lo + Vector2.ONE * size
	var dx: float = maxf(maxf(lo.x - at.x, 0.0), at.x - hi.x)
	var dz: float = maxf(maxf(lo.y - at.y, 0.0), at.y - hi.y)
	return Vector2(dx, dz).length()


## The point `t` of the way along a polyline, measured by distance rather than by segment count.
static func point_on(points: PackedVector2Array, t: float) -> Vector2:
	var lengths: Array[float] = []
	var total: float = 0.0
	for i: int in range(points.size() - 1):
		var seg: float = points[i].distance_to(points[i + 1])
		lengths.append(seg)
		total += seg
	if total <= 0.0:
		return points[0]
	var want: float = clampf(t, 0.0, 1.0) * total
	for i: int in range(lengths.size()):
		if want <= lengths[i] or i == lengths.size() - 1:
			return points[i].lerp(points[i + 1], clampf(want / maxf(0.001, lengths[i]), 0.0, 1.0))
		want -= lengths[i]
	return points[points.size() - 1]


## The unit direction of the polyline at `t`, for pushing a tree out sideways from it.
static func heading_at(points: PackedVector2Array, t: float) -> Vector2:
	var here: Vector2 = point_on(points, t)
	var dir: Vector2 = point_on(points, minf(1.0, t + 0.02)) - here
	if dir.length_squared() < 0.0001:
		dir = point_on(points, 1.0) - point_on(points, 0.0)
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT


## Puts the collider pool on the trees nearest `at`, nearest first, and returns how many bodies were used.
## Does nothing when the player has not moved collider_step since the last deal, so a frame of walking costs
## one distance check. Public so a test can drive it without a scene tree.
func deal(at: Vector3) -> int:
	if _bodies.is_empty():
		return 0
	if _dealt_at.distance_squared_to(at) < collider_step * collider_step:
		return _dealt
	_dealt_at = at
	var near: Array[int] = near_trees(at, collider_reach)
	near.sort_custom(func(a: int, b: int) -> bool:
		return _flat(_tree_rows[a]["at"], at) < _flat(_tree_rows[b]["at"], at))
	var used: int = mini(_bodies.size(), near.size())
	for k: int in _bodies.size():
		var body: StaticBody3D = _bodies[k]
		if k >= used:
			# A body with nothing to stand on is parked far below the world rather than freed: freeing and
			# remaking bodies on every deal is what makes a streaming pool hitch.
			body.position = Vector3(0.0, -4000.0, 0.0)
			continue
		var row: Dictionary = _tree_rows[near[k]]
		_body_shapes[k].radius = float(row["radius"])
		_body_shapes[k].height = float(row["height"])
		body.transform = Transform3D(Basis.from_euler(Vector3(0.0, float(row["yaw"]), 0.0)),
				(row["at"] as Vector3) + Vector3.UP * float(row["height"]) * 0.5)
	_dealt = used
	return used


## Which resident trees are within `reach` of `at`, by index into the resident rows, read out of the bucket
## index rather than by walking every tree. Unordered.
func near_trees(at: Vector3, reach: float) -> Array[int]:
	var out: Array[int] = []
	var lo := Vector2(at.x - reach, at.z - reach)
	var hi := Vector2(at.x + reach, at.z + reach)
	var reach_sq: float = reach * reach
	for bx: int in range(floori(lo.x / INDEX_BUCKET), floori(hi.x / INDEX_BUCKET) + 1):
		for bz: int in range(floori(lo.y / INDEX_BUCKET), floori(hi.y / INDEX_BUCKET) + 1):
			var bucket: Variant = _tree_index.get(Vector2i(bx, bz))
			if bucket == null:
				continue
			for i: int in bucket as Array:
				if _flat(_tree_rows[i]["at"], at) <= reach_sq:
					out.append(i)
	return out


## How many bodies the last deal put on a tree.
func colliders_dealt() -> int:
	return _dealt


## Follows `player` from the next frame on. Null parks the pool back on the anchors.
func track(player: Node3D) -> void:
	_tracked = player
	if player == null:
		_dealt_at = FAR
		deal(_first_anchor())


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length_squared()


func _first_anchor() -> Vector3:
	if collider_anchors.is_empty():
		return Vector3.ZERO
	return Vector3(collider_anchors[0].x, 0.0, collider_anchors[0].y)


## Distance from a tree to the nearest anchor, the origin included. Pure, so a test can check that a
## far-off anchor really does win colliders away from the trees beside the spawn.
static func anchor_distance(at: Vector3, anchors: PackedVector2Array) -> float:
	var flat := Vector2(at.x, at.z)
	var best: float = flat.length()
	for a: Vector2 in anchors:
		best = minf(best, flat.distance_to(a))
	return best


## Whether anything already in `grid` is inside MIN_SPACING of `cand`. The grid is keyed on MIN_SPACING
## cells, so one candidate reads nine buckets however large the wood is.
## The buckets hold plain Arrays, NOT PackedVector2Arrays: a packed array read back out of a Dictionary is
## a copy, so `(grid[key] as PackedVector2Array).append(p)` throws the append away and every candidate then
## passes. That is not a guess -- it is how this went wrong the first time, and the wood placed every one of
## 15,000 candidates on top of itself.
static func _crowded(cand: Vector2, grid: Dictionary) -> bool:
	var key := Vector2i(floori(cand.x / MIN_SPACING), floori(cand.y / MIN_SPACING))
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			var bucket: Variant = grid.get(Vector2i(key.x + dx, key.y + dz))
			if bucket == null:
				continue
			for p: Vector2 in bucket as Array:
				if p.distance_squared_to(cand) < MIN_SPACING * MIN_SPACING:
					return true
	return false


static func _mark(at: Vector2, grid: Dictionary) -> void:
	var key := Vector2i(floori(at.x / MIN_SPACING), floori(at.y / MIN_SPACING))
	if not grid.has(key):
		grid[key] = []
	(grid[key] as Array).append(at)


static func _too_close(cand: Vector2, placed: PackedVector3Array) -> bool:
	for q: Vector3 in placed:
		if Vector2(q.x, q.z).distance_squared_to(cand) < MIN_SPACING * MIN_SPACING:
			return true
	return false


static func _weighted(names: Array[String], weights: Array[float], rng: RandomNumberGenerator) -> String:
	if names.is_empty():
		return "fir"
	var total: float = 0.0
	for w: float in weights:
		total += w
	var roll: float = rng.randf() * total
	for i: int in names.size():
		roll -= weights[i]
		if roll <= 0.0:
			return names[i]
	return names[names.size() - 1]


# --- streaming -------------------------------------------------------------------------------------------

# Decides every planned chunk against the centre: frees the far resident ones now, queues the near absent
# ones nearest first. With no stream radius every absent chunk is queued and nothing is ever freed.
func _rescan(centre: Vector3) -> bool:
	var local: Vector3 = to_local(centre) if is_inside_tree() else transform.affine_inverse() * centre
	var at := Vector2(local.x, local.z)
	var size: float = maxf(1.0, chunk_size)
	var changed: bool = false
	_pending.clear()
	if stream_build_radius <= 0.0:
		for key: Vector2i in planned_chunk_keys():
			if not _chunk_rows.has(key):
				_pending.append(key)
		return false
	for key: Vector2i in _chunk_rows.keys():
		if chunk_distance(key, size, at) > stream_free_radius:
			_free_chunk(key)
			changed = true
	var distances: Dictionary = {}
	var lo := Vector2i(floori((at.x - stream_build_radius) / size), floori((at.y - stream_build_radius) / size))
	var hi := Vector2i(floori((at.x + stream_build_radius) / size), floori((at.y + stream_build_radius) / size))
	for kx: int in range(lo.x, hi.x + 1):
		for kz: int in range(lo.y, hi.y + 1):
			var key := Vector2i(kx, kz)
			if not _chunk_plan.has(key) or _chunk_rows.has(key):
				continue
			var d: float = chunk_distance(key, size, at)
			if d <= stream_build_radius:
				_pending.append(key)
				distances[key] = d
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: float = float(distances[a])
		var db: float = float(distances[b])
		return da < db if da != db else a < b)
	return changed


## One planned chunk's trees standing on the ground, the ones the level refuses left out: four parallel arrays.
func grounded_chunk(key: Vector2i) -> Dictionary:
	return _grounded_at(key, global_position if is_inside_tree() else position)


func _grounded_at(key: Vector2i, origin: Vector3) -> Dictionary:
	var positions := PackedVector3Array()
	var names := PackedStringArray()
	var yaws := PackedFloat32Array()
	var scales := PackedFloat32Array()
	for i: int in _chunk_plan.get(key, PackedInt32Array()) as PackedInt32Array:
		positions.append((_plan["positions"] as PackedVector3Array)[i])
		names.append((_plan["archetypes"] as PackedStringArray)[i])
		yaws.append((_plan["yaws"] as PackedFloat32Array)[i])
		scales.append((_plan["scales"] as PackedFloat32Array)[i])
	return GroundPlacement.ground_layout({"positions": positions, "archetypes": names, "yaws": yaws, "scales": scales, "clusters": PackedVector2Array()},
			origin, height_sampler, placement_filter)


## The crown of `archetype` at its simplest, for forest_far.gd; null for a kind this forest does not grow.
func far_crown(archetype: String, shape: int = 0) -> ArrayMesh:
	return _trees[archetype][shape]["lod2"]["cards"] if _trees.has(archetype) else null


## A grounded chunk's trees sorted into what is drawn together: rows of {kind, shape, cell, crowded, members}.
## forest_far.gd asks the same question, so a tree keeps its shape when it changes hands at cull_distance.
func groups_of(key: Vector2i, positions: PackedVector3Array, names: PackedStringArray) -> Array[Dictionary]:
	var by_kind: Dictionary = {}
	for i: int in positions.size():
		if not by_kind.has(names[i]):
			by_kind[names[i]] = []
		(by_kind[names[i]] as Array).append(i)
	var out: Array[Dictionary] = []
	for kind: String in by_kind:
		var members: Array = by_kind[kind]
		var crowded: bool = members.size() > SPLIT_ABOVE
		var shapes: int = (_trees[kind] as Array).size()
		var first: int = posmod(hash([key.x, key.y, kind]), shapes)
		var mid := Vector3.ZERO
		for i: int in members:
			mid += positions[i] / float(members.size())
		var groups: Dictionary = {}
		for i: int in members:
			# G-TREES: a visibility range is measured to the node's centre, so a 40 m chunk can only promise full
			# detail within 12 m by keeping every tree within 40 m of its centre at the near level -- 1,400 trees
			# in the densest wood. A crowded chunk is cut into quarters instead, each switching on its own.
			var cell: int = (1 if positions[i].x > mid.x else 0) + (2 if positions[i].z > mid.z else 0) if crowded else 0
			var shape: int = (first + (i if mix_shapes else cell)) % shapes
			var at := Vector2i(cell, shape)
			if not groups.has(at):
				groups[at] = {"kind": kind, "shape": shape, "cell": cell, "crowded": crowded, "members": []}
				out.append(groups[at])
			(groups[at]["members"] as Array).append(i)
	return out


# Grounds one chunk's candidates through the level's sampler and filter and sorts them into what is drawn together. The
# sub-layout goes through GroundPlacement exactly as the whole forest used to, so a chunk holds the trees the full
# build would have put there. Arithmetic only: _play runs it on a worker thread.
func _prepare(key: Vector2i, origin: Vector3) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var grounded: Dictionary = _grounded_at(key, origin)
	var ground_usec: int = Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	var positions: PackedVector3Array = grounded["positions"]
	var names: PackedStringArray = grounded["archetypes"]
	var yaws: PackedFloat32Array = grounded["yaws"]
	var scales: PackedFloat32Array = grounded["scales"]
	var rows: Array[Dictionary] = []
	for i: int in positions.size():
		rows.append({"at": positions[i], "yaw": yaws[i], "scale": scales[i], "archetype": names[i]})
	var stands: Array[Dictionary] = []
	for group: Dictionary in groups_of(key, positions, names):
		var archetype: String = group["kind"]
		var members: Array = group["members"]
		var tree: Dictionary = _trees[archetype][group["shape"]]
		var near: float = minf(lod1_distance, NEAR_RANGE_CAP - (chunk_size * 0.35 if group["crowded"] else 0.0))
		var places := PackedFloat32Array()
		for i: int in members:
			rows[i]["radius"] = float(tree["lod0"]["collider_radius"]) * scales[i]
			rows[i]["height"] = float(tree["lod0"]["height"]) * scales[i]
			var b: Basis = Basis.from_euler(Vector3(0.0, yaws[i], 0.0)).scaled(Vector3.ONE * scales[i])
			var o: Vector3 = positions[i]
			# as MultiMesh.buffer wants it: three rows of the 3 x 4 matrix
			places.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z]))
		stands.append({"tag": "%s%d_%d_%d_%d" % [archetype, group["shape"], key.x, key.y, group["cell"]], "tree": tree, "places": places, "near": near,
			"kind": archetype, "count": members.size()})
	return {"rows": rows, "stands": stands, "ground_usec": ground_usec, "usec": Time.get_ticks_usec() - started}


# Puts a chunk's multimeshes into the world, from what _prepare made of it.
func _build_chunk(key: Vector2i, made: Dictionary = {}) -> void:
	if _chunk_rows.has(key) or not _chunk_plan.has(key):
		return
	if made.is_empty():
		made = _prepare(key, global_position if is_inside_tree() else position)
	_ground_usec += int(made["ground_usec"])
	var started: int = Time.get_ticks_usec() - int(made["usec"])
	var rows: Array[Dictionary] = made["rows"]
	var nodes: Array[Node] = []
	for stand: Dictionary in made["stands"]:
		_add_levels(nodes, stand["tag"], stand["tree"], stand["places"], stand["near"])
		var archetype: String = stand["kind"]
		var count_here: int = stand["count"]
		var per: Dictionary = _stats["per_archetype"]
		per[archetype] = int(per.get(archetype, 0)) + count_here
		var v: Dictionary = _verts[archetype]
		_stats["trunk_vertices"] += int(v["trunk"]) * count_here
		_stats["card_vertices"] += int(v["cards"]) * count_here
		_stats["card_vertices_lod1"] += int(v["cards1"]) * count_here
	_chunk_nodes[key] = nodes
	_chunk_rows[key] = rows
	var print_now: int = _rows_fingerprint(rows)
	if _chunk_prints.has(key):
		if int(_chunk_prints[key]) != print_now:
			_mismatches += 1
	else:
		_chunk_prints[key] = print_now
		_chunk_counts[key] = rows.size()
		_chunk_node_counts[key] = nodes.size()
	_rows_dirty = true
	_builds += 1
	_build_usec += Time.get_ticks_usec() - started


func _free_chunk(key: Vector2i) -> void:
	if not _chunk_rows.has(key):
		return
	var rows: Array[Dictionary] = _chunk_rows[key]
	var per: Dictionary = _stats["per_archetype"]
	for row: Dictionary in rows:
		var archetype: String = row["archetype"]
		var v: Dictionary = _verts[archetype]
		per[archetype] = int(per.get(archetype, 0)) - 1
		_stats["trunk_vertices"] -= int(v["trunk"])
		_stats["card_vertices"] -= int(v["cards"])
		_stats["card_vertices_lod1"] -= int(v["cards1"])
	var in_tree: bool = is_inside_tree()
	for node: Node in _chunk_nodes[key] as Array:
		remove_child(node)
		if in_tree:
			node.queue_free()
		else:
			node.free()
		_stats["multimeshes"] -= 1
	_chunk_nodes.erase(key)
	_chunk_rows.erase(key)
	_rows_dirty = true
	_frees += 1


# After residency changed: the flat rows and bucket index the pool reads are rebuilt in chunk-key order,
# the pool grows to its cap if it can, and the deal is forced to happen again on the next call.
func _after_change() -> void:
	if not _rows_dirty:
		return
	_rows_dirty = false
	_take_flat(_flatten(_resident_rows()))


func _resident_rows() -> Array[Array]:
	var out: Array[Array] = []
	for key: Vector2i in chunk_keys():
		out.append(_chunk_rows[key])
	return out


# Every resident tree in one list, which of them stand in which square, and the layout as packed arrays. Reads rows
# that nobody changes once their chunk stands, so _play has a worker thread do it.
static func _flatten(chunks: Array[Array]) -> Dictionary:
	var rows: Array[Dictionary] = []
	var index: Dictionary = {}
	var positions := PackedVector3Array()
	var names := PackedStringArray()
	var yaws := PackedFloat32Array()
	var scales := PackedFloat32Array()
	for chunk: Array in chunks:
		for row: Dictionary in chunk:
			var i: int = rows.size()
			rows.append(row)
			var at: Vector3 = row["at"]
			positions.append(at)
			names.append(row["archetype"])
			yaws.append(row["yaw"])
			scales.append(row["scale"])
			# Plain Array, not PackedInt32Array: see _crowded. A packed array out of a Dictionary is a copy.
			var bucket := Vector2i(floori(at.x / INDEX_BUCKET), floori(at.z / INDEX_BUCKET))
			if not index.has(bucket):
				index[bucket] = []
			(index[bucket] as Array).append(i)
	return {"rows": rows, "index": index, "positions": positions, "archetypes": names, "yaws": yaws, "scales": scales}


func _take_flat(flat: Dictionary) -> void:
	_tree_rows = flat["rows"]
	_tree_index = flat["index"]
	_layout = {"positions": flat["positions"], "archetypes": flat["archetypes"], "yaws": flat["yaws"], "scales": flat["scales"],
		"clusters": _plan.get("clusters", PackedVector2Array())}
	_ensure_pool()
	_dealt_at = FAR
	if _tracked == null or not is_instance_valid(_tracked):
		deal(_first_anchor())
	residency_changed.emit()


static func _rows_fingerprint(rows: Array[Dictionary]) -> int:
	var positions := PackedVector3Array()
	var names := PackedStringArray()
	var yaws := PackedFloat32Array()
	var scales := PackedFloat32Array()
	for row: Dictionary in rows:
		positions.append(row["at"])
		names.append(row["archetype"])
		yaws.append(row["yaw"])
		scales.append(row["scale"])
	return hash([positions, names, yaws, scales])


func _add_multimesh(into: Array[Node], node_name: String, mesh: ArrayMesh, places: PackedFloat32Array, range_begin: float, range_end: float,
		shadows: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON) -> void:
	if mesh.get_surface_count() == 0 or places.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = places.size() / 12
	mm.buffer = places
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = shadows
	mmi.visibility_range_begin = range_begin
	mmi.visibility_range_end = range_end
	# Hysteresis, not a fade (fade mode stays disabled): a chunk on the line does not flicker between levels.
	mmi.visibility_range_begin_margin = LOD_HYSTERESIS if range_begin > 0.0 else 0.0
	mmi.visibility_range_end_margin = LOD_HYSTERESIS if range_end < cull_distance else 0.0
	add_child(mmi)
	into.append(mmi)
	_stats["multimeshes"] += 1


## Grows the collider pool toward its cap. The pool is collider_count bodies, made once and moved onto
## whichever trees are near the player from then on (see deal). Before W19 the bodies were made per tree
## and never moved, which meant the trees you could lean on were decided at load: fine while the forest was
## six hundred trees round the spawn, useless at 11,600 across five woods. Under streaming the resident rows
## can start small, so the pool is topped up as more trees come into reach, never beyond the cap and never
## shrunk: freeing and remaking bodies is what makes a pool hitch.
func _ensure_pool() -> void:
	var limit: int = mini(collider_count, _tree_rows.size())
	while _bodies.size() < limit:
		var k: int = _bodies.size()
		var shape := CylinderShape3D.new()
		shape.radius = 0.2
		shape.height = 1.0
		var body := StaticBody3D.new()
		body.name = "TreeBody_%d" % k
		body.collision_layer = WORLD_LAYER
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		add_child(body)
		_built.append(body)
		_bodies.append(body)
		_body_shapes.append(shape)
		_stats["colliders"] += 1


## One archetype's trees in one chunk (or quarter chunk): three levels of one skeleton, trunk and crown
## switching together at `near` and at FAR_RANGE_FRACTION of the way to cull_distance. Near and mid trees
## are drawn in full but cast the shadow of the level below: four shadow cascades of 5k-triangle trees cost
## more than the picture they are in, and no one can tell a spray's shadow from a spray's.
func _add_levels(nodes: Array[Node], tag: String, tree: Dictionary, places: PackedFloat32Array, near: float) -> void:
	var lod0: Dictionary = tree["lod0"]
	var lod1: Dictionary = tree["lod1"]
	var lod2: Dictionary = tree["lod2"]
	var far: float = clampf(maxf(cull_distance * FAR_RANGE_FRACTION, near + FAR_MIN_BAND), near, cull_distance)
	_add_multimesh(nodes, "Trunk0_" + tag, lod0["trunk"], places, 0.0, near, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_multimesh(nodes, "Cards0_" + tag, lod0["cards"], places, 0.0, near, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_multimesh(nodes, "TrunkShade_" + tag, lod1["trunk"], places, 0.0, near, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	_add_multimesh(nodes, "CardsShade_" + tag, lod1["cards"], places, 0.0, near, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	_add_multimesh(nodes, "Trunk1_" + tag, lod1["trunk"], places, near, far, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_multimesh(nodes, "Cards1_" + tag, lod1["cards"], places, near, far, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_multimesh(nodes, "TrunkShade1_" + tag, lod2["trunk"], places, near, far, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	_add_multimesh(nodes, "CardsShade1_" + tag, lod2["cards"], places, near, far, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	_add_multimesh(nodes, "Trunk2_" + tag, lod2["trunk"], places, far, cull_distance)
	_add_multimesh(nodes, "Cards2_" + tag, lod2["cards"], places, far, cull_distance)


## The three detail levels of one archetype's tree, built once per (archetype, params, seed) for the whole
## run: every Forest and every TreeStand that streams in shares them, so a site's wood costs no mesh build.
static func _tree_meshes(archetype: String, mesh_seed: int) -> Dictionary:
	var p: Dictionary = TreeGen.params_for(archetype)
	var key: Array = [archetype, mesh_seed, hash(p)]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var out: Dictionary = {}
	for level: int in 3:
		var tree: Dictionary = TreeGen.build(TreeGen.lod_params(p, level), mesh_seed)
		(tree["trunk"] as ArrayMesh).surface_set_material(0, TreeMaterials.bark_for(archetype))
		if (tree["cards"] as ArrayMesh).get_surface_count() > 0:
			(tree["cards"] as ArrayMesh).surface_set_material(0, TreeMaterials.cards_for(archetype))
		out["lod%d" % level] = tree
	_mesh_cache[key] = out
	return out


static func _vertex_count(mesh: ArrayMesh) -> int:
	if mesh.get_surface_count() == 0:
		return 0
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
