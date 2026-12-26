extends RefCounted
## The kitchen of a home, and what stands about its workroom and yard, drawn with kit_pen.gd. Same contract as
## kit_home_sit.gd.

const Pen := preload("res://scripts/systems/structures/kit_pen.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Sit := preload("res://scripts/systems/structures/kit_home_sit.gd")
const Bed := preload("res://scripts/systems/structures/kit_home_bed.gd")
const DRESSED := Pen.KitSkin.DRESSED


## A range: a stone bench with two fires under its iron plate, an oven door, pots on the boil, a plastered hood with
## a copper rim going up to the ceiling `h`, pans hung along it.
static func cooker(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.7)
	var h: float = Forms.f(p, "h", 2.7)
	var d: float = 0.72
	var s: Pen.KitSkin = n.skin("stone")
	for row: int in 4:
		var y: float = 0.1 + 0.2 * float(row)
		var x: float = -w * 0.5 + (0.0 if row % 2 == 0 else -0.13)
		while x < w * 0.5 - 0.02:
			var wide: float = 0.29
			var from: float = maxf(x, -w * 0.5)
			var to: float = minf(x + wide, w * 0.5)
			var mid: float = (from + to) * 0.5
			var hole: bool = row in [1, 2] and (absf(mid + w * 0.24) < 0.2 or absf(mid - w * 0.24) < 0.2)
			if to - from > 0.05 and not hole:
				s.stone(Basis.IDENTITY, Vector3(mid, y, d - 0.09), Vector3(to - from - 0.008, 0.192, 0.18))
			x += wide
		for side: float in [-1.0, 1.0]:
			for k: int in 2:
				s.stone(Basis.IDENTITY, Vector3(side * (w * 0.5 - 0.08), y, 0.14 + 0.29 * float(k)), Vector3(0.165, 0.192, 0.28))
	n.plain(Forms.at(0, 0.42, d * 0.5 - 0.12), Vector3(w - 0.3, 0.7, 0.3), "void")
	s.block(Forms.at(0, 0.845, d * 0.5), Vector3(w + 0.06, 0.09, d + 0.05), 0.02, DRESSED, 0.6)
	n.plain(Forms.at(0, 0.898, d * 0.5 + 0.03), Vector3(w - 0.3, 0.02, d - 0.2), "steel")
	for side: float in [-1.0, 1.0]:
		for k: int in 6:
			n.plain(Transform3D(Basis.from_euler(Vector3(n.rng.randf() * 3.0, n.rng.randf() * 3.0, 0)), Vector3(side * w * 0.24 + n.rng.randf_range(-0.12, 0.12), 0.26, d - 0.17 + n.rng.randf_range(-0.05, 0.05))), Vector3(0.09, 0.07, 0.08), "ember")
	pot(n, Vector3(-w * 0.24, 0.908, d * 0.5 + 0.06), 1.0, "copper")
	pot(n, Vector3(w * 0.12, 0.908, d * 0.5 - 0.06), 0.75, "steel")
	pan(n, Forms.at(w * 0.33, 0.915, d * 0.5 + 0.1, 0.7), 0.13, "steel")
	# The hood: plaster, tapering, on an oak shelf edged with copper.
	n.wood(0, 1.72, d * 0.5 + 0.03, Vector3(w + 0.16, 0.1, d + 0.12), 0.0, 0.018)
	n.plain(Forms.at(0, 1.665, d + 0.085), Vector3(w + 0.14, 0.025, 0.02), "copper")
	Forms.frustum(n.skin("plaster"), Forms.at(0, 0, d * 0.5), Vector2(w * 0.5 + 0.04, d * 0.5), Vector2(w * 0.26, d * 0.36), 1.77, h, Pen.KitSkin.MASONRY, 0.6)
	for k: int in 4:
		var x: float = lerpf(-w * 0.5 + 0.12, w * 0.5 - 0.12, (float(k) + 0.5) / 4.0)
		n.soft("steel").rod(Vector3(x, 1.67, d + 0.1), Vector3(x, 1.6, d + 0.1), 0.005, 0.005, 4, Color.WHITE)
		var r: float = 0.075 + 0.018 * float(k)
		pan(n, Transform3D(Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT), Vector3(x, 1.4 - r, d + 0.1)), r, "copper") # by its handle, its bottom to the room
	for k: int in 4:
		var x: float = lerpf(-w * 0.45, w * 0.45, (float(k) + 0.5) / 4.0)
		if k % 2 == 0:
			Bed.jug(n, Vector3(x, 1.77, d + 0.02), 0.7, n.paint)
		else:
			n.turn("flesh", Vector3(x, 1.77, d + 0.02), PackedVector2Array([Vector2(0.05, 0), Vector2(0.06, 0.02), Vector2(0.06, 0.12), Vector2(0.045, 0.14), Vector2(0, 0.15)]), 12, Pen.GLAZE)
	n.lights.append({"at": [0.0, 0.42, d + 0.1], "energy": Forms.f(p, "energy", 1.7), "range": 5.6, "flame": 0.0, "flicker": 0.3, "day": 0.9, "cull": 30.0})
	n.body(0, 0, d * 0.5, w, 0.9, d)
	n.body(0, 1.7, d * 0.5, w, h - 1.7, d * 0.8)


