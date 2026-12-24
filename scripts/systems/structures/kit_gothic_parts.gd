extends RefCounted
## The lighter Gothic pieces (E-CASTLE): a chapel front with an empty rose, flying buttresses, timber hoardings,
## torn banners, single windows and what a siege left behind. Same contract as kit_gothic.gd, which forwards here;
## kinds this file does not own go on to kit_burial.gd.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Burial := preload("res://scripts/systems/structures/kit_burial.gd")
const DRESSED := KitSkin.DRESSED


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	var mat: String = str(p.get("mat", "blocks"))
	var seed: int = int(p.get("seed", 1))
	match kind:
		"rose_front":
			return rose_front(Forms.f(p, "w", 10.4), Forms.f(p, "eave", 8.0), Forms.f(p, "rise", 6.5), Forms.f(p, "t", 0.9),
					Forms.f(p, "rose", 2.1), Forms.f(p, "door", 0.0), seed, mat, name)
		"flyer":
			return flyer(Forms.f(p, "span", 4.0), Forms.f(p, "hi", 6.0), Forms.f(p, "lo", 3.6), Forms.f(p, "pier", 5.2),
					bool(p.get("broken", false)), seed, mat, name)
		"hoarding":
			return hoarding(Forms.f(p, "w", 8.0), Forms.f(p, "h", 2.3), Forms.f(p, "out", 1.3), Forms.f(p, "ruin", 0.3), seed, name)
		"banner":
			return banner(Forms.f(p, "w", 1.5), Forms.f(p, "h", 5.0), seed, name)
		"lancet":
			return lancet(Forms.f(p, "w", 0.7), Forms.f(p, "h", 2.0), bool(p.get("lit", true)), mat, name)
		"trebuchet":
			return trebuchet(Forms.f(p, "h", 4.6), seed, name)
		"dead_tree":
			return dead_tree(Forms.f(p, "h", 7.0), seed, name)
	return Burial.make(kind, p, name)


