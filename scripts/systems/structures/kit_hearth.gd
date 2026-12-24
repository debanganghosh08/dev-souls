extends RefCounted
## A fire somebody left burning, drawn over kit_fire.gd's hearth_remains: field stones round a bed of ash, logs burnt
## through at the middle, a pot, a felled log to sit on, a blanket and what they ate. Every number comes from the seed.

const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const Round := preload("res://scripts/systems/structures/kit_skin_round.gd")
const Furniture := preload("res://scripts/systems/structures/kit_furniture.gd")
const Bones := preload("res://scripts/systems/structures/kit_bones.gd")
const CHARRED := Color(0.045, 0.04, 0.038)
const SOOT := Color(0.1, 0.09, 0.085)
const POLE := Color(0.40, 0.44, 0.47)
const EARTH := Color(0.46, 0.35, 0.245)
const ASH := Color(0.95, 0.93, 0.92)
const WOOLS: Array[Color] = [Color(0.045, 0.05, 0.036), Color(0.07, 0.03, 0.023), Color(0.036, 0.043, 0.056), Color(0.07, 0.054, 0.035)]
const STEEL := Color(0.16, 0.16, 0.165)

static var _soil: StandardMaterial3D


## Earth and ash: painted by vertex colour over a rough scan.
static func soil() -> StandardMaterial3D:
	if _soil == null:
		_soil = StandardMaterial3D.new()
		var root: String = StructureMaterials.TEX_ROOT + "rock_face_03/rock_face_03"
		_soil.albedo_texture = StructureMaterials._tex(root + "_diff_2k.jpg")
		_soil.normal_texture = StructureMaterials._tex(root + "_nor_gl_2k.jpg")
		_soil.normal_enabled = _soil.normal_texture != null
		_soil.normal_scale = 1.6
		# The scan is orange: this brings its mean to a neutral 0.3, so the vertex colour is the soil's own.
		_soil.albedo_color = Color(1.12, 1.39, 1.81) if _soil.albedo_texture != null else Color(0.35, 0.33, 0.31)
		_soil.vertex_color_use_as_albedo = true
		_soil.uv1_triplanar = true
		_soil.uv1_scale = Vector3.ONE * 1.4
		_soil.roughness = 1.0
		_soil.metallic_specular = 0.1
	return _soil


