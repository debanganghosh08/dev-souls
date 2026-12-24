extends RefCounted
## What a burial hall is furnished with (E-CASTLE): pointed ribs and heavy arches, chest tombs, coffins, skulls,
## candles, chains with fire bowls, heaved paving, wall niches and cobwebs. Same contract as kit_gothic.gd; the
## chain of kits ends here, so an unknown kind returns {}.
##
## Indoors everything is seen from a few metres, so these are drawn in bevelled stones kept in the far list too.
## Only what a body can walk into collides: ribs, chains, webs, candles and the cracked flags do not.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const DRESSED := KitSkin.DRESSED
const I := Transform3D.IDENTITY

static var _web: Material = null


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	var mat: String = str(p.get("mat", "blocks"))
	var seed: int = int(p.get("seed", 1))
	match kind:
		"rib":
			return rib(Forms.f(p, "span", 6.0), Forms.f(p, "rise", 2.6), Forms.f(p, "w", 0.6), Forms.f(p, "d", 0.5),
					Forms.f(p, "fill", 0.0), mat, name)
		"tomb":
			return tomb(Forms.f(p, "w", 1.0), Forms.f(p, "d", 2.3), Forms.f(p, "h", 0.8), int(p.get("lid", 0)), seed, mat, name)
		"coffin":
			return coffin(Forms.f(p, "w", 0.6), Forms.f(p, "d", 1.9), seed, name)
		"skulls":
			return skulls(int(p.get("count", 6)), Forms.f(p, "radius", 0.4), seed, name)
		"candles":
			return candles(int(p.get("count", 7)), Forms.f(p, "radius", 0.3), seed, p, name)
		"chain_lamp":
			return chain_lamp(Forms.f(p, "drop", 3.0), Forms.f(p, "radius", 0.5), bool(p.get("fire", true)), seed, p, name)
		"flags":
			return flags(Forms.f(p, "w", 6.0), Forms.f(p, "d", 6.0), int(p.get("count", 10)), seed, name)
		"loculi":
			return loculi(Forms.f(p, "w", 4.0), Forms.f(p, "h", 3.0), Forms.f(p, "t", 0.9), int(p.get("cols", 2)),
					int(p.get("rows", 3)), mat, name)
		"cobweb":
			return cobweb(Forms.f(p, "w", 1.4), Forms.f(p, "h", 1.4), name)
		"capital":
			# A moulded collar round a pillar of `radius`, where the ribs spring from. Overhead: no collider.
			var b := StructureKit.builder(mat, name)
			var s: KitSkin = Forms.skin("capital" + name)
			var r: float = Forms.f(p, "radius", 0.75)
			Forms.Round.lathe(s, I, PackedVector2Array([Vector2(r, -0.5), Vector2(r + 0.1, -0.42), Vector2(r + 0.1, -0.3), Vector2(r + 0.04, -0.24),
					Vector2(r + 0.34, 0.1), Vector2(r + 0.42, 0.14), Vector2(r + 0.42, 0.34), Vector2(r, 0.34)]), 14, KitSkin.DRESSED_UV, 1.0)
			return Forms.piece("capital", b, [[s, mat]])
	return {}


