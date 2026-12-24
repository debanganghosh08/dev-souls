extends RefCounted
## What stands in a yard or a room, drawn over the plain box that carries its collision: benches, tables, crates, log
## piles, an anvil, washing on a line and a market stall's awning. The layouts name these pieces ("benches",
## "cargo_crates"); the name chooses the form and the box gives its size, so no layout had to change for them.
##
## `mesh_of` answers null for any piece it has no form for, and kit_dress.gd goes on as before.
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const Bones := preload("res://scripts/systems/structures/kit_bones.gd")
const LINEN := Color(0.27, 0.24, 0.185)
const MADDER := Color(0.115, 0.034, 0.026)
const SACKING := Color(0.17, 0.125, 0.075)
const CUT := Color(1.35, 1.12, 0.86)

static var _mats: Dictionary = {}


static func mesh_of(d: Dictionary) -> ArrayMesh:
	var mat: String = d["mat"]
	var name: String = str(d["name"]).to_lower()
	var kind: String = d["kind"]
	var a: Dictionary = d["args"]
	if mat == "bone":
		return Bones.mesh_of(d)
	if kind == "pitched_roof" and mat == "cloth":
		return _awning(a["w"], a["d"], a["rise"], a["overhang"], name)
	if kind == "pillar" and (mat == "planks" or mat == "timber") and float(a["h"]) > float(a["radius"]) * 6.0:
		return _pole(a["radius"], a["h"], name)
	if kind != "block":
		return null
	var size: Vector3 = a["size"]
	if mat == "cloth":
		return _washing(size)
	if mat == "iron" and name.contains("anvil"):
		return _anvil(size, name)
	if mat != "planks" and mat != "timber":
		return null
	if name.contains("crate"):
		return _crate(size, mat, name)
	if name.contains("log"):
		return _logs(size, name)
	if name.contains("counter"):
		return _counter(size, mat, name)
	if name.contains("workbench") or name.contains("embalm"):
		return _table(size, mat, name, true).commit(StructureMaterials.surface_material(mat))
	if name.contains("bench") or name.contains("pew"):
		return _bench(size, mat, name)
	if name.contains("bed"):
		return _bed(size, mat, name)
	return null


## cloth: the woven shader; bark: a log's; flesh: painted by vertex colour alone (fruit, bread); iron: the kit's.
static func material(name: String) -> Material:
	if not _mats.has(name):
		match name:
			"cloth":
				var m := ShaderMaterial.new()
				m.shader = load("res://scripts/systems/structures/cloth.gdshader") as Shader
				_mats[name] = m
			"bark":
				var m := StandardMaterial3D.new()
				var bark: Texture2D = StructureMaterials._tex(StructureMaterials.TEX_ROOT + "pine_bark/pine_bark_diff_1k.jpg")
				m.albedo_color = Color(0.30, 0.22, 0.15) if bark == null else Color.WHITE
				m.albedo_texture = bark
				m.normal_texture = StructureMaterials._tex(StructureMaterials.TEX_ROOT + "pine_bark/pine_bark_nor_gl_1k.jpg")
				m.normal_enabled = m.normal_texture != null
				m.vertex_color_use_as_albedo = true
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 1.8
				m.roughness = 0.95
				m.metallic_specular = 0.2
				_mats[name] = m
			_:
				var m := StandardMaterial3D.new()
				m.vertex_color_use_as_albedo = true
				m.roughness = 0.7
				m.metallic_specular = 0.3
				_mats[name] = m
	return _mats[name]


static func _wood(label: String, size: Vector3) -> KitSkin:
	var s := KitSkin.new("%s%.2f%.2f%.2f" % [label, size.x, size.y, size.z])
	s.units_far = true
	return s


static func _at(x: float, y: float, z: float, yaw: float = 0.0, roll: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll), Vector3(x, y, z))


