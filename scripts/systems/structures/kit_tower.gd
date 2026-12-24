extends RefCounted
## What makes four plain walls a tower: one piece laid over the outside of a square shaft of any layout. A sloped foot,
## clasping buttresses that step in as they climb, a course of cut stone at every floor, frames round the doors and
## windows the walls leave open, corbels under a gallery, and a slate spire. Nothing of it reaches into the rooms.
##
## Faces are counted 0 = +Z (the door), 1 = +X, 2 = -Z, 3 = -X. The tower layouts pierce faces 2 and 3 on even storeys
## and 0 and 1 on odd ones; `holes` says otherwise as [[face, storey], ...].

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const DRESSED := KitSkin.DRESSED
## The buttress's width along its wall, and how deep each of its three stages stands out.
const CLASP := 1.15
const OUT: Array[float] = [0.55, 0.36, 0.2]
const DEEP := 2.4


static func dress(p: Dictionary, seed: int, mat: String, name: String) -> Dictionary:
	var half: float = Forms.f(p, "half", 3.25)
	var storey: float = Forms.f(p, "storey", 3.3)
	var whole: int = int(p.get("whole", 4))
	var top: float = storey * float(whole)
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("tower%s%d" % [name, seed])
	var roof: KitSkin = Forms.skin("towerr")
	var iron: KitSkin = Forms.skin("toweri")
	s.top_y = top
	_foot(s, half, Forms.f(p, "door", 1.4))
	var cut: Array[float] = [-DEEP, top * 0.24, top * 0.6, top - 1.0]
	for k: int in 4:
		var x := Transform3D(Basis(Vector3.UP, PI * 0.5 * float(k)), Vector3.ZERO)
		for i: int in 3:
			var next: float = OUT[i + 1] if i < 2 else 0.0
			_clasp(s, x, half, OUT[i], OUT[i], cut[i] + (0.4 if i > 0 else 0.0), cut[i + 1])
			_clasp(s, x, half, OUT[i], next, cut[i + 1], cut[i + 1] + 0.4, DRESSED, 0.66)
		var tall: float = cut[1] + DEEP
		var mid: float = cut[1] - tall * 0.5
		b.add_box(x * Forms.at(half - (CLASP - OUT[0]) * 0.5, mid, half + OUT[0] * 0.5), Vector3(CLASP + OUT[0], tall, OUT[0]))
		b.add_box(x * Forms.at(half + OUT[0] * 0.5, mid, half - CLASP * 0.5), Vector3(OUT[0], tall, CLASP))
	for i: int in range(1, whole + 1):
		if i < whole or not p.has("gallery"):
			_course(s, half, storey * float(i) - 0.12)
	for hole: Array in p.get("holes", _usual(whole)):
		_frame(s, _face(int(hole[0]), half) * Forms.at(0.0, storey * float(hole[1]) + 1.1, 0.0), 0.8, 1.3, true)
	_frame(s, _face(0, half), Forms.f(p, "door", 1.4), 2.4, false)
	if p.has("gallery"):
		_corbels(s, half, Forms.f(p, "gallery", 3.7), top - 0.26)
	if p.has("spire"):
		var q: Dictionary = p["spire"]
		_spire(roof, iron, b, Forms.f(q, "half", 2.55), Forms.f(q, "at", 15.6), Forms.f(q, "h", 4.6))
	return Forms.piece("tower_dress", b, [[s, mat], [roof, "roof"], [iron, "iron"]])


static func _usual(whole: int) -> Array:
	var out: Array = []
	for i: int in whole:
		out.append_array([[2, i], [3, i]] if i % 2 == 0 else [[0, i], [1, i]])
	return out


static func _face(k: int, half: float) -> Transform3D:
	var turn := Basis(Vector3.UP, PI * 0.5 * float(k))
	return Transform3D(turn, turn * Vector3(0.0, 0.0, half))


## The wall leans out at its foot, except across the doorway.
static func _foot(s: KitSkin, half: float, door: float) -> void:
	var lo: float = half + 0.34
	for k: int in 4:
		var x := Transform3D(Basis(Vector3.UP, PI * 0.5 * float(k)), Vector3.ZERO)
		for run: Array in ([[-half, half]] if k > 0 else [[-half, -door * 0.5 - 0.2], [door * 0.5 + 0.2, half]]):
			s.quad(x * Vector3(run[0], -DEEP, lo), x * Vector3(run[1], -DEEP, lo), x * Vector3(run[1], 0.25, lo), x * Vector3(run[0], 0.25, lo))
			s.quad(x * Vector3(run[0], 0.25, lo), x * Vector3(run[1], 0.25, lo), x * Vector3(run[1], 1.0, half + 0.01), x * Vector3(run[0], 1.0, half + 0.01), DRESSED, 0.62)


