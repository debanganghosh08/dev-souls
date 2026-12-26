class_name Settlements
extends Node3D
## Builds every non-fixed site of an area from data/sites/: houses, sheds, shrines, wells, carts. Each site
## is a StructureBuilder layout placed on the terrain, plus whatever interactables its entry lists. The same
## layout placed twenty times shares one set of meshes and collision shapes (StructureBuilder.share_pieces),
## which is the whole point of building a village from a handful of archetypes.
##
## Streaming (W22-B): with stream_build_radius > 0 a site is built only once the stream centre (the player)
## comes within that radius, and freed again once it is farther than stream_free_radius. The gap between the
## two is the hysteresis: walking along a boundary cannot build and free the same house every step. What a
## site is made of never changes: its floor height is pure terrain, its pieces are pure layout, so a site
## freed and rebuilt is the same site in the same place (fingerprint(), checked in tests/test_w22_stream.gd).
## Freeing a site frees its NODES only; the shared piece meshes and shapes live in StructureBuilder's static
## table and are still referenced by every other placement of that layout. With the radius at 0 every site is
## built at once and never freed, which is what it was before W22 and what the tests that count sites expect.
##
## Ground: a site's floor goes at the HIGHEST terrain point under its footprint by default, so no corner ever
## hangs over a gap; the layout is expected to carry a foundation that reaches down into the low side. `ground`
## may instead be "min", an absolute height, or "water": the river's surface at the site plus WATER_CLEARANCE,
## or the highest ground under the footprint if that is higher (a crossing: the deck must clear the water
## wherever the bed is, and must meet the bank wherever the bank is). `lift` adds to whichever is chosen.
##
## Props: {"scene": "res://scenes/props/chest.tscn", "at": [x, y, z], "yaw": deg, "set": {"prop": value}}.
## `at` is site-local, with y = 0 the site's floor. `set` assigns exported properties by name, so a new
## interactable needs no code here. Every interactable `id` must be unique in the area (test_sites.gd).

## Metres of air a `ground: "water"` site keeps between its floor (the deck's underside) and the water.
const WATER_CLEARANCE := 2.0
const FAR := Vector3(INF, INF, INF)

## Fired after an update or settle that built or freed at least one site.
signal residency_changed()

const Turn := preload("res://scripts/systems/frame_turn.gd")

## Metres beyond which a site's meshes stop drawing. A house is a few metres across; at 300 m it is pixels.
@export var draw_distance: float = 320.0
@export var draw_fade: float = 30.0
const SIGHT_LEAST := 70.0
const SIGHT_PER_METRE := 60.0
## What stands inside four walls, by the start of its piece's name: nobody makes it out from further off than this, and
## the shadow it would throw falls on the floor of a room the sun does not reach. Panes and floor slabs throw none
## worth seeing either. The square of Hollowmere drew a third of its shadows for these.
const INDOOR_SIGHT := 45.0
const INDOORS: Array[String] = ["home_", "hearth_living", "hearth_fire"]
const NO_SHADOW: Array[String] = ["pane", "floor", "foundation"]
@export var area: String = "vale"
## Ground sampling step under a footprint, in metres.
@export var sample_step: float = 1.0
@export_group("Streaming")
## Sites whose `at` is within this many metres of the stream centre are built. 0 builds every site at once.
@export var stream_build_radius: float = 0.0
## A built site is freed once its `at` is farther than this. Keep it well above stream_build_radius.
@export var stream_free_radius: float = 0.0
## How far the centre moves before the sites are checked again (one distance per site per check).
@export var stream_step: float = 8.0
## Milliseconds of building per update. At least one pending site is built per update whatever this says.
@export var stream_budget_ms: float = 4.0

var _hf: Heightfield
var _registry: Array[Dictionary] = []
var _resident: Dictionary = {}
var _floor_cache: Dictionary = {}
var _prints: Dictionary = {}
var _node_counts: Dictionary = {}
var _build_counts: Dictionary = {}
var _ever_props: int = 0
var _ever_pieces: int = 0
var _sites: int = 0
var _props: int = 0
var _pieces: int = 0
var _nodes: int = 0
var _mismatches: int = 0
var _builds: int = 0
var _frees: int = 0
var _pending: Array[int] = []
var _last_centre: Vector3 = FAR
var _tracked: Node3D = null
var _primed: int = 0