## Slats on four corner posts with a dark inside and a lid whose boards do not quite meet.
static func _crate(size: Vector3, mat: String, label: String) -> ArrayMesh:
	var s: KitSkin = _wood(label, size)
	var h: Vector3 = size * 0.5
	var post: float = 0.055
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			s.beam(_at(sx * (h.x - post * 0.6), h.y, sz * (h.z - post * 0.6)), Vector3(post, size.y - 0.01, post), 0.006)
	var rows: int = maxi(3, roundi(size.y / 0.17))
	var tall: float = size.y / float(rows)
	for r: int in rows:
		var y: float = tall * (float(r) + 0.5)
		for side: float in [-1.0, 1.0]:
			var tip: float = s.rng.randf_range(-0.012, 0.012)
			s.beam(_at(0.0, y, side * (h.z - 0.004), 0.0, tip), Vector3(size.x, tall - 0.014, 0.02), 0.004)
			s.beam(Transform3D(Basis(Vector3.RIGHT, tip), Vector3(side * (h.x - 0.004), y, 0.0)), Vector3(0.02, tall - 0.014, size.z - 0.02), 0.004)
	var boards: int = maxi(3, roundi(size.z / 0.17))
	var wide: float = size.z / float(boards)
	for k: int in boards:
		s.beam(_at(s.rng.randf_range(-0.006, 0.006), size.y + 0.006, -h.z + wide * (float(k) + 0.5)), Vector3(size.x + 0.03, 0.022, wide - 0.01), 0.004)
	for side: float in [-1.0, 1.0]:
		s.beam(_at(side * h.x * 0.62, size.y + 0.028, 0.0), Vector3(0.07, 0.022, size.z * 0.96), 0.004)
	var i: Vector3 = Vector3(h.x - 0.03, size.y - 0.02, h.z - 0.03)
	for q: Array in [[Vector3(-i.x, 0, i.z), Vector3(i.x, 0, i.z)], [Vector3(i.x, 0, i.z), Vector3(i.x, 0, -i.z)],
			[Vector3(i.x, 0, -i.z), Vector3(-i.x, 0, -i.z)], [Vector3(-i.x, 0, -i.z), Vector3(-i.x, 0, i.z)]]:
		s.quad(q[0], q[1], q[1] + Vector3.UP * i.y, q[0] + Vector3.UP * i.y, KitSkin.DRESSED, 0.05)
	return s.commit(StructureMaterials.surface_material(mat))


## Boards on four legs, with an apron; `shelf` adds a low one.
static func _table(size: Vector3, mat: String, label: String, shelf: bool) -> KitSkin:
	var s: KitSkin = _wood(label, size)
	var h: Vector3 = size * 0.5
	var along: bool = size.x >= size.z
	var across: float = size.z if along else size.x
	var n: int = maxi(2, roundi(across / 0.2))
	var wide: float = across / float(n)
	for k: int in n:
		var o: float = -across * 0.5 + wide * (float(k) + 0.5)
		var slip: float = s.rng.randf_range(-0.02, 0.02)
		var y: float = size.y - 0.025 + s.rng.randf_range(-0.003, 0.003)
		if along:
			s.beam(_at(slip, y, o), Vector3(size.x + 0.05, 0.05, wide - 0.006), 0.007)
		else:
			s.beam(_at(o, y, slip), Vector3(wide - 0.006, 0.05, size.z + 0.05), 0.007)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			s.beam(_at(sx * (h.x - 0.08), (size.y - 0.05) * 0.5, sz * (h.z - 0.07)), Vector3(0.085, size.y - 0.05, 0.085), 0.01)
	for side: float in [-1.0, 1.0]:
		s.beam(_at(0.0, size.y - 0.11, side * (h.z - 0.07)), Vector3(size.x - 0.18, 0.1, 0.035), 0.006)
		s.beam(_at(side * (h.x - 0.08), size.y - 0.11, 0.0), Vector3(0.035, 0.1, size.z - 0.18), 0.006)
	if shelf:
		for side: float in [-1.0, 1.0]:
			s.beam(_at(0.0, size.y * 0.24, side * size.z * 0.2), Vector3(size.x - 0.12, 0.03, size.z * 0.36), 0.006)
	return s


