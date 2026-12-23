extends RefCounted
## Free-standing masses (G-KIT): square towers with a battered foot and arrow slits, piers, merlons, buttresses.
## Same contract as kit_skin_stone.gd.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Courses := preload("res://scripts/systems/structures/kit_courses.gd")
const Rubble := preload("res://scripts/systems/structures/kit_rubble.gd")


## A free-standing mass: a tower when it is big, a merlon or a pedestal when it is small.
static func block(size: Vector3, plinth: Dictionary, course: Dictionary, ctx: Dictionary, label: String) -> KitSkin:
	var s := KitSkin.new("block%s%s" % [label, size])
	var free_top: bool = ctx.get("top", false)
	if free_top:
		s.top_y = size.y
	if maxf(size.x, size.z) < 1.7 and size.y < 2.6:
		_small_block(s, size, free_top)
		return s
	if size.y < 1.0 or minf(size.x, size.z) < 0.6:
		s.units_far = true
		s.block(Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), size, 0.03, KitSkin.MASONRY)
		return s
	var hx: float = size.x * 0.5
	var hz: float = size.z * 0.5
	var crest: float = size.y - 0.02
	var slits: bool = size.y > 5.0 and minf(size.x, size.z) > 2.5
	for f: int in 4:
		var turn := Transform3D(Basis(Vector3.UP, PI * 0.5 * float(f)), Vector3.ZERO)
		var half: float = hx if f % 2 == 0 else hz
		var out: float = hz if f % 2 == 0 else hx
		_tower_face(s, turn, half, out, size.y, crest, slits)
	s.quad(Vector3(-hx, crest, hz), Vector3(hx, crest, hz), Vector3(hx, crest, -hz), Vector3(-hx, crest, -hz))
	if size.y > 2.6:
		# A bridge pier is mostly buried: its corners are laid for the upper part only, in bigger stones.
		var big: float = clampf(size.y / 9.0, 1.0, 1.7)
		var y: float = maxf(0.0, size.y - 13.0)
		var flip: bool = false
		while y < size.y - 0.2:
			var tall: float = minf(s.rng.randf_range(0.34, 0.5) * big, size.y - y)
			for cx: float in [-1.0, 1.0]:
				for cz: float in [-1.0, 1.0]:
					var lx: float = 0.62 if flip == (cx * cz > 0.0) else 0.36
					var lz: float = 0.98 - lx
					s.stone(Basis.IDENTITY, Vector3(cx * (hx + Courses.OUT - lx * 0.5), y + tall * 0.5, cz * (hz + Courses.OUT - lz * 0.5)),
							Vector3(lx, tall * 0.985, lz))
			flip = not flip
			y += tall
	if not plinth.is_empty():
		var high: float = float(plinth.get("h", 0.4))
		var out: float = float(plinth.get("out", 0.12))
		if high < 1.2:
			Courses.ring_band(s, hx, hz, 0.0, high, out)
		else:
			# A tall one is a thicker wall: plain faces of the same masonry under a course of capping stones.
			Courses.faces(s, -hx - out, hx + out, 0.0, high - 0.2, hz + out)
			s.quad(Vector3(-hx - out, 0.0, -hz - out), Vector3(-hx - out, 0.0, hz + out), Vector3(-hx - out, high - 0.2, hz + out), Vector3(-hx - out, high - 0.2, -hz - out))
			s.quad(Vector3(hx + out, 0.0, hz + out), Vector3(hx + out, 0.0, -hz - out), Vector3(hx + out, high - 0.2, -hz - out), Vector3(hx + out, high - 0.2, hz + out))
			Courses.ring_band(s, hx, hz, high - 0.22, high, out)
	if not course.is_empty():
		var y: float = float(course.get("y", size.y * 0.6))
		Courses.ring_band(s, hx, hz, y, y + float(course.get("h", 0.25)), float(course.get("out", 0.1)))
	if free_top and size.y > 2.6:
		Courses.ring_band(s, hx, hz, size.y - 0.2, size.y - 0.005, 0.07)
	return s


