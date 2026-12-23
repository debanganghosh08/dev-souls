extends RefCounted
## Where a person can stand in a built site, worked out from its colliders alone (I-ITEMS): the pickup test
## asks it whether each thing lying in the Vale can be walked to, and the placement scout asks it for spots.
## A grid over the site; in every column the solids are vertical intervals; a floor is the top of one with
## room over it for a body; the fill starts from the open ground round the edge, steps up a kerb, drops off
## a ledge and goes up ladders. Sites are built as Settlements builds them. Everything is in site space.

const CELL := 0.3
const STEP_UP := 0.45
const DROP := 3.2
const HEIGHT := 1.75
const MARGIN := 2.4

var floor_y: float = 0.0
var reached: Dictionary = {}

var _hf: Heightfield
var _to_world: Transform3D
var _solids: Array[Dictionary] = []
var _ladders: Array[Dictionary] = []
var _rect: Rect2
var _columns: Dictionary = {}


## Builds `site`, reads it, frees it, and fills. `reached` then maps Vector3i(ix, iz, level) to the spot's
## Vector3 and its walking distance from outside.
func survey(site: Dictionary, hf: Heightfield) -> void:
	_hf = hf
	floor_y = Settlements.ground_height(site, hf)
	_to_world = SiteRegistry.site_transform(site, floor_y)
	var builder: StructureBuilder = Settlements.builder_for(site, hf, floor_y)
	_collect(builder, Transform3D.IDENTITY)
	builder.free()
	for raw: Variant in site.get("props", []):
		var prop: Dictionary = raw
		if str(prop.get("scene", "")).ends_with("ladder.tscn"):
			var a: Array = prop["at"]
			var values: Dictionary = prop.get("set", {})
			var foot := Transform3D(Basis(Vector3.UP, deg_to_rad(float(prop.get("yaw", 0.0)))), Vector3(float(a[0]), float(a[1]), float(a[2])))
			_ladders.append({"foot": foot.origin, "top": foot * Vector3(0.0, float(values.get("height", 4.0)), -float(values.get("lean", 0.0)) - float(values.get("landing", 0.7)))})
	_bound()
	_fill()


## The reachable floor under site-space `at` within `slack` metres of height, or INF when there is none.
func floor_near(at: Vector3, slack: float = 0.3) -> float:
	var best: float = INF
	for ox: int in [0, -1, 1]:
		for oz: int in [0, -1, 1]:
			var c := Vector2i(roundi(at.x / CELL) + ox, roundi(at.z / CELL) + oz)
			for level: int in _column(c).size():
				var key := Vector3i(c.x, c.y, level)
				if reached.has(key):
					var y: float = (reached[key]["at"] as Vector3).y
					if absf(y - at.y) <= slack and absf(y - at.y) < absf(best - at.y):
						best = y
	return best


## Horizontal room round a spot: the distance to the nearest thing in the way of a body standing there.
func room(at: Vector3) -> float:
	for ring: int in range(1, 5):
		var r: float = 0.2 * ring
		for k: int in 12:
			var p := Vector2(at.x, at.z) + Vector2.from_angle(TAU * k / 12.0) * r
			for i: Vector2 in _intervals(p):
				if i.y > at.y + STEP_UP and i.x < at.y + 1.2:
					return r - 0.2
	return 0.8


func roofed(at: Vector3) -> bool:
	for i: Vector2 in _intervals(Vector2(at.x, at.z)):
		if i.x > at.y + 1.5:
			return true
	return false


func world(at: Vector3) -> Vector3:
	return _to_world * at


func ground(at: Vector2) -> float:
	var w: Vector3 = _to_world * Vector3(at.x, 0.0, at.y)
	return _hf.height_at(w.x, w.z) - floor_y


func _collect(node: Node, at: Transform3D) -> void:
	var here: Transform3D = at * (node as Node3D).transform if node is Node3D and not node is StructureBuilder else at
	if node is CollisionShape3D:
		var shape: Shape3D = (node as CollisionShape3D).shape
		if shape is BoxShape3D:
			_solids.append({"inverse": here.affine_inverse(), "half": (shape as BoxShape3D).size * 0.5, "box": here * AABB(-(shape as BoxShape3D).size * 0.5, (shape as BoxShape3D).size)})
		elif shape is CylinderShape3D:
			var c: CylinderShape3D = shape
			var half := Vector3(c.radius, c.height * 0.5, c.radius)
			_solids.append({"inverse": here.affine_inverse(), "half": half, "round": c.radius, "box": here * AABB(-half, half * 2.0)})
	for child: Node in node.get_children():
		if not child is Area3D:
			_collect(child, here)


func _bound() -> void:
	_rect = Rect2(Vector2.ZERO, Vector2.ZERO)
	for s: Dictionary in _solids:
		var b: AABB = s["box"]
		_rect = _rect.merge(Rect2(b.position.x, b.position.z, b.size.x, b.size.z))
	_rect = _rect.grow(MARGIN)