static func noise(seed: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = frequency
	return n


static func fire(r: float, sink: float, seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7 + 3
	var kerb: Array = []
	var count: int = roundi(TAU * r / 0.37)
	for i: int in count:
		var a: float = TAU * (float(i) + rng.randf_range(-0.16, 0.16)) / float(count)
		var size := Vector3(rng.randf_range(0.24, 0.40), rng.randf_range(0.20, 0.31), rng.randf_range(0.24, 0.36))
		kerb.append([Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25))),
				Vector3(cos(a) * r * rng.randf_range(0.96, 1.08), size.y * 0.27, sin(a) * r * rng.randf_range(0.96, 1.08))), size])
	var mesh: ArrayMesh = Round.rocks(kerb, 1.0, "hearth%d" % seed, StructureMaterials.surface_material("rock"))
	var ground: Tube = _bed(r, sink, seed)
	# Logs pushed in from the rim as they burn: bark outside, charcoal where they meet.
	var wood := Tube.new()
	var logs: int = 5 + seed % 2
	for i: int in logs:
		var a: float = TAU * (float(i) + rng.randf_range(-0.2, 0.2)) / float(logs)
		var out := Vector3(cos(a) * r * rng.randf_range(0.66, 0.84), 0.09, sin(a) * r * rng.randf_range(0.66, 0.84))
		var tip := Vector3(cos(a) * 0.05, rng.randf_range(0.2, 0.3), sin(a) * 0.05)
		var girth: float = rng.randf_range(0.055, 0.082)
		var burnt: Vector3 = out.lerp(tip, rng.randf_range(0.4, 0.55))
		wood.rod(out, burnt, girth, girth * 0.96, 9, Color(0.5, 0.54, 0.56), Furniture.CUT * 0.7)
		wood.tube(PackedVector3Array([out.lerp(burnt, 0.93), burnt, burnt.lerp(tip, 0.6), tip]),
				PackedVector2Array([Vector2.ONE * girth * 1.02, Vector2.ONE * girth * 0.98, Vector2.ONE * girth * 0.74, Vector2.ONE * girth * 0.3]), 9, CHARRED)
	# A felled log to sit on, its back to the wind.
	var seat := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.25, 0.25)), Vector3(0.0, 0.13, -r - 0.62))
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for k: int in 7:
		path.append(seat * Vector3((float(k) / 6.0 - 0.5) * 1.55, rng.randf_range(-0.012, 0.012), rng.randf_range(-0.02, 0.02)))
		radii.append(Vector2(0.17, 0.165) * rng.randf_range(0.93, 1.07))
	wood.tube(path, radii, 12, Color(0.46, 0.5, 0.52), Furniture.CUT * 0.6)
	var iron := Tube.new()
	if seed % 2 == 0:
		var top := Vector3(0.0, 1.5, 0.0)
		for i: int in 3:
			var a: float = TAU * float(i) / 3.0 + 0.5
			var foot := Vector3(cos(a) * r * 1.22, -0.12, sin(a) * r * 1.22)
			wood.rod(foot, top + (top - foot).normalized() * rng.randf_range(0.1, 0.24), 0.028, 0.02, 6, POLE, Furniture.CUT * 0.7)
		iron.rod(top, Vector3(0.0, 1.06, 0.0), 0.008, 0.008, 5, STEEL)
		_pot(iron, ground, Vector3(0.0, 0.66, 0.0))
	else:
		_pot(iron, ground, Vector3(-r * 0.4, 0.0, r + 0.55))
	wood.commit(Furniture.material("bark"), mesh)
	iron.commit(StructureMaterials.surface_material("iron"), mesh)
	ground.commit(soil(), mesh)
	var coals := Tube.new()
	for i: int in 16:
		var d: float = 0.34 * sqrt(float(i) / 16.0)
		var lump: float = rng.randf_range(0.03, 0.058)
		coals.ball(Vector3(cos(float(i) * 2.4) * d, 0.075 + 0.05 * (1.0 - d * 2.5), sin(float(i) * 2.4) * d), Vector3(lump, lump * 0.7, lump * 0.9), 6, 4, Color.WHITE)
	coals.commit(StructureMaterials.surface_material("ember"), mesh)
	_bedding(r, rng, seed).commit(Furniture.material("cloth"), mesh)
	var bones := Tube.new()
	for i: int in 3:
		var at := Vector3(r + rng.randf_range(0.35, 0.8), 0.025, rng.randf_range(-0.7, 0.7))
		Bones._long_bone(bones, at, at + Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(0.12, 0.24)), 0.014)
	bones.commit(Bones.material(), mesh)
	return mesh


## Ash in the middle, soot at the stones, then trodden earth that goes under the grass.
static func _bed(r: float, sink: float, seed: int) -> Tube:
	var t := Tube.new()
	var lumps: FastNoiseLite = noise(seed, 1.6)
	var wide: float = r + 0.45
	var lie := func(u: float, v: float) -> Vector3:
		var a: float = -u * TAU
		var way := Vector2(cos(a), sin(a))
		var n: float = lumps.get_noise_2d(way.x * 2.0, way.y * 2.0)
		var d: float = minf(v / 0.9, 1.0) * (wide + n * 0.45)
		var y: float = 0.05 - 0.085 * pow(d / wide, 3.0) + 0.03 * lumps.get_noise_2d(way.x * d * 4.0, way.y * d * 4.0)
		return Vector3(way.x * maxf(d, 0.01), y if v <= 0.9 else -sink, way.y * maxf(d, 0.01))
	var dye := func(u: float, v: float) -> Color:
		var d: float = v / 0.9 * wide / r
		var n: float = 0.8 + 0.4 * lumps.get_noise_2d(u * 9.0, v * 6.0)
		var c: Color = ASH.lerp(SOOT, smoothstep(0.25, 0.75, d)).lerp(EARTH, smoothstep(0.95, 1.35, d)) * n
		c.a = 1.0
		return c
	t.sheet(30, 10, Vector2(TAU * r, r), lie, dye)
	return t