static func buttress(w: float, h: float, depth: float, ctx: Dictionary, label: String) -> KitSkin:
	var s := KitSkin.new("buttress%s%.2f%.2f" % [label, w, h])
	var hx: float = w * 0.5
	var base_h: float = h * 0.55
	s.top_y = h
	var lo := Vector3(0.0, base_h, depth)
	var hi := Vector3(0.0, h, 0.0)
	var dx := Vector3(hx, 0.0, 0.0)
	s.quad(Vector3(-hx, 0.0, depth), Vector3(hx, 0.0, depth), lo + dx, lo - dx)
	s.quad(lo - dx, lo + dx, hi + dx, hi - dx)
	s.quad(Vector3(hx, 0.0, depth), Vector3(hx, 0.0, 0.0), Vector3(hx, base_h, 0.0), lo + dx)
	s.quad(Vector3(-hx, 0.0, 0.0), Vector3(-hx, 0.0, depth), lo - dx, Vector3(-hx, base_h, 0.0))
	s.quad(lo + dx, Vector3(hx, base_h, 0.0), hi + dx, hi + dx)
	s.quad(Vector3(-hx, base_h, 0.0), lo - dx, hi - dx, hi - dx)
	Courses.stack(s, Vector3(-hx, 0.0, depth), Vector3(-1.0, 0.0, 1.0), base_h, minf(0.5, w * 0.55), minf(0.55, depth * 0.6))
	Courses.stack(s, Vector3(hx, 0.0, depth), Vector3(1.0, 0.0, 1.0), base_h, minf(0.5, w * 0.55), minf(0.55, depth * 0.6))
	# The weathering: slabs lapped up the slope like steps worn smooth, each shedding water past the one below.
	var slope: Vector3 = hi - lo
	var length: float = slope.length()
	var tilt := Basis(Vector3.RIGHT, atan2(slope.y, -slope.z))
	var n: int = maxi(2, roundi(length / 0.5))
	for i: int in n:
		var at: Vector3 = lo + slope * ((float(i) + 0.5) / float(n))
		s.stone(tilt * Basis(Vector3.RIGHT, 0.05), at, Vector3(w + 2.0 * Courses.OUT + s.rng.randf_range(0.0, 0.03), 0.13, length / float(n) * 1.12), -1.0, 0.25)
	if ctx.get("ground", false):
		for i: int in 3:
			s.stone(Rubble.turned(s, 0.2), Vector3(lerpf(-hx, hx, (float(i) + 0.5) / 3.0), 0.04, depth), Vector3(w / 3.0, 0.3, 0.16))
	return s