## A selling counter: the table, a boarded front, and what is for sale today.
static func _counter(size: Vector3, mat: String, label: String) -> ArrayMesh:
	var s: KitSkin = _table(size, mat, label, true)
	var n: int = maxi(4, roundi(size.x / 0.2))
	var wide: float = size.x / float(n)
	for k: int in n:
		s.beam(_at(-size.x * 0.5 + wide * (float(k) + 0.5), (size.y - 0.08) * 0.5, size.z * 0.5 - 0.03), Vector3(wide - 0.008, size.y - 0.1, 0.022), 0.005)
	var tray := Vector3(-size.x * 0.27, size.y, 0.0)
	var half := Vector2(size.x * 0.17, size.z * 0.36)
	for side: float in [-1.0, 1.0]:
		s.beam(_at(tray.x, tray.y + 0.045, side * half.y), Vector3(half.x * 2.0, 0.09, 0.018), 0.004)
		s.beam(_at(tray.x + side * half.x, tray.y + 0.045, 0.0), Vector3(0.018, 0.09, half.y * 2.0), 0.004)
	var mesh: ArrayMesh = s.commit(StructureMaterials.surface_material(mat))
	var food := Tube.new()
	for ix: int in 5:
		for iz: int in 4:
			var at := Vector3(lerpf(-half.x + 0.06, half.x - 0.06, float(ix) / 4.0), 0.055 + s.rng.randf() * 0.03, lerpf(-half.y + 0.06, half.y - 0.06, float(iz) / 3.0))
			var red: Color = Color(0.16, 0.022, 0.014).lerp(Color(0.19, 0.14, 0.03), s.rng.randf())
			food.ball(tray + at, Vector3(0.046, 0.042, 0.046) * s.rng.randf_range(0.85, 1.12), 7, 5, red)
	for k: int in 3:
		var crust: Color = Color(0.105, 0.052, 0.022) * s.rng.randf_range(0.8, 1.15)
		food.ball(Vector3(size.x * 0.02 + 0.2 * float(k % 2), size.y + 0.05 + 0.075 * float(k / 2), (float(k % 2) - 0.5) * size.z * 0.34), Vector3(0.13, 0.062, 0.1), 10, 6, crust)
	food.commit(material("flesh"), mesh)
	var sack := Tube.new()
	_sack(sack, Vector3(size.x * 0.36, size.y, 0.0), 0.34, SACKING, s.rng)
	sack.commit(material("cloth"), mesh)
	return mesh


## A filled sack, tied at the neck.
static func _sack(t: Tube, foot: Vector3, tall: float, dye: Color, rng: RandomNumberGenerator) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var lean := Vector3(rng.randf_range(-0.03, 0.03), 0.0, rng.randf_range(-0.03, 0.03))
	for q: Vector2 in [Vector2(0.10, 0.0), Vector2(0.155, 0.05), Vector2(0.17, 0.25), Vector2(0.155, 0.5), Vector2(0.11, 0.72), Vector2(0.045, 0.83), Vector2(0.03, 0.87), Vector2(0.065, 0.95), Vector2(0.075, 1.0)]:
		path.append(foot + Vector3(0.0, q.y * tall, 0.0) + lean * q.y)
		radii.append(Vector2(q.x, q.x * 0.86) * (tall / 0.36))
	t.tube(path, radii, 12, Color(dye.r, dye.g, dye.b, 0.0))