static func _pot(iron: Tube, dark: Tube, at: Vector3) -> void:
	iron.tube(PackedVector3Array([at, at + Vector3.UP * 0.02, at + Vector3.UP * 0.1, at + Vector3.UP * 0.2, at + Vector3.UP * 0.26, at + Vector3.UP * 0.3]),
			PackedVector2Array([Vector2.ONE * 0.08, Vector2.ONE * 0.135, Vector2.ONE * 0.18, Vector2.ONE * 0.172, Vector2.ONE * 0.14, Vector2.ONE * 0.16]), 16, STEEL)
	dark.rod(at + Vector3.UP * 0.29, at + Vector3.UP * 0.303, 0.142, 0.142, 16, SOOT * 0.25)
	var bail := PackedVector3Array()
	var thin := PackedVector2Array()
	for k: int in 9:
		var a: float = PI * float(k) / 8.0
		bail.append(at + Vector3(cos(a) * 0.155, 0.27 + sin(a) * 0.15, 0.0))
		thin.append(Vector2.ONE * 0.007)
	iron.tube(bail, thin, 5, STEEL)


## A blanket somebody slept in, its roll at the head, and the sack they left.
static func _bedding(r: float, rng: RandomNumberGenerator, seed: int) -> Tube:
	var t := Tube.new()
	var folds: FastNoiseLite = noise(seed + 40, 1.9)
	var bed := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.35, 0.35)), Vector3(-r - 0.85, 0.0, 0.25))
	var wool: Color = WOOLS[seed % WOOLS.size()]
	var lie := func(u: float, v: float) -> Vector3:
		var edge: float = clampf(minf(minf(u, 1.0 - u) * 0.8, minf(v, 1.0 - v) * 1.8) / 0.07, 0.0, 1.0)
		var x: float = (u - 0.5) * 0.8 + folds.get_noise_2d(v * 3.0, 9.0) * 0.12
		var z: float = (v - 0.5) * 1.8 + folds.get_noise_2d(u * 2.0, 3.0) * 0.1
		return bed * Vector3(x, -0.05 + edge * (0.105 + 0.055 * folds.get_noise_2d(x * 3.5, z * 2.0)), z)
	var dye := func(u: float, v: float) -> Color:
		var band: bool = absf(absf(v - 0.5) - 0.36) < 0.025
		var c: Color = wool * (2.0 if band else 1.0)
		c.a = 0.0
		return c
	t.sheet(12, 22, Vector2(0.8, 1.8), lie, dye)
	var roll := Color(wool.r * 0.8, wool.g * 0.8, wool.b * 0.8, 0.0)
	t.tube(PackedVector3Array([bed * Vector3(-0.34, 0.12, -0.78), bed * Vector3(-0.3, 0.13, -0.78), bed * Vector3(0.3, 0.13, -0.78), bed * Vector3(0.34, 0.12, -0.78)]),
			PackedVector2Array([Vector2(0.075, 0.07), Vector2(0.115, 0.1), Vector2(0.115, 0.1), Vector2(0.075, 0.07)]), 12, roll)
	var sack := Vector3(r * 0.55, 0.0, r + 0.7)
	var hide := Color(Furniture.SACKING.r, Furniture.SACKING.g, Furniture.SACKING.b, 0.0)
	t.tube(PackedVector3Array([sack, sack + Vector3(0.0, 0.03, 0.0), sack + Vector3(0.01, 0.14, 0.0), sack + Vector3(0.03, 0.27, 0.02), sack + Vector3(0.06, 0.34, 0.03), sack + Vector3(0.1, 0.4, 0.05)]),
			PackedVector2Array([Vector2(0.12, 0.1), Vector2(0.21, 0.17), Vector2(0.225, 0.19), Vector2(0.15, 0.13), Vector2(0.045, 0.04), Vector2(0.085, 0.07)]), 14, hide)
	return t