## A gable wall with an empty rose over three lancets, a buttress at either end, one shoulder of the gable gone.
## Stands on z = 0, faces +Z. `eave` is where the gable starts, `rise` how far it climbs above that. `door` metres
## wide, a doorway 3 m high is left open under the middle lancet.
static func rose_front(w: float, eave: float, rise: float, t: float, rose: float, door: float, seed: int, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("rose%s%d" % [name, seed])
	var rng: RandomNumberGenerator = s.rng
	var half: float = w * 0.5
	s.top_y = eave + rise
	var n: int = roundi(w / 0.1)
	var tops := PackedFloat32Array()
	for i: int in n:
		var x: float = -half + w * (float(i) + 0.5) / float(n)
		var y: float = eave + rise * (1.0 - absf(x) / half)
		if absf(x) > half - 0.9:
			y = eave + 2.4
		# The fall: everything right of a third of the way out is torn down to a ragged stair toward the eave.
		if x > half * 0.3:
			y = minf(y, eave + rise * 0.55 * (1.0 - (x - half * 0.3) / (half * 0.7)) + rng.randf_range(-0.3, 0.5))
			y = maxf(y, eave - 1.2 - rng.randf() * 0.8) if x > half - 0.9 else y
		tops.append(y)
	var rose_y: float = eave - rose * 0.15
	var holes: Array = [[0.0, rose_y, rose * 2.0, rose * 2.0, Forms.CIRCLE]]
	var sill: float = minf(2.6, eave * 0.3)
	var tall: float = rose_y - rose - 0.9 - sill
	for k: int in 3:
		var up: float = 1.4 if k == 1 and door > 0.0 else 0.0
		holes.append([(float(k) - 1.0) * w * 0.2, sill + up + (tall - up) * 0.5 - (0.0 if k == 1 else 0.25), 1.0, tall - up - (0.0 if k == 1 else 0.5), Forms.LANCET])
	if door > 0.0:
		holes.append([0.0, 1.5, door, 3.0, Forms.LANCET])
		for side: float in [-1.0, 1.0]:
			b.add_box(Forms.at(side * (half + door * 0.5) * 0.5, eave * 0.5, 0.0), Vector3(half - door * 0.5, eave, t))
		b.add_box(Forms.at(0.0, (eave + 3.0) * 0.5, 0.0), Vector3(door, eave - 3.0, t))
	else:
		b.add_box(Forms.at(0.0, eave * 0.5, 0.0), Vector3(w, eave, t))
	Forms.screen(s, Transform3D.IDENTITY, w, t, 0.0, tops, holes)
	# The rose: a rim of wedge stones on both faces, a hub, and what is left of the spokes. The lower five still
	# reach the hub and hold it up; the upper three are stubs on the rim.
	for face: float in [-1.0, 1.0]:
		Forms.ring(s, Forms.at(0.0, rose_y, face * (t * 0.5 - 0.06)), rose + 0.14, 26, Vector3(0.52, 0.4, 0.26))
	for k: int in 8:
		var a: float = TAU * float(k) / 8.0
		var whole: bool = sin(a) < 0.5
		var r0: float = 0.5 if whole else rose * rng.randf_range(0.55, 0.8)
		var spoke := Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a), sin(a), 0.0) * (r0 + rose) * 0.5 + Vector3(0.0, rose_y, 0.0))
		Forms.cbox(s, spoke, Vector3(rose - r0 + 0.1, 0.16, 0.22), DRESSED, 0.62, true)
	Forms.ring(s, Forms.at(0.0, rose_y, 0.0), 0.5, 8, Vector3(0.42, 0.2, 0.24))
	Forms.cbox(s, Forms.at(0.0, eave + 0.1, 0.0), Vector3(half * 1.3, 0.22, t + 0.24), DRESSED, 0.62, true)
	Forms.cbox(s, Forms.at(0.0, sill - 0.14, 0.0), Vector3(w * 0.62, 0.2, t + 0.22), DRESSED, 0.62, true)
	for side: float in [-1.0, 1.0]:
		var x := Forms.at(side * (half - 0.45), 0.0, t * 0.5)
		Forms.cbox(s, x * Forms.at(0.0, eave * 0.22, 0.6), Vector3(1.0, eave * 0.44, 1.2))
		Forms.frustum(s, x * Forms.at(0.0, 0.0, 0.6), Vector2(0.5, 0.6), Vector2(0.5, 0.0), eave * 0.44, eave * 0.44 + 0.9, DRESSED, 0.66)
		Forms.cbox(s, x * Forms.at(0.0, eave * 0.36, 0.3), Vector3(0.9, eave * 0.72, 0.6))
		Forms.frustum(s, x * Forms.at(0.0, 0.0, 0.3), Vector2(0.45, 0.3), Vector2(0.45, 0.0), eave * 0.72, eave * 0.72 + 0.7, DRESSED, 0.66)
		b.add_box(x * Forms.at(0.0, eave * 0.22, 0.6), Vector3(1.0, eave * 0.44, 1.2))
		if side < 0.0:
			Forms.frustum(s, Forms.at(side * (half - 0.45), 0.0, 0.0), Vector2(0.42, 0.42), Vector2.ZERO, eave + 2.4, eave + 4.6, DRESSED, 0.6)
	return Forms.piece("rose_front", b, [[s, mat]])


