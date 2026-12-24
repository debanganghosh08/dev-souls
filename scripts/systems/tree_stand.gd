extends Node3D
## A small stand of trees placed as a site prop (S2-K2: the Tally Wood on the Keel's shoulder).
##
## Why this exists: the level's own Forest cannot grow a wood outside the Vale. Vale._tree_allowed refuses
## everything beyond the ridge, and tests/test_w19_fellwood.gd holds every row of data/forest/vale_groves.json
## inside 390 m and above 1000 trees. So an island's wood is a second, small Forest owned by a site: the same
## TreeGen meshes, the same grove planner (Forest.plan_grove), the same multimeshes, LOD ranges and collider
## pool, built when the site streams in and freed with it. Nothing in forest.gd or vale.gd changed.
##
## Everything is world space: `centre_x` / `centre_z`, `clear` and `lanes` are world XZ, and the Forest child
## is top-level at the world origin, because Forest grounds trees by its own position and knows no rotation
## (a site is yawed). Every node is made inside build(), which _ready calls, so Settlements counts the same
## nodes when it frees the site as when it built it. The test runner never enters a tree: it calls build().

@export_file("*.json") var area_path: String = "res://data/areas/vale.json"
@export var centre_x: float = 0.0
@export var centre_z: float = 0.0
@export var radius: float = 20.0
## Candidates asked of the planner; spacing, slope, height and the keep-clear shapes thin them.
@export var count: int = 60
@export var seed_value: int = 1
@export var mix: Dictionary = {"fir": 5.0, "pine": 4.0, "dead": 1.0}
## Trees stand only on ground at least this high (world y) and no steeper than `max_slope` degrees.
@export var min_height: float = -6.0
@export var max_slope: float = 38.0
## Circles no trunk may stand in: [[x, z, radius], ...].
@export var clear: Array = []
## Corridors no trunk may stand in: [[x0, z0, x1, z1, half_width], ...].
@export var lanes: Array = []
## Bodies in the collider pool. Keep it at or above the trees that survive, so every trunk is solid.
@export var collider_count: int = 96
@export var lod1_distance: float = 45.0
@export var cull_distance: float = 140.0
## Multiplies the bark's own colour, [r, g, b]: a burnt wood is charred. Empty leaves it as it grew.
@export var bark_tint: Array = []

var _forest: Forest = null
var _hf: Heightfield = null
## The ground by area file: reading it again for every stand took 20 ms each time an island came into range.
static var _fields: Dictionary = {}
var _build_usec: int = 0


func _ready() -> void:
	if _forest == null:
		build()


func build() -> void:
	var started: int = Time.get_ticks_usec()
	if _forest != null:
		remove_child(_forest)
		_forest.free()
	if not _fields.has(area_path):
		_fields[area_path] = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(area_path)) as Dictionary)
	_hf = _fields[area_path]
	_forest = Forest.new()
	_forest.name = "Trees"
	_forest.auto_build = false
	_forest.top_level = true
	_forest.count = 0
	_forest.archetype_mix = mix
	_forest.seed_value = seed_value
	_forest.mix_shapes = true
	_forest.grove_centre = Vector2(centre_x, centre_z)
	_forest.grove_radius = radius
	_forest.grove_clearing = 0.0
	_forest.grove_count = count
	_forest.lod1_distance = lod1_distance
	_forest.cull_distance = cull_distance
	_forest.collider_count = collider_count
	_forest.collider_reach = radius * 2.0 + 8.0
	_forest.collider_anchors = PackedVector2Array([Vector2(centre_x, centre_z)])
	_forest.height_sampler = _hf.height_at
	_forest.placement_filter = allows
	add_child(_forest)
	_forest.rebuild()
	_tint_bark()
	_build_usec = Time.get_ticks_usec() - started


func _tint_bark() -> void:
	if bark_tint.size() < 3:
		return
	var charred: Dictionary = {}
	for child: Node in _forest.get_children():
		if not (child is MultiMeshInstance3D and String(child.name).begins_with("Trunk")):
			continue
		var node := child as MultiMeshInstance3D
		var bark := node.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
		if bark == null:
			continue
		if not charred.has(bark):
			var own := bark.duplicate() as StandardMaterial3D
			own.albedo_color = bark.albedo_color * Color(float(bark_tint[0]), float(bark_tint[1]), float(bark_tint[2]))
			charred[bark] = own
		node.material_override = charred[bark]


## Whether a trunk may stand at world (x, z).
func allows(x: float, z: float) -> bool:
	if _hf == null or _hf.height_at(x, z) < min_height or _hf.slope_at(x, z) > max_slope:
		return false
	var p := Vector2(x, z)
	for raw: Variant in clear:
		var c: Array = raw
		if c.size() >= 3 and p.distance_to(Vector2(float(c[0]), float(c[1]))) < float(c[2]):
			return false
	for raw: Variant in lanes:
		var l: Array = raw
		if l.size() < 5:
			continue
		var a := Vector2(float(l[0]), float(l[1]))
		var b := Vector2(float(l[2]), float(l[3]))
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < float(l[4]):
			return false
	return true


## The trees that stand, world space (the Forest child is at the origin).
func positions() -> PackedVector3Array:
	return _forest.positions() if _forest != null else PackedVector3Array()


func forest() -> Forest:
	return _forest


## {trees, colliders, build_ms}: what the last build() made and what it cost.
func stats() -> Dictionary:
	return {"trees": positions().size(), "colliders": _forest.colliders_dealt() if _forest != null else 0,
		"build_ms": float(_build_usec) / 1000.0}
