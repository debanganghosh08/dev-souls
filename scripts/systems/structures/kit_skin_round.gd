extends RefCounted
## Turned and generic skins (G-KIT): pillars, round towers, every prop that is a handful of boxes and lathes, and
## living rock. Same contract as kit_skin_stone.gd.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const STONE: Array[String] = ["castle_wall", "blocks", "stone", "paving", "rock"]
const WOOD: Array[String] = ["planks", "timber"]


static func pillar(radius: float, h: float, tile: float, ctx: Dictionary, label: String) -> KitSkin:
	return _tower(radius, h, tile, ctx, label) if radius > 1.4 else _column(radius, h, label)


## A column in drums: a moulded base and capital inside the massing's flare, a joint every half metre or so.
static func _column(radius: float, h: float, label: String) -> KitSkin:
	var s := KitSkin.new("column%s%.2f%.2f" % [label, radius, h])
	var flare: float = radius * 1.18
	var band: float = minf(0.35, h * 0.1)
	var p := PackedVector2Array([Vector2(flare, 0.0), Vector2(flare, band * 0.55), Vector2(flare * 0.97, band * 0.66),
			Vector2(radius * 1.05, band * 0.72), Vector2(radius * 1.09, band * 0.86), Vector2(radius, band + 0.05)])
	var body: float = h - 2.0 * band - 0.1
	var drums: int = maxi(1, roundi(body / 0.62))
	for i: int in range(1, drums):
		var y: float = band + 0.05 + body * float(i) / float(drums)
		p.append_array(PackedVector2Array([Vector2(radius, y - 0.016), Vector2(radius * 0.955, y), Vector2(radius, y + 0.016)]))
	p.append_array(PackedVector2Array([Vector2(radius, h - band - 0.05), Vector2(radius * 1.08, h - band * 0.86),
			Vector2(radius * 1.04, h - band * 0.72), Vector2(flare, h - band * 0.5), Vector2(flare, h)]))
	lathe(s, Transform3D.IDENTITY, p, 16, KitSkin.DRESSED_UV, 1.7)
	return s


## A round tower: battered foot, corbel ring, a parapet of merlons when it is whole and a torn crest when it is a
## stump. All of it stays inside the massing's flared radius, which is also its collider.
static func _tower(radius: float, h: float, tile: float, ctx: Dictionary, label: String) -> KitSkin:
	var s := KitSkin.new("round%s%.2f%.2f" % [label, radius, h])
	var flare: float = radius * 1.18
	var stump: bool = h < radius * 1.8
	s.top_y = h
	var p := PackedVector2Array([Vector2(radius * 1.1, 0.0), Vector2(radius * 1.085, 0.4), Vector2(radius, minf(2.4, h * 0.4))])
	if stump:
		p.append(Vector2(radius, h - 0.12))
	else:
		p.append_array(PackedVector2Array([Vector2(radius, h - 1.0), Vector2(flare * 0.97, h - 0.62), Vector2(flare * 0.97, h - 0.02)]))
	lathe(s, Transform3D.IDENTITY, p, 32, KitSkin.MASONRY_UV, tile)
	var n: int = roundi(TAU * radius / 0.8)
	for i: int in n:
		var a: float = TAU * float(i) / float(n)
		var turn := Basis(Vector3.UP, -a + PI * 0.5)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var wide: float = TAU * radius / float(n)
		s.stone(turn, dir * (radius * 1.1 - 0.08) + Vector3(0.0, 0.18, 0.0), Vector3(wide * 1.17, 0.5, 0.34), -1.0, 0.2)
		if stump:
			continue
		s.stone(turn, dir * (radius + 0.12) + Vector3(0.0, h - 0.86, 0.0), Vector3(0.26, 0.4, 0.42))
	if stump:
		for i: int in roundi(TAU * radius * 2.6):
			var a: float = s.rng.randf() * TAU
			var r: float = radius * (s.rng.randf_range(0.9, 0.97) if i % 3 != 0 else sqrt(s.rng.randf()) * 0.85)
			s.stone(Basis.from_euler(Vector3(s.rng.randf_range(-0.12, 0.12), -a + PI * 0.5, s.rng.randf_range(-0.12, 0.12))), Vector3(cos(a) * r, h - s.rng.randf_range(0.02, 0.16), sin(a) * r),
					Vector3(s.rng.randf_range(0.35, 0.8), s.rng.randf_range(0.2, 0.42), s.rng.randf_range(0.3, 0.5)), -1.0, 0.2)
		return s
	var teeth: int = maxi(8, roundi(TAU * flare / 2.0))
	for i: int in teeth * 2:
		var a: float = TAU * (float(i) + 0.5) / float(teeth * 2)
		var turn := Basis(Vector3.UP, -a + PI * 0.5)
		var dir := Vector3(cos(a), 0.0, sin(a)) * (flare * 0.97 - 0.2)
		var wide: float = TAU * flare * 0.93 / float(teeth * 2)
		var tall: float = 0.95 if i % 2 == 0 else 0.3
		if not ctx.get("top", true):
			continue
		if tall > 0.5 and s.rng.randf() < 0.2:
			tall = s.rng.randf_range(0.35, 0.6)
		s.stone(turn, dir + Vector3(0.0, h + tall * 0.5 - 0.03, 0.0), Vector3(wide * 1.02, tall, 0.42))
		if tall > 0.9:
			s.stone(turn, dir + Vector3(0.0, h + tall + 0.02, 0.0), Vector3(wide * 1.08, 0.14, 0.5), -1.0, 0.25)
	return s


