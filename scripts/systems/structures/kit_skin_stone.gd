extends RefCounted
## Masonry skins (G-KIT): walls, ruined walls, arches, stairs and floors, drawn on top of the
## massing StructureKit builds. Every function takes the massing's own numbers and a `ctx` from kit_context.gd
## saying what the piece stands beside: a free end gets quoins, a joint with the next module gets nothing (so no
## seam shows), only a bare top gets coping, only a wall on the ground gets footings and fallen stones.
## Nothing enters an opening, tops stay level with the collision, and faces grow by at most Courses.OUT (fallen
## stones by Rubble.SPILL, and only where no stair or doorway is near).

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Courses := preload("res://scripts/systems/structures/kit_courses.gd")
const Rubble := preload("res://scripts/systems/structures/kit_rubble.gd")


static func wall(w: float, h: float, t: float, opening: Dictionary, plinth: Dictionary, course: Dictionary,
		ctx: Dictionary, label: String) -> KitSkin:
	var s := KitSkin.new("wall%s%.2f%.2f" % [label, w, h])
	var hx: float = w * 0.5
	var hz: float = t * 0.5
	var free_top: bool = ctx.get("top", false)
	var cap: bool = free_top and h > 0.4
	var crest: float = h - (0.02 if cap else 0.0)
	if free_top:
		s.top_y = h
	var door := Rect2()
	if opening.is_empty():
		Courses.faces(s, -hx, hx, 0.0, crest, hz)
	else:
		var ow: float = float(opening.get("width", 1.4))
		var sill: float = float(opening.get("sill", 0.0))
		door = Rect2(float(opening.get("offset", 0.0)) - ow * 0.5, sill, ow, minf(float(opening.get("height", 2.4)), h - sill))
		Courses.faces_round(s, hx, crest, hz, door)
		Courses.dress_opening(s, door, h, hz, hx)
	Courses.shell(s, hx, 0.0, crest, hz)
	if not plinth.is_empty():
		Courses.band(s, hx, hz, 0.0, minf(float(plinth.get("h", 0.4)), h), float(plinth.get("out", 0.12)), door)
	if not course.is_empty():
		var y: float = float(course.get("y", h * 0.6))
		Courses.band(s, hx, hz, y, minf(y + float(course.get("h", 0.25)), h), float(course.get("out", 0.1)), door)
	if cap:
		Courses.coping(s, -hx, hx, h, hz)
	if h > 1.2:
		for side: float in [-1.0, 1.0]:
			if ctx.get("l" if side < 0.0 else "r", false):
				Courses.quoins(s, side * hx, side, 0.0, h - (0.16 if cap else 0.0), hz)
		Courses.proud(s, hx, h, hz, door, 0.12)
	for side: float in [-1.0, 1.0]:
		var corner: Vector3 = ctx.get("corner_l" if side < 0.0 else "corner_r", Vector3.ZERO)
		if corner == Vector3.ZERO:
			continue
		Courses.corner_pile(s, side, hx, hz, corner, h - (0.02 if cap else 0.0))
		if not plinth.is_empty():
			Courses.corner_stone(s, side, hx, hz, corner, 0.0, minf(float(plinth.get("h", 0.4)), h), float(plinth.get("out", 0.12)))
		if not course.is_empty():
			var y: float = float(course.get("y", h * 0.6))
			Courses.corner_stone(s, side, hx, hz, corner, y, minf(y + float(course.get("h", 0.25)), h), float(course.get("out", 0.1)))
		if cap:
			Courses.corner_stone(s, side, hx, hz, corner, h - 0.15, h, 0.05)
	if ctx.get("ground", false) and h > 1.2:
		Rubble.footing(s, hx, hz, door, float(plinth.get("out", 0.0)))
	return s