func _process(_delta: float) -> void:
	if _tracked == null or not is_instance_valid(_tracked):
		return
	var at: Vector3 = _tracked.global_position
	# one heavy thing a frame (frame_turn.gd)
	if (not _pending.is_empty() or _last_centre == FAR or _last_centre.distance_squared_to(at) >= stream_step * stream_step) and Turn.take():
		update(at)


## The W8-H entry point, kept: registers the area's sites and builds every one of them now.
func build(hf: Heightfield) -> void:
	prepare(hf)
	var keep_build: float = stream_build_radius
	var keep_free: float = stream_free_radius
	stream_build_radius = 0.0
	stream_free_radius = 0.0
	settle(Vector3.ZERO)
	stream_build_radius = keep_build
	stream_free_radius = keep_free


## Reads the area's sites and frees anything built before. Builds nothing: settle() or update() do.
func prepare(hf: Heightfield) -> void:
	_hf = hf
	for id: String in _resident.keys():
		_free_site(id)
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_registry.clear()
	_resident.clear()
	_floor_cache.clear()
	_prints.clear()
	_node_counts.clear()
	_build_counts.clear()
	_pending.clear()
	_sites = 0
	_props = 0
	_pieces = 0
	_nodes = 0
	_ever_props = 0
	_ever_pieces = 0
	_mismatches = 0
	_builds = 0
	_frees = 0
	_last_centre = FAR
	_primed = 0
	for site: Dictionary in SiteRegistry.load_area(area):
		if not bool(site.get("fixed", false)):
			_registry.append(site)


## Makes the pieces of every site once and lets go of the nodes, a few sites a call: a layout's meshes are kept after
## the first build (StructureBuilder.share_pieces), and that first one costs 50 to 70 ms for a monastery or a
## catacomb. For a loading screen. True when there is nothing left to make.
func prime(budget_ms: float) -> bool:
	var started: int = Time.get_ticks_usec()
	while _primed < _registry.size() and float(Time.get_ticks_usec() - started) / 1000.0 < budget_ms:
		var site: Dictionary = _registry[_primed]
		var id: String = id_of(site, _primed)
		_primed += 1
		if _resident.has(id):
			continue
		if not _floor_cache.has(id):
			_floor_cache[id] = ground_height(site, _hf, sample_step)
		builder_for(site, _hf, _floor_cache[id]).free()
	return _primed >= _registry.size()


## Every prop scene the area's sites name, once each: what a loading screen may read ahead of the walk.
func prop_scenes() -> PackedStringArray:
	var out: PackedStringArray = []
	for site: Dictionary in _registry:
		for raw: Variant in site.get("props", []):
			var path: String = str((raw as Dictionary).get("scene", "")) if raw is Dictionary else ""
			if path != "" and not out.has(path):
				out.append(path)
	return out


## Follows `player` from the next frame on.
func track(player: Node3D) -> void:
	_tracked = player


## One streaming step: frees what is beyond the free radius, builds what is inside the build radius, nearest
## first and within the budget; the rest waits for the next update. Returns true when anything changed.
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
		_build_site(_pending.pop_front())
		built += 1
		changed = true
	if changed:
		residency_changed.emit()
	return changed


## Brings the stream fully up to date at `centre`: everything inside the build radius built, everything
## beyond the free radius gone, nothing pending. The load path and the probes use this.
func settle(centre: Vector3) -> void:
	_last_centre = centre
	var changed: bool = _rescan(centre)
	while not _pending.is_empty():
		_build_site(_pending.pop_front())
		changed = true
	if changed:
		residency_changed.emit()


