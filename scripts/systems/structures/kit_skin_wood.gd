extends RefCounted
## Timber, plaster and roof skins (G-KIT), same contract as kit_skin_stone.gd: the massing and its collision are
## untouched, nothing enters an opening, everything stays within a few centimetres of the old faces. A plank wall
## is real boards over a thin core; a plaster wall shows the frame it hangs on; a roof is lapped rows on rafters
## with a ridge that has sunk a little. Timber on plaster and under roofs is the second image of the same
## material, so none of this costs a draw call.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Courses := preload("res://scripts/systems/structures/kit_courses.gd")
const Rubble := preload("res://scripts/systems/structures/kit_rubble.gd")
const BOARD := 0.21


## `slope` lifts the top linearly from the -X end to h + slope at the +X end (a lean-to's side wall); `tops`,
## when given, are the broken heights of a ruined wall instead.
static func board_wall(w: float, h: float, t: float, opening: Dictionary, ctx: Dictionary, label: String,
		slope: float = 0.0, tops: PackedFloat32Array = PackedFloat32Array()) -> KitSkin:
	var s := KitSkin.new("boards%s%.2f%.2f" % [label, w, h])
	var hx: float = w * 0.5
	var core_z: float = maxf(t * 0.5 - 0.018, 0.008)
	var door := Rect2(hx, 0.0, 0.0, 0.0)
	if not opening.is_empty():
		var ow: float = float(opening.get("width", 1.4))
		door = Rect2(float(opening.get("offset", 0.0)) - ow * 0.5, float(opening.get("sill", 0.0)), ow, float(opening.get("height", 2.4)))
	var ruined: bool = not tops.is_empty()
	for span: Vector2 in [Vector2(-hx, door.position.x), Vector2(door.position.x, door.end.x), Vector2(door.end.x, hx)]:
		if span.y - span.x < 0.02:
			continue
		var n: int = maxi(1, roundi((span.y - span.x) / BOARD))
		var wide: float = (span.y - span.x) / float(n)
		var over: bool = span.x >= door.position.x - 0.001 and span.y <= door.end.x + 0.001 and door.size.x > 0.0
		for i: int in n:
			var x: float = span.x + wide * (float(i) + 0.5)
			var top: float = h + slope * (x - wide * 0.5 + hx) / w
			if ruined:
				top = maxf(0.25, Rubble.crest_at(tops, (x + hx) / w) + s.rng.randf_range(-0.35, 0.12))
				if s.rng.randf() < 0.06:
					continue
			elif ctx.get("top", false):
				top -= s.rng.randf_range(0.0, 0.05)
			if over:
				_board(s, x, wide, door.end.y, top, t, ruined)
				_board(s, x, wide, 0.0, door.position.y, t, false)
			else:
				_board(s, x, wide, 0.0, top, t, ruined)
	# The core closes the gaps and is what stands at a distance.
	if ruined:
		var n: int = tops.size()
		for i: int in n:
			var xa: float = -hx + w * float(i) / float(n)
			_core(s, xa, xa + w / float(n), 0.0, maxf(0.15, tops[i] - 0.45), core_z)
	else:
		_core(s, -hx, door.position.x, 0.0, h - 0.03, core_z)
		if door.size.x > 0.0:
			_core(s, door.end.x, hx, 0.0, h - 0.03, core_z)
			_core(s, door.position.x, door.end.x, door.end.y + 0.005, h - 0.03, core_z)
			_core(s, door.position.x, door.end.x, 0.0, door.position.y - 0.005, core_z)
	var face: float = t * 0.5 + 0.02
	var low: float = tops[tops.size() - 1] if ruined else h
	if h > 1.2:
		for y: float in [h * 0.2, h * 0.82]:
			for span: Vector2 in [Vector2(-hx, door.position.x), Vector2(door.end.x, hx)]:
				var level: bool = y < door.position.y - 0.1 or y > door.end.y + 0.1
				var a: float = -hx if level else span.x
				var b: float = hx if level else span.y
				if b - a > 0.3 and (not ruined or y < low):
					s.beam(_at((a + b) * 0.5, y, -face + 0.005), Vector3(b - a - 0.01, 0.13, 0.05), 0.01)
				if level:
					break
	if door.size.x > 0.0:
		_door_frame(s, door, h, t)
	return s


