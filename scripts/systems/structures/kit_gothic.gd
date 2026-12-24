extends RefCounted
## The tall parts of a Gothic ruin (E-CASTLE): a great keep, drum towers and battlements, each ONE piece drawn into
## a few surfaces (kit_forms.gd says why). StructureBuilder.make_piece falls through to make(); a kind this file
## does not own goes on to kit_gothic_parts.gd and comes back {} if nobody knows it.
##
## Conventions are StructureKit's: origin at the base centre, +Y up. Angles in layouts are degrees in the piece's
## own frame, 0 along +X and 90 along +Z. Every piece records collision: a tower can be walked into, and
## tests/test_structures.gd wants a body on every castle piece.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Parts := preload("res://scripts/systems/structures/kit_gothic_parts.gd")
const Hollow := preload("res://scripts/systems/structures/kit_keep.gd")
const Rooms := preload("res://scripts/systems/structures/kit_keep_rooms.gd")
const Rubble := preload("res://scripts/systems/structures/kit_rubble.gd")
const Tower := preload("res://scripts/systems/structures/kit_tower.gd")
const DRESSED := KitSkin.DRESSED
const I := Transform3D.IDENTITY


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	var mat: String = str(p.get("mat", "castle_wall"))
	var seed: int = int(p.get("seed", 1))
	match kind:
		"keep":
			return keep(Forms.f(p, "w", 15.0), Forms.f(p, "h", 36.0), deg_to_rad(Forms.f(p, "burst", 60.0)),
					Forms.f(p, "lit", 0.3), seed, mat, name, Forms.f(p, "door", 0.0))
		"drum":
			return drum(Forms.f(p, "radius", 2.4), Forms.f(p, "h", 9.0), str(p.get("top", "crenel")), Forms.f(p, "roof", 5.0),
					deg_to_rad(Forms.f(p, "burst", 0.0)), int(p.get("lit", 1)), bool(p.get("batter", false)), seed, mat, name)
		"battlement":
			return battlement(Forms.f(p, "w", 10.0), Forms.f(p, "t", 1.3), Forms.f(p, "out", 0.0), Forms.f(p, "ruin", 0.15),
					seed, mat, name)
		"coals":
			return Rubble.coals(Forms.f(p, "radius", 1.2), int(p.get("count", 90)), seed, name)
		"tower_dress":
			return Tower.dress(p, seed, mat, name)
	var inner: Dictionary = Rooms.make(kind, p, name)
	return inner if not inner.is_empty() else Parts.make(kind, p, name)


static func _sq(a: float) -> Vector2:
	return Vector2(a, a)


## A projecting course round a square shaft: a slope out, a face, a slope back in.
static func _band(s: KitSkin, x: Transform3D, a: float, out: float, y: float, tall: float) -> void:
	Forms.frustum(s, x, _sq(a), _sq(a + out), y - out * 0.6, y, DRESSED, 0.42)
	Forms.frustum(s, x, _sq(a + out), _sq(a + out), y, y + tall, DRESSED, 0.6)
	Forms.frustum(s, x, _sq(a + out), _sq(a), y + tall, y + tall + out * 0.7, DRESSED, 0.68)