## A surface of revolution, smooth around and crisp along its profile. The image closes on itself: its width is
## rounded to a whole number of copies.
static func lathe(s: KitSkin, xform: Transform3D, profile: PackedVector2Array, sides: int, mode: float, tile: float) -> void:
	var widest: float = 0.0
	for q: Vector2 in profile:
		widest = maxf(widest, q.x)
	var copies: float = maxf(1.0, roundf(TAU * widest / tile))
	for i: int in profile.size() - 1:
		s.band(xform, profile[i], profile[i + 1], sides, copies, tile, mode)
	var ring := PackedVector2Array()
	for k: int in sides + 1:
		ring.append(Vector2.from_angle(TAU * float(k) / float(sides)))
	var world: float = KitSkin.DRESSED if mode == KitSkin.DRESSED_UV else KitSkin.MASONRY
	for up: bool in [false, true]:
		var end: Vector2 = profile[profile.size() - 1] if up else profile[0]
		if end.x < 0.002:
			continue
		var centre: Vector3 = xform * Vector3(0.0, end.y, 0.0)
		for k: int in sides:
			var a: Vector3 = xform * Vector3(ring[k].x * end.x, end.y, ring[k].y * end.x)
			var b: Vector3 = xform * Vector3(ring[k + 1].x * end.x, end.y, ring[k + 1].y * end.x)
			if up:
				s.quad(centre, b, a, a, world)
			else:
				s.quad(centre, a, b, b, world)


## Any piece made of boxes and lathes: wood becomes beams, stone becomes hewn blocks, the rest gets soft edges.
static func generic(b: StructureMeshBuilder, mat: String, label: String) -> KitSkin:
	var s := KitSkin.new("%s%s%d" % [label, mat, b.boxes.size()])
	s.units_far = true
	var wood: bool = WOOD.has(mat)
	var stone: bool = STONE.has(mat)
	for item: Array in b.boxes:
		var size: Vector3 = item[1]
		var xform: Transform3D = item[0]
		if wood:
			s.beam(xform, size, minf(0.015, size[size.min_axis_index()] * 0.2), s.rng.randf_range(0.36, 0.64))
		elif stone and size[size.max_axis_index()] < 2.2:
			s.stone(xform.basis, xform.origin, size)
		else:
			s.block(xform, size, minf(0.03, size[size.min_axis_index()] * 0.18), KitSkin.MASONRY)
	var tile: float = 1.7 if stone else StructureMaterials.surface_tile(mat)
	for item: Array in b.lathes:
		lathe(s, item[0], item[1], maxi(int(item[2]), 12 if stone else 10), KitSkin.DRESSED_UV if stone else KitSkin.MASONRY_UV, tile)
	for item: Array in b.flats:
		s.quad(item[0], item[1], item[2], item[3])
	return s


# --- living rock -----------------------------------------------------------------------------------------------------

const ROCKS := 8
const GRID := 5
const ROCK_V := 6 * GRID * GRID
static var _rocks: Array = []
static var _rock_near := PackedInt32Array()
static var _rock_far := PackedInt32Array()


