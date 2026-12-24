extends RefCounted
## What the rooms of a great keep are made of (data/structures/castle_morrow_keep.json): flights carried on a wall,
## windows seen from inside, a fireplace, a lord's seat, timber floors from below, tables and books. Same contract as
## the other kits: origin at the base centre, +Y up, a piece on a wall stands on z = 0 and faces +Z. {} for a kind this
## file does not own.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const DRESSED := KitSkin.DRESSED
const I := Transform3D.IDENTITY


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	var mat: String = str(p.get("mat", "blocks"))
	match kind:
		"flight":
			return flight(Forms.f(p, "w", 1.3), Forms.f(p, "rise", 6.0), Forms.f(p, "tread", 0.35), Forms.f(p, "rail", 0.0), mat, name)
		"day_window":
			return day_window(Forms.f(p, "w", 1.0), Forms.f(p, "h", 3.0), p, mat, name)
		"great_hearth":
			return great_hearth(Forms.f(p, "w", 3.2), p, mat, name)
		"throne":
			return throne(mat, name)
		"joists":
			return joists(Forms.f(p, "w", 13.2), Forms.f(p, "d", 13.2), int(p.get("beams", 4)), name)
		"trestle":
			return trestle(Forms.f(p, "w", 4.0), Forms.f(p, "d", 1.0), bool(p.get("over", false)), name)
		"bookcase":
			return bookcase(Forms.f(p, "w", 1.8), Forms.f(p, "h", 2.4), int(p.get("seed", 1)), name)
	return {}