## `tops` are the heights of the massing's segments, left to right; the crest is broken around them.
static func broken_wall(w: float, h: float, t: float, tops: PackedFloat32Array, ctx: Dictionary, label: String) -> KitSkin:
	var s := KitSkin.new("broken%s%.2f%.2f" % [label, w, h])
	var hx: float = w * 0.5
	var hz: float = t * 0.5
	var n: int = maxi(3, roundi(w / 0.42))
	var step: float = w / float(n)
	var front := PackedFloat32Array()
	var back := PackedFloat32Array()
	for i: int in n + 1:
		var y: float = Rubble.crest_at(tops, float(i) / float(n)) - 0.1
		# Mostly ragged by a course or so, now and then a bite taken out of one face.
		var bite: float = s.rng.randf_range(0.25, 0.55) if s.rng.randf() < 0.16 else 0.0
		front.append(maxf(0.12, y + s.rng.randf_range(-0.26, 0.1) - bite))
		back.append(maxf(0.12, y + s.rng.randf_range(-0.26, 0.1) - bite * s.rng.randf_range(0.6, 1.0)))
	s.top_y = h * 0.75
	for i: int in n:
		var xa: float = -hx + step * float(i)
		var xb: float = xa + step
		s.quad(Vector3(xa, 0.0, hz), Vector3(xb, 0.0, hz), Vector3(xb, front[i + 1], hz), Vector3(xa, front[i], hz))
		s.quad(Vector3(xb, 0.0, -hz), Vector3(xa, 0.0, -hz), Vector3(xa, back[i], -hz), Vector3(xb, back[i + 1], -hz))
		s.quad(Vector3(xa, front[i], hz), Vector3(xb, front[i + 1], hz), Vector3(xb, back[i + 1], -hz),
				Vector3(xa, back[i], -hz), KitSkin.MASONRY, 0.36, 0.3)
	s.quad(Vector3(-hx, 0.0, -hz), Vector3(-hx, 0.0, hz), Vector3(-hx, front[0], hz), Vector3(-hx, back[0], -hz))
	s.quad(Vector3(hx, 0.0, hz), Vector3(hx, 0.0, -hz), Vector3(hx, back[n], -hz), Vector3(hx, front[n], hz))
	Rubble.crest_stones(s, front, hx, hz, 1.0)
	if t > 0.3:
		Rubble.crest_stones(s, back, hx, hz, -1.0)
	if t > 0.6:
		Rubble.crest_heart(s, front, hx, hz)
	for side: float in [-1.0, 1.0]:
		if ctx.get("l" if side < 0.0 else "r", false):
			Rubble.toothing(s, side * hx, side, front[0] if side < 0.0 else front[n], hz)
		var corner: Vector3 = ctx.get("corner_l" if side < 0.0 else "corner_r", Vector3.ZERO)
		if corner != Vector3.ZERO:
			Courses.corner_pile(s, side, hx, hz, corner, front[0] if side < 0.0 else front[n])
	Courses.proud(s, hx, minf(front[0], front[n]), hz, Rect2(), 0.18)
	if ctx.get("ground", false):
		Rubble.footing(s, hx, hz, Rect2(), 0.0)
		Rubble.fallen(s, hx, hz, Rubble.TIGHT if ctx.get("tight", false) else Rubble.SPILL)
	return s


static func arch(w: float, h: float, t: float, ow: float, oh: float, ctx: Dictionary, label: String) -> KitSkin:
	var s := KitSkin.new("arch%s%.2f%.2f" % [label, w, h])
	var hx: float = w * 0.5
	var hz: float = t * 0.5
	var cap: bool = ctx.get("top", false)
	var crest: float = h - (0.02 if cap else 0.0)
	if cap:
		s.top_y = h
	var r: float = ow * 0.5
	var spring: float = oh - r
	var hole: float = r + Courses.HOLE
	Courses.faces(s, -hx, -hole, 0.0, crest, hz)
	Courses.faces(s, hole, hx, 0.0, crest, hz)
	var n: int = 12
	for i: int in n:
		var a0: float = PI * float(i) / float(n)
		var a1: float = PI * float(i + 1) / float(n)
		# Walked from the right springing to the left one.
		var p0 := Vector2(cos(a0) * hole, spring + sin(a0) * hole)
		var p1 := Vector2(cos(a1) * hole, spring + sin(a1) * hole)
		s.quad(Vector3(p1.x, p1.y, hz), Vector3(p0.x, p0.y, hz), Vector3(p0.x, crest, hz), Vector3(p1.x, crest, hz))
		s.quad(Vector3(p0.x, p0.y, -hz), Vector3(p1.x, p1.y, -hz), Vector3(p1.x, crest, -hz), Vector3(p0.x, crest, -hz))
		s.quad(Vector3(p0.x, p0.y, hz), Vector3(p1.x, p1.y, hz), Vector3(p1.x, p1.y, -hz), Vector3(p0.x, p0.y, -hz))
	s.quad(Vector3(-hole, 0.0, hz), Vector3(-hole, 0.0, -hz), Vector3(-hole, spring, -hz), Vector3(-hole, spring, hz))
	s.quad(Vector3(hole, 0.0, -hz), Vector3(hole, 0.0, hz), Vector3(hole, spring, hz), Vector3(hole, spring, -hz))
	Courses.shell(s, hx, 0.0, crest, hz)
	# The ring: wedge stones standing on the curve, their inner faces on the old soffit, a taller key at the crown.
	var count: int = maxi(7, roundi(PI * r / 0.34) | 1)
	var room: float = maxf(0.2, h - oh)
	for i: int in count:
		var a: float = PI * (float(i) + 0.5) / float(count)
		@warning_ignore("integer_division")
		var key: bool = i == count / 2
		var deep: float = minf(0.46 if key else s.rng.randf_range(0.32, 0.4), room * 0.8)
		var wide: float = PI * (r + deep * 0.5) / float(count) * 0.99
		var basis := Basis(Vector3.BACK, a - PI * 0.5)
		s.stone(basis, Vector3(cos(a) * (r + deep * 0.5), spring + sin(a) * (r + deep * 0.5), 0.0),
				Vector3(wide, deep, t + 2.0 * (Courses.OUT + (0.03 if key else s.rng.randf_range(0.0, 0.012)))))
	for side: float in [-1.0, 1.0]:
		Courses.jamb(s, side * r, side, 0.0, spring - 0.16, hz)
		s.stone(Basis.IDENTITY, Vector3(side * (r + 0.24), spring - 0.08, 0.0), Vector3(0.48, 0.17, t + 0.14))
	if cap:
		Courses.coping(s, -hx, hx, h, hz)
	for side: float in [-1.0, 1.0]:
		if ctx.get("l" if side < 0.0 else "r", false):
			Courses.quoins(s, side * hx, side, 0.0, h - 0.16, hz)
		var corner: Vector3 = ctx.get("corner_l" if side < 0.0 else "corner_r", Vector3.ZERO)
		if corner != Vector3.ZERO:
			Courses.corner_pile(s, side, hx, hz, corner, h)
	Courses.proud(s, hx, h, hz, Rect2(-r - 0.5, 0.0, ow + 1.0, oh + 0.5), 0.12)
	if ctx.get("ground", false):
		Rubble.footing(s, hx, hz, Rect2(-r, 0.0, ow, oh), 0.0)
	return s