static func plaster_wall(w: float, h: float, t: float, opening: Dictionary, ctx: Dictionary, label: String, slope: float = 0.0) -> KitSkin:
	var s := KitSkin.new("plaster%s%.2f%.2f" % [label, w, h])
	var hx: float = w * 0.5
	var hz: float = t * 0.5
	var deep: float = t + 0.05
	s.top_y = h if ctx.get("top", false) else INF
	var door := Rect2()
	if opening.is_empty():
		Courses.faces(s, -hx, hx, 0.0, h, hz)
	else:
		var ow: float = float(opening.get("width", 1.4))
		var sill: float = float(opening.get("sill", 0.0))
		door = Rect2(float(opening.get("offset", 0.0)) - ow * 0.5, sill, ow, minf(float(opening.get("height", 2.4)), h - sill))
		Courses.faces_round(s, hx, h, hz, door)
		_door_frame(s, door, h, t)
	Courses.shell(s, hx, 0.0, h, hz)
	if slope > 0.001:
		_wedge(s, hx, h, slope, hz)
	if h < 1.4:
		return s
	var wood: float = 0.15
	s.beam(_at(0.0, h - wood * 0.5, 0.0), Vector3(w, wood, deep), 0.012)
	var posts: Array[float] = [-hx + wood * 0.5, hx - wood * 0.5]
	var bays: int = maxi(1, roundi(w / 1.7))
	for i: int in range(1, bays):
		posts.append(-hx + w * float(i) / float(bays))
	posts.sort()
	for x: float in posts:
		if door.size.x > 0.0 and x > door.position.x - 0.2 and x < door.end.x + 0.2:
			continue
		s.beam(_at(x, h * 0.5 - wood * 0.5, 0.0), Vector3(wood, h - wood, deep - 0.012), 0.012)
	for i: int in posts.size() - 1:
		var a: float = posts[i] + wood * 0.5
		var b: float = posts[i + 1] - wood * 0.5
		if b - a < 0.5 or (door.size.x > 0.0 and b > door.position.x - 0.1 and a < door.end.x + 0.1):
			continue
		var y: float = h * 0.46
		s.beam(_at((a + b) * 0.5, y, 0.0), Vector3(b - a, wood * 0.9, deep - 0.02), 0.012)
		var run: float = b - a
		var up: float = y - wood
		var lean: float = atan2(up, run) * (1.0 if i % 2 == 0 else -1.0)
		s.beam(Transform3D(Basis(Vector3.BACK, lean), Vector3((a + b) * 0.5, up * 0.5, 0.0)), Vector3(sqrt(run * run + up * up) * 0.96, wood * 0.8, deep - 0.026), 0.012)
	return s


## Boards under a pitched roof, cut to its slope and hidden behind a pair of rafters.
static func board_gable(w: float, rise: float, t: float, plaster: bool, label: String) -> KitSkin:
	var s := KitSkin.new("gable%s%.2f%.2f" % [label, w, rise])
	var hx: float = w * 0.5
	var core_z: float = t * 0.5 if plaster else maxf(t * 0.5 - 0.018, 0.008)
	var dz := Vector3(0.0, 0.0, core_z)
	var apex := Vector3(0.0, rise, 0.0)
	var l := Vector3(-hx, 0.0, 0.0)
	var r := Vector3(hx, 0.0, 0.0)
	s.quad(l + dz, r + dz, apex + dz, apex + dz)
	s.quad(r - dz, l - dz, apex - dz, apex - dz)
	s.quad(r + dz, r - dz, apex - dz, apex + dz)
	s.quad(l - dz, l + dz, apex + dz, apex - dz)
	if not plaster:
		var n: int = maxi(2, roundi(w / BOARD))
		var wide: float = w / float(n)
		for i: int in n:
			var x: float = -hx + wide * (float(i) + 0.5)
			_board(s, x, wide, 0.0, rise * (1.0 - (absf(x) + wide * 0.5) / hx), t, false)
	var deep: float = t + 0.07
	var slope_len: float = sqrt(hx * hx + rise * rise)
	var phi: float = atan2(rise, hx)
	for side: float in [-1.0, 1.0]:
		var inward := Vector3(-side * sin(phi), -cos(phi), 0.0) * 0.075
		s.beam(Transform3D(Basis(Vector3.BACK, -side * phi), Vector3(side * hx * 0.5, rise * 0.5, 0.0) + inward), Vector3(slope_len - 0.1, 0.13, deep), 0.012)
	s.beam(_at(0.0, 0.08, 0.0), Vector3(w - 0.2, 0.15, deep + 0.01), 0.012)
	if rise > 1.2:
		s.beam(_at(0.0, rise * 0.5 - 0.06, 0.0), Vector3(0.14, rise - 0.3, deep - 0.01), 0.012)
		s.beam(_at(0.0, rise * 0.46, 0.0), Vector3(w * 0.5, 0.12, deep - 0.005), 0.012)
	return s