static func pot(n: Pen, at: Vector3, by: float, mat: String) -> void:
	n.turn(mat, at, PackedVector2Array([Vector2(0.1, 0) * by, Vector2(0.15, 0.03) * by, Vector2(0.16, 0.13) * by, Vector2(0.15, 0.18) * by, Vector2(0.165, 0.19) * by, Vector2(0.14, 0.215) * by, Vector2(0.03, 0.24) * by, Vector2(0.012, 0.25) * by, Vector2(0.022, 0.275) * by, Vector2(0, 0.285) * by]), 18, Color.WHITE)
	for side: float in [-1.0, 1.0]:
		n.soft(mat).tube(PackedVector3Array([at + Vector3(side * 0.155, 0.13, -0.04) * by, at + Vector3(side * 0.2, 0.14, 0) * by, at + Vector3(side * 0.155, 0.13, 0.04) * by]), PackedVector2Array([Vector2.ONE * 0.008, Vector2.ONE * 0.008, Vector2.ONE * 0.008]), 5, Color.WHITE)


## A long-handled pan, its handle along +X.
static func pan(n: Pen, x: Transform3D, r: float, mat: String) -> void:
	n.place_on(func() -> void:
		n.turn(mat, Vector3.ZERO, PackedVector2Array([Vector2(r * 0.8, 0), Vector2(r, 0.045), Vector2(r * 0.96, 0.045), Vector2(r * 0.76, 0.006), Vector2(0, 0.005)]), 16, Color.WHITE)
		n.soft(mat).tube(PackedVector3Array([Vector3(r * 0.96, 0.035, 0), Vector3(r + 0.09, 0.05, 0), Vector3(r + 0.22, 0.055, 0)]), PackedVector2Array([Vector2(0.012, 0.005), Vector2(0.009, 0.005), Vector2(0.013, 0.005)]), 6, Color.WHITE), x)


