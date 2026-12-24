extends RefCounted
## A plank door standing open in a hole in a wall: boards on three ledges with a brace between them, iron straps on the
## weather side, a ring to pull it by, and an oak frame round the hole. Set at the middle of the threshold, +Z out of
## the house; it swings outwards. A wide hole gets a pair. `broken` leaves it hanging off one hinge with boards gone.
## The leaf is solid; the frame is not, so the way in stays as wide as the hole.

const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const THICK := 0.05


static func door(p: Dictionary, name: String) -> Dictionary:
	var w: float = Forms.f(p, "w", 1.2)
	var h: float = Forms.f(p, "h", 2.3)
	var t: float = Forms.f(p, "t", 0.4)
	var broken: bool = bool(p.get("broken", false))
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("door%s%d" % [name, int(p.get("seed", 1))])
	var iron: KitSkin = Forms.skin("dooriron")
	var half: float = w * 0.5
	var upright := Basis(Vector3.BACK, PI * 0.5)
	for side: float in [-1.0, 1.0]:
		s.beam(Transform3D(upright, Vector3(side * (half - 0.03), h * 0.5, t * 0.5 - 0.05)), Vector3(h, 0.08, 0.14), 0.01, 0.4)
	s.beam(Forms.at(0.0, h - 0.04, t * 0.5 - 0.05), Vector3(w + 0.1, 0.1, 0.15), 0.01, 0.42)
	var pair: bool = w > 1.9
	var sides: Array = [-1.0, 1.0] if pair else [Forms.f(p, "side", 1.0)]
	for side: float in sides:
		var wide: float = (half if pair else w) - 0.03
		var swing: float = deg_to_rad(Forms.f(p, "swing", 150.0)) + s.rng.randf_range(-0.07, 0.07)
		var hang: float = 0.0 if not broken else s.rng.randf_range(0.06, 0.11)
		var leaf := Transform3D(Basis(Vector3.UP, side * swing) * Basis(Vector3.BACK, side * hang), Vector3(side * half, 0.0, t * 0.5 + 0.07))
		_leaf(s, iron, b, leaf, -side, wide, h - 0.1, broken)
	return Forms.piece("door", b, [[s, "planks"], [iron, "iron"]])


## One leaf from its hinge at the origin along `to` X, its weather side at +Z.
static func _leaf(s: KitSkin, iron: KitSkin, b: StructureMeshBuilder, x: Transform3D, to: float, w: float, h: float, broken: bool) -> void:
	var upright := Basis(Vector3.BACK, PI * 0.5)
	b.add_box(x * Forms.at(to * w * 0.5, h * 0.5, 0.0), Vector3(w, h, 0.1))
	var boards: int = maxi(4, roundi(w / 0.2))
	var each: float = w / float(boards)
	for k: int in boards:
		var top: float = h
		var foot: float = 0.02 + s.rng.randf_range(0.0, 0.015)
		if broken:
			if k > 0 and k < boards - 1 and s.rng.randf() < 0.22: # the hinge board and the one with the ring stay
				continue
			top -= s.rng.randf_range(0.0, 0.5) if s.rng.randf() < 0.5 else 0.0
			foot += s.rng.randf_range(0.0, 0.3)
		s.beam(x * Transform3D(upright, Vector3(to * each * (float(k) + 0.5), (top + foot) * 0.5, 0.0)),
				Vector3(top - foot, each - 0.007, THICK), 0.006, s.rng.randf_range(0.36, 0.58))
	var ledges: Array[float] = [h * 0.13, h * 0.5, h * 0.87]
	for y: float in ledges:
		s.beam(x * Forms.at(to * w * 0.5, y, -THICK * 0.5 - 0.018), Vector3(w - 0.06, 0.13, 0.036), 0.007, 0.34)
	for k: int in 2:
		if broken and k == 0:
			continue
		var from := Vector2(0.12, ledges[k] + 0.06)
		var upto := Vector2(w - 0.12, ledges[k + 1] - 0.06)
		s.beam(x * Transform3D(Basis(Vector3.BACK, to * (upto - from).angle()), Vector3(to * w * 0.5, (from.y + upto.y) * 0.5, -THICK * 0.5 - 0.017)),
				Vector3(from.distance_to(upto), 0.1, 0.03), 0.006, 0.38)
	for y: float in [ledges[0], ledges[2]]:
		iron.block(x * Forms.at(to * w * 0.4, y, THICK * 0.5 + 0.006), Vector3(w * 0.8, 0.055, 0.012), 0.003, KitSkin.DRESSED)
		iron.block(x * Forms.at(0.0, y, 0.0), Vector3(0.045, 0.14, 0.09), 0.01, KitSkin.DRESSED)
		for n: int in 4:
			iron.block(x * Forms.at(to * w * (0.12 + 0.2 * float(n)), y, THICK * 0.5 + 0.016), Vector3.ONE * 0.024, 0.008, KitSkin.DRESSED)
	for face: float in [-1.0, 1.0]:
		var hub := Vector3(to * (w - 0.13), h * 0.46, face * (THICK * 0.5 + 0.012))
		iron.block(x * Transform3D(Basis.IDENTITY, hub), Vector3(0.09, 0.14, 0.014), 0.004, KitSkin.DRESSED)
		for n: int in 8:
			var a: float = TAU * float(n) / 8.0
			iron.block(x * Transform3D(Basis(Vector3.BACK, a), hub + Vector3(cos(a) * 0.06, sin(a) * 0.06 - 0.05, face * 0.016)), Vector3(0.014, 0.05, 0.014), 0.003, KitSkin.DRESSED)