## Resident sites, props and pieces, plus what the stream has done so far: `ever_*` counts every distinct
## site built at least once (so a sweep across the map reports the area's content, not the view's), `nodes`
## is the resident node count, `ever_nodes` what every site together would hold, `mismatches` the rebuilds
## that did not reproduce their first build.
func stats() -> Dictionary:
	var ever_nodes: int = 0
	for id: String in _node_counts:
		ever_nodes += int(_node_counts[id])
	return {
		"sites": _sites, "props": _props, "pieces": _pieces, "nodes": _nodes,
		"registered": _registry.size(), "ever_sites": _node_counts.size(), "ever_props": _ever_props,
		"ever_pieces": _ever_pieces, "ever_nodes": ever_nodes, "mismatches": _mismatches,
		"builds": _builds, "frees": _frees, "pending": _pending.size(),
	}


## Whether the site with this id is built right now.
func is_resident(id: String) -> bool:
	return _resident.has(id)


## The built root of a site, or null.
func site_node(id: String) -> Node3D:
	return _resident.get(id) as Node3D


## How many times this site has been built since prepare().
func build_count(id: String) -> int:
	return int(_build_counts.get(id, 0))


## Sites registered for streaming (every non-fixed site of the area), in registry order.
func registered() -> Array[Dictionary]:
	return _registry


## The id a site is built under.
static func id_of(site: Dictionary, fallback: int = 0) -> String:
	return str(site.get("id", "site_%d" % fallback))


## Order-dependent digest of a built subtree: every node's class, name and local transform. Two builds of
## the same site at the same place give the same number; a piece moved a centimetre does not. A name the
## engine made up (`@CollisionShape3D@<instance id>`, given to an unnamed second sibling) is skipped: it
## carries an instance id, which is different every build and says nothing about the site.
static func fingerprint(node: Node) -> int:
	var parts: Array = []
	_collect(node, parts)
	return hash(parts)


static func _collect(node: Node, into: Array) -> void:
	into.append(node.get_class())
	if not String(node.name).begins_with("@"):
		into.append(node.name)
	if node is Node3D:
		into.append((node as Node3D).transform)
	for child: Node in node.get_children():
		_collect(child, into)


static func count_nodes(node: Node) -> int:
	var n: int = 1
	for child: Node in node.get_children():
		n += count_nodes(child)
	return n


## (lowest, highest) terrain height under the site's ground footprint. A layout with no ground pieces is
## sampled at its origin alone.
static func ground_span(site: Dictionary, hf: Heightfield, step: float = 1.0) -> Vector2:
	var lo: float = INF
	var hi: float = -INF
	var obbs: Array[Dictionary] = SiteRegistry.world_obbs(site)
	if obbs.is_empty():
		var at: Vector2 = SiteRegistry.at_of(site)
		var h: float = hf.height_at(at.x, at.y)
		return Vector2(h, h)
	var s: float = maxf(0.25, step)
	for obb: Dictionary in obbs:
		var c: Vector2 = obb["centre"]
		var ux: Vector2 = obb["ux"]
		var uz: Vector2 = obb["uz"]
		var nx: int = maxi(1, ceili(float(obb["hx"]) * 2.0 / s))
		var nz: int = maxi(1, ceili(float(obb["hz"]) * 2.0 / s))
		for i: int in range(nx + 1):
			var a: float = -float(obb["hx"]) + float(obb["hx"]) * 2.0 * float(i) / float(nx)
			for j: int in range(nz + 1):
				var b: float = -float(obb["hz"]) + float(obb["hz"]) * 2.0 * float(j) / float(nz)
				var p: Vector2 = c + ux * a + uz * b
				var h: float = hf.height_at(p.x, p.y)
				lo = minf(lo, h)
				hi = maxf(hi, h)
	return Vector2(lo, hi)


static func ground_height(site: Dictionary, hf: Heightfield, step: float = 1.0) -> float:
	var lift: float = float(site.get("lift", 0.0)) if (site.get("lift", 0.0) is float or site.get("lift", 0.0) is int) else 0.0
	var mode: Variant = site.get("ground", "max")
	if mode is float or mode is int:
		return float(mode) + lift
	var span: Vector2 = ground_span(site, hf, step)
	if str(mode) == "water":
		# surface_at is -INF away from any river, so a "water" site with no river under it is a "max" site.
		var at: Vector2 = SiteRegistry.at_of(site)
		return maxf(hf.surface_at(at.x, at.y).x + WATER_CLEARANCE, span.y) + lift
	return (span.x if str(mode) == "min" else span.y) + lift