## One mesh of split, flat-sided masses standing where the massing's boxes stand. `swell` stretches them upward so a
## stack of slabs closes into one crag.
static func rocks(boxes: Array, swell: float, label: String, material: Material) -> ArrayMesh:
	if _rocks.is_empty():
		_prepare_rocks()
	var rng := RandomNumberGenerator.new()
	rng.seed = label.hash()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var near := PackedInt32Array()
	var far := PackedInt32Array()
	for item: Array in boxes:
		var xform: Transform3D = item[0]
		var size: Vector3 = (item[1] as Vector3) * Vector3(1.1, swell, 1.1)
		var rock: Array = _rocks[rng.randi() % ROCKS]
		var base: int = v.size()
		v.append_array(Transform3D(xform.basis * Basis.from_scale(size), xform.origin) * (rock[0] as PackedVector3Array))
		n.append_array(Transform3D(xform.basis * Basis.from_scale(Vector3.ONE / size), Vector3.ZERO) * (rock[1] as PackedVector3Array))
		var tone := PackedColorArray()
		tone.resize(ROCK_V)
		tone.fill(KitSkin.paint(rng.randf_range(0.38, 0.62), 0.1, 1.0, KitSkin.MASONRY))
		c.append_array(tone)
		for i: int in _rock_near:
			near.append(i + base)
		for i: int in _rock_far:
			far.append(i + base)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = near
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {KitSkin.FAR_ERROR: far})
	mesh.surface_set_material(0, material)
	return mesh


## Swollen cubes with slices struck off: a grid per cube face, pushed out to a rounded box, then cut back by a dozen
## random planes. The cuts are what makes it split rock and not a pebble.
static func _prepare_rocks() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 90210
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for f: int in 6:
		for i: int in GRID - 1:
			for j: int in GRID - 1:
				var q: int = f * GRID * GRID + i * GRID + j
				_rock_near.append_array(PackedInt32Array([q, q + GRID + 1, q + 1, q, q + GRID, q + GRID + 1]))
		for i: int in range(0, GRID - 1, 2):
			for j: int in range(0, GRID - 1, 2):
				var q: int = f * GRID * GRID + i * GRID + j
				_rock_far.append_array(PackedInt32Array([q, q + 2 * GRID + 2, q + 2, q, q + 2 * GRID, q + 2 * GRID + 2]))
	for _r: int in ROCKS:
		var cuts: Array[Plane] = []
		for _k: int in 13:
			var dir := Vector3(dice.randfn(), dice.randfn() * 0.8, dice.randfn()).normalized()
			cuts.append(Plane(dir, dice.randf_range(0.36, 0.52)))
		var p := PackedVector3Array()
		for f: int in 6:
			var up: Vector3 = axes[f]
			var a := Vector3(up.y, up.z, up.x)
			var b: Vector3 = up.cross(a)
			for i: int in GRID:
				for j: int in GRID:
					var c: Vector3 = up + a * (float(j) / float(GRID - 1) * 2.0 - 1.0) + b * (float(i) / float(GRID - 1) * 2.0 - 1.0)
					var q: Vector3 = c / pow(pow(absf(c.x), 5.0) + pow(absf(c.y), 5.0) + pow(absf(c.z), 5.0), 0.2) * 0.54
					for cut: Plane in cuts:
						var over: float = cut.distance_to(q)
						if over > 0.0:
							q -= cut.normal * over
					p.append(q)
		var sums: Dictionary = {}
		for t: int in range(0, _rock_near.size(), 3):
			var i0: int = _rock_near[t]
			var i1: int = _rock_near[t + 1]
			var i2: int = _rock_near[t + 2]
			var face: Vector3 = (p[i2] - p[i0]).cross(p[i1] - p[i0])
			for i: int in [i0, i1, i2]:
				var key: Vector3 = p[i].snappedf(0.001)
				sums[key] = (sums.get(key, Vector3.ZERO) as Vector3) + face
		var n := PackedVector3Array()
		for q: Vector3 in p:
			var sum: Vector3 = sums.get(q.snappedf(0.001), q)
			n.append(sum.normalized() if sum.dot(q) > 0.0 else q.normalized())
		_rocks.append([p, n])