## The great tower: three solid stages stepping in, clasping buttresses that step in with them, a pilaster on every
## face, and above them a hollow crown `h` high whose corner toward `burst` has come down. Four corner turrets of
## four heights: the one over the fall is a stump, the one opposite keeps its slate cone. With a `door` metres wide it
## is hollow (kit_keep.gd): a porch on its +Z face, rooms for another layout to furnish, a roof to stand on.
static func keep(w: float, h: float, burst: float, lit: float, seed: int, mat: String, name: String, door: float = 0.0) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("keep%s%d" % [name, seed])
	var dark: KitSkin = Forms.skin("keepd")
	var glow: KitSkin = Forms.skin("keepg")
	var roof: KitSkin = Forms.skin("keepr")
	var iron: KitSkin = Forms.skin("keepi")
	s.top_y = h
	var rng: RandomNumberGenerator = s.rng
	var half: float = w * 0.5
	var y1: float = h * 0.28
	var y2: float = h * 0.57
	var y3: float = h * 0.79
	if door > 0.0:
		Hollow.lower_stage(s, half, y1)
		Hollow.porch(s, door)
		Hollow.roof(s, half, y3)
		Hollow.shell(b, half, y1, y3, door)
	else:
		Forms.frustum(s, I, _sq(half + 1.1), _sq(half + 0.5), 0.0, 2.8)
		Forms.frustum(s, I, _sq(half + 0.5), _sq(half + 0.5), 2.8, y1)
		Forms.cap(s, I, _sq(half), y3, KitSkin.MASONRY, 0.25)
		b.add_box(Forms.at(0.0, y1 * 0.5, 0.0), Vector3(w + 1.6, y1, w + 1.6))
		b.add_box(Forms.at(0.0, (y1 + y3) * 0.5, 0.0), Vector3(w + 0.4, y3 - y1, w + 0.4))
		b.add_box(Forms.at(0.0, (y3 + h) * 0.5, 0.0), Vector3(w, h - y3, w))
	Forms.frustum(s, I, _sq(half + 0.5), _sq(half + 0.2), y1, y1 + 0.5, DRESSED, 0.66)
	Forms.frustum(s, I, _sq(half + 0.2), _sq(half + 0.2), y1 + 0.5, y2)
	Forms.frustum(s, I, _sq(half + 0.2), _sq(half), y2, y2 + 0.4, DRESSED, 0.66)
	Forms.frustum(s, I, _sq(half), _sq(half), y2 + 0.4, y3)
	_band(s, I, half + 0.5, 0.14, y1 - 0.5, 0.3)
	_band(s, I, half + 0.2, 0.12, y2 - 0.45, 0.28)
	_band(s, I, half, 0.12, y3 - 0.2, 0.26)
	var tile: float = StructureMaterials.surface_tile(mat)
	var fallen: Vector3 = Vector3(cos(burst), 0.0, sin(burst)) * half * 1.3
	var order: Array[float] = [h + 5.5, h + 2.6, h + 4.2, h + 1.2]
	for k: int in 4:
		var a: float = PI * 0.25 + PI * 0.5 * float(k)
		var c := Transform3D(Basis.IDENTITY, Vector3(signf(cos(a)) * half, 0.0, signf(sin(a)) * half))
		var stages: Array[Array] = [[2.3, 1.9, 0.0, 2.8], [1.9, 1.9, 2.8, y1], [1.9, 1.5, y1, y1 + 0.7], [1.5, 1.5, y1 + 0.7, y2],
				[1.5, 1.15, y2, y2 + 0.6], [1.15, 1.15, y2 + 0.6, y3 - 0.3]]
		for i: int in stages.size():
			var g: Array = stages[i]
			var cut: bool = i == 2 or i == 4 # the weathering between two stages
			if door > 0.0:
				Hollow.corner(s, k, half, g, DRESSED if cut else KitSkin.MASONRY, 0.66 if cut else 0.5)
			else:
				Forms.frustum(s, c, _sq(g[0]), _sq(g[1]), g[2], g[3], DRESSED if cut else KitSkin.MASONRY, 0.66 if cut else 0.5)
		if door > 0.0:
			Hollow.corner_body(b, k, half, y1)
		else:
			b.add_box(c * Forms.at(0.0, y1 * 0.5, 0.0), Vector3(3.8, y1, 3.8))
		# Turrets take their heights in order of how far they stand from the fall: nearest is the stump.
		var rank: int = 0
		for j: int in 4:
			var o: float = PI * 0.25 + PI * 0.5 * float(j)
			if Vector3(signf(cos(o)) * half, 0.0, signf(sin(o)) * half).distance_to(fallen) > c.origin.distance_to(fallen) + 0.01:
				rank += 1
		var stump: bool = rank == 3
		var top: float = y3 + 2.2 if stump else order[rank]
		var tr: float = 1.6
		var prof := PackedVector2Array([Vector2(1.2, y3 - 0.9), Vector2(tr, y3 + 0.2), Vector2(tr, top - 1.0)])
		if not stump:
			prof.append_array(PackedVector2Array([Vector2(tr + 0.28, top - 0.6), Vector2(tr + 0.28, top)]))
		Forms.Round.lathe(s, c, prof, 12, KitSkin.MASONRY_UV, tile)
		if door > 0.0:
			var drum_body := CylinderShape3D.new()
			drum_body.radius = tr
			drum_body.height = top - y3 + 0.9
			b.shapes.append({"shape": drum_body, "transform": c * Forms.at(0.0, (top + y3 - 0.9) * 0.5, 0.0)})
		if stump:
			for i: int in 7:
				var q: float = rng.randf() * TAU
				Forms.cbox(s, c * Forms.at(cos(q) * tr * 0.7, top - 1.0 + rng.randf_range(0.1, 0.5), sin(q) * tr * 0.7, q),
						Vector3(rng.randf_range(0.5, 0.9), rng.randf_range(0.5, 1.3), 0.5))
		elif rank == 0:
			Forms.Round.lathe(roof, c, PackedVector2Array([Vector2(tr + 0.8, top - 0.12), Vector2(tr + 0.42, top + 0.3),
					Vector2(tr * 0.5, top + 2.8), Vector2(0.05, top + 5.6)]), 12, KitSkin.MASONRY_UV, 3.4)
			Forms.cbox(iron, c * Forms.at(0.0, top + 6.1, 0.0), Vector3(0.07, 1.3, 0.07))
			Forms.window(s, glow, c * Forms.at(cos(a) * tr, top - 3.4, sin(a) * tr, -a + PI * 0.5), 0.5, 1.4)
		else:
			_merlons(s, c, tr + 0.28, top, 6, rng, 0.2)
	for f: int in 4:
		var turn := Transform3D(Basis(Vector3.UP, PI * 0.5 * float(f)), Vector3.ZERO)
		var foot: float = Hollow.PORCH_H + 0.2 if door > 0.0 and f == 0 else 0.0 # the front one is carried on the porch
		Forms.cbox(s, turn * Forms.at(0.0, (foot + y2 - 1.2) * 0.5, half + 0.7), Vector3(2.2, y2 - 1.2 - foot, 1.0))
		Forms.frustum(s, turn * Forms.at(0.0, 0.0, half + 0.7), Vector2(1.1, 0.5), Vector2(1.1, 0.0), y2 - 1.2, y2 - 0.2, DRESSED, 0.66)
		_crown(s, turn, w, y3, h, fallen, rng, b if door > 0.0 else null)
		if door > 0.0 and (f == 0 or f == 3): # the hall's own windows
			for side: float in [-1.0, 1.0]:
				Forms.window(s, dark, turn * Forms.at(side * 2.1, 6.3, half + 0.5), 1.0, 3.2)
		for side: float in [-1.0, 1.0]:
			Forms.window(s, glow if rng.randf() < lit else dark, turn * Forms.at(side * w * 0.26, lerpf(y1, y2, 0.42), half + 0.2), 0.9, 2.7)
		Forms.window(s, glow if rng.randf() < lit else dark, turn * Forms.at(0.0, lerpf(y2, y3, 0.25), half), 1.2, 3.2)
		Forms.window(s, dark, turn * Forms.at(w * 0.27, y1 * 0.55, half + 0.5), 0.34, 1.7)
		for _i: int in roundi(w * 2.2):
			var x: float = rng.randf_range(1.6, half - 2.2) * (1.0 if rng.randf() < 0.5 else -1.0)
			var y: float = rng.randf_range(3.2, y2 - 1.0)
			s.stone(turn.basis, turn * Vector3(x, y, half + (0.5 if y < y1 else 0.2) - 0.06 + rng.randf_range(0.008, 0.03)),
					Vector3(rng.randf_range(0.4, 0.8), rng.randf_range(0.16, 0.26), 0.16), rng.randf_range(0.12, 0.42))
	return Forms.piece("keep", b, [[s, mat], [roof, "roof"], [dark, "pane"], [glow, "glow"], [iron, "iron"]])