## A pointed rib across X between two springers at y = 0, `rise` high at its point, `w` across and `d` deep.
## With `fill` the wall above it is carried up to that height: a transverse arch that holds a ceiling.
static func rib(span: float, rise: float, w: float, d: float, fill: float, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("rib%s%.2f" % [name, span])
	s.units_far = true
	var half: float = span * 0.5
	var n: int = maxi(5, roundi(span / 1.5))
	for side: float in [-1.0, 1.0]:
		for k: int in n:
			var t0: float = float(k) / float(n)
			var t1: float = float(k + 1) / float(n)
			var p0 := Vector2(side * half * (1.0 - t0 * t0), rise * pow(t0, 1.1))
			var p1 := Vector2(side * half * (1.0 - t1 * t1), rise * pow(t1, 1.1))
			var mid: Vector2 = (p0 + p1) * 0.5
			s.stone(Basis(Vector3.BACK, (p1 - p0).angle()), Vector3(mid.x, mid.y, 0.0), Vector3(p0.distance_to(p1) * 1.04, d, w))
	s.stone(Basis.IDENTITY, Vector3(0.0, rise + 0.03, 0.0), Vector3(0.46, d + 0.2, w + 0.1), 0.66)
	if fill > rise:
		var m: int = maxi(8, roundi(span / 0.7))
		for i: int in m:
			var x: float = -half + span * (float(i) + 0.5) / float(m)
			var y: float = rise * pow(1.0 - absf(x) / half, 0.55) + d * 0.3
			Forms.cbox(s, Forms.at(x, (y + fill) * 0.5, 0.0), Vector3(span / float(m), fill - y, w * 0.72), KitSkin.MASONRY, 0.5, true)
	return Forms.piece("rib", b, [[s, mat]])


## A chest tomb lying along Z. `lid`: 0 an effigy, 1 a slab with a raised cross, 2 a slab cracked across, 3 none --
## the chest open and empty, its slab leaning against the side, never laid.
static func tomb(w: float, d: float, h: float, lid: int, seed: int, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("tomb%s%d%d" % [name, seed, lid])
	s.units_far = true
	var rng: RandomNumberGenerator = s.rng
	var tone: float = rng.randf_range(0.38, 0.6)
	s.stone(Basis.IDENTITY, Vector3(0.0, 0.07, 0.0), Vector3(w + 0.22, 0.14, d + 0.22), 0.4, 0.2)
	b.add_box(Forms.at(0.0, (h + 0.13) * 0.5, 0.0), Vector3(w + 0.2, h + 0.13, d + 0.2))
	var body: float = h - 0.14
	var top: float = h + 0.13
	if lid == 3:
		for side: float in [-1.0, 1.0]:
			s.block(Forms.at(side * (w * 0.5 - 0.06), 0.14 + body * 0.5, 0.0), Vector3(0.12, body, d), 0.012, DRESSED, tone)
			s.block(Forms.at(0.0, 0.14 + body * 0.5, side * (d * 0.5 - 0.06)), Vector3(w - 0.24, body, 0.12), 0.012, DRESSED, tone)
		s.quad(Vector3(-w * 0.5, 0.18, d * 0.5), Vector3(w * 0.5, 0.18, d * 0.5), Vector3(w * 0.5, 0.18, -d * 0.5), Vector3(-w * 0.5, 0.18, -d * 0.5), DRESSED, 0.15)
		s.block(Transform3D(Basis(Vector3.BACK, deg_to_rad(104.0)), Vector3(w * 0.5 + 0.3, (w + 0.14) * 0.485, 0.1)),
				Vector3(w + 0.14, 0.13, d + 0.14), 0.03, DRESSED, 0.62)
		return Forms.piece("tomb", b, [[s, mat]])
	s.block(Forms.at(0.0, 0.14 + body * 0.5, 0.0), Vector3(w, body, d), 0.02, DRESSED, tone)
	for side: float in [-1.0, 1.0]:
		for k: int in 4:
			s.stone(Basis.IDENTITY, Vector3(side * (w * 0.5 + 0.015), 0.14 + body * 0.5, d * (float(k) / 3.0 - 0.5) * 0.9), Vector3(0.07, body - 0.12, 0.15))
	if lid == 2:
		s.block(Forms.at(0.0, h + 0.065, -d * 0.23), Vector3(w + 0.14, 0.13, d * 0.54 + 0.07), 0.03, DRESSED, 0.6)
		s.block(Transform3D(Basis.from_euler(Vector3(0.07, 0.06, 0.03)), Vector3(0.03, h + 0.04, d * 0.29)), Vector3(w + 0.14, 0.13, d * 0.42), 0.03, DRESSED, 0.55)
		return Forms.piece("tomb", b, [[s, mat]])
	s.block(Forms.at(0.0, h + 0.065, 0.0), Vector3(w + 0.14, 0.13, d + 0.14), 0.03, DRESSED, 0.62)
	if lid == 1:
		s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.02, 0.0), Vector3(0.12, 0.05, d * 0.74), 0.66)
		s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.02, -d * 0.19), Vector3(w * 0.58, 0.05, 0.12), 0.66)
		return Forms.piece("tomb", b, [[s, mat]])
	# The effigy, head toward -Z: pillow, head, breast with folded hands, legs, and the block the feet rest on.
	var z0: float = -d * 0.5 + 0.12
	s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.045, z0 + d * 0.1), Vector3(0.46, 0.09, d * 0.16), 0.6)
	s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.19, z0 + d * 0.1), Vector3(0.23, 0.2, 0.26), 0.55)
	s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.11, z0 + d * 0.34), Vector3(0.5, 0.22, d * 0.3), 0.5)
	s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.26, z0 + d * 0.3), Vector3(0.2, 0.09, 0.2), 0.56)
	s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.085, z0 + d * 0.66), Vector3(0.4, 0.17, d * 0.36), 0.48)
	s.stone(Basis.IDENTITY, Vector3(0.0, top + 0.13, z0 + d * 0.87), Vector3(0.36, 0.26, 0.15), 0.55)
	return Forms.piece("tomb", b, [[s, mat]])


