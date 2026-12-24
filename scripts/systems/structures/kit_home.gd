extends RefCounted
## What makes a room somebody's: a hearth with a pot over it, a dresser of crockery, a table laid for supper, a
## barrel, a chest, things hung to dry, a rug, sacks, tools by the door, pews. Same contract as kit_burial.gd, whose
## chain ends here. A piece for a wall stands on z = 0 and faces +Z. tools/furnish_houses.py says what stands where.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const Furniture := preload("res://scripts/systems/structures/kit_furniture.gd")
const Small := preload("res://scripts/systems/structures/kit_home_small.gd")
const DRESSED := KitSkin.DRESSED
const I := Transform3D.IDENTITY


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	var seed: int = int(p.get("seed", 1))
	match kind:
		"fireplace":
			return fireplace(Forms.f(p, "w", 1.1), Forms.f(p, "h", 2.6), p, str(p.get("mat", "stone")), name)
		"dresser":
			return dresser(Forms.f(p, "w", 1.2), Forms.f(p, "h", 1.8), seed, name)
		"wall_shelf":
			return wall_shelf(Forms.f(p, "w", 1.0), seed, name)
		"laid_table":
			return laid_table(Forms.f(p, "w", 1.4), Forms.f(p, "d", 0.8), seed, p, name)
		"stool":
			return stool(seed, name)
		"barrel":
			return barrel(Forms.f(p, "radius", 0.3), Forms.f(p, "h", 0.85), seed, name)
		"chest":
			return chest(Forms.f(p, "w", 0.95), seed, name)
		"pew":
			return pew(Forms.f(p, "w", 2.4), name)
	return Small.make(kind, p, name)


## `extra` surfaces are [Tube, material] pairs, painted by vertex colour.
static func _done(kind: String, b: StructureMeshBuilder, skins: Array, extra: Array = [], lights: Array = []) -> Dictionary:
	var out: Dictionary = Forms.piece(kind, b, skins, lights)
	for part: Array in extra:
		(part[0] as Tube).commit(Furniture.material(str(part[1])), out["drawn"] as ArrayMesh)
	return out


