extends Node3D
## The woods as seen from across the valley. Forest streams its trees and draws none past cull_distance, so every
## long view was bare hills; this keeps the simplest crown of every tree in the plan, one multimesh a chunk and
## kind, drawn only from where Forest stops. No trunks, shadows or colliders: from there no one can tell. Chunks are
## grounded a few milliseconds a frame after the level loads, nearest the edge of sight first.

const BUDGET_MS := 2.0
## Forest cuts a crowded chunk in quarters, whose centres are not the chunk's: begin this much early and overlap.
const OVERLAP := 14.0
const MARGIN := 3.0

var _forest: Forest
var _waiting: Array[Vector2i] = []
var _trees: int = 0


func begin(forest: Forest, from: Vector3) -> void:
	_forest = forest
	_waiting = forest.planned_chunk_keys()
	var at := Vector2(from.x, from.z)
	var size: float = maxf(1.0, forest.chunk_size)
	var order: Dictionary = {}
	for key: Vector2i in _waiting:
		var d: float = Forest.chunk_distance(key, size, at)
		order[key] = d if d > forest.cull_distance * 0.6 else 10000.0 - d
	_waiting.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return order[a] < order[b] if order[a] != order[b] else a < b)


func _process(_delta: float) -> void:
	work(BUDGET_MS)


## Grounds and builds chunks for up to `ms` milliseconds (one at least); true once there is nothing left to do.
func work(ms: float) -> bool:
	var started: int = Time.get_ticks_usec()
	while not _waiting.is_empty():
		_build(_waiting.pop_front())
		if float(Time.get_ticks_usec() - started) / 1000.0 >= ms:
			break
	if _waiting.is_empty():
		set_process(false)
	return _waiting.is_empty()


func trees() -> int:
	return _trees


func _build(key: Vector2i) -> void:
	var rows: Dictionary = _forest.grounded_chunk(key)
	var positions: PackedVector3Array = rows["positions"]
	var by_tree: Dictionary = {}
	for group: Dictionary in _forest.groups_of(key, positions, rows["archetypes"]):
		var tree: Array = [group["kind"], group["shape"]]
		if not by_tree.has(tree):
			by_tree[tree] = []
		for i: int in group["members"] as Array:
			(by_tree[tree] as Array).append(Transform3D(
					Basis.from_euler(Vector3(0.0, rows["yaws"][i], 0.0)).scaled(Vector3.ONE * float(rows["scales"][i])), positions[i]))
	for tree: Array in by_tree:
		var crown: ArrayMesh = _forest.far_crown(tree[0], tree[1])
		if crown == null or crown.get_surface_count() == 0:
			continue
		var xforms: Array = by_tree[tree]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = crown
		mm.instance_count = xforms.size()
		for i: int in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Far_%s%d_%d_%d" % [tree[0], tree[1], key.x, key.y]
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_begin = maxf(0.0, _forest.cull_distance - OVERLAP)
		node.visibility_range_begin_margin = MARGIN
		add_child(node)
		_trees += xforms.size()