## A flying buttress. The wall it props is at z = 0; the pier stands `span` out along +Z under a pinnacle. The
## flyer leaves the wall at `hi` and lands on the pier at `lo`. `broken`: only the two stubs are left.
static func flyer(span: float, hi: float, lo: float, pier: float, broken: bool, seed: int, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("flyer%s%d" % [name, seed])
	s.top_y = pier + 2.6
	var reach: float = span - 0.75
	var n: int = 9
	for k: int in n:
		var u0: float = float(k) / float(n)
		var u1: float = float(k + 1) / float(n)
		if broken and u0 > 0.2 and u1 < 0.85:
			continue
		var p0 := Vector2(u0 * reach, lo + (hi - lo) * sqrt(1.0 - u0 * u0))
		var p1 := Vector2(u1 * reach, lo + (hi - lo) * sqrt(1.0 - u1 * u1))
		var mid: Vector2 = (p0 + p1) * 0.5
		var x := Transform3D(Basis(Vector3.RIGHT, -atan2(p1.y - p0.y, p1.x - p0.x)), Vector3(0.0, mid.y, mid.x))
		Forms.cbox(s, x, Vector3(0.6, 0.5, p0.distance_to(p1) + 0.05), DRESSED, s.rng.randf_range(0.45, 0.65), true)
	if not broken:
		var a := Vector2(0.0, hi + 0.75)
		var c := Vector2(reach, lo + 0.35)
		Forms.cbox(s, Transform3D(Basis(Vector3.RIGHT, -atan2(c.y - a.y, c.x - a.x)), Vector3(0.0, (a.y + c.y) * 0.5, (a.x + c.x) * 0.5)),
				Vector3(0.5, 0.3, a.distance_to(c)), DRESSED, 0.6, true)
	var px := Forms.at(0.0, 0.0, span)
	Forms.frustum(s, px, Vector2(0.6, 0.9), Vector2(0.55, 0.8), 0.0, 1.0)
	Forms.frustum(s, px, Vector2(0.55, 0.8), Vector2(0.55, 0.8), 1.0, pier)
	Forms.frustum(s, px, Vector2(0.62, 0.87), Vector2(0.62, 0.87), pier, pier + 0.22, DRESSED, 0.62)
	Forms.cap(s, px, Vector2(0.62, 0.87), pier + 0.22, DRESSED, 0.62)
	Forms.frustum(s, px, Vector2(0.36, 0.36), Vector2(0.36, 0.36), pier + 0.22, pier + 0.9, DRESSED, 0.58)
	Forms.frustum(s, px, Vector2(0.42, 0.42), Vector2.ZERO, pier + 0.9, pier + (1.6 if broken else 2.7), DRESSED, 0.6)
	b.add_box(px * Forms.at(0.0, pier * 0.5, 0.0), Vector3(1.2, pier, 1.8))
	return Forms.piece("flyer", b, [[s, mat]])


## A timber fighting gallery hung on a wall face (z = 0, out along +Z), its floor at the origin: joists on braces,
## posts, a boarded front with boards missing, a lean-to of boards over it. `ruin` is the share that has gone.
static func hoarding(w: float, h: float, out: float, ruin: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("hoard%s%d" % [name, seed])
	s.units_far = true
	var rng: RandomNumberGenerator = s.rng
	var bays: int = maxi(2, roundi(w / 1.3))
	var bay: float = w / float(bays)
	var gone: Array[bool] = []
	for i: int in bays:
		gone.append(rng.randf() < ruin)
	for i: int in bays + 1:
		var x: float = -w * 0.5 + bay * float(i)
		var none: bool = gone[mini(i, bays - 1)] and gone[maxi(i - 1, 0)]
		s.beam(Forms.at(x, -0.1, out * 0.5), Vector3(0.18, 0.2, out + 0.1), 0.015)
		s.beam(Transform3D(Basis(Vector3.RIGHT, -atan2(1.1, out * 0.9)), Vector3(x, -0.7, out * 0.45)), Vector3(0.13, 0.13, Vector2(1.1, out * 0.9).length()), 0.012)
		if not none:
			s.beam(Forms.at(x, h * 0.5, out - 0.08), Vector3(0.15, h, 0.15), 0.012)
	for i: int in bays:
		if gone[i]:
			continue
		var x: float = -w * 0.5 + bay * (float(i) + 0.5)
		s.beam(Forms.at(x, 0.03, out * 0.5), Vector3(bay, 0.06, out), 0.01)
		s.beam(Forms.at(x, h, out - 0.08), Vector3(bay, 0.14, 0.14), 0.012)
		for k: int in 4:
			if rng.randf() < 0.18:
				continue
			var tall: float = h * rng.randf_range(0.5, 0.62)
			s.beam(Forms.at(x + (float(k) - 1.5) * bay * 0.25, tall * 0.5 + 0.05, out), Vector3(bay * 0.235, tall, 0.04), 0.008)
		s.beam(Transform3D(Basis(Vector3.RIGHT, atan2(0.7, out + 0.3)), Vector3(x, h + 0.42, out * 0.5 + 0.05)),
				Vector3(bay * 0.98, 0.05, Vector2(0.7, out + 0.3).length() + 0.2), 0.01, rng.randf_range(0.3, 0.6))
	b.add_box(Forms.at(0.0, h * 0.5, out * 0.5), Vector3(w, h, out))
	return Forms.piece("hoarding", b, [[s, "timber"]])


## A long banner on an iron bar bracketed off a wall face (z = 0, out along +Z), the top of the cloth at the
## origin: strips of different lengths, because the wind has had it for years.
static func banner(w: float, h: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("iron", name)
	var cloth: KitSkin = Forms.skin("banner%s%d" % [name, seed])
	var trim: KitSkin = Forms.skin("bannert")
	var iron: KitSkin = Forms.skin("banneri")
	var rng: RandomNumberGenerator = cloth.rng
	var n: int = 7
	var sw: float = w / float(n)
	for i: int in n:
		var x0: float = -w * 0.5 + sw * float(i)
		var long: float = h * (rng.randf_range(0.45, 1.0) if i != 3 else 1.0)
		var into: KitSkin = trim if i == 0 or i == n - 1 else cloth
		var y: float = 0.0
		var z: float = 0.3
		while y < long - 0.01:
			var step: float = minf(h / 6.0, long - y)
			var z1: float = 0.3 + sin((y + step) * 1.7 + float(seed)) * 0.07 * (y + step) / h * 2.0
			var end: float = sw if long - y - step > 0.01 else sw * rng.randf_range(0.3, 0.9)
			into.quad(Vector3(x0, -y - step, z1), Vector3(x0 + end, -y - step, z1), Vector3(x0 + sw, -y, z), Vector3(x0, -y, z))
			y += step
			z = z1
	Forms.cbox(iron, Forms.at(0.0, 0.04, 0.3), Vector3(w + 0.3, 0.06, 0.06), DRESSED, 0.5, true)
	for side: float in [-1.0, 1.0]:
		Forms.cbox(iron, Forms.at(side * w * 0.45, 0.04, 0.15), Vector3(0.05, 0.05, 0.32), DRESSED, 0.5, true)
	b.add_box(Forms.at(0.0, 0.04, 0.2), Vector3(w, 0.1, 0.3))
	return Forms.piece("banner", b, [[cloth, "banner"], [trim, "trim"], [iron, "iron"]])


## One window for a wall that has none: see Forms.window. Sill at the origin on the face z = 0, looking out along +Z.
static func lancet(w: float, h: float, lit: bool, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("lancet" + name)
	var pane: KitSkin = Forms.skin("lancetp")
	Forms.window(s, pane, Transform3D.IDENTITY, w, h)
	b.add_box(Forms.at(0.0, -0.07, 0.07), Vector3(w + 0.34, 0.14, 0.2))
	return Forms.piece("lancet", b, [[s, mat], [pane, "glow" if lit else "void"]])


## A counterweight engine that threw its last stone long ago: two trestles on sills, the axle between them, the
## arm down with its long end in the grass and the weight box burst beside it. The sills are 1.8 m underground.
static func trebuchet(h: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("treb%s%d" % [name, seed])
	s.units_far = true
	var rng: RandomNumberGenerator = s.rng
	var lean: float = atan2(1.5, h)
	var leg: float = Vector2(1.5, h).length()
	for side: float in [-1.0, 1.0]:
		s.beam(Forms.at(side * 1.1, -0.75, 0.0), Vector3(0.28, 2.1, 4.6), 0.02)
		for fore: float in [-1.0, 1.0]:
			s.beam(Transform3D(Basis(Vector3.RIGHT, -fore * lean), Vector3(side * 1.1, h * 0.5, fore * 0.75)), Vector3(0.2, leg, 0.2), 0.02)
		s.beam(Forms.at(side * 1.1, h * 0.45, 0.0), Vector3(0.14, 0.14, 1.7), 0.012)
	s.beam(Forms.at(0.0, h, 0.0), Vector3(2.7, 0.22, 0.22), 0.02)
	s.beam(Forms.at(0.0, -0.6, 2.1), Vector3(2.6, 1.8, 0.24), 0.02)
	var arm: float = h * 1.9
	var drop: float = asin(clampf((h - 0.2) / (arm * 0.72), 0.0, 1.0))
	s.beam(Transform3D(Basis(Vector3.UP, 0.12) * Basis(Vector3.RIGHT, drop), Vector3(0.1, h - sin(drop) * arm * 0.22, cos(drop) * arm * 0.22)),
			Vector3(0.24, 0.26, arm), 0.02)
	for k: int in 5:
		s.beam(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))),
				Vector3(rng.randf_range(-1.6, 1.6), 0.08 + float(k) * 0.02, -2.2 + rng.randf_range(-0.8, 0.8))), Vector3(1.3, 0.07, 0.3), 0.01)
	b.add_box(Forms.at(0.0, h * 0.5, 0.0), Vector3(2.6, h, 1.6))
	return Forms.piece("trebuchet", b, [[s, "timber"]])


## A tree long dead: a leaning bole that forks, and bare limbs that fork again. Only the bole collides.
static func dead_tree(h: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("timber", name)
	var s: KitSkin = Forms.skin("tree%s%d" % [name, seed])
	var rng: RandomNumberGenerator = s.rng
	rng.seed = seed * 7919 + 13
	var r: float = h * 0.026
	var lean := Transform3D(Basis(Vector3(1.0, 0.0, 0.3).normalized(), rng.randf_range(-0.14, 0.14)), Vector3(0.0, -0.4, 0.0))
	Forms.Round.lathe(s, lean, PackedVector2Array([Vector2(r * 2.1, 0.0), Vector2(r * 1.25, 0.6), Vector2(r, h * 0.3),
			Vector2(r * 0.8, h * 0.42)]), 9, KitSkin.MASONRY_UV, 1.6)
	_limbs(s, lean * Forms.at(0.0, h * 0.4, 0.0), h * 0.24, r * 0.8, 5, rng)
	var shape := CylinderShape3D.new()
	shape.radius = r * 1.3
	shape.height = h * 0.5
	b.shapes.append({"shape": shape, "transform": Forms.at(0.0, h * 0.25, 0.0)})
	return Forms.piece("dead_tree", b, [[s, "deadwood"]])


static func _limbs(s: KitSkin, from: Transform3D, length: float, r: float, depth: int, rng: RandomNumberGenerator) -> void:
	var count: int = 3 if depth == 5 else 2
	var spin: float = rng.randf() * TAU
	var sides: int = 3 + ceili(float(depth) * 0.7)
	for k: int in count:
		var yaw: float = spin + TAU * float(k) / float(count) + rng.randf_range(-0.5, 0.5)
		var x: Transform3D = from * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(0.3, 0.85)), Vector3.ZERO)
		var l: float = length * rng.randf_range(0.7, 1.15)
		# Two lengths with an elbow between them: a limb that lost its leader grows on at another angle.
		var bend: Transform3D = x * Forms.at(0.0, l * 0.5, 0.0) * Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.2), 0.0, rng.randf_range(-0.35, 0.35))), Vector3.ZERO)
		Forms.Round.lathe(s, x, PackedVector2Array([Vector2(r, -r), Vector2(r * 0.8, l * 0.5 + r * 0.2)]), sides, KitSkin.MASONRY_UV, 1.6)
		Forms.Round.lathe(s, bend, PackedVector2Array([Vector2(r * 0.8, -r * 0.2), Vector2(r * (0.6 if depth > 1 else 0.12), l * 0.5)]), sides, KitSkin.MASONRY_UV, 1.6)
		if depth > 1:
			_limbs(s, bend * Forms.at(0.0, l * 0.5, 0.0), length * 0.72, r * 0.6, depth - 1, rng)