## A split log for a seat on two or three splayed pairs of legs; a pew has boards for ends instead.
static func _bench(size: Vector3, mat: String, label: String) -> ArrayMesh:
	var s: KitSkin = _wood(label, size)
	var pew: bool = label.contains("pew")
	var thick: float = 0.06
	var planks: int = 2 if size.z > 0.42 else 1
	for k: int in planks:
		var wide: float = size.z / float(planks)
		s.beam(_at(0.0, size.y - thick * 0.5, -size.z * 0.5 + wide * (float(k) + 0.5)), Vector3(size.x, thick, wide - 0.008), 0.014)
	var stands: int = 2 if size.x < 2.4 else roundi(size.x / 1.3) + 1
	for k: int in stands:
		var x: float = lerpf(-size.x * 0.5 + 0.18, size.x * 0.5 - 0.18, float(k) / float(stands - 1))
		if pew:
			s.beam(_at(x, (size.y - thick) * 0.5, 0.0), Vector3(0.05, size.y - thick, size.z * 0.86), 0.008)
			continue
		for side: float in [-1.0, 1.0]:
			s.beam(Transform3D(Basis(Vector3.RIGHT, -side * 0.16), Vector3(x, (size.y - thick) * 0.5, side * size.z * 0.3)), Vector3(0.075, size.y - thick + 0.03, 0.075), 0.012)
		s.beam(_at(x, size.y - thick - 0.035, 0.0), Vector3(0.07, 0.06, size.z * 0.84), 0.008)
	s.beam(_at(0.0, size.y * 0.4, 0.0), Vector3(size.x - 0.36, 0.065, 0.04), 0.008)
	return s.commit(StructureMaterials.surface_material(mat))


## A cot: a low frame, a sagging straw tick and a blanket thrown back.
static func _bed(size: Vector3, mat: String, label: String) -> ArrayMesh:
	var s: KitSkin = _wood(label, size)
	var h: Vector3 = size * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			s.beam(_at(sx * (h.x - 0.04), h.y + 0.05, sz * (h.z - 0.04)), Vector3(0.08, size.y + 0.1, 0.08), 0.012)
		s.beam(_at(sx * (h.x - 0.04), size.y * 0.62, 0.0), Vector3(0.045, 0.16, size.z - 0.16), 0.008)
		s.beam(_at(0.0, size.y * 0.62, sx * (h.z - 0.04)), Vector3(size.x - 0.16, 0.16, 0.045), 0.008)
	var mesh: ArrayMesh = s.commit(StructureMaterials.surface_material(mat))
	var t := Tube.new()
	var top := func(u: float, v: float) -> Vector3:
		var edge: float = minf(minf(u, 1.0 - u) * 9.0, minf(v, 1.0 - v) * 5.0)
		var lump: float = sin(u * 17.0) * sin(v * 9.0 + u * 5.0) * 0.012
		return Vector3((u - 0.5) * (size.x - 0.14), size.y * 0.58 + size.y * 0.42 * (1.0 - pow(1.0 - clampf(edge, 0.0, 1.0), 2.0)) + lump, (v - 0.5) * (size.z - 0.1))
	t.sheet(22, 12, Vector2(size.x, size.z), top, func(_u: float, _v: float) -> Color: return Color(SACKING * 1.25, 0.0))
	var blanket := func(u: float, v: float) -> Vector3:
		var fold: float = sin(v * 21.0 + u * 4.0) * 0.010
		var over: float = absf(v - 0.5) * 2.0
		return Vector3(lerpf(-0.02 + 0.06 * sin(v * 6.0), h.x - 0.05, u), size.y + 0.02 + fold - 0.2 * pow(over, 9.0), (v - 0.5) * (size.z + 0.03))
	t.sheet(14, 18, Vector2(size.x * 0.5, size.z), blanket, func(_u: float, _v: float) -> Color: return Color(0.07, 0.066, 0.062, 0.0))
	t.commit(material("cloth"), mesh)
	return mesh