## A scrubbed table with the cooking under way: bread on its board, a knife, a cabbage, carrots, leeks, eggs in a bowl.
static func worktable(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.6)
	var d: float = 0.75
	var top: float = 0.86
	for k: int in 4:
		n.wood(0, top - 0.03, d * ((float(k) + 0.5) / 4.0 - 0.5), Vector3(w, 0.06, d / 4.0 - 0.004), 0.12, 0.01)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			n.wood(sx * (w * 0.5 - 0.09), 0.4, sz * (d * 0.5 - 0.09), Vector3(0.09, 0.8, 0.09), 0.0, 0.016)
	n.wood(0, 0.22, 0, Vector3(w - 0.12, 0.035, d - 0.12), 0.0)
	Sit.loaf(n, Vector3(-w * 0.28, top, 0.12))
	n.wood(0.08, top + 0.012, 0.05, Vector3(0.36, 0.022, 0.24), 0.2, 0.006)
	n.soft("flesh").tube(PackedVector3Array([Vector3(0.0, top + 0.028, 0.13), Vector3(0.12, top + 0.028, 0.13), Vector3(0.19, top + 0.028, 0.14)]), PackedVector2Array([Vector2(0.018, 0.002), Vector2(0.017, 0.002), Vector2(0.002, 0.001)]), 6, Pen.STEEL * 3.0)
	n.soft("flesh").rod(Vector3(-0.1, top + 0.03, 0.13), Vector3(0.0, top + 0.03, 0.13), 0.012, 0.01, 7, Color(0.09, 0.05, 0.025))
	for k: int in 5: # carrots
		var at := Vector3(0.0 + 0.045 * float(k), top + 0.04, 0.0)
		n.soft("flesh").rod(at + Vector3(0, 0, 0.08), at + Vector3(0.02, 0, -0.07), 0.005, 0.017, 7, Color(0.38, 0.12, 0.018))
		for q: int in 3:
			n.soft("flesh").rod(at + Vector3(0.02, 0, -0.07), at + Vector3(0.0 + 0.02 * float(q), 0.015, -0.16), 0.004, 0.006, 4, Pen.LEAF * 1.5)
	cabbage(n, Vector3(w * 0.32, top + 0.085, -0.14), 0.095)
	cabbage(n, Vector3(w * 0.32 + 0.12, top + 0.075, 0.05), 0.08)
	n.turn("flesh", Vector3(-w * 0.1, top, -0.2), PackedVector2Array([Vector2(0.06, 0), Vector2(0.13, 0.08), Vector2(0.122, 0.082), Vector2(0.05, 0.02), Vector2(0, 0.02)]), 16, Pen.GLAZE)
	for k: int in 6:
		n.soft("flesh").ball(Vector3(-w * 0.1 + 0.05 * cos(float(k)), top + 0.06, -0.2 + 0.05 * sin(float(k))), Vector3(0.022, 0.028, 0.022), 8, 6, Color(0.4, 0.3, 0.2))
	pot(n, Vector3(-0.35, 0.238, 0), 1.1, "copper")
	Bed.jug(n, Vector3(0.1, 0.238, 0.05), 1.3, Pen.CLAY)
	crate(n, Vector3(0.45, 0.238, 0), Color(0.16, 0.10, 0.05))
	n.body(0, 0, 0, w, top, d)


static func cabbage(n: Pen, at: Vector3, r: float) -> void:
	n.soft("flesh").ball(at, Vector3(r * 0.86, r * 0.8, r * 0.86), 10, 7, Color(0.13, 0.19, 0.07))
	for k: int in 7:
		var g: float = float(k) * 2.4
		var way := Vector3(cos(g), 0, sin(g))
		var leaf := func(u: float, v: float) -> Vector3:
			var h: float = g + (u - 0.5) * 1.5
			var up: float = lerpf(-1.1, 0.75, v)
			return at + (Vector3(cos(h) * cos(up), sin(up), sin(h) * cos(up)) + way * 0.16 * v * v) * r * (1.0 + 0.04 * sin(u * 20.0))
		n.drape(5, 4, Vector2(r, r), leaf, func(u: float, v: float) -> Color: return Pen.flat(Color(0.10, 0.17, 0.055).lerp(Color(0.22, 0.28, 0.13), 0.7 if absf(u - 0.5) < 0.12 else 0.2 * v)))


static func crate(n: Pen, at: Vector3, col: Color) -> void:
	for side: float in [-1.0, 1.0]:
		n.dyed(Forms.at(at.x + side * 0.19, at.y + 0.09, at.z), Vector3(0.02, 0.18, 0.3), col, 0.004)
		n.dyed(Forms.at(at.x, at.y + 0.09, at.z + side * 0.15), Vector3(0.4, 0.18, 0.02), col * 1.1, 0.004)
	for k: int in 9:
		n.soft("flesh").ball(at + Vector3(-0.12 + 0.12 * float(k % 3), 0.13 + n.rng.randf() * 0.03, -0.09 + 0.09 * float(k / 3)), Vector3(0.05, 0.042, 0.045), 8, 5, Color(0.19, 0.12, 0.055) * n.rng.randf_range(0.8, 1.2))


