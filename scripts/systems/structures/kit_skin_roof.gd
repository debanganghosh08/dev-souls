extends RefCounted
## Roofs (G-KIT): lapped rows on boards and rafters, eaves that do not quite line up, a ridge sunk in the middle, and
## the ruined kind with a bay sagging, a bay fallen in and a bay bare to its rafters.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const LAP := 0.5
const LIP := 0.035


static func pitched_roof(w: float, d: float, rise: float, t: float, overhang: float, label: String) -> KitSkin:
	var s := KitSkin.new("roof%s%.2f%.2f" % [label, w, d])
	var full: float = w + 2.0 * overhang
	var sag: float = minf(0.10, full * 0.012)
	for side: float in [-1.0, 1.0]:
		_slope(s, _frame(0.0, d, rise, side, 0.0), full, _length(d, rise, overhang), t, sag, sag, true)
	_ridge(s, 0.0, full, rise + t * 0.6, sag)
	return s


## The massing's own bays: one slope whole; on the other a bay sagging, one fallen inside, one bare to its rafters.
static func collapsed_roof(w: float, d: float, rise: float, t: float, sag_angle: float, fallen: Transform3D, fallen_size: Vector3, label: String) -> KitSkin:
	var s := KitSkin.new("ruinroof%s%.2f%.2f" % [label, w, d])
	var overhang: float = 0.3
	var full: float = w + 2.0 * overhang
	var bay: float = full / 3.0
	var length: float = _length(d, rise, overhang)
	var sag: float = minf(0.12, full * 0.016)
	_slope(s, _frame(0.0, d, rise, -1.0, 0.0), full, length, t, sag, sag, true)
	_slope(s, _frame(-bay, d, rise, 1.0, sag_angle), bay, length, t, 0.05, 0.0, true, 0.35)
	_slope(s, Transform3D(fallen.basis, fallen.origin - fallen.basis.y * t * 0.5 - fallen.basis.z * fallen_size.z * 0.5), fallen_size.x, fallen_size.z, t, 0.06, 0.0, false, 0.3)
	var bare: Transform3D = _frame(bay, d, rise, 1.0, 0.0)
	for k: int in 4:
		var x: float = bay * ((float(k) + 0.5) / 4.0 - 0.5)
		var run: float = length * (s.rng.randf_range(0.45, 0.8) if k == 1 else s.rng.randf_range(0.92, 1.02))
		s.beam(bare * Transform3D(Basis(Vector3.UP, s.rng.randf_range(-0.03, 0.03)), Vector3(x, 0.03, run * 0.5)), Vector3(0.13, 0.15, run), 0.018)
	for y: float in [0.3, 0.62]:
		s.beam(bare * _at(-bay * 0.18, 0.11, length * y), Vector3(bay * 0.6, 0.05, 0.09), 0.01)
	_ridge(s, 0.0, full, rise + t * 0.6, sag)
	return s


static func lean_roof(w: float, d: float, drop: float, t: float, overhang: float, label: String) -> KitSkin:
	var s := KitSkin.new("lean%s%.2f%.2f" % [label, w, d])
	var phi: float = atan2(drop, d)
	var frame := Transform3D(Basis(Vector3.RIGHT, phi), Vector3(0.0, 0.0, -d * 0.5))
	frame.origin -= frame.basis.z * overhang
	_slope(s, frame, w + 2.0 * overhang, sqrt(drop * drop + d * d) + 2.0 * overhang, t, 0.04, 0.0, true)
	s.beam(_at(0.0, -0.07, -d * 0.5), Vector3(w, 0.14, 0.14), 0.015)
	return s


## Ridge at the origin, +Z running down the slope, +Y out of the roof: the frame the slab was built in.
static func _frame(x: float, d: float, rise: float, side: float, extra: float) -> Transform3D:
	var phi: float = atan2(rise, d * 0.5) + extra
	var down := Vector3(0.0, -sin(phi), side * cos(phi))
	var out := Vector3(0.0, cos(phi), side * sin(phi))
	return Transform3D(Basis(out.cross(down), out, down), Vector3(x, rise, 0.0))


static func _length(d: float, rise: float, overhang: float) -> float:
	return sqrt(rise * rise + d * d * 0.25) + overhang


