extends RefCounted
## A stack of hay as one builds them by hand: round, bellied out at a third of its height, raked down so that the rain
## runs off, slumped a little to one side, with loose stalks standing out of it and lying round its foot.

const SIDES := 30
const RINGS := 15
## Loose wisps to the square metre of radius by height.
const WISPS := 1100.0
## The mesh drops its loose stalks at this screen error (StructureKit's own MID_ERROR).
const STALKS_TO := 0.045

static var _hay: ShaderMaterial


static func material() -> ShaderMaterial:
	if _hay == null:
		_hay = ShaderMaterial.new()
		_hay.shader = preload("res://scripts/systems/structures/hay.gdshader")
	return _hay


static func stack(r: float, h: float, sink: float, name: String) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("hay" + name)
	var lean := Vector2.from_angle(rng.randf() * TAU) * r * 0.1
	var lumps := FastNoiseLite.new()
	lumps.seed = rng.randi() % 9999
	lumps.frequency = 1.1 / r
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var body := PackedInt32Array()
	for j: int in RINGS + 1:
		for i: int in SIDES + 1:
			points.append(_at(float(i) / SIDES, float(j) / RINGS, r, h, sink, lean, lumps))
	for j: int in RINGS + 1:
		for i: int in SIDES + 1:
			var u: float = float(i) / SIDES
			var v: float = float(j) / RINGS
			var round_it: Vector3 = _at(u + 0.004, v, r, h, sink, lean, lumps) - _at(u - 0.004, v, r, h, sink, lean, lumps)
			var up_it: Vector3 = _at(u, minf(v + 0.01, 1.0), r, h, sink, lean, lumps) - _at(u, maxf(v - 0.01, 0.0), r, h, sink, lean, lumps)
			var n: Vector3 = up_it.cross(round_it)
			normals.append(n.normalized() if j < RINGS and n.length_squared() > 1e-12 else Vector3.UP)
			uvs.append(Vector2(u * roundf(TAU * r), points[j * (SIDES + 1) + i].y + v * r * 0.6))
			colours.append(Color(clampf(v * 0.9 + rng.randf_range(-0.05, 0.05), 0.0, 1.0), 0.0, 0.0))
			if i < SIDES and j < RINGS:
				var a: int = j * (SIDES + 1) + i
				var b: int = a + SIDES + 1
				body.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
	var all: PackedInt32Array = body.duplicate()
	# wisps lying down the side, thick as thatch; every ninth one sticks out, every seventh lies round the foot
	for k: int in roundi(WISPS * r * h):
		var u: float = rng.randf()
		var foot: bool = k % 7 == 0
		var wild: bool = k % 9 == 0
		var v: float = 0.135 if foot else 0.14 + 0.86 * (1.0 - sqrt(rng.randf()))
		var at: Vector3 = _at(u, v, r, h, sink, lean, lumps)
		var out := Vector3(cos(u * TAU), 0.0, sin(u * TAU))
		var side: Vector3 = Vector3.UP.cross(out)
		var fall: Vector3 = (_at(u, maxf(v - 0.05, 0.1301), r, h, sink, lean, lumps) - at).normalized()
		if foot:
			at += out * r * rng.randf_range(-0.05, 0.22) + Vector3(0.0, 0.012, 0.0)
			fall = side * rng.randf_range(-1.6, 1.6) + out * rng.randf_range(-0.3, 0.8)
		var long: float = rng.randf_range(0.14, 0.36)
		var way: Vector3 = (fall + out * (rng.randf_range(0.3, 1.1) if wild else rng.randf_range(0.02, 0.24)) + side * rng.randf_range(-0.6, 0.6)).normalized()
		var wide: Vector3 = way.cross(out + Vector3.UP * 0.4).normalized() * (0.004 if wild or foot else rng.randf_range(0.006, 0.016))
		var first: int = points.size()
		points.append_array(PackedVector3Array([at - wide, at + wide, at + way * long]))
		var tone := Color(clampf(v + rng.randf_range(-0.4, 0.2), 0.0, 1.0), 1.0, rng.randf())
		for _c: int in 3:
			normals.append((out * 0.8 + Vector3.UP * lerpf(0.25, 1.2, v) + side * rng.randf_range(-0.3, 0.3)).normalized())
			uvs.append(Vector2.ZERO)
			colours.append(tone)
		all.append_array(PackedInt32Array([first, first + 1, first + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = all
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {STALKS_TO: body})
	mesh.surface_set_material(0, material())
	return mesh


# `u` round it, `v` from the buried foot (0), past the ground (0.13), to the crown (1)
static func _at(u: float, v: float, r: float, h: float, sink: float, lean: Vector2, lumps: FastNoiseLite) -> Vector3:
	var up: float = maxf(0.0, (v - 0.13) / 0.87)
	var y: float = h * up if v >= 0.13 else lerpf(-sink, 0.0, v / 0.13)
	var wide: float = r * (0.86 + 0.14 * sin(minf(up / 0.34, 1.0) * PI * 0.5)) if up < 0.34 else r * pow(maxf(0.0, 1.0 - pow((up - 0.34) / 0.66, 1.75)), 0.72)
	var dir := Vector2.from_angle(u * TAU)
	var swell: float = lumps.get_noise_3d(dir.x * r, y * 1.4, dir.y * r) * 0.2 * (0.35 + up)
	wide *= 1.0 + swell
	return Vector3(dir.x * wide + lean.x * up * up, y, dir.y * wide + lean.y * up * up)