## A stone trough on a bench with a tap barrel over it, plates drying in a rack and a bucket below.
static func sink(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.3)
	var s: Pen.KitSkin = n.skin("stone")
	for side: float in [-1.0, 1.0]:
		s.block(Forms.at(side * (w * 0.5 - 0.12), 0.32, 0.28), Vector3(0.2, 0.64, 0.46), 0.025, DRESSED, 0.5)
		s.block(Forms.at(side * w * 0.21 - w * 0.12 + side * 0.07, 0.75, 0.29), Vector3(0.07, 0.22, 0.52), 0.02, DRESSED, 0.62)
	s.block(Forms.at(-w * 0.12, 0.66, 0.29), Vector3(w * 0.56 + 0.12, 0.07, 0.56), 0.015, DRESSED, 0.58)
	for z: float in [0.05, 0.54]:
		s.block(Forms.at(-w * 0.12, 0.75, z), Vector3(w * 0.56 + 0.06, 0.22, 0.06), 0.02, DRESSED, 0.64)
	n.plain(Forms.at(-w * 0.12, 0.79, 0.29), Vector3(w * 0.5, 0.01, 0.44), "water", 0.002)
	n.wood(w * 0.34, 0.83, 0.29, Vector3(w * 0.34, 0.045, 0.52), 0.12, 0.01)
	for k: int in 5:
		n.soft("flesh").rod(Vector3(w * 0.23 + 0.06 * float(k), 0.97, 0.3), Vector3(w * 0.23 + 0.06 * float(k) + 0.012, 0.972, 0.3), 0.11, 0.12, 16, Pen.GLAZE if k % 2 == 0 else n.paint)
	n.turn("copper", Vector3(-w * 0.32, 0.0, 0.72), PackedVector2Array([Vector2(0.11, 0), Vector2(0.15, 0.26), Vector2(0.142, 0.26), Vector2(0.1, 0.03), Vector2(0, 0.03)]), 16, Color.WHITE)
	n.wood(0, 1.34, 0.12, Vector3(w, 0.035, 0.24), 0.05)
	n.turn("copper", Vector3(-w * 0.12, 1.358, 0.13), PackedVector2Array([Vector2(0.11, 0), Vector2(0.12, 0.02), Vector2(0.12, 0.24), Vector2(0.07, 0.29), Vector2(0.02, 0.3), Vector2(0, 0.32)]), 16, Color.WHITE)
	n.soft("brass").rod(Vector3(-w * 0.12, 1.4, 0.24), Vector3(-w * 0.12, 1.37, 0.32), 0.012, 0.012, 7, Color.WHITE)
	Bed.jug(n, Vector3(w * 0.2, 1.358, 0.13), 0.8, n.paint)
	n.hanging(Forms.at(w * 0.42, 1.3, 0.24), 0.26, 0.42, n.linen, n.a, 1.6)
	n.body(0, 0, 0.29, w, 0.86, 0.58)