static func frame(w: float, h: float, d: float, beam: float, label: String) -> KitSkin:
	var s := KitSkin.new("frame%s%.2f%.2f" % [label, w, h])
	s.units_far = true
	var hx: float = w * 0.5 - beam * 0.5
	var hz: float = d * 0.5 - beam * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			s.beam(_at(sx * hx, h * 0.5, sz * hz), Vector3(beam, h, beam) * Vector3(s.rng.randf_range(1.0, 1.06), 1.0, s.rng.randf_range(1.0, 1.06)), 0.02)
			# Knee braces, kept to the top fifth so no head meets one.
			var arm: float = minf(0.55, h * 0.18)
			s.beam(Transform3D(Basis(Vector3.BACK, sx * PI * 0.25), Vector3(sx * (hx - arm * 0.5), h - beam - arm * 0.5, sz * hz)), Vector3(arm * 1.45, beam * 0.55, beam * 0.6), 0.015)
			s.beam(Transform3D(Basis(Vector3.RIGHT, -sz * PI * 0.25), Vector3(sx * hx, h - beam - arm * 0.5, sz * (hz - arm * 0.5))), Vector3(beam * 0.6, beam * 0.55, arm * 1.45), 0.015)
		s.beam(_at(0.0, h - beam * 0.5, sx * hz), Vector3(w + 0.1, beam, beam * 1.02), 0.02)
		s.beam(_at(sx * hx, h - beam * 0.5, 0.0), Vector3(beam, beam * 0.98, d - 2.0 * beam + 0.02), 0.02)
	return s


## A plank floor: loose boards with the exact old top, on joists that show from below.
static func floor_boards(size: Vector3, label: String) -> KitSkin:
	var s := KitSkin.new("floor%s%s" % [label, size])
	var long_x: bool = size.x >= size.z
	var run: float = size.x if long_x else size.z
	var span: float = size.z if long_x else size.x
	var turn := Basis.IDENTITY if long_x else Basis(Vector3.UP, PI * 0.5)
	Courses.faces(s, -size.x * 0.5 + 0.01, size.x * 0.5 - 0.01, 0.01, size.y - 0.012, size.z * 0.5 - 0.01)
	Courses.shell(s, size.x * 0.5 - 0.01, 0.01, size.y - 0.012, size.z * 0.5 - 0.01)
	s.quad(Vector3(-size.x * 0.5, 0.01, -size.z * 0.5), Vector3(size.x * 0.5, 0.01, -size.z * 0.5), Vector3(size.x * 0.5, 0.01, size.z * 0.5), Vector3(-size.x * 0.5, 0.01, size.z * 0.5))
	var n: int = maxi(1, roundi(span / BOARD))
	var wide: float = span / float(n)
	for i: int in n:
		var short: float = s.rng.randf_range(0.0, 0.04)
		s.beam(Transform3D(turn, turn * Vector3(s.rng.randf_range(-0.01, 0.01), size.y * 0.5 - s.rng.randf_range(0.0, 0.004), -span * 0.5 + wide * (float(i) + 0.5))),
				Vector3(run - short, size.y, wide * 0.97), 0.008)
	if size.y <= 0.2 and span > 1.0:
		var joists: int = maxi(2, roundi(run / 0.9))
		for i: int in joists:
			s.beam(Transform3D(turn, turn * Vector3(run * ((float(i) + 0.5) / float(joists) - 0.5), -0.045, 0.0)), Vector3(0.11, 0.1, span - 0.04), 0.012)
	return s