## One stage of the buttress on the corner between +Z and +X: its two outer faces and the cheek beside each.
static func _clasp(s: KitSkin, x: Transform3D, half: float, out0: float, out1: float, y0: float, y1: float,
		mode: float = KitSkin.MASONRY, tone: float = 0.5) -> void:
	var a: float = half - CLASP
	var w: float = half - 0.02
	var b0: float = half + out0
	var b1: float = half + out1
	s.quad(x * Vector3(a, y0, b0), x * Vector3(b0, y0, b0), x * Vector3(b1, y1, b1), x * Vector3(a, y1, b1), mode, tone)
	s.quad(x * Vector3(b0, y0, b0), x * Vector3(b0, y0, a), x * Vector3(b1, y1, a), x * Vector3(b1, y1, b1), mode, tone)
	s.quad(x * Vector3(a, y0, w), x * Vector3(a, y0, b0), x * Vector3(a, y1, b1), x * Vector3(a, y1, w), mode, tone)
	s.quad(x * Vector3(b0, y0, a), x * Vector3(w, y0, a), x * Vector3(w, y1, a), x * Vector3(b1, y1, a), mode, tone)


static func _course(s: KitSkin, half: float, y: float) -> void:
	var a := Vector2(half, half)
	var o: Vector2 = a + Vector2(0.11, 0.11)
	Forms.frustum(s, Transform3D.IDENTITY, a, o, y - 0.08, y, DRESSED, 0.42)
	Forms.frustum(s, Transform3D.IDENTITY, o, o, y, y + 0.16, DRESSED, 0.6)
	Forms.frustum(s, Transform3D.IDENTITY, o, a, y + 0.16, y + 0.28, DRESSED, 0.68)


## Cut stone round an opening `w` by `h`, its foot at the origin: long and short blocks up the sides, a lintel with a
## keystone, a hood to throw the rain off, and a sill if it is a window.
static func _frame(s: KitSkin, x: Transform3D, w: float, h: float, sill: bool) -> void:
	var hw: float = w * 0.5
	var courses: int = maxi(4, roundi(h / 0.32))
	var each: float = h / float(courses)
	var lintel: float = 0.34 if sill else 0.46
	for side: float in [-1.0, 1.0]:
		for i: int in courses:
			var wide: float = 0.34 if i % 2 == 0 else 0.2
			Forms.cbox(s, x * Forms.at(side * (hw + wide * 0.5), each * (float(i) + 0.5), 0.05), Vector3(wide, each - 0.012, 0.16), DRESSED,
					0.52 + 0.08 * float(i % 2), true)
	Forms.cbox(s, x * Forms.at(0.0, h + lintel * 0.5, 0.05), Vector3(w + 0.68, lintel, 0.16), DRESSED, 0.58, true)
	Forms.cbox(s, x * Forms.at(0.0, h + lintel * 0.5, 0.09), Vector3(0.24, lintel + 0.08, 0.2), DRESSED, 0.66, true)
	Forms.cbox(s, x * Forms.at(0.0, h + lintel + 0.06, 0.12), Vector3(w + 0.9, 0.12, 0.34), DRESSED, 0.68, true)
	if sill:
		Forms.cbox(s, x * Forms.at(0.0, -0.09, 0.11), Vector3(w + 0.5, 0.18, 0.34), DRESSED, 0.66, true)


## Two stepped blocks under the gallery's lip, `lip` out from the middle, every eighty centimetres.
static func _corbels(s: KitSkin, half: float, lip: float, y: float) -> void:
	var out: float = lip - half
	var n: int = maxi(3, roundi(half * 2.0 / 0.82))
	for k: int in 4:
		var x: Transform3D = _face(k, half)
		for i: int in n + 1:
			var at: float = lerpf(-half + 0.12, half - 0.12, float(i) / float(n))
			Forms.cbox(s, x * Forms.at(at, y - 0.14, out * 0.45), Vector3(0.27, 0.28, out * 0.9), DRESSED, 0.6, true)
			Forms.cbox(s, x * Forms.at(at, y - 0.4, out * 0.26), Vector3(0.27, 0.26, out * 0.52), DRESSED, 0.52, true)


## Four slopes of slate with a kick at the eaves, a boarded soffit and an iron point.
static func _spire(roof: KitSkin, iron: KitSkin, b: StructureMeshBuilder, half: float, y: float, h: float) -> void:
	var x := Transform3D.IDENTITY
	var eave: float = half + 0.42
	Forms.cbox(roof, Forms.at(0.0, y + 0.02, 0.0), Vector3(eave * 2.0, 0.12, eave * 2.0), KitSkin.MASONRY, 0.35, true)
	Forms.frustum(roof, x, Vector2(eave, eave), Vector2(half * 0.8, half * 0.8), y + 0.08, y + 0.75)
	Forms.frustum(roof, x, Vector2(half * 0.8, half * 0.8), Vector2(0.05, 0.05), y + 0.75, y + h)
	Forms.cbox(iron, Forms.at(0.0, y + h + 0.6, 0.0), Vector3(0.07, 1.5, 0.07))
	Forms.cbox(iron, Forms.at(0.0, y + h + 0.85, 0.0), Vector3(0.62, 0.06, 0.06), KitSkin.MASONRY, 0.5, true)
	b.add_box(Forms.at(0.0, y + 0.35, 0.0), Vector3(eave * 2.0, 0.7, eave * 2.0))
	b.add_box(Forms.at(0.0, y + 0.7 + (h - 0.7) * 0.25, 0.0), Vector3(half * 1.2, (h - 0.7) * 0.5, half * 1.2))