static func stairs(w: float, tread: float, steps: int, rise: float, skirt: float, ctx: Dictionary, label: String) -> KitSkin:
	var s := KitSkin.new("stairs%s%.2f%d" % [label, w, steps])
	var hx: float = w * 0.5
	var riser: float = rise / float(steps)
	var across: int = clampi(roundi(w / 0.85), 1, 5)
	for i: int in steps:
		var top: float = riser * float(i + 1)
		var zf: float = -tread * float(i)
		var zb: float = zf - tread
		var low: float = -skirt
		s.quad(Vector3(hx, low, zf), Vector3(hx, low, zb), Vector3(hx, top - 0.01, zb), Vector3(hx, top - 0.01, zf))
		s.quad(Vector3(-hx, low, zb), Vector3(-hx, low, zf), Vector3(-hx, top - 0.01, zf), Vector3(-hx, top - 0.01, zb))
		s.quad(Vector3(-hx, top - riser, zf), Vector3(hx, top - riser, zf), Vector3(hx, top - 0.01, zf), Vector3(-hx, top - 0.01, zf), KitSkin.DRESSED)
		s.quad(Vector3(-hx, top - 0.01, zf), Vector3(hx, top - 0.01, zf), Vector3(hx, top - 0.01, zb), Vector3(-hx, top - 0.01, zb), KitSkin.DRESSED)
		var x: float = -hx - 0.015
		var span: float = w + 0.03
		for k: int in across:
			var wide: float = span / float(across) if k == across - 1 else span / float(across) * s.rng.randf_range(0.8, 1.2)
			if k == across - 1:
				wide = hx + 0.015 - x
			s.stone(Basis.IDENTITY, Vector3(x + wide * 0.5, top - riser * 0.5 + 0.006, zf + 0.022 - (tread + 0.03) * 0.5),
					Vector3(wide * 0.995, riser + 0.008, tread + 0.03))
			x += wide
	var last: float = -tread * float(steps)
	s.quad(Vector3(hx, -skirt, last), Vector3(-hx, -skirt, last), Vector3(-hx, rise - 0.01, last), Vector3(hx, rise - 0.01, last))
	if ctx.get("ground", false) and steps > 3:
		for side: float in [-1.0, 1.0]:
			for i: int in 3:
				s.stone(Rubble.turned(s, 0.6), Vector3(side * (hx - 0.01), 0.03, -s.rng.randf_range(0.2, tread * float(steps))), Rubble.lump(s, 0.12, 0.2), -1.0, 0.2)
	return s


## A floor keeps its exact top; only its rim is worked.
static func slab(size: Vector3, label: String) -> KitSkin:
	var s := KitSkin.new("slab%s%s" % [label, size])
	s.units_far = true
	s.block(Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), size, 0.02, KitSkin.MASONRY)
	return s


## A triangle wall. The roof lies on its slopes, so nothing is laid there.
static func gable(w: float, rise: float, t: float, label: String) -> KitSkin:
	var s := KitSkin.new("gable%s%.2f" % [label, w])
	var hx: float = w * 0.5
	var hz: float = t * 0.5
	var apex := Vector3(0.0, rise, 0.0)
	var dz := Vector3(0.0, 0.0, hz)
	var l := Vector3(-hx, 0.0, 0.0)
	var r := Vector3(hx, 0.0, 0.0)
	s.quad(l + dz, r + dz, apex + dz, apex + dz)
	s.quad(r - dz, l - dz, apex - dz, apex - dz)
	s.quad(r + dz, r - dz, apex - dz, apex + dz)
	s.quad(l - dz, l + dz, apex + dz, apex - dz)
	for _i: int in roundi(w * rise * 0.12):
		var y: float = s.rng.randf_range(0.2, rise * 0.7)
		var reach: float = hx * (1.0 - y / rise) - 0.4
		if reach > 0.1:
			Courses.one_proud(s, s.rng.randf_range(-reach, reach), y, hz, 1.0 if s.rng.randf() < 0.5 else -1.0)
	return s
