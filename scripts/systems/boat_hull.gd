class_name BoatHull
extends RefCounted
## The look of a skiff: a clinker hull of overlapping boards on ribs, with a stem, a transom, a rail, floorboards over
## the water that would otherwise stand inside, two benches and its oars laid along them. Boat keeps the box it
## collides with; this only draws, inside the same beam and length, bow toward -Z. Keel at y = 0.

const STATIONS := 16
const STRAKES := 6
const LAP := 0.02
const FLOOR_Y := 0.40
const PLANKS := "res://assets/textures/shared/weathered_planks/weathered_planks_%s_2k.jpg"
const FRESH := Color(0.80, 0.70, 0.58)
const WORN := Color(0.62, 0.55, 0.47)
const WET := Color(0.27, 0.27, 0.21)

static var _paint: StandardMaterial3D = null
## The planked hull by its measures: every skiff of a size is the same skiff.
static var _hulls: Dictionary = {}


static func build(hull: Vector3, draft: float) -> MeshInstance3D:
	var key := Vector4(hull.x, hull.y, hull.z, draft)
	if not _hulls.has(key):
		_hulls[key] = _shape(hull, draft)
	var out := MeshInstance3D.new()
	out.name = "Skiff"
	out.mesh = _hulls[key]
	out.material_override = _material()
	return out


static func _shape(hull: Vector3, draft: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for side: float in [-1.0, 1.0]:
		_boards(tool, hull, side, draft)
		_rail(tool, hull, side)
	_transom(tool, hull, draft)
	_stem(tool, hull)
	for k: int in 6:
		_rib(tool, hull, 0.16 + 0.145 * k)
	_floor(tool, hull)
	for s: float in [0.40, 0.80]:
		var half: float = half_beam(s, hull) * 0.97
		_box(tool, Transform3D(Basis.IDENTITY, Vector3(0.0, sheer(s, hull) - 0.13, z_at(s, hull))), Vector3(half * 2.0, 0.035, 0.24), FRESH)
	for side: float in [-1.0, 1.0]:
		_oar(tool, hull, side)
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


## Half the beam at `s`, 0 the bow and 1 the stern; fullest a little aft of the middle.
static func half_beam(s: float, hull: Vector3) -> float:
	var fore: float = pow(sin(clampf(s / 0.56, 0.0, 1.0) * PI * 0.5), 0.78)
	var aft: float = 1.0 - 0.28 * pow(clampf((s - 0.56) / 0.44, 0.0, 1.0), 2.0)
	return maxf(hull.x * 0.5 * fore * aft, 0.012)


static func sheer(s: float, hull: Vector3) -> float:
	return hull.y * (1.0 + 0.40 * pow(1.0 - s, 3.0) + 0.10 * s * s * s)


static func z_at(s: float, hull: Vector3) -> float:
	return (s - 0.5) * hull.z


## A point of the skin at `s`, `t` of the way from the keel (0) to the rail (1).
static func skin(s: float, t: float, hull: Vector3) -> Vector3:
	var keel: float = 0.42 * pow(1.0 - s, 5.0) * hull.y
	return Vector3(half_beam(s, hull) * pow(sin(t * PI * 0.5), 0.72), lerpf(keel, sheer(s, hull), pow(t, 1.35)), z_at(s, hull))


static func _boards(tool: SurfaceTool, hull: Vector3, side: float, draft: float) -> void:
	for k: int in STRAKES:
		var low: float = float(k) / STRAKES
		var high: float = float(k + 1) / STRAKES
		var shade: float = 0.86 + 0.24 * fposmod(sin(float(k) * 12.9 + side * 3.1) * 43.7, 1.0)
		for i: int in STATIONS:
			var s0: float = float(i) / STATIONS
			var s1: float = float(i + 1) / STATIONS
			var out := Vector3(LAP, -LAP * 0.5, 0.0)
			var quad: Array[Vector3] = [skin(s0, low, hull) + out, skin(s1, low, hull) + out, skin(s1, high, hull), skin(s0, high, hull)]
			var under: Array[Vector3] = [skin(s0, low, hull), skin(s1, low, hull), quad[1], quad[0]]
			for face: Array[Vector3] in [quad, under]:
				for j: int in 4:
					face[j].x *= side
				_quad(tool, face, side > 0.0, k * 0.21, draft, shade)


static func _transom(tool: SurfaceTool, hull: Vector3, draft: float) -> void:
	for k: int in STRAKES:
		var a: Vector3 = skin(1.0, float(k) / STRAKES, hull)
		var b: Vector3 = skin(1.0, float(k + 1) / STRAKES, hull)
		for inside: float in [0.0, -0.035]:
			var face: Array[Vector3] = [Vector3(-a.x, a.y, a.z + inside), Vector3(a.x, a.y, a.z + inside), Vector3(b.x, b.y, b.z + inside), Vector3(-b.x, b.y, b.z + inside)]
			_quad(tool, face, inside == 0.0, k * 0.21, draft, 0.95)


static func _rail(tool: SurfaceTool, hull: Vector3, side: float) -> void:
	for i: int in STATIONS:
		var a: Vector3 = skin(float(i) / STATIONS, 1.0, hull)
		var b: Vector3 = skin(float(i + 1) / STATIONS, 1.0, hull)
		a.x *= side
		b.x *= side
		_beam(tool, a, b, Vector2(0.055, 0.042), FRESH)
	var stern: Vector3 = skin(1.0, 1.0, hull)
	if side > 0.0:
		_beam(tool, Vector3(-stern.x, stern.y, stern.z), stern, Vector2(0.055, 0.05), FRESH)


static func _stem(tool: SurfaceTool, hull: Vector3) -> void:
	var last: Vector3 = skin(0.0, 0.0, hull)
	last.x = 0.0
	for k: int in 6:
		var next: Vector3 = skin(0.0, float(k + 1) / 6.0, hull)
		next.x = 0.0
		if k == 5:
			next.y += 0.12
		_beam(tool, last + Vector3(0.0, 0.0, -0.02), next + Vector3(0.0, 0.0, -0.02), Vector2(0.06, 0.08), WORN)
		last = next
	for i: int in STATIONS:
		var a: Vector3 = skin(float(i) / STATIONS, 0.0, hull)
		var b: Vector3 = skin(float(i + 1) / STATIONS, 0.0, hull)
		_beam(tool, Vector3(0.0, a.y - 0.02, a.z), Vector3(0.0, b.y - 0.02, b.z), Vector2(0.06, 0.07), WET)


static func _rib(tool: SurfaceTool, hull: Vector3, s: float) -> void:
	for side: float in [-1.0, 1.0]:
		for k: int in range(2, 8):
			var a: Vector3 = skin(s, float(k) / 8.0, hull) * Vector3(0.965 * side, 1.0, 1.0)
			var b: Vector3 = skin(s, float(k + 1) / 8.0, hull) * Vector3(0.965 * side, 1.0, 1.0)
			_beam(tool, a, b, Vector2(0.04, 0.03), WORN)


static func _floor(tool: SurfaceTool, hull: Vector3) -> void:
	for k: int in 7:
		var x: float = (float(k) - 3.0) * 0.165
		# a board runs as far forward as the hull is wide enough for it
		var from: float = 0.10
		while from < 0.6 and skin(from, 0.62, hull).x < absf(x) + 0.09:
			from += 0.02
		var length: float = z_at(0.975, hull) - z_at(from, hull)
		var at := Vector3(x, FLOOR_Y - 0.0125 + 0.004 * float(k % 2), z_at(from, hull) + length * 0.5)
		_box(tool, Transform3D(Basis.IDENTITY, at), Vector3(0.155, 0.025, length), WORN * (0.9 + 0.05 * float((k * 3) % 4)))


static func _oar(tool: SurfaceTool, hull: Vector3, side: float) -> void:
	var from := Vector3(side * hull.x * 0.27, sheer(0.8, hull) - 0.085, z_at(0.93, hull))
	var to := Vector3(side * hull.x * 0.20, sheer(0.4, hull) - 0.085, z_at(0.16, hull))
	_beam(tool, from, to, Vector2(0.042, 0.042), FRESH)
	_beam(tool, to, to + (to - from).normalized() * 0.42, Vector2(0.13, 0.022), FRESH)


static func _beam(tool: SurfaceTool, a: Vector3, b: Vector3, thick: Vector2, tint: Color) -> void:
	var along: Vector3 = b - a
	if along.length() < 0.001:
		return
	var z: Vector3 = along.normalized()
	var x: Vector3 = (Vector3.UP if absf(z.y) < 0.95 else Vector3.BACK).cross(z).normalized()
	_box(tool, Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), Vector3(thick.x, thick.y, along.length() + 0.012), tint)


