extends RefCounted
## What a camp or a wayside is drawn with, over the plain boxes of kit_fire.gd and kit_props_camp.gd that carry its
## collision: a fire ring of field stones with logs burnt through at the middle, iron cressets, graves heaped with
## earth, canvas tents and racked spears. kit_dress.gd asks here first; null means the piece is none of these.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const Round := preload("res://scripts/systems/structures/kit_skin_round.gd")
const Furniture := preload("res://scripts/systems/structures/kit_furniture.gd")
const Hearth := preload("res://scripts/systems/structures/kit_hearth.gd")
const POLE := Hearth.POLE
const EARTH := Hearth.EARTH
const CANVAS := Color(0.235, 0.205, 0.155)
const STEEL := Color(0.16, 0.16, 0.165)


## Tells kit_dress.gd to draw `piece` as `kind` from these numbers.
static func draw(piece: Dictionary, kind: String, args: Dictionary) -> Dictionary:
	(piece["dress"] as Dictionary).merge({"kind": kind, "args": args}, true)
	return piece


static func mesh_of(d: Dictionary) -> ArrayMesh:
	var a: Dictionary = d["args"]
	var name: String = d["name"]
	match str(d["kind"]):
		"hearth_remains":
			return Hearth.fire(a["radius"], a["sink"], int(a["seed"]))
		"torch_post":
			return _torch_post(a["h"], a["sink"], name)
		"wall_torch":
			return _wall_torch(a["out"], name)
		"grave_mound":
			return _grave(a["w"], a["d"], a["sink"], name)
		"tent_frame":
			return _tent(a["w"], a["d"], a["h"], a["covered"], a["sink"], name)
		"weapon_rack":
			return _rack(a["w"], a["h"], int(a["spears"]), a["sink"], name)
	return null


## An iron fire basket: straps flaring from a socket through two hoops, coals inside.
static func _cresset(iron: KitSkin, coals: Tube, at: Vector3, size: float) -> void:
	for k: int in 7:
		var turn := Basis(Vector3.UP, TAU * float(k) / 7.0)
		iron.block(Transform3D(turn * Basis(Vector3.BACK, -0.36), at + turn * Vector3(0.095 * size, 0.13 * size, 0.0)), Vector3(0.012, 0.28 * size, 0.022), 0.003, KitSkin.DRESSED)
	for hoop: Vector2 in [Vector2(0.075, 0.05), Vector2(0.128, 0.2)]:
		var o: float = hoop.x * size + 0.008
		Round.lathe(iron, Transform3D(Basis.IDENTITY, at), PackedVector2Array([Vector2(o - 0.012, hoop.y * size), Vector2(o, hoop.y * size),
				Vector2(o, hoop.y * size + 0.022), Vector2(o - 0.012, hoop.y * size + 0.022), Vector2(o - 0.012, hoop.y * size)]), 14, KitSkin.DRESSED, 1.0)
	for k: int in 11:
		var d: float = 0.085 * size * sqrt(float(k) / 11.0)
		var lump: float = (0.03 + 0.012 * float(k % 3)) * size
		coals.ball(at + Vector3(cos(float(k) * 2.4) * d, (0.17 - 0.09 * float(k % 4) / 3.0) * size, sin(float(k) * 2.4) * d), Vector3(lump, lump * 0.8, lump), 6, 4, Color.WHITE)