## A plank coffin lying along Z, wider at the shoulder, its lid slipped.
static func coffin(w: float, d: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("coffin%s%d" % [name, seed])
	s.units_far = true
	s.beam(Forms.at(0.0, 0.19, -d * 0.3), Vector3(w, 0.38, d * 0.4), 0.015)
	s.beam(Forms.at(0.0, 0.18, d * 0.2), Vector3(w * 0.8, 0.36, d * 0.6), 0.015)
	s.beam(Transform3D(Basis.from_euler(Vector3(0.0, s.rng.randf_range(-0.12, 0.12), s.rng.randf_range(-0.05, 0.05))),
			Vector3(s.rng.randf_range(-0.06, 0.06), 0.41, 0.0)), Vector3(w * 0.96, 0.035, d * 1.0), 0.008)
	b.add_box(Forms.at(0.0, 0.2, 0.0), Vector3(w, 0.4, d))
	return Forms.piece("coffin", b, [[s, "timber"]])


## Skulls and long bones heaped within `radius`.
static func skulls(count: int, radius: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("bone", name)
	var s: KitSkin = Forms.skin("skulls%s%d" % [name, seed])
	s.units_far = true
	var rng: RandomNumberGenerator = s.rng
	for i: int in count:
		var a: float = rng.randf() * TAU
		var at: Vector3 = Vector3(cos(a), 0.0, sin(a)) * radius * sqrt(rng.randf())
		var r: float = rng.randf_range(0.085, 0.105)
		Forms.Round.lathe(s, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))), at + Vector3(0.0, r * 0.15, 0.0)),
				PackedVector2Array([Vector2(r * 0.55, 0.0), Vector2(r, r * 0.6), Vector2(r * 0.95, r * 1.1), Vector2(r * 0.6, r * 1.55), Vector2(0.012, r * 1.75)]),
				7, KitSkin.DRESSED_UV, 1.7)
		var q: float = rng.randf() * TAU
		s.stone(Basis.from_euler(Vector3(0.0, q, rng.randf_range(-0.2, 0.2))), Vector3(cos(q), 0.0, sin(q)) * radius * rng.randf() + Vector3(0.0, 0.03, 0.0),
				Vector3(rng.randf_range(0.24, 0.42), 0.045, 0.05), 0.6)
	return Forms.piece("skulls", b, [[s, "bone"]])


## A cluster of candles burnt to different heights in their own spilt wax, with one small light between them.
static func candles(count: int, radius: float, seed: int, p: Dictionary, name: String) -> Dictionary:
	var b := StructureKit.builder("stone", name)
	var wax: KitSkin = Forms.skin("candles%s%d" % [name, seed])
	var fire: KitSkin = Forms.skin("candlef")
	var rng: RandomNumberGenerator = wax.rng
	Forms.Round.lathe(wax, I, PackedVector2Array([Vector2(radius * 0.9, 0.0), Vector2(radius * 0.7, 0.012)]), 9, KitSkin.DRESSED_UV, 1.0)
	for i: int in count:
		var a: float = rng.randf() * TAU
		var at: Vector3 = Vector3(cos(a), 0.0, sin(a)) * radius * 0.8 * sqrt(rng.randf())
		var tall: float = rng.randf_range(0.07, 0.34)
		var r: float = rng.randf_range(0.018, 0.03)
		Forms.Round.lathe(wax, Transform3D(Basis.IDENTITY, at), PackedVector2Array([Vector2(r * 1.8, 0.0), Vector2(r * 1.1, 0.02), Vector2(r, tall)]), 6, KitSkin.DRESSED_UV, 1.0)
		if rng.randf() < 0.2:
			continue
		for turn: float in [0.0, PI * 0.5, PI, PI * 1.5]:
			var x := Transform3D(Basis(Vector3.UP, turn), at + Vector3(0.0, tall, 0.0))
			fire.quad(x * Vector3(-0.011, 0.035, 0.0), x * Vector3(0.0, 0.008, 0.0), x * Vector3(0.011, 0.035, 0.0), x * Vector3(0.0, 0.085, 0.0))
	return Forms.piece("candles", b, [[wax, "wax"], [fire, "candle"]], [{"at": [0.0, 0.42, 0.0], "energy": Forms.f(p, "energy", 0.9),
			"range": Forms.f(p, "range", 4.5), "flame": 0.0, "flicker": 0.2, "day": Forms.f(p, "day", 1.0), "cull": Forms.f(p, "cull", 45.0)}])


