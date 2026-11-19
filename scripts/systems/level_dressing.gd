extends Node3D
class_name LevelDressing
## Non-gameplay set dressing (rocks, logs, stumps, ferns, shrubs, crates) built from a JSON description in
## data/dressing/ so the level scene stays small and every placement is reviewable text. Repeated models go
## through MultiMesh, one per model per `chunk_size` cell, so distance culling and mesh LOD act on local
## groups instead of one level-wide bounding box. Only sets marked `collide` get a StaticBody3D; the JSON's
## keep_out rectangles fence random scatter off the probe routes, the props and the pit.
##
## Streaming (W22-B): build() PLANS every set (one seeded RNG pass, as before, so every placement is where
## it always was) and buckets the placements into chunk_size cells; the cells' multimeshes and colliders
## are then built only within stream_build_radius of the stream centre and freed beyond stream_free_radius.
## The plan is fixed after build(), so a cell freed and rebuilt is the same cell (chunk_fingerprint, checked
## in tests/test_w22_stream.gd). stream_build_radius 0 builds every cell in build() and never frees one,
## which is what the greybox and the dressing tests still get. The model scenes are loaded during the plan,
## not per cell: there are a dozen of them whatever the size of the world, and a load() of a photoscan on
## the main thread is a hitch nobody should pay for mid-walk.
##
## Set keys: model (gltf/glb path) · mesh (one MeshInstance3D name: its glTF offset is dropped so the piece
## centres on the placement) or meshes (several names: their offsets are kept so a multi-part prop assembles)
## · y · scale [min, max] for scatter · place [{at: [x, z], yaw, scale}] · scatter [{zone: {min, max},
## count, min_gap}] · range_end · shadows · collide.

const WORLD_LAYER := 1
const DEFAULT_RANGE_END := 90.0
const COLLIDER_SHRINK := 0.85
const SCATTER_TRIES := 30
const FAR := Vector3(INF, INF, INF)

## Fired after a build, update or settle that built or freed at least one cell.
signal residency_changed()

@export_file("*.json") var data_path: String = ""
@export var chunk_size: float = 24.0
## Off when a level sets height_sampler / placement_filter first and calls build() itself.
@export var auto_build: bool = true
@export_group("Streaming")
## Cells whose square comes within this many metres of the stream centre are built. 0 builds every cell.
@export var stream_build_radius: float = 0.0
## A built cell is freed once its square is farther than this. Keep it above stream_build_radius.
@export var stream_free_radius: float = 0.0
## How far the centre moves before the cells are checked again.
@export var stream_step: float = 8.0
## Milliseconds of cell building per update. At least one pending cell is built per update regardless.
@export var stream_budget_ms: float = 3.0

## Optional world ground (x, z) -> y: a set's `y` then becomes an offset above the ground, not absolute.
var height_sampler: Callable = Callable()
## Optional (x, z) -> bool: scatter points failing it (water, cliffs) are dropped; `place` entries are kept.
var placement_filter: Callable = Callable()
## Optional world ground normal (x, z) -> Vector3. When valid, scattered props tilt `align` of the way toward
## it and sink `sink` metres (per set, else the file's align_default / sink_default), so nothing hangs off a
## slope by one edge. Flat levels without it (greybox) place exactly as before.
var normal_sampler: Callable = Callable()
var _align_default: float = 0.5
var _sink_default: float = 0.0

var _instances: int = 0
var _multimeshes: int = 0
var _colliders: int = 0
var _triangles: int = 0
var _origins: PackedVector3Array = PackedVector3Array()
var _mesh_cache: Dictionary = {}
# The plan: per set what to draw and how, and per cell which sets place what there.
var _sets: Array[Dictionary] = []
var _chunk_plan: Dictionary = {}
var _chunk_nodes: Dictionary = {}
var _chunk_prints: Dictionary = {}
var _chunk_counts: Dictionary = {}
var _chunk_node_counts: Dictionary = {}
var _resident_instances: int = 0
var _pending: Array[Vector2i] = []
var _last_centre: Vector3 = FAR
var _tracked: Node3D = null
var _mismatches: int = 0
var _builds: int = 0
var _frees: int = 0
var _plan_usec: int = 0
var _mesh_usec: int = 0
var _build_usec: int = 0


func _ready() -> void:
	if data_path != "" and auto_build:
		build(load_data(data_path))