static func _torch_post(h: float, sink: float, name: String) -> ArrayMesh:
	var wood := KitSkin.new("torchpost" + name)
	wood.units_far = true
	wood.beam(Transform3D(Basis.IDENTITY, Vector3(0.0, (h - sink) * 0.5, 0.0)), Vector3(0.12, h + sink, 0.12), 0.018, 0.4)
	for k: int in 2: # wedged at the foot
		wood.beam(Transform3D(Basis(Vector3.UP, PI * 0.5 * float(k)) * Basis(Vector3.BACK, 0.62), Vector3(0.0, 0.17, 0.0) + Basis(Vector3.UP, PI * 0.5 * float(k)) * Vector3(-0.17, 0.0, 0.0)),
				Vector3(0.055, 0.5, 0.055), 0.008, 0.35)
	var iron := KitSkin.new("torchiron")
	iron.units_far = true
	for y: float in [h - 0.05, h - 0.3]:
		iron.block(Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.0)), Vector3(0.14, 0.045, 0.14), 0.006, KitSkin.DRESSED)
	var coals := Tube.new()
	_cresset(iron, coals, Vector3(0.0, h - 0.01, 0.0), 1.15)
	var mesh: ArrayMesh = wood.commit(StructureMaterials.surface_material("timber"))
	iron.commit(StructureMaterials.surface_material("iron"), mesh)
	coals.commit(StructureMaterials.surface_material("ember"), mesh)
	return mesh


static func _wall_torch(out: float, name: String) -> ArrayMesh:
	var iron := KitSkin.new("walltorch" + name)
	iron.units_far = true
	iron.block(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.1, 0.012)), Vector3(0.1, 0.34, 0.024), 0.006, KitSkin.DRESSED)
	for y: float in [0.02, -0.22]:
		iron.block(Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.03)), Vector3.ONE * 0.026, 0.008, KitSkin.DRESSED)
	iron.block(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.02, out * 0.5)), Vector3(0.026, 0.03, out), 0.004, KitSkin.DRESSED)
	var from := Vector3(0.0, -0.24, 0.02)
	for k: int in 4: # a brace bowed under the arm
		var a := from.lerp(Vector3(0.0, -0.03, out * 0.8), float(k) / 4.0) - Vector3(0.0, sin(PI * float(k) / 4.0) * 0.035, 0.0)
		var b := from.lerp(Vector3(0.0, -0.03, out * 0.8), float(k + 1) / 4.0) - Vector3(0.0, sin(PI * float(k + 1) / 4.0) * 0.035, 0.0)
		iron.block(Transform3D(Basis(Vector3.RIGHT, -atan2(b.y - a.y, b.z - a.z)), (a + b) * 0.5), Vector3(0.02, 0.018, a.distance_to(b) + 0.008), 0.003, KitSkin.DRESSED)
	var coals := Tube.new()
	_cresset(iron, coals, Vector3(0.0, 0.0, out), 1.0)
	var mesh: ArrayMesh = iron.commit(StructureMaterials.surface_material("iron"))
	coals.commit(StructureMaterials.surface_material("ember"), mesh)
	return mesh