## Jambs, a smoked beam for a lintel with a shelf over it, a breast tapering to the ceiling `h` up, a fire on the
## slab and a pot on a crane. `w` is the opening.
static func fireplace(w: float, h: float, p: Dictionary, mat: String, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("fireplace" + name)
	var soot: KitSkin = Forms.skin("fireplacev")
	var wood: KitSkin = Forms.skin("fireplacew")
	var burnt: KitSkin = Forms.skin("fireplacel")
	var coal: KitSkin = Forms.skin("fireplacec")
	var iron: KitSkin = Forms.skin("fireplacei")
	var hw: float = w * 0.5
	var deep: float = 0.56
	var over: float = 1.16
	s.units_far = true
	wood.units_far = true
	s.block(Forms.at(0.0, 0.04, 0.45), Vector3(w + 0.7, 0.08, 0.9), 0.02, DRESSED, 0.36)
	soot.quad(Vector3(-hw, 0.05, 0.05), Vector3(hw, 0.05, 0.05), Vector3(hw, over + 0.1, 0.05), Vector3(-hw, over + 0.1, 0.05))
	for side: float in [-1.0, 1.0]:
		for k: int in 4:
			var tall: float = (over - 0.08) / 4.0
			s.stone(Basis.IDENTITY, Vector3(side * (hw + 0.14), 0.08 + tall * (float(k) + 0.5), deep * 0.5),
					Vector3(0.3 if k % 2 == 0 else 0.26, tall - 0.012, deep + (0.03 if k % 2 == 0 else 0.0)))
		b.add_box(Forms.at(side * (hw + 0.14), over * 0.5, deep * 0.5), Vector3(0.3, over, deep))
	wood.beam(Forms.at(0.0, over + 0.1, deep * 0.5 + 0.06), Vector3(w + 0.66, 0.2, deep + 0.06), 0.02, 0.16)
	wood.beam(Forms.at(0.0, over + 0.225, deep * 0.5 + 0.1), Vector3(w + 0.8, 0.045, deep + 0.18), 0.01, 0.4)
	Forms.frustum(s, Forms.at(0.0, 0.0, 0.27), Vector2(hw + 0.26, 0.3), Vector2(hw * 0.62, 0.24), over + 0.24, h, KitSkin.MASONRY, 0.5)
	b.add_box(Forms.at(0.0, (over + h) * 0.5, deep * 0.4), Vector3(w + 0.5, h - over, deep * 0.8))
	b.add_box(Forms.at(0.0, 0.2, 0.3), Vector3(w * 0.8, 0.4, 0.44))
	for k: int in 5:
		burnt.beam(Transform3D(Basis.from_euler(Vector3(burnt.rng.randf() * 3.0, burnt.rng.randf_range(-0.5, 0.5), burnt.rng.randf_range(-0.1, 0.1))),
				Vector3(burnt.rng.randf_range(-0.08, 0.08), 0.15 + 0.07 * float(k / 2), 0.22 + 0.1 * float(k % 3))), Vector3(w * 0.52, 0.09, 0.09), 0.03)
	for k: int in 12:
		Forms.cbox(coal, Transform3D(Basis.from_euler(Vector3(coal.rng.randf() * 3.0, coal.rng.randf() * 3.0, 0.0)),
				Vector3(coal.rng.randf_range(-0.3, 0.3) * w, 0.1, 0.32 + coal.rng.randf_range(-0.17, 0.17))), Vector3(0.1, 0.07, 0.09), DRESSED, 0.5, true)
	# The crane: a bar out of the jamb, a hook, and the pot, clear of the flame's tip.
	Forms.cbox(iron, Forms.at(-0.02, over - 0.1, 0.36), Vector3(w, 0.03, 0.03), DRESSED, 0.4, true)
	Forms.cbox(iron, Forms.at(0.12 * w, over - 0.24, 0.36), Vector3(0.016, 0.26, 0.016), DRESSED, 0.4)
	Forms.Round.lathe(iron, Forms.at(0.12 * w, over - 0.66, 0.36), PackedVector2Array([Vector2(0.06, 0.0), Vector2(0.15, 0.05), Vector2(0.18, 0.14),
			Vector2(0.155, 0.25), Vector2(0.175, 0.28), Vector2(0.15, 0.275), Vector2(0.13, 0.2)]), 14, KitSkin.DRESSED_UV, 1.0)
	var clay := Tube.new()
	var y: float = over + 0.248
	var rng: RandomNumberGenerator = wood.rng
	for k: int in 4:
		var x: float = lerpf(-hw - 0.2, hw + 0.2, (float(k) + rng.randf_range(0.2, 0.8)) / 4.0)
		crock(clay, Vector3(x, y, deep + 0.05), rng)
	return _done("fireplace", b, [[s, mat], [soot, "void"], [wood, "timber"], [burnt, "char"], [coal, "ember"], [iron, "iron"]], [[clay, "flesh"]],
			[{"at": [0.0, 0.34, 0.36], "energy": Forms.f(p, "energy", 2.4), "range": Forms.f(p, "range", 7.5), "flame": 0.42, "flicker": 0.35,
			"day": 1.0, "cull": 48.0}])


## One thing off a kitchen shelf: a jug, a jar, a bowl or a small pot, standing at `at`.
static func crock(t: Tube, at: Vector3, rng: RandomNumberGenerator, only: int = -1) -> void:
	var kind: int = only if only >= 0 else rng.randi() % 4
	var clay: Color = [Color(0.105, 0.062, 0.041), Color(0.165, 0.145, 0.112), Color(0.062, 0.058, 0.052), Color(0.082, 0.075, 0.052)][rng.randi() % 4]
	clay *= rng.randf_range(0.8, 1.15)
	clay.a = 1.0
	var by: float = rng.randf_range(0.85, 1.12)
	var shape: Array = [
		[Vector2(0.045, 0.0), Vector2(0.075, 0.03), Vector2(0.085, 0.09), Vector2(0.06, 0.16), Vector2(0.036, 0.2), Vector2(0.046, 0.235), Vector2(0.034, 0.232), Vector2(0.028, 0.19)],
		[Vector2(0.06, 0.0), Vector2(0.07, 0.02), Vector2(0.073, 0.13), Vector2(0.055, 0.155), Vector2(0.062, 0.175), Vector2(0.05, 0.172), Vector2(0.045, 0.14)],
		[Vector2(0.04, 0.0), Vector2(0.045, 0.012), Vector2(0.09, 0.055), Vector2(0.1, 0.075), Vector2(0.09, 0.073), Vector2(0.035, 0.022)],
		[Vector2(0.04, 0.0), Vector2(0.07, 0.03), Vector2(0.074, 0.07), Vector2(0.05, 0.105), Vector2(0.057, 0.12), Vector2(0.045, 0.118), Vector2(0.04, 0.09)]][kind]
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for q: Vector2 in shape:
		path.append(at + Vector3(0.0, q.y * by, 0.0))
		radii.append(Vector2(q.x, q.x) * by)
	t.tube(path, radii, 11, clay, clay * Color(0.35, 0.35, 0.35))
	if kind == 0: # the jug's handle
		var turn: float = rng.randf() * TAU
		var loop := PackedVector3Array()
		var thin := PackedVector2Array()
		for k: int in 6:
			var a: float = lerpf(-1.25, 1.25, float(k) / 5.0)
			loop.append(at + Basis(Vector3.UP, turn) * (Vector3(0.045 + cos(a) * 0.055, 0.145 + sin(a) * 0.065, 0.0) * by))
			thin.append(Vector2(0.011, 0.007))
		t.tube(loop, thin, 5, clay)


## A cupboard to the hip with two doors, open shelves over it, and the household's crockery on them.
static func dresser(w: float, h: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("dresser%s%d" % [name, seed])
	var iron: KitSkin = Forms.skin("dresseri")
	var clay := Tube.new()
	s.units_far = true
	var rng: RandomNumberGenerator = s.rng
	var hip: float = 0.82
	var backing: int = maxi(4, roundi(w / 0.17))
	for k: int in backing:
		s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-w * 0.5 + w * (float(k) + 0.5) / float(backing), h * 0.5, 0.02)), Vector3(h, w / float(backing) - 0.006, 0.02), 0.004, rng.randf_range(0.2, 0.34))
	for side: float in [-1.0, 1.0]:
		s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * (w * 0.5 - 0.02), hip * 0.5, 0.21)), Vector3(hip, 0.04, 0.4), 0.006, 0.4)
		s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * (w * 0.5 - 0.02), (hip + h) * 0.5, 0.13)), Vector3(h - hip, 0.035, 0.23), 0.006, 0.42)
		for k: int in 2:
			s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * w * (0.12 + 0.23 * float(k)), hip * 0.5, 0.415)), Vector3(hip - 0.1, w * 0.225, 0.022), 0.005, rng.randf_range(0.36, 0.52))
		s.beam(Forms.at(side * w * 0.24, hip * 0.24, 0.433), Vector3(w * 0.43, 0.06, 0.018), 0.004, 0.36)
		s.beam(Forms.at(side * w * 0.24, hip * 0.78, 0.433), Vector3(w * 0.43, 0.06, 0.018), 0.004, 0.36)
		Forms.cbox(iron, Forms.at(side * 0.05, hip * 0.52, 0.44), Vector3(0.022, 0.09, 0.02), DRESSED, 0.4, true)
	s.beam(Forms.at(0.0, hip, 0.22), Vector3(w + 0.05, 0.045, 0.47), 0.01, 0.55)
	s.beam(Forms.at(0.0, h, 0.14), Vector3(w + 0.07, 0.05, 0.29), 0.012, 0.44)
	var rows: int = maxi(1, roundi((h - hip) / 0.36) - 1)
	for r: int in rows + 1:
		var y: float = hip + (h - hip) * float(r) / float(rows + 1)
		if r > 0:
			s.beam(Forms.at(0.0, y, 0.13), Vector3(w - 0.05, 0.028, 0.22), 0.005, 0.46)
		var x: float = -w * 0.5 + 0.14
		while x < w * 0.5 - 0.1:
			var here := Vector3(x, y + (0.014 if r > 0 else 0.0225), 0.14 if r > 0 else 0.3)
			if rng.randf() < 0.24 and r > 0: # a plate stood on its edge against the boards
				var dish: Color = Color(0.15, 0.13, 0.1) * rng.randf_range(0.7, 1.0)
				clay.tube(PackedVector3Array([here + Vector3(0.0, 0.1, -0.075), here + Vector3(0.0, 0.103, -0.058)]), PackedVector2Array([Vector2(0.06, 0.06), Vector2(0.1, 0.1)]), 14, dish)
			elif rng.randf() < 0.86:
				crock(clay, here, rng, 2 + rng.randi() % 2 if h - hip < 0.5 else -1)
			x += rng.randf_range(0.17, 0.26)
	b.add_box(Forms.at(0.0, hip * 0.5, 0.22), Vector3(w, hip, 0.44))
	b.add_box(Forms.at(0.0, (hip + h) * 0.5, 0.13), Vector3(w, h - hip, 0.26))
	return _done("dresser", b, [[s, "planks"], [iron, "iron"]], [[clay, "flesh"]])