## Round logs with pale sawn ends: one to sit on, or as many as the box holds.
static func _logs(size: Vector3, label: String) -> ArrayMesh:
	var t := Tube.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = label.hash()
	var r: float = size.y * 0.5
	var n: int = maxi(1, roundi(size.z / (r * 2.0)))
	for k: int in n:
		var z: float = 0.0 if n == 1 else lerpf(-size.z * 0.5 + r, size.z * 0.5 - r, float(k) / float(n - 1))
		var path := PackedVector3Array()
		var radii := PackedVector2Array()
		var fat: float = r * rng.randf_range(0.9, 1.0)
		var slip: float = rng.randf_range(-0.05, 0.05)
		for i: int in 6:
			var u: float = float(i) / 5.0
			path.append(Vector3((u - 0.5) * size.x + slip, fat + rng.randf_range(-0.01, 0.01), z + rng.randf_range(-0.012, 0.012)))
			radii.append(Vector2(1.0, 1.0) * fat * lerpf(1.0, 0.9, u) * rng.randf_range(0.96, 1.03))
		t.tube(path, radii, 14, Color(0.55, 0.55, 0.55), CUT * 1.1)
		if n > 1 and k < n - 1:
			t.rod(Vector3(-size.x * 0.46, fat * 2.6, z + r), Vector3(size.x * 0.44, fat * 2.55, z + r), fat * 0.72, fat * 0.66, 12, Color(0.55, 0.55, 0.55), CUT * 1.1)
	var mesh := ArrayMesh.new()
	t.commit(material("bark"), mesh)
	return mesh


## A peeled pole that is not quite straight.
static func _pole(r: float, h: float, label: String) -> ArrayMesh:
	var t := Tube.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = label.hash()
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for i: int in 7:
		var u: float = float(i) / 6.0
		path.append(Vector3(rng.randf_range(-0.16, 0.16) * r, u * h, rng.randf_range(-0.16, 0.16) * r))
		radii.append(Vector2(1.0, 1.0) * r * lerpf(1.12, 0.78, u) * rng.randf_range(0.95, 1.05))
	t.tube(path, radii, 10, Color(0.42, 0.44, 0.46), CUT * 0.7)
	var mesh := ArrayMesh.new()
	t.commit(material("bark"), mesh)
	return mesh


## A waisted anvil with a horn, on a banded stump. The forge has the stump and the anvil as two pieces.
static func _anvil(size: Vector3, label: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var whole: bool = not label.contains("block") and not label.contains("horn")
	var stump: float = 0.0 if label.contains("horn") else (size.y - 0.3 if whole else size.y)
	if stump > 0.0:
		var t := Tube.new()
		var r: float = minf(size.x, size.z) * 0.5
		t.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.08, 0), Vector3(0, stump, 0)]),
				PackedVector2Array([Vector2(r * 1.12, r * 1.12), Vector2(r, r), Vector2(r * 0.94, r * 0.94)]), 16, Color(0.5, 0.5, 0.5), CUT)
		t.commit(material("bark"), mesh)
	if label.contains("block"):
		return mesh
	var long: float = 0.62 if whole else size.x * 0.62
	var tall: float = 0.3 if whole else size.y
	var deep: float = 0.17 if whole else size.z * 0.5
	var s: KitSkin = _wood(label, size)
	s.block(_at(0.0, stump + tall * 0.12, 0.0), Vector3(long * 0.62, tall * 0.24, deep * 1.35), 0.02, KitSkin.MASONRY)
	s.block(_at(0.0, stump + tall * 0.4, 0.0), Vector3(long * 0.36, tall * 0.4, deep * 0.8), 0.025, KitSkin.MASONRY)
	s.block(_at(0.0, stump + tall * 0.79, 0.0), Vector3(long, tall * 0.42, deep * 1.1), 0.015, KitSkin.MASONRY)
	s.commit(StructureMaterials.surface_material("iron"), mesh)
	var horn := Tube.new()
	var y: float = stump + tall * 0.84
	horn.tube(PackedVector3Array([Vector3(long * 0.48, y, 0), Vector3(long * 0.7, y + 0.005, 0), Vector3(long * 0.88, y + 0.02, 0), Vector3(long, y + 0.04, 0)]),
			PackedVector2Array([Vector2(deep * 0.5, tall * 0.16), Vector2(deep * 0.38, tall * 0.13), Vector2(deep * 0.2, tall * 0.08), Vector2(0.004, 0.004)]), 12, Color.WHITE)
	horn.commit(StructureMaterials.surface_material("iron"), mesh)
	return mesh