## Earth heaped the length of a body, settled in the middle, field stones along its foot and a cross gone out of true.
static func _grave(w: float, d: float, sink: float, name: String) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("grave" + name).hash()
	var kerb: Array = []
	var count: int = roundi((w + d) * 2.0 / 0.33)
	for i: int in count:
		var a: float = TAU * float(i) / float(count)
		var size := Vector3(rng.randf_range(0.17, 0.3), rng.randf_range(0.15, 0.24), rng.randf_range(0.17, 0.27))
		var way := Vector2(cos(a), sin(a))
		var push: float = 1.0 / maxf(absf(way.x), absf(way.y))
		var at := Vector2(way.x, way.y) * lerpf(1.0, push, 0.6)
		kerb.append([Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0.0)),
				Vector3(at.x * w * 0.5, size.y * 0.2, at.y * d * 0.5)), size])
	var mesh: ArrayMesh = Round.rocks(kerb, 1.0, "grave" + name, StructureMaterials.surface_material("rock"))
	var lumps: FastNoiseLite = Hearth.noise(rng.randi() % 999, 1.5)
	var earth := Tube.new()
	# Off the heap the ground falls away on a slope: the bank below the stones spreads out as it goes down.
	var heap := func(u: float, v: float) -> Vector3:
		var x: float = (u * 2.0 - 1.0) * 1.4
		var z: float = (v * 2.0 - 1.0) * 1.2
		var past: float = maxf(maxf(absf(x), absf(z)) - 1.0, 0.0) / (0.4 if absf(x) > absf(z) else 0.2)
		var i: float = clampf(x, -1.0, 1.0)
		var j: float = clampf(z, -1.0, 1.0)
		var y: float = 0.36 * (1.0 - pow(absf(i), 2.4)) * (1.0 - pow(absf(j), 4.0)) * (0.86 + 0.14 * j * j)
		var spread: float = minf(past, 1.0) * 0.42
		return Vector3(i * w * 0.5 + (x - i) / 0.4 * 0.42, y + 0.05 * lumps.get_noise_2d(i * w, j * d) * (1.0 - past) - pow(past, 1.6) * (0.55 if past < 0.99 else sink) - spread * 0.05,
				j * d * 0.5 + (z - j) / 0.2 * 0.42)
	var dye := func(u: float, v: float) -> Color:
		var n: float = lumps.get_noise_2d(u * 5.0 + 20.0, v * 9.0)
		var edge: float = smoothstep(0.62, 0.8, maxf(absf(u * 2.0 - 1.0), absf(v * 2.0 - 1.0)))
		var c: Color = EARTH.lerp(Color(0.33, 0.36, 0.15), maxf(smoothstep(0.0, 0.35, n), edge * 0.85)) * (0.9 + 0.3 * n)
		c.a = 1.0
		return c
	earth.sheet(16, 24, Vector2(w, d), heap, dye)
	earth.commit(Hearth.soil(), mesh)
	var wood := KitSkin.new("gravecross" + name)
	wood.units_far = true
	var lean := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.09, 0.05), rng.randf_range(-0.12, 0.12), rng.randf_range(-0.08, 0.08))), Vector3(0.0, 0.0, -d * 0.5 - 0.06))
	wood.beam(lean * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 0.0)), Vector3(0.085, 1.3, 0.05), 0.01, 0.35)
	wood.beam(lean * Transform3D(Basis(Vector3.BACK, 0.05), Vector3(0.0, 0.62, 0.028)), Vector3(0.48, 0.085, 0.04), 0.01, 0.42)
	wood.commit(StructureMaterials.surface_material("planks"), mesh)
	return mesh


static func _tent(w: float, d: float, h: float, covered: bool, sink: float, name: String) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("tent" + name).hash()
	var half: float = d * 0.5
	var poles := Tube.new()
	for sx: float in [-1.0, 1.0]:
		var x: float = sx * (w * 0.5 - 0.05)
		for sz: float in [-1.0, 1.0]:
			var foot := Vector3(x, 0.0, sz * half)
			var top := Vector3(x + rng.randf_range(-0.02, 0.02), h, 0.0)
			var up: Vector3 = (top - foot).normalized()
			poles.rod(foot - up * sink, top + up * rng.randf_range(0.16, 0.3), 0.036, 0.024, 7, POLE, Furniture.CUT * 0.8)
	poles.rod(Vector3(-w * 0.5 - 0.2, h + 0.02, 0.0), Vector3(w * 0.5 + 0.2, h + 0.02, 0.0), 0.034, 0.028, 7, POLE, Furniture.CUT * 0.8)
	var mesh := ArrayMesh.new()
	if covered:
		var cloth := Tube.new()
		var slack: FastNoiseLite = Hearth.noise(rng.randi() % 999, 0.9)
		var dye := func(u: float, v: float) -> Color:
			var wear: float = 0.85 + 0.35 * slack.get_noise_2d(u * 4.0, v * 4.0)
			var foot: float = smoothstep(0.75, 1.0, absf(v * 2.0 - 1.0))
			return Color(CANVAS.r * wear * (1.0 - foot * 0.45), CANVAS.g * wear * (1.0 - foot * 0.5), CANVAS.b * wear * (1.0 - foot * 0.55), 0.12 * (1.0 - foot))
		var over := func(u: float, v: float) -> Vector3:
			var t: float = v * 2.0 - 1.0
			var e: float = absf(t)
			var sag: float = sin(PI * u) * 0.05 * (1.0 - e) + sin(PI * e) * (0.07 + 0.05 * sin(PI * u))
			var peg: float = 0.05 * absf(sin(u * PI * 3.0)) * smoothstep(0.8, 1.0, e)
			return Vector3((u - 0.5) * (w + 0.14), h * (1.0 - e) + 0.065 - sag * 0.7 + peg - 0.05 * smoothstep(0.9, 1.0, e),
					t * (half + 0.1) - signf(t) * sag * 0.6 + 0.03 * slack.get_noise_2d(u * 5.0, v * 5.0))
		cloth.sheet(16, 22, Vector2(w, d * 1.6), over, dye)
		var back := func(u: float, v: float) -> Vector3: # the end away from the way in, laced shut
			var y: float = v * h
			return Vector3(-w * 0.5 + 0.04 * sin(u * 9.0) * (1.0 - v), y, (u - 0.5) * 2.0 * (half * (1.0 - v) + 0.01))
		cloth.sheet(10, 10, Vector2(d, h), back, dye)
		cloth.commit(Furniture.material("cloth"), mesh)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var peg := Vector3(sx * (w * 0.5 + 0.75), 0.0, sz * half * 0.75)
				poles.rod(Vector3(sx * (w * 0.5 + 0.1), h, 0.0), peg + Vector3.UP * 0.08, 0.006, 0.006, 4, POLE)
				poles.rod(peg + Vector3(-sx * 0.05, -0.25, 0.0), peg + Vector3(sx * 0.03, 0.14, 0.0), 0.018, 0.02, 5, POLE)
	poles.commit(Furniture.material("bark"), mesh)
	return mesh