static func step_boards(w: float, tread: float, steps: int, rise: float, skirt: float, label: String) -> KitSkin:
	var s := KitSkin.new("steps%s%.2f%d" % [label, w, steps])
	var hx: float = w * 0.5
	var riser: float = rise / float(steps)
	for i: int in steps:
		var top: float = riser * float(i + 1)
		var zf: float = -tread * float(i)
		var zb: float = zf - tread
		s.quad(Vector3(hx - 0.02, -skirt, zf), Vector3(hx - 0.02, -skirt, zb), Vector3(hx - 0.02, top - 0.02, zb), Vector3(hx - 0.02, top - 0.02, zf))
		s.quad(Vector3(-hx + 0.02, -skirt, zb), Vector3(-hx + 0.02, -skirt, zf), Vector3(-hx + 0.02, top - 0.02, zf), Vector3(-hx + 0.02, top - 0.02, zb))
		s.quad(Vector3(-hx, top - riser, zf), Vector3(hx, top - riser, zf), Vector3(hx, top - 0.01, zf), Vector3(-hx, top - 0.01, zf), KitSkin.MASONRY, 0.25)
		s.quad(Vector3(-hx, top - 0.02, zf), Vector3(hx, top - 0.02, zf), Vector3(hx, top - 0.02, zb), Vector3(-hx, top - 0.02, zb))
		s.beam(_at(0.0, top - 0.03, zf + 0.02 - (tread + 0.02) * 0.5), Vector3(w + s.rng.randf_range(-0.01, 0.03), 0.06, tread + 0.02), 0.01)
	var last: float = -tread * float(steps)
	s.quad(Vector3(hx, -skirt, last), Vector3(-hx, -skirt, last), Vector3(-hx, rise - 0.02, last), Vector3(hx, rise - 0.02, last))
	return s


static func _board(s: KitSkin, x: float, wide: float, ya: float, yb: float, t: float, snapped_end: bool) -> void:
	if yb - ya < 0.06:
		return
	var lean: float = s.rng.randf_range(-0.012, 0.012) if snapped_end else 0.0
	s.beam(Transform3D(Basis(Vector3.BACK, lean), Vector3(x, (ya + yb) * 0.5, s.rng.randf_range(-0.006, 0.006))), Vector3(wide * 0.97, yb - ya, t), 0.008)


static func _core(s: KitSkin, xa: float, xb: float, ya: float, yb: float, hz: float) -> void:
	if xb - xa < 0.02 or yb - ya < 0.02:
		return
	s.quad(Vector3(xa, ya, hz), Vector3(xb, ya, hz), Vector3(xb, yb, hz), Vector3(xa, yb, hz), KitSkin.MASONRY, 0.3)
	s.quad(Vector3(xb, ya, -hz), Vector3(xa, ya, -hz), Vector3(xa, yb, -hz), Vector3(xb, yb, -hz), KitSkin.MASONRY, 0.3)
	s.quad(Vector3(xa, yb, hz), Vector3(xb, yb, hz), Vector3(xb, yb, -hz), Vector3(xa, yb, -hz), KitSkin.MASONRY, 0.3)
	s.quad(Vector3(xa, ya, -hz), Vector3(xa, ya, hz), Vector3(xa, yb, hz), Vector3(xa, yb, -hz), KitSkin.MASONRY, 0.3)
	s.quad(Vector3(xb, ya, hz), Vector3(xb, ya, -hz), Vector3(xb, yb, -hz), Vector3(xb, yb, hz), KitSkin.MASONRY, 0.3)


## Two posts and a head around an opening, all of it outside the opening itself.
static func _door_frame(s: KitSkin, door: Rect2, h: float, t: float) -> void:
	var deep: float = t + 0.09
	for side: float in [-1.0, 1.0]:
		var x: float = (door.position.x if side < 0.0 else door.end.x) + side * 0.06
		s.beam(_at(x, door.get_center().y, 0.0), Vector3(0.12, door.size.y, deep), 0.015)
	if h - door.end.y > 0.12:
		s.beam(_at(door.get_center().x, door.end.y + 0.065, 0.0), Vector3(door.size.x + 0.4, 0.13, deep + 0.01), 0.015)
	if door.position.y > 0.15:
		s.beam(_at(door.get_center().x, door.position.y - 0.045, 0.0), Vector3(door.size.x + 0.3, 0.09, deep + 0.05), 0.015)


static func _wedge(s: KitSkin, hx: float, h: float, slope: float, hz: float) -> void:
	var l := Vector3(-hx, h, 0.0)
	var r := Vector3(hx, h, 0.0)
	var top := Vector3(hx, h + slope, 0.0)
	var dz := Vector3(0.0, 0.0, hz)
	s.quad(l + dz, r + dz, top + dz, top + dz)
	s.quad(r - dz, l - dz, top - dz, top - dz)
	s.quad(r + dz, r - dz, top - dz, top + dz)
	s.quad(l + dz, top + dz, top - dz, l - dz)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