func _process(_delta: float) -> void:
	if _tracked == null or not is_instance_valid(_tracked):
		return
	update(_tracked.global_position)


## instances planned · multimeshes resident (one draw each, before culling) · colliders resident · LOD0
## triangles if every planned instance drew. Plus the streaming bookkeeping: resident_instances and
## resident_chunks, ever_instances (cells built at least once), nodes (resident node count), mismatches
## (rebuilds that did not reproduce their first build) and the load split in ms (plan, mesh, build).
func stats() -> Dictionary:
	var ever: int = 0
	for key: Vector2i in _chunk_counts:
		ever += int(_chunk_counts[key])
	var ever_nodes: int = 0
	for key: Vector2i in _chunk_node_counts:
		ever_nodes += int(_chunk_node_counts[key])
	return {
		"ever_nodes": ever_nodes,
		"instances": _instances, "multimeshes": _multimeshes, "colliders": _colliders, "triangles": _triangles,
		"resident_instances": _resident_instances, "resident_chunks": _chunk_nodes.size(),
		"planned_chunks": _chunk_plan.size(), "ever_instances": ever, "ever_chunks": _chunk_counts.size(),
		"nodes": _multimeshes + _colliders * 2, "mismatches": _mismatches, "builds": _builds, "frees": _frees,
		"pending": _pending.size(), "plan_ms": float(_plan_usec) / 1000.0, "mesh_ms": float(_mesh_usec) / 1000.0,
		"build_ms": float(_build_usec) / 1000.0,
	}


## World origin of every PLANNED instance, kept CPU-side: a headless (dummy) renderer discards MultiMesh
## buffers, so transforms cannot be read back from the MultiMesh there.
func origins() -> PackedVector3Array:
	return _origins


static func load_data(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("LevelDressing: %s missing" % path)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		push_error("LevelDressing: %s is not a JSON object" % path)
		return {}
	return json.data


## The farthest any set in `data` draws, for a level choosing its stream radius.
static func max_range_end(data: Dictionary) -> float:
	var best: float = 0.0
	for set: Variant in data.get("sets", []):
		if set is Dictionary:
			best = maxf(best, float((set as Dictionary).get("range_end", DEFAULT_RANGE_END)))
	return best


## True when the XZ point lies inside a {"min": [x, z], "max": [x, z]} rectangle, edges inclusive.
static func in_rect(point: Vector3, rect: Dictionary) -> bool:
	var lo: Array = rect.get("min", [0, 0])
	var hi: Array = rect.get("max", [0, 0])
	return point.x >= float(lo[0]) and point.x <= float(hi[0]) \
		and point.z >= float(lo[1]) and point.z <= float(hi[1])


static func chunk_key(point: Vector3, size: float) -> Vector2i:
	var cell: float = maxf(size, 0.001)
	return Vector2i(floori(point.x / cell), floori(point.z / cell))


## Distance from an XZ point to the nearest point of a cell's square (0 inside it).
static func chunk_distance(key: Vector2i, size: float, at: Vector2) -> float:
	var lo := Vector2(float(key.x) * size, float(key.y) * size)
	var hi := lo + Vector2.ONE * size
	var dx: float = maxf(maxf(lo.x - at.x, 0.0), at.x - hi.x)
	var dz: float = maxf(maxf(lo.y - at.y, 0.0), at.y - hi.y)
	return Vector2(dx, dz).length()


## Deterministic random XZ points inside `zone`, outside every keep_out rect and at least `min_gap` apart.
## A point that finds no room in SCATTER_TRIES is dropped, so a crowded zone yields fewer, never a hang.
static func scatter_points(zone: Dictionary, count: int, min_gap: float, keep_out: Array,
		rng: RandomNumberGenerator) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var lo: Array = zone.get("min", [0, 0])
	var hi: Array = zone.get("max", [0, 0])
	for _i: int in count:
		for _attempt: int in SCATTER_TRIES:
			var p := Vector3(rng.randf_range(float(lo[0]), float(hi[0])), 0.0, rng.randf_range(float(lo[1]), float(hi[1])))
			if _blocked(p, keep_out) or _too_close(p, out, min_gap):
				continue
			out.append(p)
			break
	return out


## Plans every set, then builds every cell (stream_build_radius 0) or leaves them to settle() / update().
func build(data: Dictionary) -> void:
	for key: Vector2i in _chunk_nodes.keys():
		_free_chunk(key)
	_sets.clear()
	_chunk_plan.clear()
	_chunk_prints.clear()
	_chunk_counts.clear()
	_chunk_node_counts.clear()
	_pending.clear()
	_origins = PackedVector3Array()
	_instances = 0
	_triangles = 0
	_mismatches = 0
	_builds = 0
	_frees = 0
	_mesh_usec = 0
	_build_usec = 0
	_last_centre = FAR
	var started: int = Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 1))
	_align_default = float(data.get("align_default", 0.5))
	_sink_default = float(data.get("sink_default", 0.0))
	var keep_out: Array = data.get("keep_out", [])
	for set: Variant in data.get("sets", []):
		if set is Dictionary:
			_plan_set(set, keep_out, rng)
	_plan_usec = Time.get_ticks_usec() - started - _mesh_usec
	if stream_build_radius <= 0.0:
		settle(Vector3.ZERO)
	else:
		residency_changed.emit()