static func _rack(w: float, h: float, spears: int, sink: float, name: String) -> ArrayMesh:
	var wood := KitSkin.new("rack" + name)
	wood.units_far = true
	for sx: float in [-1.0, 1.0]:
		wood.beam(Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 - 0.06), (h - sink) * 0.5 + 0.04, 0.0)), Vector3(0.1, h + sink + 0.08, 0.1), 0.014, 0.4)
		wood.beam(Transform3D(Basis(Vector3.RIGHT, 0.55), Vector3(sx * (w * 0.5 - 0.06), 0.2, -0.16)), Vector3(0.06, 0.62, 0.06), 0.008, 0.36)
	for y: float in [h - 0.04, h * 0.45]:
		wood.beam(Transform3D(Basis(Vector3.BACK, wood.rng.randf_range(-0.012, 0.012)), Vector3(0.0, y, 0.03)), Vector3(w + 0.12, 0.075, 0.06), 0.01, 0.45)
	var shafts := Tube.new()
	var steel := Tube.new()
	var n: int = maxi(1, spears)
	for i: int in n:
		var x: float = -w * 0.5 + w * (float(i) + 0.5) / float(n)
		var foot := Vector3(x + wood.rng.randf_range(-0.05, 0.05), 0.0, 0.44)
		var lean := Vector3(wood.rng.randf_range(-0.05, 0.05), h, 0.085) + Vector3(x, 0.0, 0.0)
		var up: Vector3 = (lean - foot).normalized()
		var long: float = wood.rng.randf_range(1.68, 1.98)
		var neck: Vector3 = foot + up * long
		shafts.rod(foot, neck, 0.017, 0.014, 7, Color(0.7, 0.58, 0.45), Furniture.CUT * 0.7)
		steel.rod(neck - up * 0.12, neck + up * 0.02, 0.02, 0.017, 8, STEEL)
		steel.tube(PackedVector3Array([neck, neck + up * 0.05, neck + up * 0.1, neck + up * 0.3]),
				PackedVector2Array([Vector2(0.014, 0.012), Vector2(0.034, 0.008), Vector2(0.036, 0.007), Vector2(0.002, 0.002)]), 8, STEEL * 1.3)
	var mesh: ArrayMesh = wood.commit(StructureMaterials.surface_material("timber"))
	shafts.commit(Furniture.material("bark"), mesh)
	steel.commit(StructureMaterials.surface_material("iron"), mesh)
	return mesh