## Lapped rows from eave to ridge, each row's foot standing LIP proud of the one below, over boards and rafters.
## `sag` sinks the middle of the slope, `ridge_sag` the middle of the ridge; `holes` is the share of slates gone.
static func _slope(s: KitSkin, frame: Transform3D, width: float, length: float, t: float, sag: float, ridge_sag: float,
		rafters: bool, holes: float = 0.05) -> void:
	var rows: int = maxi(2, roundi(length / LAP))
	var cells: int = maxi(2, roundi(width / 0.62))
	var hx: float = width * 0.5
	var step: float = length / float(rows)
	var wide: float = width / float(cells)
	var foot := PackedVector3Array()
	var head := PackedVector3Array()
	for r: int in rows:
		foot.clear()
		head.clear()
		var eave: bool = r == rows - 1
		var z0: float = step * float(r)
		for c: int in cells + 1:
			var x: float = -hx + wide * float(c)
			var z1: float = z0 + step + s.rng.randf_range(-0.05, 0.05 if eave else 0.02)
			foot.append(Vector3(x, t + _dip(x, z1, hx, length, sag, ridge_sag), z1))
			head.append(Vector3(x, t + _dip(x, z0, hx, length, sag, ridge_sag), z0))
		foot = frame * foot
		head = frame * head
		var drop: Vector3 = frame.basis.y * (t * 0.9 + LIP if eave else LIP + 0.02)
		for c: int in cells:
			var gone: bool = s.rng.randf() < holes
			var lift: Vector3 = frame.basis.y * (0.004 if gone else LIP + s.rng.randf_range(-0.008, 0.012))
			var a: Vector3 = foot[c] + lift
			var b: Vector3 = foot[c + 1] + lift
			s.quad(a, b, head[c + 1], head[c], KitSkin.DRESSED if gone else KitSkin.MASONRY, 0.3 if gone else s.rng.randf_range(0.38, 0.62))
			s.quad(a - drop, b - drop, b, a, KitSkin.MASONRY, 0.25)
	# Underside, and a closing face at both verges behind the barge boards.
	var bends: int = maxi(1, roundi(width / 2.0))
	for i: int in bends:
		var xa: float = -hx + width * float(i) / float(bends)
		var xb: float = xa + width / float(bends)
		var ya0: float = _dip(xa, 0.0, hx, length, sag, ridge_sag)
		var yb0: float = _dip(xb, 0.0, hx, length, sag, ridge_sag)
		var ya1: float = _dip(xa, length, hx, length, sag, ridge_sag)
		var yb1: float = _dip(xb, length, hx, length, sag, ridge_sag)
		s.quad(frame * Vector3(xa, ya0, 0.0), frame * Vector3(xb, yb0, 0.0), frame * Vector3(xb, yb1, length - 0.05), frame * Vector3(xa, ya1, length - 0.05), KitSkin.DRESSED, 0.35)
	for side: float in [-1.0, 1.0]:
		var x: float = side * hx
		var p: Array[Vector3] = [Vector3(x, 0.0, 0.0), Vector3(x, 0.0, length), Vector3(x, t, length), Vector3(x, t, 0.0)]
		if side > 0.0:
			p.reverse()
		s.quad(frame * p[0], frame * p[1], frame * p[2], frame * p[3], KitSkin.DRESSED, 0.35)
		s.beam(frame * _at(side * (hx - 0.005), t * 0.5 - 0.01, length * 0.5), Vector3(0.045, t + 0.09, length + 0.01), 0.008)
	if rafters:
		var n: int = maxi(2, roundi(width / 1.05))
		for i: int in n:
			var x: float = -hx + 0.12 + (width - 0.24) * float(i) / float(n - 1)
			var run: float = length + s.rng.randf_range(0.0, 0.05)
			s.beam(frame * _at(x, _dip(x, length * 0.5, hx, length, sag, ridge_sag) - 0.035, run * 0.5), Vector3(0.09, 0.1, run), 0.01)


static func _dip(x: float, z: float, hx: float, length: float, sag: float, ridge_sag: float) -> float:
	var f: float = x / hx
	var across: float = 1.0 - f * f
	var k: float = clampf(z / length, 0.0, 1.0)
	return -across * (ridge_sag * (1.0 - k) + sag * 0.5 * sin(PI * k)) + 0.012 * sin(x * 2.7 + z * 1.9)


static func _ridge(s: KitSkin, x: float, full: float, y: float, sag: float) -> void:
	var n: int = maxi(3, roundi(full / 0.7))
	var wide: float = full / float(n)
	for i: int in n:
		var at: float = -full * 0.5 + wide * (float(i) + 0.5)
		var f: float = at / (full * 0.5)
		var slope: float = 2.0 * sag * f / (full * 0.5)
		s.beam(Transform3D(Basis(Vector3.BACK, slope + s.rng.randf_range(-0.02, 0.02)), Vector3(x + at, y - sag * (1.0 - f * f) + 0.02, 0.0)), Vector3(wide * 1.03, 0.13, 0.2), 0.03)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
