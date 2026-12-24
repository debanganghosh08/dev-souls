extends RefCounted
## Free shapes for kit pieces that no box can stand in for: tubes swept along a path (a rib, a log, a sack, a rope)
## and sheets hung over a grid (cloth). Each Shape is one surface; `commit` appends it to a mesh. Vertex colour is
## the pigment, so one material serves a whole basket of things.
##
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _u := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


func triangles() -> int:
	@warning_ignore("integer_division")
	return _i.size() / 3


## `radii` are (sideways, up) half widths per point of the path; an end wider than nothing is closed with a cap.
func tube(path: PackedVector3Array, radii: PackedVector2Array, sides: int, col: Color, end_col: Color = Color(0, 0, 0, 0)) -> void:
	var side: Vector3 = Vector3.ZERO
	var base: int = _v.size()
	var run: float = 0.0
	for k: int in path.size():
		var ahead: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = ahead.cross(Vector3.UP if absf(ahead.y) < 0.9 else Vector3.BACK).normalized()
		side = (side - ahead * side.dot(ahead)).normalized()
		var up: Vector3 = side.cross(ahead)
		if k > 0:
			run += path[k].distance_to(path[k - 1])
		var slope: float = 0.0
		if path.size() > 1:
			var a: int = maxi(k - 1, 0)
			var b: int = mini(k + 1, path.size() - 1)
			slope = (radii[b].x + radii[b].y - radii[a].x - radii[a].y) * 0.5 / maxf(0.001, path[a].distance_to(path[b]))
		for j: int in sides + 1:
			var t: float = TAU * float(j) / float(sides)
			var r: Vector2 = radii[k]
			_v.append(path[k] + side * cos(t) * r.x + up * sin(t) * r.y)
			var flat: Vector3 = side * cos(t) * maxf(r.y, 0.001) + up * sin(t) * maxf(r.x, 0.001)
			_n.append((flat.normalized() - ahead * slope).normalized())
			_u.append(Vector2(float(j) / float(sides) * TAU * (r.x + r.y) * 0.5, run))
			_c.append(col)
	for k: int in path.size() - 1:
		for j: int in sides:
			var a: int = base + k * (sides + 1) + j
			var b: int = a + sides + 1
			_i.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	for last: bool in [false, true]:
		var k: int = path.size() - 1 if last else 0
		if maxf(radii[k].x, radii[k].y) < 0.004:
			continue
		var ring: int = base + k * (sides + 1)
		var out: Vector3 = (path[k] - path[k - 1 if last else 1]).normalized()
		var hub: int = _v.size()
		_v.append(path[k])
		_n.append(out)
		_u.append(Vector2.ZERO)
		_c.append(end_col if end_col.a > 0.0 else col)
		for j: int in sides + 1:
			_v.append(_v[ring + j])
			_n.append(out)
			_u.append(Vector2.from_angle(TAU * float(j) / float(sides)))
			_c.append(end_col if end_col.a > 0.0 else col)
		for j: int in sides:
			_i.append_array(PackedInt32Array([hub, hub + 2 + j, hub + 1 + j] if last else [hub, hub + 1 + j, hub + 2 + j]))


## A straight tube.
func rod(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color, end_col: Color = Color(0, 0, 0, 0)) -> void:
	tube(PackedVector3Array([a, b]), PackedVector2Array([Vector2(r0, r0), Vector2(r1, r1)]), sides, col, end_col)


## A round thing: an apple, a loaf, a knuckle of bone.
func ball(at: Vector3, r: Vector3, sides: int, rings: int, col: Color) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for k: int in rings + 1:
		var t: float = PI * float(k) / float(rings)
		path.append(at + Vector3(0.0, -cos(t) * r.y, 0.0))
		radii.append(Vector2(r.x, r.z) * maxf(sin(t), 0.001))
	tube(path, radii, sides, col)


## A sheet of (nx + 1) x (ny + 1) points; `point` gives each corner from u, v in 0..1, `dye` its colour (alpha is
## how freely it swings) and `size` how many metres of cloth it is across and down.
func sheet(nx: int, ny: int, size: Vector2, point: Callable, dye: Callable) -> void:
	var base: int = _v.size()
	for y: int in ny + 1:
		for x: int in nx + 1:
			var uv := Vector2(float(x) / float(nx), float(y) / float(ny))
			var p: Vector3 = point.call(uv.x, uv.y)
			var e: float = 0.01
			var du: Vector3 = (point.call(uv.x + e, uv.y) as Vector3) - (point.call(uv.x - e, uv.y) as Vector3)
			var dv: Vector3 = (point.call(uv.x, uv.y + e) as Vector3) - (point.call(uv.x, uv.y - e) as Vector3)
			_v.append(p)
			_n.append(dv.cross(du).normalized())
			_u.append(uv * size)
			_c.append(dye.call(uv.x, uv.y))
	for y: int in ny:
		for x: int in nx:
			var a: int = base + y * (nx + 1) + x
			var b: int = a + nx + 1
			_i.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))


func commit(material: Material, mesh: ArrayMesh) -> void:
	if _i.is_empty():
		return
	# Godot's front face is the clockwise one: every triangle is turned to agree with the normals it carries.
	for t: int in range(0, _i.size(), 3):
		var o: Vector3 = _v[_i[t]]
		var face: Vector3 = (_v[_i[t + 1]] - o).cross(_v[_i[t + 2]] - o)
		if face.dot(_n[_i[t]] + _n[_i[t + 1]] + _n[_i[t + 2]]) > 0.0:
			var keep: int = _i[t + 1]
			_i[t + 1] = _i[t + 2]
			_i[t + 2] = keep
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_TEX_UV] = _u
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
