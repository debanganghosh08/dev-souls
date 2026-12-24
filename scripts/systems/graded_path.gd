extends RefCounted
## A way cut into the ground at a height of its own choosing (`graded` in an area's JSON): a ledge down the
## wall of a pit, a floor levelled for standing stones. Points are [x, z, y]; the ground is put at y within
## `half_width` of the line and eased back to what it was over `bank`. It digs and it fills, so a ledge can
## stick out of a wall it is only half cut into; that is what a crest, a cut and a plateau cannot do.
##
## Two ways that meet are one way: where several reach the same point the nearer line (counted from its own
## edge) decides, so a ledge runs out onto a floor without a step between them.

var _ways: Array[Dictionary] = []
## Round every way there is: height_at asks this one box first and most of the Vale is outside it.
var box: Rect2 = Rect2()


func read(list: Array) -> void:
	for raw: Variant in list:
		if not raw is Dictionary:
			continue
		var way: Dictionary = raw
		var line := PackedVector3Array()
		for q: Variant in way.get("points", []):
			if q is Array and (q as Array).size() >= 3:
				line.append(Vector3(float(q[0]), float(q[2]), float(q[1])))
		if line.size() < 2:
			continue
		var half: float = maxf(0.5, float(way.get("half_width", 2.4)))
		var bank: float = maxf(0.5, float(way.get("bank", 4.0)))
		var span := Rect2(Vector2(line[0].x, line[0].z), Vector2.ZERO)
		for q: Vector3 in line:
			span = span.expand(Vector2(q.x, q.z))
		span = span.grow(half + bank + 0.5)
		box = span if _ways.is_empty() else box.merge(span)
		_ways.append({"name": str(way.get("name", "")), "line": line, "half": half, "bank": bank, "box": span})


func is_empty() -> bool:
	return _ways.is_empty()


func ways() -> Array[Dictionary]:
	return _ways


## The ground at (x, z), given that it was `h`.
func apply(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	var weight: float = 0.0
	var sum: float = 0.0
	var most: float = 0.0
	for way: Dictionary in _ways:
		if not (way["box"] as Rect2).has_point(p):
			continue
		var near: Vector2 = _nearest(way["line"], x, z)
		var t: float = clampf((near.y - float(way["half"])) / float(way["bank"]), 0.0, 1.0)
		var w: float = 1.0 - t * t * (3.0 - 2.0 * t)
		if w <= 0.0:
			continue
		# Cubed, so the way whose edge is nearer wins clearly and two loops of one spiral do not average.
		var share: float = w * w * w
		weight += share
		sum += near.x * share
		most = maxf(most, w)
	return h if weight <= 0.0 else lerpf(h, sum / weight, most)


## [height of the line nearest (x, z), distance to it].
static func _nearest(line: PackedVector3Array, x: float, z: float) -> Vector2:
	var best: float = INF
	var y: float = 0.0
	for i: int in line.size() - 1:
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		var dx: float = b.x - a.x
		var dz: float = b.z - a.z
		var span: float = dx * dx + dz * dz
		var f: float = 0.0 if span < 0.000001 else clampf(((x - a.x) * dx + (z - a.z) * dz) / span, 0.0, 1.0)
		var ox: float = x - (a.x + dx * f)
		var oz: float = z - (a.z + dz * f)
		var d: float = ox * ox + oz * oz
		if d < best:
			best = d
			y = lerpf(a.y, b.y, f)
	return Vector2(y, sqrt(best))