## Larder shelves: cheeses, jars, a ham, loaves, sacks below.
static func larder(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.3)
	var h: float = 1.95
	var d: float = 0.42
	for side: float in [-1.0, 1.0]:
		for z: float in [0.03, d - 0.03]:
			n.wood(side * (w * 0.5 - 0.025), h * 0.5, z, Vector3(0.05, h, 0.05), 0.0, 0.01)
	for r: int in 4:
		var y: float = 0.52 + 0.44 * float(r)
		n.wood(0, y, d * 0.5, Vector3(w, 0.03, d), 0.05)
		var x: float = -w * 0.5 + 0.17
		while x < w * 0.5 - 0.1:
			var at := Vector3(x, y + 0.015, d * 0.52)
			match n.rng.randi() % 5:
				0:
					n.turn("flesh", at, PackedVector2Array([Vector2(0.105, 0), Vector2(0.115, 0.03), Vector2(0.115, 0.075), Vector2(0.105, 0.1), Vector2(0, 0.1)]), 16, Color(0.36, 0.22, 0.05))
				1:
					n.soft("flesh").ball(at + Vector3(0, 0.055, 0), Vector3(0.1, 0.055, 0.075), 11, 6, Pen.CRUST)
				2:
					n.turn("flesh", at, PackedVector2Array([Vector2(0.06, 0), Vector2(0.075, 0.03), Vector2(0.07, 0.17), Vector2(0.05, 0.19)]), 12, Pen.CLAY)
					n.turn("wicker", at + Vector3(0, 0.185, 0), PackedVector2Array([Vector2(0.075, 0), Vector2(0.055, 0.02), Vector2(0, 0.024)]), 12, n.linen)
				3:
					Bed.jug(n, at, 0.95, [n.paint, Pen.GLAZE, Pen.CLAY][n.rng.randi() % 3])
				_:
					Sit.apples(n, at)
			x += n.rng.randf_range(0.24, 0.3)
	for side: float in [-1.0, 1.0]:
		crate(n, Vector3(side * w * 0.24, 0.0, d * 0.5), Color(0.17, 0.11, 0.055))
	n.body(0, 0, d * 0.5, w, h, d)


## Herbs, garlic and onions drying from a pole under a beam at y = 0.
static func herbs(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.3)
	n.soft("flesh").rod(Vector3(-w * 0.5, -0.08, 0), Vector3(w * 0.5, -0.08, 0), 0.014, 0.014, 7, Color(0.14, 0.09, 0.05))
	for side: float in [-1.0, 1.0]:
		n.soft("flesh").rod(Vector3(side * w * 0.44, -0.08, 0), Vector3(side * w * 0.44, 0.02, 0), 0.005, 0.005, 4, Pen.TWINE)
	var many: int = roundi(w / 0.19)
	for k: int in many:
		var at := Vector3(lerpf(-w * 0.44, w * 0.44, float(k) / float(many - 1)), -0.08, 0)
		if k % 4 == 2:
			for i: int in 8:
				var g: float = float(i) * 2.4
				n.soft("flesh").ball(at + Vector3(cos(g) * 0.026, -0.06 - 0.035 * float(i), sin(g) * 0.026), Vector3(0.029, 0.026, 0.029), 7, 5, Color(0.2, 0.11, 0.04) if k % 8 == 2 else Color(0.36, 0.33, 0.27))
			continue
		var leaf: Color = [Color(0.055, 0.09, 0.03), Color(0.13, 0.09, 0.17), Color(0.1, 0.1, 0.045)][k % 3]
		n.soft("flesh").rod(at, at + Vector3(0, -0.07, 0), 0.013, 0.016, 6, Pen.TWINE)
		for i: int in 9:
			var g: float = float(i) * 2.4
			var tip: Vector3 = at + Vector3(cos(g) * 0.06, -n.rng.randf_range(0.24, 0.36), sin(g) * 0.06)
			n.soft("flesh").tube(PackedVector3Array([at + Vector3(0, -0.06, 0), at.lerp(tip, 0.6), tip]), PackedVector2Array([Vector2(0.004, 0.004), Vector2(0.014, 0.01), Vector2(0.004, 0.003)]), 5, leaf * n.rng.randf_range(0.8, 1.4))