# Solid spans on the vertical line through `p`, as (bottom, top).
func _intervals(p: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: Dictionary in _solids:
		var b: AABB = s["box"]
		if p.x < b.position.x or p.x > b.end.x or p.y < b.position.z or p.y > b.end.z:
			continue
		var inverse: Transform3D = s["inverse"]
		var o: Vector3 = inverse * Vector3(p.x, 0.0, p.y)
		var d: Vector3 = inverse.basis * Vector3.UP
		var h: Vector3 = s["half"]
		if s.has("round") and Vector2(o.x, o.z).length() > float(s["round"]) and absf(d.y) > 0.9:
			continue
		var lo: float = -INF
		var hi: float = INF
		for axis: int in 3:
			if absf(d[axis]) < 0.0001:
				if absf(o[axis]) > h[axis]:
					lo = INF
				continue
			var a: float = (-h[axis] - o[axis]) / d[axis]
			var c: float = (h[axis] - o[axis]) / d[axis]
			lo = maxf(lo, minf(a, c))
			hi = minf(hi, maxf(a, c))
		if hi > lo:
			out.append(Vector2(lo, hi))
	return out


# The floors of one column, lowest first.
func _column(c: Vector2i) -> Array[float]:
	if _columns.has(c):
		return _columns[c]
	var p := Vector2(c) * CELL
	var spans: Array[Vector2] = _intervals(p)
	var tops: Array[float] = [ground(p)]
	for i: Vector2 in spans:
		tops.append(i.y)
	tops.sort()
	var out: Array[float] = []
	for y: float in tops:
		if y < tops[0] or y < ground(p) - 0.001:
			continue
		var clear: bool = true
		for i: Vector2 in spans:
			if i.y > y + 0.03 and i.x < y + HEIGHT:
				clear = false
				break
		if clear and (out.is_empty() or y - out[-1] > 0.03):
			out.append(y)
	_columns[c] = out
	return out


func _fill() -> void:
	var lo := Vector2i((_rect.position / CELL).ceil())
	var hi := Vector2i((_rect.end / CELL).floor())
	var queue: Array[Vector3i] = []
	for x: int in range(lo.x, hi.x + 1):
		for z: int in range(lo.y, hi.y + 1):
			if (x == lo.x or x == hi.x or z == lo.y or z == hi.y) and not _column(Vector2i(x, z)).is_empty():
				_reach(Vector3i(x, z, 0), 0, queue)
	var head: int = 0
	while head < queue.size():
		var key: Vector3i = queue[head]
		head += 1
		var at: Vector3 = reached[key]["at"]
		var depth: int = reached[key]["depth"]
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c := Vector2i(key.x, key.y) + step
			if c.x < lo.x or c.x > hi.x or c.y < lo.y or c.y > hi.y:
				continue
			var floors: Array[float] = _column(c)
			for level: int in floors.size():
				var rise: float = floors[level] - at.y
				if (rise <= STEP_UP or _stepped(Vector2(at.x, at.z) + Vector2(step) * CELL * 0.5, at.y, floors[level])) and rise >= -DROP and not _walled(Vector2(at.x, at.z) + Vector2(step) * CELL * 0.5, maxf(floors[level], at.y)):
					_reach(Vector3i(c.x, c.y, level), depth + 1, queue)
		for ladder: Dictionary in _ladders:
			var foot: Vector3 = ladder["foot"]
			if Vector2(foot.x - at.x, foot.z - at.z).length() < 1.2 and absf(foot.y - at.y) < 2.2:
				var top: Vector3 = ladder["top"]
				var c := Vector2i(roundi(top.x / CELL), roundi(top.z / CELL))
				var floors: Array[float] = _column(c)
				for level: int in floors.size():
					if absf(floors[level] - top.y) < 0.8:
						_reach(Vector3i(c.x, c.y, level), depth + 10, queue)


# A steep flight can put two risers inside one cell: a tread half way up makes it a stair and not a wall.
func _stepped(p: Vector2, from: float, to: float) -> bool:
	if to - from > STEP_UP * 2.0:
		return false
	for i: Vector2 in _intervals(p):
		if i.y - from <= STEP_UP and to - i.y <= STEP_UP and i.y > from:
			return true
	return false


func _walled(p: Vector2, y: float) -> bool:
	for i: Vector2 in _intervals(p):
		if i.y > y + STEP_UP and i.x < y + HEIGHT:
			return true
	return false


func _reach(key: Vector3i, depth: int, queue: Array[Vector3i]) -> void:
	if reached.has(key):
		return
	reached[key] = {"at": Vector3(key.x * CELL, _column(Vector2i(key.x, key.y))[key.z], key.y * CELL), "depth": depth}
	queue.append(key)