## The builder for a site, set up the way the level builds it: the layout, shared pieces, and the terrain
## under it for any piece that reaches for the ground. Public so a test builds exactly what the game does.
static func builder_for(site: Dictionary, hf: Heightfield, floor_y: float) -> StructureBuilder:
	var builder := StructureBuilder.new()
	builder.name = "Builder"
	builder.layout_path = str(site.get("layout", ""))
	builder.share_pieces = true
	builder.ground_at = hf.height_at
	builder.site_transform = SiteRegistry.site_transform(site, floor_y)
	builder.build()
	return builder


# Decides every site against the centre: frees the far ones now, queues the near ones nearest first.
func _rescan(centre: Vector3) -> bool:
	# Sites are placed in this node's space; the centre arrives in world space. Out of a tree (the test
	# runner) there is no global transform, so the node's own is used.
	var local: Vector3 = to_local(centre) if is_inside_tree() else transform.affine_inverse() * centre
	var flat := Vector2(local.x, local.z)
	var changed: bool = false
	_pending.clear()
	var distances: Dictionary = {}
	for i: int in _registry.size():
		var site: Dictionary = _registry[i]
		var id: String = id_of(site, i)
		var d: float = SiteRegistry.at_of(site).distance_to(flat)
		if _resident.has(id):
			if stream_build_radius > 0.0 and d > stream_free_radius:
				_free_site(id)
				changed = true
		elif stream_build_radius <= 0.0 or d <= stream_build_radius:
			_pending.append(i)
			distances[i] = d
	_pending.sort_custom(func(a: int, b: int) -> bool: return float(distances[a]) < float(distances[b]))
	return changed


func _build_site(index: int) -> void:
	var site: Dictionary = _registry[index]
	var id: String = id_of(site, index)
	if _resident.has(id):
		return
	var root := Node3D.new()
	root.name = id.validate_node_name()
	if not _floor_cache.has(id):
		_floor_cache[id] = ground_height(site, _hf, sample_step)
	var floor_y: float = _floor_cache[id]
	root.transform = SiteRegistry.site_transform(site, floor_y)
	root.set_meta(&"site_id", str(site.get("id", "")))
	var builder: StructureBuilder = builder_for(site, _hf, floor_y)
	root.add_child(builder)
	var pieces: int = int(builder.stats().get("pieces", 0))
	_limit_draw(builder)
	var props: int = 0
	for raw: Variant in site.get("props", []):
		if raw is Dictionary:
			var prop: Node = spawn_prop(raw)
			if prop != null:
				root.add_child(prop)
				props += 1
	add_child(root)
	_resident[id] = root
	_sites += 1
	_props += props
	_pieces += pieces
	var nodes: int = count_nodes(root)
	_nodes += nodes
	var print_now: int = fingerprint(root)
	if _prints.has(id):
		if int(_prints[id]) != print_now:
			_mismatches += 1
	else:
		_prints[id] = print_now
		_node_counts[id] = nodes
		_ever_props += props
		_ever_pieces += pieces
	_build_counts[id] = int(_build_counts.get(id, 0)) + 1
	_builds += 1


func _free_site(id: String) -> void:
	var root: Node3D = _resident.get(id) as Node3D
	if root == null:
		return
	_resident.erase(id)
	_sites -= 1
	_nodes -= count_nodes(root)
	var builder: StructureBuilder = root.get_node_or_null(^"Builder") as StructureBuilder
	if builder != null:
		_pieces -= int(builder.stats().get("pieces", 0))
	_props -= root.get_child_count() - (1 if builder != null else 0)
	var in_tree: bool = is_inside_tree()
	remove_child(root)
	# Out of the tree at once (groups, physics and tree walks no longer see it); the memory goes at the end
	# of the frame when a tree exists, and now when there is none (the test runner).
	if in_tree:
		root.queue_free()
	else:
		root.free()
	_frees += 1