## Follows `player` from the next frame on.
func track(player: Node3D) -> void:
	_tracked = player


## One streaming step at `centre` (world). Returns true when anything was built or freed.
func update(centre: Vector3) -> bool:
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
		residency_changed.emit()
	return changed


## Everything inside the build radius of `centre` built, everything beyond the free radius gone, nothing
## pending. With stream_build_radius 0 this builds every cell.
func settle(centre: Vector3) -> void:
	_last_centre = centre
	var changed: bool = _rescan(centre)
	while not _pending.is_empty():
		_build_chunk(_pending.pop_front())
		changed = true
	if changed:
		residency_changed.emit()


func chunk_keys() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Vector2i in _chunk_nodes:
		out.append(key)
	out.sort()
	return out


## Planned instances in a cell, resident or not; 0 for a cell that plans nothing.
func chunk_instance_count(key: Vector2i) -> int:
	var n: int = 0
	for entry: Dictionary in _chunk_plan.get(key, []) as Array:
		n += (entry["xforms"] as Array).size()
	return n


func planned_chunk_keys() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Vector2i in _chunk_plan:
		out.append(key)
	out.sort()
	return out


## Digest of a resident cell's nodes (class, name, transform, instance counts); 0 when not resident.
func chunk_fingerprint(key: Vector2i) -> int:
	if not _chunk_nodes.has(key):
		return 0
	var parts: Array = []
	for node: Node in _chunk_nodes[key] as Array:
		_collect(node, parts)
	return hash(parts)


# Engine-made names (`@CollisionShape3D@<instance id>`) are skipped: the id changes every build.
static func _collect(node: Node, into: Array) -> void:
	into.append(node.get_class())
	if not String(node.name).begins_with("@"):
		into.append(node.name)
	if node is Node3D:
		into.append((node as Node3D).transform)
	if node is MultiMeshInstance3D:
		into.append((node as MultiMeshInstance3D).multimesh.instance_count)
	if node is CollisionShape3D and (node as CollisionShape3D).shape is BoxShape3D:
		into.append(((node as CollisionShape3D).shape as BoxShape3D).size)
	for child: Node in node.get_children():
		_collect(child, into)


func _plan_set(set: Dictionary, keep_out: Array, rng: RandomNumberGenerator) -> void:
	var model: String = str(set.get("model", ""))
	var parts: Array[Dictionary] = []
	if set.has("meshes"):
		for mesh_name: Variant in set["meshes"]:
			var part: Dictionary = _mesh_for(model, str(mesh_name), true)
			if not part.is_empty():
				parts.append(part)
	else:
		var part: Dictionary = _mesh_for(model, str(set.get("mesh", "")), false)
		if not part.is_empty():
			parts.append(part)
	if parts.is_empty():
		return
	var transforms: Array[Transform3D] = _transforms_for(set, keep_out, rng)
	if transforms.is_empty():
		return
	var index: int = _sets.size()
	_sets.append({
		"name": str(set.get("name", parts[0]["name"])),
		"parts": parts,
		"range_end": float(set.get("range_end", DEFAULT_RANGE_END)),
		"shadows": bool(set.get("shadows", true)),
		"collide": bool(set.get("collide", false)),
	})
	for part: Dictionary in parts:
		_triangles += int(part["triangles"]) * transforms.size()
	_instances += transforms.size()
	var per_cell: Dictionary = {}
	for t: Transform3D in transforms:
		_origins.append(t.origin)
		var key: Vector2i = chunk_key(t.origin, chunk_size)
		if not per_cell.has(key):
			per_cell[key] = [] as Array[Transform3D]
		(per_cell[key] as Array[Transform3D]).append(t)
	for key: Vector2i in per_cell:
		if not _chunk_plan.has(key):
			_chunk_plan[key] = []
		(_chunk_plan[key] as Array).append({"set": index, "xforms": per_cell[key]})