## One face of the hollow crown: a wall with two tall empty windows, torn down toward `fallen`, a corbel table and
## merlons wherever it still stands to its full height.
static func _crown(s: KitSkin, turn: Transform3D, w: float, y3: float, h: float, fallen: Vector3, rng: RandomNumberGenerator,
		b: StructureMeshBuilder = null) -> void:
	var half: float = w * 0.5
	var n: int = roundi(w / 0.5)
	var sw: float = w / float(n)
	var tops := PackedFloat32Array()
	for i: int in n:
		var x: float = -half + sw * (float(i) + 0.5)
		var bite: float = smoothstep(w * 0.95, w * 0.2, (turn * Vector3(x, 0.0, half)).distance_to(fallen))
		tops.append(h if bite < 0.08 else lerpf(h, y3 + 0.7, bite) + rng.randf_range(-0.5, 0.5))
	if b != null:
		Hollow.parapet(b, turn, w, y3, tops)
	var tall: float = h - y3
	Forms.screen(s, turn * Forms.at(0.0, 0.0, half - 0.65), w, 1.3, y3, tops,
			[[-w * 0.24, y3 + tall * 0.44, 1.3, tall * 0.6, Forms.LANCET], [w * 0.24, y3 + tall * 0.44, 1.3, tall * 0.6, Forms.LANCET]])
	var run: int = -1
	for i: int in n + 1:
		var whole: bool = i < n and tops[i] >= h - 0.01
		if whole and run < 0:
			run = i
		if not whole and run >= 0:
			var x0: float = -half + sw * float(run)
			var x1: float = -half + sw * float(i)
			Forms.cbox(s, turn * Forms.at((x0 + x1) * 0.5, h - 2.0, half + 0.2), Vector3(x1 - x0, 0.5, 0.42), DRESSED, 0.6, true)
			Forms.cbox(s, turn * Forms.at((x0 + x1) * 0.5, h - 0.9, half + 0.25), Vector3(x1 - x0, 1.8, 0.5), KitSkin.MASONRY, 0.5, true)
			var x: float = x0 + 0.5
			while x < x1 - 0.3:
				s.stone(turn.basis, turn * Vector3(x, h - 2.45, half + 0.16), Vector3(0.3, 0.42, 0.36))
				x += 0.85
			run = -1
		if whole and i % 4 < 2:
			Forms.cbox(s, turn * Forms.at(-half + sw * (float(i) + 0.5), h + 0.55, half + 0.2), Vector3(sw, 1.1, 0.6))