## A flight carried on the wall beside it, climbing toward -Z from its foot at the origin: treads on a raking slab, and
## on the open side (`rail` -1 or 1, along X) a parapet as high as a hip.
static func flight(w: float, rise: float, tread: float, rail: float, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("flight%s%.2f" % [name, rise])
	var n: int = maxi(1, roundi(rise / StructureKit.DEFAULT_RISER))
	var riser: float = rise / float(n)
	var pitch: float = atan2(riser, tread)
	var slope := Basis(Vector3.RIGHT, pitch)
	var long: float = Vector2(rise, tread * float(n)).length()
	var mid := Vector3(0.0, rise * 0.5, -tread * float(n) * 0.5)
	s.block(Transform3D(slope, mid - slope.y * 0.33), Vector3(w, 0.42, long), 0.02, DRESSED, 0.42)
	for i: int in n:
		var top: float = riser * float(i + 1)
		var z: float = -tread * (float(i) + 0.5)
		s.block(Forms.at(s.rng.randf_range(-0.01, 0.01), top - riser * 0.5 - 0.02, z + 0.01), Vector3(w, riser + 0.04, tread + 0.05), 0.022, DRESSED, s.rng.randf_range(0.42, 0.62))
		b.add_box(Forms.at(0.0, maxf(top - 0.35, top * 0.5), z), Vector3(w, minf(0.7, top), tread))
		if rail != 0.0:
			b.add_box(Forms.at(rail * (w * 0.5 - 0.1), top + 0.45, z), Vector3(0.2, 0.9, tread))
	if rail != 0.0:
		s.block(Transform3D(slope, mid + Vector3(rail * (w * 0.5 - 0.07), 0.4, 0.0)), Vector3(0.24, 1.1, long), 0.02, DRESSED, 0.5)
		s.block(Transform3D(slope, mid + Vector3(rail * (w * 0.5 - 0.07), 1.0, 0.0)), Vector3(0.32, 0.12, long), 0.02, DRESSED, 0.66)
	var k: float = 0.9
	while k < tread * float(n) - 0.4:
		var y: float = k / tread * riser - 0.62
		if y > 0.4:
			s.block(Forms.at(0.0, y - 0.12, -k), Vector3(w * 0.94, 0.34, 0.3), 0.03, DRESSED, 0.56)
		k += 1.5
	return Forms.piece("flight", b, [[s, mat]])


## A tall pointed window seen from the room: a sloping sill, a splayed frame, a mullion and transom, the glass bright
## by day and nearly black at night, and the little light that comes through it.
static func day_window(w: float, h: float, p: Dictionary, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("daywin" + name)
	var pane: KitSkin = Forms.skin("daywinp")
	Forms.window(s, pane, I, w, h)
	var hw: float = w * 0.5
	var shoulder: float = h - w * 0.9
	s.block(Forms.at(0.0, -0.16, 0.12), Vector3(w + 0.6, 0.2, 0.34), 0.03, DRESSED, 0.6)
	for side: float in [-1.0, 1.0]:
		s.block(Forms.at(side * (hw + 0.2), shoulder * 0.5, 0.1), Vector3(0.2, shoulder, 0.26), 0.03, DRESSED, 0.52)
	for k: int in maxi(1, roundi(shoulder / 0.8)):
		Forms.cbox(s, Forms.at(0.0, 0.8 * float(k + 1), 0.05), Vector3(w, 0.05, 0.06), DRESSED, 0.4)
	var lights: Array = []
	var energy: float = Forms.f(p, "energy", 0.7)
	if energy > 0.0:
		lights = [{"at": [0.0, h * 0.45, 1.1], "energy": energy, "range": Forms.f(p, "range", 7.0), "flame": 0.0, "flicker": 0.0, "day": 1.0,
				"cull": Forms.f(p, "cull", 40.0), "color": [0.50, 0.63, 0.88]}]
	return Forms.piece("day_window", b, [[s, mat], [pane, "daypane"]], lights)


## A fireplace a man can stand in: jambs, a lintel in one piece, a hood going up into the wall, logs burning low.
static func great_hearth(w: float, p: Dictionary, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("hearth" + name)
	var soot: KitSkin = Forms.skin("hearthv")
	var wood: KitSkin = Forms.skin("hearthw")
	var coal: KitSkin = Forms.skin("hearthc")
	var hw: float = w * 0.5
	s.block(Forms.at(0.0, 0.06, 0.75), Vector3(w + 0.5, 0.12, 1.7), 0.02, DRESSED, 0.4)
	soot.quad(Vector3(-hw, 0.1, 0.03), Vector3(hw, 0.1, 0.03), Vector3(hw, 2.0, 0.03), Vector3(-hw, 2.0, 0.03))
	for side: float in [-1.0, 1.0]:
		for k: int in 4:
			s.block(Forms.at(side * (hw - 0.02), 0.12 + 0.44 * (float(k) + 0.5), 0.42), Vector3(0.44 if k % 2 == 0 else 0.38, 0.435, 0.84), 0.025, DRESSED, s.rng.randf_range(0.4, 0.6))
		s.block(Forms.at(side * (hw - 0.02), 1.98, 0.62), Vector3(0.5, 0.24, 1.0), 0.05, DRESSED, 0.62)
		b.add_box(Forms.at(side * (hw - 0.02), 1.0, 0.42), Vector3(0.44, 2.0, 0.84))
	s.block(Forms.at(0.0, 2.3, 0.56), Vector3(w + 0.56, 0.42, 1.08), 0.04, DRESSED, 0.6)
	s.block(Forms.at(0.0, 2.56, 0.6), Vector3(w + 0.8, 0.12, 1.24), 0.03, DRESSED, 0.68)
	Forms.frustum(s, Forms.at(0.0, 0.0, 0.0), Vector2(hw + 0.2, 1.0), Vector2(hw * 0.5, 0.35), 2.6, 5.6, KitSkin.MASONRY, 0.46)
	b.add_box(Forms.at(0.0, 3.6, 0.5), Vector3(w + 0.5, 3.0, 1.0))
	for k: int in 6:
		var a: float = wood.rng.randf_range(-0.35, 0.35)
		wood.beam(Transform3D(Basis.from_euler(Vector3(wood.rng.randf() * 3.0, a, wood.rng.randf_range(-0.12, 0.12))),
				Vector3(wood.rng.randf_range(-0.3, 0.3), 0.2 + 0.1 * float(k / 2), 0.35 + 0.16 * float(k % 3))), Vector3(w * 0.42, 0.15, 0.15), 0.04)
	for k: int in 16:
		Forms.cbox(coal, Transform3D(Basis.from_euler(Vector3(coal.rng.randf() * 3.0, coal.rng.randf() * 3.0, 0.0)),
				Vector3(coal.rng.randf_range(-0.7, 0.7), 0.15, 0.46 + coal.rng.randf_range(-0.28, 0.28))), Vector3(0.16, 0.1, 0.13), DRESSED, 0.5, true)
	b.add_box(Forms.at(0.0, 0.2, 0.45), Vector3(w * 0.5, 0.4, 0.6))
	return Forms.piece("great_hearth", b, [[s, mat], [soot, "void"], [wood, "char"], [coal, "ember"]],
			[{"at": [0.0, 0.55, 0.62], "energy": Forms.f(p, "energy", 3.4), "range": Forms.f(p, "range", 12.0), "flame": 0.8, "flicker": 0.35, "day": 1.0, "cull": 45.0}])


## The lord's seat, its back to z = 0: one block hollowed out, arms worn round, a back as high as a door, and laid
## across the arms the bar that shut the gate.
static func throne(mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("throne" + name)
	var iron: KitSkin = Forms.skin("thronei")
	s.block(Forms.at(0.0, 0.1, 0.72), Vector3(1.9, 0.2, 1.44), 0.03, DRESSED, 0.5)
	s.block(Forms.at(0.0, 0.42, 0.62), Vector3(1.34, 0.46, 0.96), 0.03, DRESSED, 0.46)
	for side: float in [-1.0, 1.0]:
		s.block(Forms.at(side * 0.68, 0.62, 0.62), Vector3(0.24, 0.86, 1.0), 0.05, DRESSED, 0.56)
		s.block(Forms.at(side * 0.68, 1.1, 0.68), Vector3(0.32, 0.14, 1.14), 0.05, DRESSED, 0.64)
		s.block(Forms.at(side * 0.72, 1.6, 0.16), Vector3(0.26, 3.0, 0.32), 0.04, DRESSED, 0.54)
		Forms.frustum(s, Forms.at(side * 0.72, 0.0, 0.16), Vector2(0.17, 0.2), Vector2(0.01, 0.01), 3.1, 3.75, DRESSED, 0.62)
	s.block(Forms.at(0.0, 1.55, 0.12), Vector3(1.24, 2.7, 0.2), 0.03, DRESSED, 0.44)
	Forms.window(s, s, Forms.at(0.0, 0.95, 0.23), 0.86, 1.9)
	Forms.frustum(s, Forms.at(0.0, 0.0, 0.13), Vector2(0.62, 0.12), Vector2(0.02, 0.1), 2.9, 3.6, DRESSED, 0.6)
	iron.block(Transform3D(Basis(Vector3.BACK, 0.05), Vector3(0.1, 1.24, 0.9)), Vector3(2.5, 0.12, 0.09), 0.012, DRESSED, 0.4)
	b.add_box(Forms.at(0.0, 0.55, 0.7), Vector3(1.7, 1.1, 1.3))
	b.add_box(Forms.at(0.0, 1.6, 0.16), Vector3(1.7, 3.2, 0.32))
	return Forms.piece("throne", b, [[s, mat], [iron, "iron"]])


## The underside of a timber floor `w` by `d`, hanging down from y = 0: great beams across X on stone corbels,
## joists along Z over them, boards above. Overhead: no collider, the slab on top has it.
static func joists(w: float, d: float, beams: int, name: String) -> Dictionary:
	var b := StructureKit.builder("timber", name)
	var s: KitSkin = Forms.skin("joists" + name)
	var stone: KitSkin = Forms.skin("joistss" + name)
	s.units_far = true
	s.quad(Vector3(-w * 0.5, -0.02, -d * 0.5), Vector3(w * 0.5, -0.02, -d * 0.5), Vector3(w * 0.5, -0.02, d * 0.5), Vector3(-w * 0.5, -0.02, d * 0.5), DRESSED, 0.25)
	var n: int = roundi(w / 0.62)
	for i: int in n:
		var x: float = -w * 0.5 + w * (float(i) + 0.5) / float(n)
		s.beam(Forms.at(x + s.rng.randf_range(-0.03, 0.03), -0.12, 0.0, PI * 0.5), Vector3(d, 0.2, 0.13), 0.012, s.rng.randf_range(0.3, 0.5))
	for k: int in beams:
		var z: float = -d * 0.5 + d * (float(k) + 0.5) / float(beams)
		s.beam(Forms.at(0.0, -0.42, z), Vector3(w, 0.42, 0.34), 0.025, s.rng.randf_range(0.34, 0.46))
		for side: float in [-1.0, 1.0]:
			stone.block(Forms.at(side * (w * 0.5 - 0.2), -0.76, z), Vector3(0.4, 0.26, 0.42), 0.04, DRESSED, 0.6)
			stone.block(Forms.at(side * (w * 0.5 - 0.12), -0.98, z), Vector3(0.24, 0.2, 0.36), 0.04, DRESSED, 0.5)
	return Forms.piece("joists", b, [[s, "timber"], [stone, "blocks"]])


## A table for twenty: boards on trestles, long side along X. `over`: thrown on its side, the boards toward +Z.
static func trestle(w: float, d: float, over: bool, name: String) -> Dictionary:
	var b := StructureKit.builder("timber", name)
	var s: KitSkin = Forms.skin("trestle%s%s" % [name, over])
	s.units_far = true
	var x: Transform3D = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(86.0)), Vector3(0.0, d * 0.5, -0.6)) if over else I
	for i: int in 4:
		s.beam(x * Forms.at(s.rng.randf_range(-0.04, 0.04), 0.76 + s.rng.randf_range(-0.004, 0.004), d * ((float(i) + 0.5) / 4.0 - 0.5)),
				Vector3(w, 0.06, d * 0.245), 0.012, s.rng.randf_range(0.36, 0.6))
	for k: int in maxi(2, roundi(w / 1.8)):
		var at: float = -w * 0.5 + 0.45 + (w - 0.9) * float(k) / float(maxi(1, roundi(w / 1.8) - 1))
		s.beam(x * Forms.at(at, 0.69, 0.0, PI * 0.5), Vector3(d * 0.86, 0.1, 0.12), 0.012, 0.4)
		for side: float in [-1.0, 1.0]:
			s.beam(x * Transform3D(Basis(Vector3.RIGHT, side * 0.24) * Basis(Vector3.BACK, PI * 0.5), Vector3(at, 0.34, side * d * 0.3)), Vector3(0.7, 0.09, 0.09), 0.012, 0.42)
		s.beam(x * Forms.at(at, 0.26, 0.0, PI * 0.5), Vector3(d * 0.66, 0.07, 0.06), 0.01, 0.45)
	if over:
		b.add_box(Forms.at(0.0, d * 0.5, 0.0), Vector3(w, d, 0.5))
	else:
		b.add_box(Forms.at(0.0, 0.4, 0.0), Vector3(w, 0.8, d))
	return Forms.piece("trestle", b, [[s, "timber"]])


## Shelves against the wall behind z = 0, most of the books still on them.
static func bookcase(w: float, h: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("timber", name)
	var s: KitSkin = Forms.skin("bookcase%s%d" % [name, seed])
	var dyes: Array[KitSkin] = [Forms.skin("booksa"), Forms.skin("booksb"), Forms.skin("booksc")]
	s.units_far = true
	var rng: RandomNumberGenerator = s.rng
	for side: float in [-1.0, 1.0]:
		s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * w * 0.5, h * 0.5, 0.18)), Vector3(h, 0.06, 0.36), 0.01, 0.4)
	s.quad(Vector3(-w * 0.5, 0.0, 0.02), Vector3(w * 0.5, 0.0, 0.02), Vector3(w * 0.5, h, 0.02), Vector3(-w * 0.5, h, 0.02), DRESSED, 0.2)
	var rows: int = roundi(h / 0.44)
	for r: int in rows + 1:
		var y: float = 0.08 + (h - 0.1) * float(r) / float(rows)
		s.beam(Forms.at(0.0, y, 0.18), Vector3(w, 0.04, 0.35), 0.008, 0.44)
		var x: float = -w * 0.5 + 0.06
		while r < rows and x < w * 0.5 - 0.1:
			var thick: float = rng.randf_range(0.03, 0.075)
			if rng.randf() < 0.16:
				x += rng.randf_range(0.08, 0.3)
				continue
			var tall: float = rng.randf_range(0.22, 0.34)
			dyes[rng.randi() % 3].beam(Transform3D(Basis(Vector3.BACK, PI * 0.5 + (rng.randf_range(-0.18, 0.0) if rng.randf() < 0.2 else 0.0)),
					Vector3(x + thick * 0.5, y + 0.02 + tall * 0.5, 0.2)), Vector3(tall, thick * 0.94, rng.randf_range(0.2, 0.27)), 0.006, rng.randf_range(0.1, 0.75))
			x += thick
	b.add_box(Forms.at(0.0, h * 0.5, 0.18), Vector3(w, h, 0.36))
	return Forms.piece("bookcase", b, [[s, "timber"], [dyes[0], "leather"], [dyes[1], "leather_red"], [dyes[2], "leather_dark"]])