func _transforms_for(set: Dictionary, keep_out: Array, rng: RandomNumberGenerator) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var y: float = float(set.get("y", 0.0))
	var scale_range: Array = set.get("scale", [1.0, 1.0])
	for placed: Variant in set.get("place", []):
		if placed is Dictionary:
			var at: Array = placed.get("at", [0, 0])
			out.append(_make_transform(GroundPlacement.ground(float(at[0]), float(at[1]), y, height_sampler), float(placed.get("yaw", 0.0)), float(placed.get("scale", 1.0))))
	var grounded: bool = normal_sampler.is_valid()
	var align: float = float(set.get("align", _align_default)) if grounded else 0.0
	var sink: float = float(set.get("sink", _sink_default)) if grounded else 0.0
	for zone: Variant in set.get("scatter", []):
		if zone is Dictionary:
			var points: Array[Vector3] = scatter_points(zone.get("zone", {}), int(zone.get("count", 0)), float(zone.get("min_gap", 0.0)), keep_out, rng)
			for p: Vector3 in points:
				var s: float = rng.randf_range(float(scale_range[0]), float(scale_range[1]))
				if placement_filter.is_valid() and not bool(placement_filter.call(p.x, p.z)):
					continue
				var n: Vector3 = normal_sampler.call(p.x, p.z) if grounded else Vector3.UP
				out.append(_make_transform(GroundPlacement.ground(p.x, p.z, y - sink * s, height_sampler), rng.randf_range(0.0, 360.0), s, n, align))
	return out


static func _make_transform(at: Vector3, yaw_deg: float, scale: float, normal: Vector3 = Vector3.UP, align: float = 0.0) -> Transform3D:
	return Transform3D(GroundPlacement.aligned_basis(normal, deg_to_rad(yaw_deg), align, scale), at)


# --- streaming -------------------------------------------------------------------------------------------

func _rescan(centre: Vector3) -> bool:
	var local: Vector3 = to_local(centre) if is_inside_tree() else transform.affine_inverse() * centre
	var at := Vector2(local.x, local.z)
	var size: float = maxf(chunk_size, 0.001)
	var changed: bool = false
	_pending.clear()
	if stream_build_radius <= 0.0:
		for key: Vector2i in planned_chunk_keys():
			if not _chunk_nodes.has(key):
				_pending.append(key)
		return false
	for key: Vector2i in _chunk_nodes.keys():
		if chunk_distance(key, size, at) > stream_free_radius:
			_free_chunk(key)
			changed = true
	var distances: Dictionary = {}
	var lo := Vector2i(floori((at.x - stream_build_radius) / size), floori((at.y - stream_build_radius) / size))
	var hi := Vector2i(floori((at.x + stream_build_radius) / size), floori((at.y + stream_build_radius) / size))
	for kx: int in range(lo.x, hi.x + 1):
		for kz: int in range(lo.y, hi.y + 1):
			var key := Vector2i(kx, kz)
			if not _chunk_plan.has(key) or _chunk_nodes.has(key):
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


func _build_chunk(key: Vector2i) -> void:
	if _chunk_nodes.has(key) or not _chunk_plan.has(key):
		return
	var started: int = Time.get_ticks_usec()
	var nodes: Array[Node] = []
	var instances: int = 0
	for entry: Dictionary in _chunk_plan[key] as Array:
		var set: Dictionary = _sets[int(entry["set"])]
		var xforms: Array[Transform3D] = entry["xforms"]
		var parts: Array[Dictionary] = set["parts"]
		for part: Dictionary in parts:
			var local: Transform3D = part["local"]
			var placed: Array[Transform3D] = []
			for t: Transform3D in xforms:
				placed.append(t * local)
			_add_multimesh(nodes, "%s_%s_%d_%d" % [set["name"], part["name"], key.x, key.y], part["mesh"], placed,
					float(set["range_end"]), bool(set["shadows"]))
		if bool(set["collide"]):
			for j: int in xforms.size():
				_add_collider(nodes, "%s_collider_%d_%d_%d" % [set["name"], key.x, key.y, j], xforms[j], parts[0]["aabb"], parts[0]["local"])
		instances += xforms.size()
	_chunk_nodes[key] = nodes
	_resident_instances += instances
	var print_now: int = chunk_fingerprint(key)
	if _chunk_prints.has(key):
		if int(_chunk_prints[key]) != print_now:
			_mismatches += 1
	else:
		_chunk_prints[key] = print_now
		_chunk_counts[key] = instances
		var node_count: int = 0
		for node: Node in nodes:
			node_count += 2 if node is StaticBody3D else 1
		_chunk_node_counts[key] = node_count
	_builds += 1
	_build_usec += Time.get_ticks_usec() - started