static func _box(tool: SurfaceTool, at: Transform3D, size: Vector3, tint: Color) -> void:
	var h: Vector3 = size * 0.5
	for axis: int in 3:
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v: Vector3 = n.cross(u)
			var face: Array[Vector3] = []
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				face.append((n + u * c.x + v * c.y) * h)
			for tri: int in [0, 2, 1, 0, 3, 2]:
				var p: Vector3 = face[tri]
				tool.set_color(tint)
				# the grain runs along the longest side
				tool.set_uv(Vector2(p.z * 0.55 + 0.1, (p.x + p.y) * 0.55 + 0.3) if size.z >= size.x else Vector2(p.x * 0.55, (p.z + p.y) * 0.55))
				tool.add_vertex(at * p)


static func _quad(tool: SurfaceTool, p: Array[Vector3], flip: bool, grain: float, draft: float, shade: float) -> void:
	for i: int in ([0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2]):
		var wet: float = 1.0 - smoothstep(draft - 0.02, draft + 0.14, p[i].y)
		var tint: Color = (WORN * shade).lerp(WET, wet)
		tool.set_color(Color(tint.r, tint.g, tint.b))
		tool.set_uv(Vector2(p[i].z * 0.55, grain + (p[i].y + absf(p[i].x)) * 0.55))
		tool.add_vertex(p[i])


static func _material() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paint.roughness = 0.86
		_paint.metallic_specular = 0.3
		if ResourceLoader.exists(PLANKS % "diff"):
			_paint.albedo_texture = load(PLANKS % "diff")
		else:
			_paint.albedo_color = Color(0.45, 0.36, 0.27)
		if ResourceLoader.exists(PLANKS % "nor_gl"):
			_paint.normal_enabled = true
			_paint.normal_texture = load(PLANKS % "nor_gl")
	return _paint