## Instances one prop entry. Public and static-free of the tree so a test can check the `set` coercion.
static func spawn_prop(entry: Dictionary) -> Node:
	var path: String = str(entry.get("scene", ""))
	if not ResourceLoader.exists(path):
		push_error("Settlements: prop scene %s missing" % path)
		return null
	var node: Node = (load(path) as PackedScene).instantiate()
	if node is Node3D:
		var a: Array = entry.get("at", [0.0, 0.0, 0.0])
		var yaw: float = float(entry.get("yaw", 0.0))
		(node as Node3D).transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)),
				Vector3(float(a[0]), float(a[1]), float(a[2])) if a.size() >= 3 else Vector3.ZERO)
	var values: Dictionary = entry.get("set", {})
	for key: Variant in values:
		set_coerced(node, str(key), values[key])
	return node


## JSON has no StringName, and an exported StringName or int assigned a String or a float would otherwise
## keep the wrong type silently. Coerce to whatever the property already holds.
static func set_coerced(node: Object, key: String, value: Variant) -> void:
	# "Talk/lore_key" sets a property on a CHILD, which is how a villager scene gets a line of its own
	# without a script of its own and without one scene per villager. Everything else is unchanged.
	if key.contains("/") and node is Node:
		var cut: int = key.rfind("/")
		var child: Node = (node as Node).get_node_or_null(NodePath(key.substr(0, cut)))
		if child == null:
			push_error("Settlements: no child '%s' to set" % key.substr(0, cut))
			return
		set_coerced(child, key.substr(cut + 1), value)
		return
	var current: Variant = node.get(key)
	match typeof(current):
		TYPE_STRING_NAME:
			node.set(key, StringName(str(value)))
		TYPE_INT:
			node.set(key, int(value))
		TYPE_FLOAT:
			node.set(key, float(value))
		TYPE_BOOL:
			node.set(key, bool(value))
		_:
			node.set(key, value)


func _limit_draw(node: Node) -> void:
	limit_draw(node, draw_distance, draw_fade)


## The same for a place that is part of the level's scene and not of the stream: `limit` is how far it is ever seen.
static func limit_draw(node: Node, limit: float, fade: float, indoors: bool = false) -> void:
	# A fire (W9-F) culls itself, and far shorter than a house does: its flame and its light stop at
	# FireLight.cull_distance, so a 320 m draw range must not be written over them.
	if node is FireLight:
		return
	var inside: bool = indoors or _named(node, INDOORS)
	if node is GeometryInstance3D:
		var g: GeometryInstance3D = node
		var sight: float = sight_of(g, minf(limit, INDOOR_SIGHT) if inside else limit)
		g.visibility_range_end = sight
		g.visibility_range_end_margin = fade * sight / limit
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if inside or _named(node, NO_SHADOW) or _named(node.get_parent(), NO_SHADOW):
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		limit_draw(child, limit, fade, inside)


static func _named(node: Node, starts: Array[String]) -> bool:
	for start: String in starts:
		if node != null and String(node.name).begins_with(start):
			return true
	return false


## How far off a piece is still drawn. A stool is a pixel at 150 m but costs a draw in every shadow cascade; a wall is
## seen from the whole `limit`. A layout's own `far` stands. For a row of one piece the row's half length is added.
static func sight_of(g: GeometryInstance3D, limit: float) -> float:
	var most: float = minf(limit, g.visibility_range_end) if g.visibility_range_end > 0.0 else limit
	var mesh: Mesh = null
	var half_row: float = 0.0
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		var many: MultiMesh = (g as MultiMeshInstance3D).multimesh
		mesh = many.mesh
		for i: int in many.instance_count:
			half_row = maxf(half_row, many.get_instance_transform(i).origin.distance_to(many.get_instance_transform(0).origin))
	if mesh == null:
		return most
	return minf(most, SIGHT_LEAST + SIGHT_PER_METRE * mesh.get_aabb().size.length() + half_row)