## A board on two brackets with a few pots; hung over head height or over furniture, so nobody walks into it.
static func wall_shelf(w: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("wallshelf%s%d" % [name, seed])
	var clay := Tube.new()
	s.units_far = true
	s.beam(Forms.at(0.0, 0.0, 0.13), Vector3(w, 0.035, 0.24), 0.006, 0.42)
	for side: float in [-1.0, 1.0]:
		s.beam(Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(side * w * 0.36, -0.1, 0.09)), Vector3(0.04, 0.035, 0.24), 0.006, 0.36)
	var x: float = -w * 0.5 + 0.12
	while x < w * 0.5 - 0.09:
		if s.rng.randf() < 0.82:
			crock(clay, Vector3(x, 0.018, 0.13), s.rng)
		x += s.rng.randf_range(0.18, 0.28)
	return _done("wall_shelf", b, [[s, "planks"]], [[clay, "flesh"]])


## A table with supper on it: bowls and spoons at the places, a loaf cut open, a jug, and with `candle` a light.
static func laid_table(w: float, d: float, seed: int, p: Dictionary, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Furniture._table(Vector3(w, 0.76, d), "planks", "laid%s%d" % [name, seed], false)
	var wax: KitSkin = Forms.skin("laidx")
	var fire: KitSkin = Forms.skin("laidf")
	var food := Tube.new()
	var rng: RandomNumberGenerator = s.rng
	var top: float = 0.764
	var places: int = maxi(1, roundi(w / 0.7))
	for k: int in places:
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.25:
				continue
			var at := Vector3(lerpf(-w * 0.5, w * 0.5, (float(k) + 0.5) / float(places)) + rng.randf_range(-0.05, 0.05), top, side * d * 0.3)
			crock(food, at, rng, 2)
			var spoon: float = rng.randf_range(-0.4, 0.4)
			var along := Vector3(sin(spoon), 0.0, cos(spoon)) * 0.09
			food.rod(at + Vector3(0.15, 0.008, 0.0) - along, at + Vector3(0.15, 0.008, 0.0) + along, 0.006, 0.005, 5, Color(0.12, 0.07, 0.035))
			food.ball(at + Vector3(0.15, 0.01, 0.0) - along * 1.15, Vector3(0.018, 0.008, 0.026), 7, 4, Color(0.12, 0.07, 0.035))
	var crust := Color(0.10, 0.056, 0.027)
	food.ball(Vector3(-w * 0.12, top + 0.05, 0.0), Vector3(0.13, 0.058, 0.085), 12, 7, crust)
	food.rod(Vector3(-w * 0.12 + 0.14, top + 0.045, 0.02), Vector3(-w * 0.12 + 0.165, top + 0.045, 0.024), 0.05, 0.05, 11, crust, Color(0.30, 0.24, 0.16))
	crock(food, Vector3(w * 0.12, top, -d * 0.06), rng, 0)
	var lights: Array = []
	if bool(p.get("candle", true)):
		var c := Forms.at(w * 0.27, top, d * 0.04)
		Forms.Round.lathe(wax, c, PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.035, 0.012), Vector2(0.018, 0.02), Vector2(0.016, 0.15)]), 8, KitSkin.DRESSED_UV, 1.0)
		for turn: float in [0.0, PI * 0.5, PI, PI * 1.5]:
			var x: Transform3D = c * Transform3D(Basis(Vector3.UP, turn), Vector3(0.0, 0.15, 0.0))
			fire.quad(x * Vector3(-0.011, 0.035, 0.0), x * Vector3(0.0, 0.008, 0.0), x * Vector3(0.011, 0.035, 0.0), x * Vector3(0.0, 0.085, 0.0))
		lights = [{"at": [w * 0.27, top + 0.3, d * 0.04], "energy": 0.7, "range": 3.6, "flame": 0.0, "flicker": 0.2, "day": 1.0, "cull": 30.0}]
	b.add_box(Forms.at(0.0, 0.38, 0.0), Vector3(w, 0.76, d))
	return _done("laid_table", b, [[s, "planks"], [wax, "wax"], [fire, "candle"]], [[food, "flesh"]], lights)