func _free_chunk(key: Vector2i) -> void:
	if not _chunk_nodes.has(key):
		return
	var in_tree: bool = is_inside_tree()
	var instances: int = 0
	for node: Node in _chunk_nodes[key] as Array:
		if node is MultiMeshInstance3D:
			_multimeshes -= 1
		elif node is StaticBody3D:
			_colliders -= 1
		remove_child(node)
		if in_tree:
			node.queue_free()
		else:
			node.free()
	for entry: Dictionary in _chunk_plan[key] as Array:
		instances += (entry["xforms"] as Array).size()
	_resident_instances -= instances
	_chunk_nodes.erase(key)
	_frees += 1


func _add_multimesh(into: Array[Node], node_name: String, mesh: Mesh, transforms: Array[Transform3D], range_end: float, shadows: bool) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i: int in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.visibility_range_end = range_end
	instance.visibility_range_end_margin = range_end * 0.1
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	into.append(instance)
	_multimeshes += 1


func _add_collider(into: Array[Node], node_name: String, t: Transform3D, aabb: AABB, local: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var scale: Vector3 = t.basis.get_scale() * local.basis.get_scale()
	body.transform = Transform3D(t.basis.orthonormalized(), t.origin)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = aabb.size * scale * COLLIDER_SHRINK
	shape.shape = box
	shape.position = (local.origin + aabb.get_center() * local.basis.get_scale()) * t.basis.get_scale()
	body.add_child(shape)
	add_child(body)
	into.append(body)
	_colliders += 1


# Pulls one named MeshInstance3D out of an imported model scene. Cached per (model, mesh) so a set used by
# several entries instantiates the heavy scene once. `local` is the glTF node's own transform (scale always,
# offset only for multi-part props) so the piece lands where the placement says.
func _mesh_for(model: String, mesh_name: String, keep_offset: bool) -> Dictionary:
	var key: String = "%s::%s::%s" % [model, mesh_name, keep_offset]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var started: int = Time.get_ticks_usec()
	var packed: PackedScene = load(model) as PackedScene
	if packed == null:
		push_error("LevelDressing: cannot load model %s" % model)
		_mesh_usec += Time.get_ticks_usec() - started
		return {}
	var scene: Node = packed.instantiate()
	var found: MeshInstance3D = null
	if mesh_name == "":
		var all: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		found = all[0] as MeshInstance3D if not all.is_empty() else null
	else:
		found = scene.find_child(mesh_name, true, false) as MeshInstance3D
	if found == null or found.mesh == null:
		push_error("LevelDressing: no mesh '%s' in %s" % [mesh_name, model])
		scene.free()
		_mesh_usec += Time.get_ticks_usec() - started
		return {}
	var local: Transform3D = found.transform if keep_offset else Transform3D(found.transform.basis, Vector3.ZERO)
	var entry: Dictionary = {
		"name": found.name,
		"mesh": found.mesh,
		"local": local,
		"aabb": found.mesh.get_aabb(),
		"triangles": triangle_count(found.mesh),
	}
	scene.free()
	_mesh_cache[key] = entry
	_mesh_usec += Time.get_ticks_usec() - started
	return entry


static func triangle_count(mesh: Mesh) -> int:
	var total: int = 0
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if indices.size() > 0:
			total += indices.size() / 3
		else:
			total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


static func _blocked(p: Vector3, keep_out: Array) -> bool:
	for rect: Variant in keep_out:
		if rect is Dictionary and in_rect(p, rect):
			return true
	return false


static func _too_close(p: Vector3, others: Array[Vector3], gap: float) -> bool:
	if gap <= 0.0:
		return false
	for other: Vector3 in others:
		if Vector2(p.x - other.x, p.z - other.z).length_squared() < gap * gap:
			return true
	return false