## A great wheel for spinning, a hank of wool on its distaff and a basket of the household's yarns.
static func spinning_wheel(n: Pen, _p: Dictionary) -> void:
	n.wood_at(Transform3D(Basis(Vector3.BACK, 0.1), Vector3(0, 0.4, 0)), Vector3(0.95, 0.06, 0.16), 0.0, 0.014)
	for at: Vector2 in [Vector2(-0.38, 0.1), Vector2(-0.38, -0.1), Vector2(0.38, 0.0)]:
		n.wood(at.x, 0.2, at.y, Vector3(0.04, 0.42, 0.04), 0.0, 0.01)
	var hub := Vector3(0.2, 0.82, 0.0)
	for z: float in [-0.07, 0.07]:
		n.wood(hub.x, 0.63, z, Vector3(0.05, 0.46, 0.03), 0.04, 0.01)
	var path := PackedVector3Array()
	var girth := PackedVector2Array()
	for k: int in 25:
		var g: float = TAU * float(k) / 24.0
		path.append(hub + Vector3(cos(g), sin(g), 0) * 0.36)
		girth.append(Vector2(0.03, 0.016))
	n.soft("paint").tube(path, girth, 6, Color(0.16, 0.095, 0.045))
	for k: int in 10:
		var g: float = TAU * float(k) / 10.0
		n.soft("paint").rod(hub, hub + Vector3(cos(g), sin(g), 0) * 0.35, 0.011, 0.008, 6, Color(0.14, 0.08, 0.04))
	n.soft("paint").rod(hub - Vector3(0, 0, 0.09), hub + Vector3(0, 0, 0.09), 0.03, 0.03, 9, Color(0.1, 0.06, 0.03))
	n.soft("paint").rod(Vector3(-0.36, 0.38, 0), Vector3(-0.36, 1.12, 0), 0.013, 0.009, 7, Color(0.14, 0.08, 0.04))
	n.soft("wicker").ball(Vector3(-0.36, 1.02, 0), Vector3(0.075, 0.15, 0.075), 10, 8, n.linen * 1.1)
	n.soft("cloth").rod(Vector3(-0.33, 0.95, 0), Vector3(-0.18, 0.62, 0), 0.002, 0.002, 4, Pen.flat(n.linen))
	n.soft("paint").rod(Vector3(-0.26, 0.62, 0), Vector3(-0.1, 0.62, 0), 0.028, 0.028, 9, n.a)
	n.place_on(yarn.bind(n, {}), Forms.at(-0.1, 0, 0.44))
	n.body(0, 0, 0, 0.9, 1.1, 0.24)


static func yarn(n: Pen, _p: Dictionary) -> void:
	n.turn("wicker", Vector3.ZERO, PackedVector2Array([Vector2(0.13, 0), Vector2(0.18, 0.13), Vector2(0.19, 0.15), Vector2(0.17, 0.15), Vector2(0.12, 0.03), Vector2(0, 0.03)]), 16, Color(0.19, 0.125, 0.055))
	for k: int in 6:
		var g: float = TAU * float(k) / 5.0
		n.soft("wicker").ball(Vector3(cos(g) * 0.085 * float(k != 5), 0.14 + 0.05 * float(k == 5), sin(g) * 0.085 * float(k != 5)), Vector3.ONE * 0.058, 9, 7, [n.a, n.linen, n.c, n.paint, n.a * 0.6, n.linen * 0.8][k])


## An upright loom, the web half done.
static func loom(n: Pen, _p: Dictionary) -> void:
	var w: float = 1.35
	for side: float in [-1.0, 1.0]:
		n.wood(side * w * 0.5, 0.95, 0.12, Vector3(0.09, 1.9, 0.09), 0.0, 0.016)
		n.wood(side * w * 0.5, 0.04, 0.3, Vector3(0.1, 0.08, 0.66), -0.04, 0.016)
		n.wood_at(Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(side * w * 0.5, 0.3, 0.36)), Vector3(0.05, 0.6, 0.05), 0.0)
	for y: float in [1.82, 0.42]:
		n.soft("paint").rod(Vector3(-w * 0.56, y, 0.13), Vector3(w * 0.56, y, 0.13), 0.045, 0.045, 10, Color(0.15, 0.09, 0.045))
	n.wood(0, 1.2, 0.2, Vector3(w + 0.06, 0.04, 0.04), 0.08)
	for k: int in 44:
		var x: float = lerpf(-w * 0.42, w * 0.42, float(k) / 43.0)
		n.soft("cloth").rod(Vector3(x, 1.8, 0.17), Vector3(x, 1.02, 0.19), 0.0018, 0.0018, 3, Pen.flat(n.linen))
	var web := func(u: float, v: float) -> Vector3: return Vector3((u - 0.5) * w * 0.86, 1.03 - v * 0.6, 0.19 - 0.01 * v)
	n.drape(28, 24, Vector2(w * 0.86, 0.6), web, func(u: float, v: float) -> Color:
		var zig: float = absf(fmod(u * 7.0, 1.0) - 0.5) * 0.22
		var band: int = int((v + zig) * 9.0) % 4
		return Pen.flat([n.a, n.linen, n.c, n.linen * 0.7][band]))
	n.body(0, 0, 0.2, w + 0.1, 1.9, 0.4)