## Linen pegged on a line: the line runs past the cloth to the next one and to the posts.
static func _washing(size: Vector3) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var t := Tube.new()
	t.rod(Vector3(-size.x * 0.5 - 0.76, size.y, 0.0), Vector3(size.x * 0.5 + 0.76, size.y, 0.0), 0.008, 0.008, 5, Color(0.25, 0.20, 0.13, 0.0))
	for part: Array in [[-0.5, 0.12, 1.0, LINEN, 1.0], [0.18, 0.5, 0.72, Color(0.085, 0.10, 0.12), 2.7]]:
		var x0: float = float(part[0]) * size.x
		var x1: float = float(part[1]) * size.x
		var drop: float = float(part[2]) * size.y
		var phase: float = part[4]
		var hang := func(u: float, v: float) -> Vector3:
			var peg: float = absf(sin(u * PI * 2.0))
			var fold: float = sin(u * 19.0 + phase + v * 1.1) * 0.022 + sin(u * 7.0 + phase * 2.0) * 0.03
			return Vector3(lerpf(x0, x1, u) + (0.5 - u) * v * 0.05, size.y + 0.012 - peg * 0.022 * (1.0 - v) - v * (drop + 0.03 * sin(u * 9.0 + phase)), fold * (0.25 + v))
		var dye: Color = part[3]
		t.sheet(26, 10, Vector2(x1 - x0, drop), hang, func(_u: float, v: float) -> Color: return Color(dye.r, dye.g, dye.b, v))
		for k: int in 3:
			var px: float = lerpf(x0, x1, float(k) * 0.5)
			t.rod(Vector3(px, size.y - 0.04, 0.012), Vector3(px, size.y + 0.03, 0.012), 0.009, 0.007, 5, Color(0.42, 0.32, 0.2, 0.0))
	t.commit(material("cloth"), mesh)
	return mesh


## Striped canvas over a ridge pole, sagging between its battens, with a scalloped edge that moves in the wind.
static func _awning(w: float, d: float, rise: float, overhang: float, label: String) -> ArrayMesh:
	var full: float = w + overhang * 2.0
	var half: float = d * 0.5 + overhang * 0.8
	var fall: float = rise * half / (d * 0.5)
	var s: KitSkin = _wood(label, Vector3(w, rise, d))
	s.beam(_at(0.0, rise - 0.03, 0.0), Vector3(full, 0.08, 0.08), 0.012)
	for side: float in [-1.0, 1.0]:
		s.beam(_at(0.0, rise - fall * (d * 0.5) / half - 0.03, side * d * 0.5), Vector3(full, 0.06, 0.06), 0.01)
	var mesh: ArrayMesh = s.commit(StructureMaterials.surface_material("timber"))
	var t := Tube.new()
	var stripes: float = maxf(6.0, roundf(full / 0.36))
	for side: float in [-1.0, 1.0]:
		var roof := func(u: float, v: float) -> Vector3:
			var sag: float = sin(v * PI) * (0.09 + 0.035 * cos(u * TAU * 2.0)) + sin(u * PI) * 0.03
			return Vector3((u - 0.5) * full, rise + 0.03 - fall * v - sag, side * half * v)
		var dye := func(u: float, _v: float) -> Color:
			var c: Color = MADDER if int(floorf(clampf(u, 0.0, 0.999) * stripes)) % 2 == 0 else LINEN
			return Color(c.r, c.g, c.b, 0.0)
		t.sheet(int(stripes) * 3, 8, Vector2(full, Vector2(half, fall).length()), roof, dye)
		var edge: Vector3 = Vector3(0.0, rise + 0.03 - fall, side * half)
		var skirt := func(u: float, v: float) -> Vector3:
			var tongue: float = 0.10 + 0.09 * absf(sin(u * PI * stripes))
			return edge + Vector3((u - 0.5) * full, -sin(u * PI) * 0.03 - v * tongue, side * 0.012 * sin(u * 40.0) * v)
		t.sheet(int(stripes) * 6, 2, Vector2(full, 0.18), skirt, func(u: float, v: float) -> Color:
			var c: Color = dye.call(u, 0.0)
			return Color(c.r, c.g, c.b, v))
	t.commit(material("cloth"), mesh)
	return mesh