## Merlons and the low wall between them round a circle of radius `r` at height `y`.
static func _merlons(s: KitSkin, x: Transform3D, r: float, y: float, teeth: int, rng: RandomNumberGenerator, ruin: float) -> void:
	for i: int in teeth * 2:
		var a: float = TAU * (float(i) + 0.5) / float(teeth * 2)
		var tall: float = 1.0 if i % 2 == 0 else 0.34
		if tall > 0.5 and rng.randf() < ruin:
			tall = rng.randf_range(0.3, 0.6)
		Forms.cbox(s, x * Forms.at(cos(a) * (r - 0.22), y + tall * 0.5 - 0.02, sin(a) * (r - 0.22), -a + PI * 0.5),
				Vector3(TAU * r / float(teeth * 2) * 1.04, tall, 0.44))


## A round tower or the upper stage of one. `top`: "crenel" (corbelled parapet), "cone" (slate roof `roof_h` high)
## or "burst" (the wall torn open toward `burst`, down to about half its height, charred joists across the gap).
static func drum(r: float, h: float, top: String, roof_h: float, burst: float, lit: int, batter: bool, seed: int,
		mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("drum%s%d" % [name, seed])
	var dark: KitSkin = Forms.skin("drumd")
	var glow: KitSkin = Forms.skin("drumg")
	var roof: KitSkin = Forms.skin("drumr")
	var wood: KitSkin = Forms.skin("drumw%d" % seed)
	wood.units_far = true
	s.top_y = h
	var rng: RandomNumberGenerator = s.rng
	var tile: float = StructureMaterials.surface_tile(mat)
	var sides: int = 20
	var low: float = h * 0.5
	var p := PackedVector2Array([Vector2(r * 1.1 if batter else r, 0.0)])
	if batter:
		p.append(Vector2(r, minf(2.6, h * 0.3)))
	if top == "burst":
		p.append(Vector2(r, low))
	else:
		p.append_array(PackedVector2Array([Vector2(r, h - 1.3), Vector2(r + 0.3, h - 0.85), Vector2(r + 0.3, h)]))
	Forms.Round.lathe(s, I, p, sides, KitSkin.MASONRY_UV, tile)
	if top == "crenel":
		_merlons(s, I, r + 0.3, h, maxi(6, roundi(TAU * (r + 0.3) / 2.0)), rng, 0.25)
	elif top == "cone":
		Forms.Round.lathe(roof, I, PackedVector2Array([Vector2(r + 0.95, h - 0.15), Vector2(r + 0.5, h + 0.35),
				Vector2(r * 0.5, h + roof_h * 0.5), Vector2(0.05, h + roof_h)]), 16, KitSkin.MASONRY_UV, 3.4)
		Forms.cbox(dark, Forms.at(0.0, h + roof_h + 0.6, 0.0), Vector3(0.08, 1.4, 0.08))
	elif top == "burst":
		var ri: float = r - 0.65
		var was: float = -1.0
		for k: int in sides + 1:
			var a0: float = TAU * float(k) / float(sides)
			var a1: float = TAU * float(k + 1) / float(sides)
			var bite: float = pow(maxf(0.0, cos((a0 + a1) * 0.5 - burst) * 0.5 + 0.5), 1.4)
			var t: float = clampf(lerpf(h, low + 0.4, bite) + rng.randf_range(-0.5, 0.5), low + 0.3, h)
			var o0 := Vector3(cos(a0) * r, 0.0, sin(a0) * r)
			var o1 := Vector3(cos(a1) * r, 0.0, sin(a1) * r)
			var i0 := Vector3(cos(a0) * ri, 0.0, sin(a0) * ri)
			var i1 := Vector3(cos(a1) * ri, 0.0, sin(a1) * ri)
			var up := Vector3(0.0, t, 0.0)
			var dn := Vector3(0.0, low, 0.0)
			if was >= 0.0:
				var hi: Vector3 = Vector3(0.0, maxf(was, t), 0.0)
				var lo: Vector3 = Vector3(0.0, minf(was, t), 0.0)
				s.quad(o0 + lo, i0 + lo, i0 + hi, o0 + hi)
				s.quad(i0 + lo, o0 + lo, o0 + hi, i0 + hi)
			was = t
			if k == sides:
				break
			s.quad(o0 + dn, o0 + up, o1 + up, o1 + dn)
			s.quad(i0 + dn, i1 + dn, i1 + up, i0 + up, KitSkin.MASONRY, 0.3)
			s.quad(o0 + up, i0 + up, i1 + up, o1 + up, DRESSED, 0.6)
		for k: int in 3:
			var q: float = burst + rng.randf_range(-0.9, 0.9)
			wood.beam(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.2), -q, 0.0)), Vector3(cos(q) * r * 0.25, low + 0.5 + float(k) * 0.7, sin(q) * r * 0.25)),
					Vector3(r * rng.randf_range(1.5, 2.1), 0.2, 0.24), 0.015)
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h
	b.shapes.append({"shape": cyl, "transform": Forms.at(0.0, h * 0.5, 0.0)})
	for k: int in lit + 2:
		var a: float = rng.randf() * TAU if top != "burst" else burst + PI + rng.randf_range(-1.0, 1.0)
		var y: float = h * rng.randf_range(0.42, 0.7) if top != "burst" else low * rng.randf_range(0.5, 0.8)
		Forms.window(s, glow if k < lit else dark, Forms.at(cos(a) * r, y, sin(a) * r, -a + PI * 0.5), 0.5, 1.5)
	return Forms.piece("drum", b, [[s, mat], [roof, "roof"], [dark, "pane"], [glow, "glow"], [wood, "char"]])