## A chain hanging `drop` metres from the origin (a ceiling), and with `fire` an iron bowl of coals on three stays
## at the end of it.
static func chain_lamp(drop: float, r: float, fire: bool, seed: int, p: Dictionary, name: String) -> Dictionary:
	var b := StructureKit.builder("iron", name)
	var iron: KitSkin = Forms.skin("chain%s%d" % [name, seed])
	var coal: KitSkin = Forms.skin("chainc")
	var links: int = roundi((drop - (0.8 if fire else 0.0)) / 0.1)
	for i: int in links:
		Forms.cbox(iron, Forms.at(0.0, -0.05 - 0.1 * float(i), 0.0, PI * 0.5 * float(i % 2)), Vector3(0.055, 0.125, 0.016), DRESSED, 0.5, true)
	if not fire:
		return Forms.piece("chain_lamp", b, [[iron, "iron"]])
	for k: int in 3:
		var a: float = TAU * float(k) / 3.0 + float(seed)
		var from := Vector3(0.0, -drop + 0.8, 0.0)
		var to := Vector3(cos(a) * r, -drop + 0.04, sin(a) * r)
		var up: Vector3 = (to - from).normalized()
		var x: Vector3 = up.cross(Vector3.UP).normalized()
		Forms.cbox(iron, Transform3D(Basis(x, up, x.cross(up)), (from + to) * 0.5), Vector3(0.03, from.distance_to(to), 0.03), DRESSED, 0.5)
	Forms.Round.lathe(iron, Forms.at(0.0, -drop - 0.26, 0.0), PackedVector2Array([Vector2(r * 0.3, 0.0), Vector2(r, 0.26), Vector2(r * 1.04, 0.3),
			Vector2(r * 0.94, 0.3), Vector2(r * 0.3, 0.08)]), 12, KitSkin.DRESSED_UV, 1.0)
	for k: int in 5:
		var a: float = TAU * float(k) / 5.0
		Forms.cbox(coal, Forms.at(cos(a) * r * 0.36, -drop - 0.01, sin(a) * r * 0.36, a), Vector3(r * 0.38, 0.12, r * 0.38))
	return Forms.piece("chain_lamp", b, [[iron, "iron"], [coal, "ember"]], [{"at": [0.0, -drop + 0.12, 0.0], "energy": Forms.f(p, "energy", 3.0),
			"range": Forms.f(p, "range", 14.0), "flame": Forms.f(p, "flame", 0.55), "flicker": 0.3, "day": Forms.f(p, "day", 1.0), "cull": Forms.f(p, "cull", 70.0)}])