## One side of a square tower in its own turned frame: the lowest quarter leans in to the wall line, and tall ones
## carry two arrow slits cut a hand deep.
static func _tower_face(s: KitSkin, turn: Transform3D, half: float, out: float, h: float, crest: float, slits: bool) -> void:
	var foot: float = 0.11 if h > 2.6 else 0.0
	var knee: float = minf(h * 0.22, 2.0)
	var y0: float = 0.0
	if foot > 0.0:
		_flat(s, turn, [Vector3(-half - foot, 0.0, out + foot), Vector3(half + foot, 0.0, out + foot), Vector3(half, knee, out), Vector3(-half, knee, out)])
		y0 = knee
	if not slits:
		_flat(s, turn, [Vector3(-half, y0, out), Vector3(half, y0, out), Vector3(half, crest, out), Vector3(-half, crest, out)])
		return
	var hw: float = 0.08
	_flat(s, turn, [Vector3(-half, y0, out), Vector3(-hw, y0, out), Vector3(-hw, crest, out), Vector3(-half, crest, out)])
	_flat(s, turn, [Vector3(hw, y0, out), Vector3(half, y0, out), Vector3(half, crest, out), Vector3(hw, crest, out)])
	var y: float = y0
	for at: float in [h * 0.36, h * 0.68]:
		var ya: float = at
		var yb: float = at + 1.15
		var deep: float = out - 0.32
		_flat(s, turn, [Vector3(-hw, y, out), Vector3(hw, y, out), Vector3(hw, ya, out), Vector3(-hw, ya, out)])
		_flat(s, turn, [Vector3(-hw, ya, out), Vector3(-hw, ya, deep), Vector3(-hw, yb, deep), Vector3(-hw, yb, out)], 0.2)
		_flat(s, turn, [Vector3(hw, ya, deep), Vector3(hw, ya, out), Vector3(hw, yb, out), Vector3(hw, yb, deep)], 0.2)
		_flat(s, turn, [Vector3(-hw, ya, deep), Vector3(hw, ya, deep), Vector3(hw, yb, deep), Vector3(-hw, yb, deep)], 0.0)
		_flat(s, turn, [Vector3(-hw, ya, out), Vector3(hw, ya, out), Vector3(hw, ya, deep), Vector3(-hw, ya, deep)], 0.3)
		_flat(s, turn, [Vector3(-hw, yb, deep), Vector3(hw, yb, deep), Vector3(hw, yb, out), Vector3(-hw, yb, out)], 0.0)
		for side: float in [-1.0, 1.0]:
			for k: int in 3:
				var wide: float = 0.34 if (k % 2 == 0) == (side > 0.0) else 0.22
				s.stone(turn.basis, turn * Vector3(side * (hw + wide * 0.5 - 0.004), ya + 1.15 * (float(k) + 0.5) / 3.0, out - 0.06), Vector3(wide, 0.38, 0.18))
		s.stone(turn.basis, turn * Vector3(0.0, yb + 0.1, out - 0.06), Vector3(0.62, 0.21, 0.19))
		s.stone(turn.basis, turn * Vector3(0.0, ya - 0.08, out - 0.05), Vector3(0.5, 0.16, 0.22))
		y = yb
	_flat(s, turn, [Vector3(-hw, y, out), Vector3(hw, y, out), Vector3(hw, crest, out), Vector3(-hw, crest, out)])
	for _i: int in roundi(half * h * 0.2):
		var x: float = s.rng.randf_range(0.6, half - 0.6) * (1.0 if s.rng.randf() < 0.5 else -1.0)
		s.stone(turn.basis, turn * Vector3(x, s.rng.randf_range(knee + 0.3, h - 0.6), out + s.rng.randf_range(0.008, 0.028) - 0.08),
				Vector3(s.rng.randf_range(0.34, 0.7), s.rng.randf_range(0.14, 0.23), 0.16), s.rng.randf_range(0.12, 0.42))


static func _flat(s: KitSkin, turn: Transform3D, p: Array[Vector3], tone: float = 0.5) -> void:
	s.quad(turn * p[0], turn * p[1], turn * p[2], turn * p[3], KitSkin.MASONRY, tone)


## Merlons, pedestals, altars, coffins: a dressed body under a slab that overhangs it by a finger.
static func _small_block(s: KitSkin, size: Vector3, free_top: bool) -> void:
	s.units_far = true
	var cap: float = clampf(size.y * 0.2, 0.06, 0.16) if free_top and size.y > 0.4 and minf(size.x, size.z) > 0.35 else 0.0
	var body: float = size.y - cap
	var y: float = 0.0
	var rows: int = maxi(1, roundi(body / 0.42))
	for i: int in rows:
		var tall: float = body / float(rows)
		var cut: int = 2 if maxf(size.x, size.z) > 0.9 else 1
		for k: int in cut:
			var part: Vector3 = Vector3(size.x, tall * 0.995, size.z)
			var at := Vector3(0.0, y + tall * 0.5, 0.0)
			if cut == 2:
				var f: float = 0.42 if i % 2 == 0 else 0.58
				var share: float = f if k == 0 else 1.0 - f
				var axis: int = 0 if size.x >= size.z else 2
				part[axis] = size[axis] * share
				at[axis] = size[axis] * ((share - 1.0) * 0.5 if k == 0 else (1.0 - share) * 0.5)
			s.stone(Basis.IDENTITY, at, part)
		y += tall
	if cap > 0.0:
		s.stone(Basis.IDENTITY, Vector3(0.0, size.y - cap * 0.5, 0.0), Vector3(size.x + 0.09, cap, size.z + 0.09), -1.0, 0.25)