## Pegs by the door: a cloak, a hat, a bag; boots under them.
static func pegs(n: Pen, _p: Dictionary) -> void:
	n.wood(0, 1.72, 0.02, Vector3(1.1, 0.11, 0.035), 0.05, 0.012)
	for k: int in 4:
		n.soft("paint").rod(Vector3(-0.42 + 0.28 * float(k), 1.72, 0.03), Vector3(-0.42 + 0.28 * float(k), 1.75, 0.11), 0.013, 0.016, 7, Color(0.14, 0.085, 0.04))
	n.hanging(Forms.at(-0.36, 1.74, 0.1), 0.42, 1.15, n.a * 0.8, n.c, 3.0, 1.12)
	n.hanging(Forms.at(0.14, 1.74, 0.1), 0.34, 0.8, n.c * 0.8, n.linen, 2.5, 1.1)
	n.turn("wicker", Vector3(0.42, 1.55, 0.09), PackedVector2Array([Vector2(0.17, 0), Vector2(0.09, 0.02), Vector2(0.08, 0.1), Vector2(0, 0.13)]), 16, Color(0.24, 0.17, 0.075))
	for k: int in 4:
		n.soft("flesh").ball(Vector3(-0.3 + 0.12 * float(k) + (0.1 if k > 1 else 0.0), 0.04, 0.2), Vector3(0.042, 0.04, 0.12), 8, 5, Color(0.06, 0.032, 0.018))
		n.soft("flesh").rod(Vector3(-0.3 + 0.12 * float(k) + (0.1 if k > 1 else 0.0), 0.03, 0.13), Vector3(-0.3 + 0.12 * float(k) + (0.1 if k > 1 else 0.0), 0.3, 0.12), 0.046, 0.055, 9, Color(0.065, 0.035, 0.02), Color(0.012, 0.01, 0.01))


## A line between two posts in the yard with the week's washing on it; it moves in the wind.
static func washing_line(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 4.0)
	for side: float in [-1.0, 1.0]:
		n.wood(side * w * 0.5, 0.2, 0, Vector3(0.09, 3.6, 0.09), 0.0, 0.016)
	n.soft("flesh").tube(PackedVector3Array([Vector3(-w * 0.5, 1.95, 0), Vector3(0, 1.84, 0), Vector3(w * 0.5, 1.95, 0)]), PackedVector2Array([Vector2.ONE * 0.007, Vector2.ONE * 0.007, Vector2.ONE * 0.007]), 5, Pen.TWINE)
	var x: float = -w * 0.5 + 0.5
	var k: int = 0
	while x < w * 0.5 - 0.3:
		var wide: float = [0.62, 0.4, 0.5, 0.36][k % 4]
		var long: float = [0.95, 0.62, 0.8, 0.5][k % 4]
		var col: Color = [n.linen * 1.1, n.a, Color(0.38, 0.35, 0.29), n.c][k % 4]
		var y: float = 1.95 - 0.11 * (1.0 - pow(absf(x) / (w * 0.5), 2.0))
		var mid: float = x + wide * 0.5
		var lie := func(u: float, v: float) -> Vector3: return Vector3(mid + (u - 0.5) * wide, y - v * long, 0.03 * sin(u * 9.0) * v)
		n.drape(10, 9, Vector2(wide, long), lie, func(_u: float, v: float) -> Color: return Color(col.r, col.g, col.b, v * 0.7))
		x += wide + 0.16
		k += 1
	for side: float in [-1.0, 1.0]:
		n.body(side * w * 0.5, -1.6, 0, 0.12, 3.6, 0.12)