static func stool(seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("planks", name)
	var s: KitSkin = Forms.skin("stool%s%d" % [name, seed])
	s.units_far = true
	Forms.Round.lathe(s, Forms.at(0.0, 0.41, 0.0), PackedVector2Array([Vector2(0.15, 0.0), Vector2(0.17, 0.012), Vector2(0.17, 0.045), Vector2(0.155, 0.055)]), 14, KitSkin.DRESSED_UV, 1.4)
	for k: int in 3:
		var a: float = TAU * float(k) / 3.0 + s.rng.randf()
		s.beam(Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.17), Vector3(cos(a) * 0.125, 0.21, sin(a) * 0.125)), Vector3(0.04, 0.43, 0.04), 0.008)
	b.add_box(Forms.at(0.0, 0.23, 0.0), Vector3(0.3, 0.46, 0.3))
	return _done("stool", b, [[s, "planks"]])


## Staves bent out to the bilge, three iron hoops and a sunk head.
static func barrel(r: float, h: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("timber", name)
	var s: KitSkin = Forms.skin("barrel%s%d" % [name, seed])
	var iron: KitSkin = Forms.skin("barreli")
	s.units_far = true
	var neck: float = r * 0.82
	var n: int = 13
	var bend: float = atan2(r - neck, h * 0.5)
	for k: int in n:
		var turn := Basis(Vector3.UP, TAU * float(k) / float(n))
		var tone: float = s.rng.randf_range(0.3, 0.56)
		for half: float in [-1.0, 1.0]:
			s.beam(Transform3D(turn * Basis(Vector3.RIGHT, -half * bend), turn * Vector3(0.0, h * (0.5 + 0.25 * half), (r + neck) * 0.5 - 0.012)),
					Vector3(TAU * r / float(n) * 0.985, h * 0.508, 0.026), 0.006, tone)
	for hoop: Vector2 in [Vector2(0.06, 0.0), Vector2(0.3, 0.0), Vector2(0.7, 0.0), Vector2(0.94, 0.0)]:
		var y: float = hoop.x * h
		var wide: float = lerpf(r, neck, absf(hoop.x - 0.5) * 2.0) + 0.012
		iron.band(I, Vector2(wide, y - 0.018), Vector2(wide, y + 0.018), 18, 1.0, 1.0, KitSkin.DRESSED_UV)
	Forms.Round.lathe(s, Forms.at(0.0, h - 0.05, 0.0), PackedVector2Array([Vector2(neck - 0.02, 0.0), Vector2(neck - 0.02, 0.015)]), 13, KitSkin.DRESSED_UV, 1.0)
	b.add_box(Forms.at(0.0, h * 0.5, 0.0), Vector3(r * 1.7, h, r * 1.7))
	return _done("barrel", b, [[s, "timber"], [iron, "iron"]])


## A boarded chest with a rounded lid and iron straps, its front to +Z.
static func chest(w: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("timber", name)
	var s: KitSkin = Forms.skin("chest%s%d" % [name, seed])
	var iron: KitSkin = Forms.skin("chesti")
	s.units_far = true
	var d: float = 0.48
	for k: int in 3:
		for side: float in [-1.0, 1.0]:
			s.beam(Forms.at(0.0, 0.07 + 0.125 * float(k), side * (d * 0.5 - 0.012)), Vector3(w, 0.12, 0.026), 0.005)
			s.beam(Forms.at(side * (w * 0.5 - 0.012), 0.07 + 0.125 * float(k), 0.0, PI * 0.5), Vector3(d - 0.05, 0.12, 0.026), 0.005)
	for k: int in 5: # the lid, a fifth of the way round at a time
		var a: float = lerpf(-1.0, 1.0, (float(k) + 0.5) / 5.0) * 1.12
		s.beam(Transform3D(Basis(Vector3.RIGHT, a), Vector3(0.0, 0.29 + cos(a) * 0.235, sin(a) * 0.25)), Vector3(w + 0.03, 0.028, 0.122), 0.006)
	for side: float in [-1.0, 1.0]:
		var x: float = side * w * 0.33
		Forms.cbox(iron, Forms.at(x, 0.2, d * 0.5 + 0.006), Vector3(0.05, 0.4, 0.012), DRESSED, 0.4)
		for k: int in 5:
			var a: float = lerpf(-1.0, 1.0, (float(k) + 0.5) / 5.0) * 1.12
			Forms.cbox(iron, Transform3D(Basis(Vector3.RIGHT, a), Vector3(x, 0.29 + cos(a) * 0.254, sin(a) * 0.268)), Vector3(0.05, 0.01, 0.13), DRESSED, 0.4)
		s.quad(Vector3(side * w * 0.5, 0.36, side * 0.21), Vector3(side * w * 0.5, 0.36, -side * 0.21), Vector3(side * w * 0.5, 0.5, -side * 0.1), Vector3(side * w * 0.5, 0.5, side * 0.1), DRESSED, 0.3)
	Forms.cbox(iron, Forms.at(0.0, 0.36, d * 0.5 + 0.012), Vector3(0.12, 0.14, 0.022), DRESSED, 0.4, true)
	b.add_box(Forms.at(0.0, 0.27, 0.0), Vector3(w, 0.54, d))
	return _done("chest", b, [[s, "timber"], [iron, "iron"]])


## A pew whose back is to +Z: whoever sits in it looks along -Z, to the altar.
static func pew(w: float, name: String) -> Dictionary:
	var b := StructureKit.builder("timber", name)
	var s: KitSkin = Forms.skin("pew%s%.2f" % [name, w])
	s.units_far = true
	s.beam(Forms.at(0.0, 0.44, 0.0), Vector3(w - 0.04, 0.045, 0.38), 0.01)
	for k: int in 3:
		s.beam(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, 0.56 + 0.15 * float(k), 0.2 + 0.018 * float(k))), Vector3(w - 0.04, 0.142, 0.026), 0.007)
	s.beam(Forms.at(0.0, 0.965, 0.25), Vector3(w + 0.02, 0.05, 0.075), 0.014, 0.5)
	s.beam(Forms.at(0.0, 0.14, -0.05), Vector3(w - 0.1, 0.07, 0.04), 0.008)
	for side: float in [-1.0, 1.0]:
		s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * (w * 0.5 - 0.02), 0.3, 0.02)), Vector3(0.6, 0.05, 0.46), 0.014, 0.44)
		s.beam(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * (w * 0.5 - 0.02), 0.76, 0.2)), Vector3(0.46, 0.05, 0.16), 0.014, 0.44)
	b.add_box(Forms.at(0.0, 0.23, 0.02), Vector3(w, 0.46, 0.44))
	b.add_box(Forms.at(0.0, 0.7, 0.23), Vector3(w, 0.55, 0.1))
	return _done("pew", b, [[s, "timber"]])