## The parapet of a curtain wall `t` thick, standing on its outer (+Z) edge: a low wall, merlons every 1.9 m with a
## share of them broken, and with `out` a corbel table that carries it out past the face.
static func battlement(w: float, t: float, out: float, ruin: float, seed: int, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("battlement%s%d" % [name, seed])
	s.top_y = 2.0
	var z: float = t * 0.5 - 0.27 + out
	var n: int = maxi(2, roundi(w / 1.9))
	var pitch: float = w / float(n)
	Forms.cbox(s, Forms.at(0.0, 0.42, z), Vector3(w, 0.84, 0.54), KitSkin.MASONRY, 0.5, out > 0.0)
	b.add_box(Forms.at(0.0, 0.42, z), Vector3(w, 0.84, 0.54))
	for i: int in n:
		var x: float = -w * 0.5 + pitch * (float(i) + 0.5)
		var tall: float = 0.95
		if s.rng.randf() < ruin:
			tall = s.rng.randf_range(0.0, 0.5)
		if tall > 0.1:
			Forms.cbox(s, Forms.at(x, 0.84 + tall * 0.5, z), Vector3(pitch * 0.56, tall, 0.54), KitSkin.MASONRY, s.rng.randf_range(0.42, 0.6))
		if tall > 0.9:
			s.stone(Basis.IDENTITY, Vector3(x, 0.84 + tall + 0.05, z), Vector3(pitch * 0.56 + 0.1, 0.13, 0.64), -1.0, 0.25)
		if out > 0.0:
			for side: float in [-0.25, 0.25]:
				Forms.cbox(s, Forms.at(x + side * pitch, -0.3, t * 0.5 + out * 0.5), Vector3(0.3, 0.6, out), DRESSED, 0.55, true)
	return Forms.piece("battlement", b, [[s, mat]])