## Paving that has heaved: flags lying a finger proud and a little askew, chips beside them, cracks running between.
## Nothing here is higher than 5 cm and none of it collides.
static func flags(w: float, d: float, count: int, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("stone", name)
	var s: KitSkin = Forms.skin("flags%s%d" % [name, seed])
	var crack: KitSkin = Forms.skin("flagsc")
	s.units_far = true
	var rng: RandomNumberGenerator = s.rng
	for i: int in count:
		var at := Vector3(rng.randf_range(-w, w) * 0.5, 0.004, rng.randf_range(-d, d) * 0.5)
		s.stone(Basis.from_euler(Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.12, 0.12), rng.randf_range(-0.03, 0.03))), at,
				Vector3(rng.randf_range(0.7, 1.3), 0.035, rng.randf_range(0.6, 1.0)), rng.randf_range(0.42, 0.6))
		for _k: int in 2:
			s.stone(Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())), at + Vector3(rng.randf_range(-0.8, 0.8), 0.02, rng.randf_range(-0.8, 0.8)),
					Vector3(rng.randf_range(0.08, 0.2), rng.randf_range(0.04, 0.08), rng.randf_range(0.08, 0.16)))
		if i % 2 == 0:
			var heading: float = rng.randf() * TAU
			var from: Vector3 = Vector3(at.x, 0.006, at.z)
			for _k: int in 5:
				heading += rng.randf_range(-0.7, 0.7)
				var to: Vector3 = from + Vector3(cos(heading), 0.0, sin(heading)) * rng.randf_range(0.4, 0.9)
				if absf(to.x) > w * 0.5 or absf(to.z) > d * 0.5:
					break
				var side: Vector3 = Vector3(-sin(heading), 0.0, cos(heading)) * rng.randf_range(0.012, 0.03)
				crack.quad(from - side, from + side, to + side, to - side)
				from = to
	return Forms.piece("flags", b, [[s, "blocks"], [crack, "void"]])


## A wall of burial niches along X, `cols` by `rows`, each cut clean through `t` of masonry to the wall behind.
static func loculi(w: float, h: float, t: float, cols: int, rows: int, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("loculi%s%d%d" % [name, cols, rows])
	var tops := PackedFloat32Array()
	tops.resize(roundi(w / 0.25))
	tops.fill(h)
	var tier: float = (h - 0.5) / float(rows)
	var holes: Array = []
	for r: int in rows:
		for c: int in cols:
			holes.append([-w * 0.5 + w * (float(c) + 0.5) / float(cols), 0.35 + tier * (float(r) + 0.5), w / float(cols) - 0.5, tier - 0.3, Forms.RECT])
		Forms.cbox(s, Forms.at(0.0, 0.31 + tier * float(r), 0.0), Vector3(w, 0.08, t + 0.12), DRESSED, 0.62, true)
	Forms.screen(s, I, w, t, 0.0, tops, holes)
	b.add_box(Forms.at(0.0, h * 0.5, 0.0), Vector3(w, h, t))
	return Forms.piece("loculi", b, [[s, mat]])


## A web hung in the XY plane from its top-left corner at the origin, `w` across and `h` down.
static func cobweb(w: float, h: float, name: String) -> Dictionary:
	var b := StructureKit.builder("stone", name)
	if _web == null:
		var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
		img.fill(Color(1.0, 1.0, 1.0, 0.0))
		for k: int in 8:
			var a: float = PI * 0.5 * float(k) / 7.0
			for i: int in 400:
				var r: float = float(i) / 400.0 * 126.0
				img.set_pixel(clampi(int(cos(a) * r), 0, 127), clampi(int(sin(a) * r), 0, 127), Color(1.0, 1.0, 1.0, 0.75))
		for ring: int in 9:
			for i: int in 500:
				var a: float = PI * 0.5 * float(i) / 500.0
				var r: float = (12.0 + 13.0 * float(ring)) * (1.0 - 0.07 * absf(sin(a * 7.0)))
				img.set_pixel(clampi(int(cos(a) * r), 0, 127), clampi(int(sin(a) * r), 0, 127), Color(1.0, 1.0, 1.0, 0.5))
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.albedo_color = Color(0.62, 0.62, 0.6, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_web = m
	var web := StructureMeshBuilder.new(1.0)
	web.add_quad(Vector3(0.0, -h, 0.0), Vector3(w, -h, 0.0), Vector3(w, 0.0, 0.0), Vector3.ZERO)
	var mesh: ArrayMesh = web.commit(_web)
	var arrays: Array = mesh.surface_get_arrays(0)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)])
	var drawn := ArrayMesh.new()
	drawn.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	drawn.surface_set_material(0, _web)
	return {"kind": "cobweb", "mesh": mesh, "shapes": b.shapes, "verts": 4, "dress": {"kind": "cobweb"}, "drawn": drawn}
