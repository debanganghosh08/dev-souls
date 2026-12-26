extends RefCounted
## The soft and loose half of kit_home.gd: rugs, sacks, tools leaning by a door, herbs and onions hung to dry, a cloth
## over an altar. All of it is painted tubes and sheets; only the sacks have a body to bump into.

const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const Furniture := preload("res://scripts/systems/structures/kit_furniture.gd")
const Casement := preload("res://scripts/systems/structures/kit_window.gd")
const Hoop := preload("res://scripts/systems/structures/kit_hoop.gd")
const Door := preload("res://scripts/systems/structures/kit_door.gd")
const Rooms := preload("res://scripts/systems/structures/kit_home_rooms.gd")
const Walls := preload("res://scripts/systems/structures/kit_home_walls.gd")
const POLE := Color(0.15, 0.095, 0.05)
const STEEL := Color(0.075, 0.07, 0.068)
const TWINE := Color(0.16, 0.12, 0.07)


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	var seed: int = int(p.get("seed", 1))
	match kind:
		"rug":
			return rug(Forms.f(p, "w", 1.8), Forms.f(p, "d", 1.2), str(p.get("style", "rag")), seed, name)
		"sacks":
			return sacks(int(p.get("count", 3)), seed, name)
		"tools":
			return tools(seed, name)
		"hung":
			return hung(Forms.f(p, "w", 1.2), seed, name)
		"altar_cloth":
			return altar_cloth(Forms.f(p, "w", 1.2), Forms.f(p, "d", 0.9), Forms.f(p, "drop", 0.55), name)
		"casement":
			return Casement.casement(Forms.f(p, "w", 1.0), Forms.f(p, "h", 1.1), Forms.f(p, "t", 0.4), p, name)
		"door":
			return Door.door(p, name)
		"hoop":
			return Hoop.hoop(p, str(p.get("mat", "stone")), name)
		"partition", "boards", "house_stair", "lining":
			return Walls.make(kind, p, name)
	return Rooms.make(kind, p, name)


static func _done(kind: String, t: Tube, mat: String, name: String, b: StructureMeshBuilder = null) -> Dictionary:
	var out: Dictionary = Forms.piece(kind, b if b != null else StructureKit.builder("cloth", name), [])
	t.commit(Furniture.material(mat), out["drawn"] as ArrayMesh)
	return out


static func _rng(name: String, seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s%d" % [name, seed]).hash()
	return rng


## Woven of rags in stripes, or with `style` "runner" a madder carpet with a pale border. Trodden: it does not lie flat.
static func rug(w: float, d: float, style: String, seed: int, name: String) -> Dictionary:
	var rng: RandomNumberGenerator = _rng(name, seed)
	var dyes: Array[Color] = [Color(0.066, 0.031, 0.025), Color(0.12, 0.104, 0.078), Color(0.038, 0.043, 0.048), Color(0.078, 0.062, 0.041), Color(0.044, 0.045, 0.036)]
	var bands: Array[Color] = []
	for _k: int in maxi(6, roundi(w / 0.13)):
		bands.append(dyes[rng.randi() % dyes.size()] * rng.randf_range(0.75, 1.1))
	var off: float = rng.randf() * 9.0
	var t := Tube.new()
	var lie := func(u: float, v: float) -> Vector3:
		var edge: float = clampf(minf(minf(u, 1.0 - u) * w, minf(v, 1.0 - v) * d) / 0.05, 0.0, 1.0)
		var ruck: float = 0.004 * sin(u * w * 5.0 + off) + 0.004 * sin(v * d * 6.0 + u * 3.0 + off)
		return Vector3((u - 0.5) * w + 0.015 * sin(v * d * 4.0 + off), 0.004 + edge * (0.012 + ruck), (v - 0.5) * d + 0.015 * sin(u * w * 3.0 + off))
	var dye := func(u: float, v: float) -> Color:
		var c: Color = bands[clampi(int(u * float(bands.size())), 0, bands.size() - 1)]
		if style == "runner":
			var rim: float = minf(minf(u, 1.0 - u) * w, minf(v, 1.0 - v) * d)
			c = Color(0.105, 0.085, 0.055) if rim > 0.09 and rim < 0.17 else Color(0.055, 0.017, 0.016)
			c *= 0.8 + 0.2 * sin(v * d * 2.3 + off) * sin(u * 5.0)
		c.a = 0.0
		return c
	t.sheet(clampi(roundi(w / 0.075), 8, 40), clampi(roundi(d / 0.075), 8, 90), Vector2(w, d), lie, dye)
	return _done("rug", t, "cloth", name)


static func sacks(count: int, seed: int, name: String) -> Dictionary:
	var rng: RandomNumberGenerator = _rng(name, seed)
	var b := StructureKit.builder("cloth", name)
	var t := Tube.new()
	var step: float = 0.44
	for k: int in count:
		var foot := Vector3((float(k) - float(count - 1) * 0.5) * step, 0.0, rng.randf_range(-0.05, 0.05))
		var tall: float = rng.randf_range(0.56, 0.72)
		_sack(t, foot, tall, rng)
	b.add_box(Forms.at(0.0, 0.28, 0.0), Vector3(step * float(count) + 0.06, 0.56, 0.5))
	return _done("sacks", t, "cloth", name, b)


## Hemp full of grain: it sits down on itself, creases round the belly and stands up in two ears where it is tied.
static func _sack(t: Tube, foot: Vector3, tall: float, rng: RandomNumberGenerator) -> void:
	var off: float = rng.randf() * 20.0
	var tone: Color = Color(0.135, 0.118, 0.088) * rng.randf_range(0.82, 1.15)
	var turn: float = rng.randf() * TAU
	var lean := Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.04, 0.04))
	var skin := func(u: float, v: float) -> Vector3:
		var a: float = u * TAU
		var r: float = lerpf(0.13, 0.205, smoothstep(0.0, 0.16, v)) * lerpf(1.0, 0.76, smoothstep(0.3, 0.8, v))
		r = lerpf(r, 0.05, smoothstep(0.76, 0.87, v))
		r += 0.075 * smoothstep(0.88, 1.0, v) * absf(cos(a)) # the ears
		r += 0.011 * sin(a * 3.0 + off + v * 5.0) + 0.006 * sin(a * 8.0 + off * 2.0 - v * 13.0) * (1.0 - v)
		r *= 1.0 - 0.018 * sin(v * 19.0 + 2.0 * sin(a + off)) * smoothstep(0.1, 0.4, v) * smoothstep(0.85, 0.6, v)
		var squash: float = lerpf(1.0, 0.34, smoothstep(0.84, 1.0, v))
		var y: float = tall * (v + 0.04 * sin(a * 2.0 + off) * v)
		return foot + Vector3(cos(a + turn) * r + lean.x * v, y, sin(a + turn) * r * squash + lean.y * v)
	var dye := func(u: float, v: float) -> Color:
		var c: Color = tone * (0.88 + 0.12 * sin(u * 19.0 + v * 7.0 + off))
		if v > 0.83 and v < 0.89:
			c = TWINE * 0.6
		c.a = 0.0
		return c
	t.sheet(22, 24, Vector2(1.1, tall * 1.2), skin, dye)


## A besom, a hayfork and a spade leaning on the wall behind z = 0.
static func tools(seed: int, name: String) -> Dictionary:
	var rng: RandomNumberGenerator = _rng(name, seed)
	var t := Tube.new()
	for k: int in 3:
		var x: float = (float(k) - 1.0) * 0.26 + rng.randf_range(-0.04, 0.04)
		var tall: float = rng.randf_range(1.35, 1.6)
		var foot := Vector3(x, 0.02, rng.randf_range(0.26, 0.34))
		var tip := Vector3(x + rng.randf_range(-0.1, 0.1), tall, 0.05)
		var up: Vector3 = (tip - foot).normalized()
		var side: Vector3 = up.cross(Vector3.BACK).normalized()
		match k:
			0: # bristles down
				t.rod(foot + up * 0.35, tip, 0.015, 0.013, 7, POLE)
				for i: int in 16:
					var a: float = TAU * float(i) / 16.0
					var out: Vector3 = (side * cos(a) + side.cross(up) * sin(a)) * rng.randf_range(0.35, 1.0)
					t.rod(foot + up * 0.44 + out * 0.02, foot + out * 0.085, 0.008, 0.003, 4, Color(0.17, 0.115, 0.05) * rng.randf_range(0.7, 1.1))
				t.rod(foot + up * 0.33, foot + up * 0.4, 0.034, 0.03, 8, TWINE)
			1: # tines up
				t.rod(foot, foot + up * (tall * 0.76), 0.016, 0.014, 7, POLE)
				var neck: Vector3 = foot + up * (tall * 0.76)
				for i: int in 3:
					var o: float = (float(i) - 1.0) * 0.085
					t.tube(PackedVector3Array([neck, neck + side * o + up * 0.07, neck + side * o + up * 0.32]), PackedVector2Array([Vector2(0.009, 0.009), Vector2(0.009, 0.009), Vector2(0.003, 0.003)]), 5, STEEL)
			2: # blade down
				t.rod(foot + up * 0.26, tip, 0.017, 0.015, 7, POLE)
				t.tube(PackedVector3Array([foot, foot + up * 0.05, foot + up * 0.27, foot + up * 0.3]), PackedVector2Array([Vector2(0.03, 0.004), Vector2(0.085, 0.006), Vector2(0.09, 0.008), Vector2(0.02, 0.014)]), 10, STEEL)
				t.rod(tip - side * 0.06, tip + side * 0.06, 0.014, 0.014, 6, POLE)
	return _done("tools", t, "flesh", name)


## A pole under a ceiling (y = 0) with bunches of herbs, a string of onions and a ham tied to it.
static func hung(w: float, seed: int, name: String) -> Dictionary:
	var rng: RandomNumberGenerator = _rng(name, seed)
	var t := Tube.new()
	var y: float = -0.12
	t.rod(Vector3(-w * 0.5, y, 0.0), Vector3(w * 0.5, y, 0.0), 0.016, 0.014, 7, POLE)
	for side: float in [-1.0, 1.0]:
		t.rod(Vector3(side * w * 0.42, y, 0.0), Vector3(side * w * 0.42, 0.0, 0.0), 0.006, 0.006, 4, TWINE)
	var n: int = maxi(3, roundi(w / 0.24))
	for k: int in n:
		var at := Vector3(lerpf(-w * 0.44, w * 0.44, float(k) / float(n - 1)) + rng.randf_range(-0.02, 0.02), y, 0.0)
		var kind: int = 2 if k == n / 2 and n > 3 else rng.randi() % 5
		match kind:
			2: # a ham
				t.rod(at, at + Vector3(0.0, -0.12, 0.0), 0.005, 0.005, 4, TWINE)
				t.tube(PackedVector3Array([at + Vector3(0, -0.1, 0), at + Vector3(0, -0.17, 0), at + Vector3(0.01, -0.28, 0), at + Vector3(0.015, -0.37, 0), at + Vector3(0.01, -0.41, 0)]),
						PackedVector2Array([Vector2(0.018, 0.018), Vector2(0.03, 0.028), Vector2(0.085, 0.07), Vector2(0.075, 0.06), Vector2(0.01, 0.01)]), 11, Color(0.085, 0.036, 0.024))
			0, 1: # onions, plaited
				t.rod(at, at + Vector3(0.0, -0.42, 0.0), 0.008, 0.006, 5, TWINE)
				for i: int in 9:
					var a: float = float(i) * 2.4
					t.ball(at + Vector3(cos(a) * 0.028, -0.1 - 0.036 * float(i), sin(a) * 0.028), Vector3(0.03, 0.026, 0.03) * rng.randf_range(0.8, 1.15), 7, 5, Color(0.165, 0.095, 0.038) * rng.randf_range(0.8, 1.1))
			_: # herbs, heads down
				var leaf: Color = Color(0.055, 0.07, 0.028).lerp(Color(0.12, 0.095, 0.04), rng.randf())
				t.rod(at + Vector3(0, 0.02, 0), at + Vector3(0, -0.08, 0), 0.014, 0.016, 6, TWINE)
				for i: int in 14:
					var a: float = rng.randf() * TAU
					var out := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.02, 0.085)
					var tip: Vector3 = at + out + Vector3(0.0, -rng.randf_range(0.26, 0.4), 0.0)
					t.rod(at + Vector3(0, -0.07, 0), tip, 0.003, 0.003, 3, leaf)
					for q: float in [0.55, 0.75, 0.95]:
						t.ball((at + Vector3(0, -0.07, 0)).lerp(tip, q) + Vector3(rng.randf_range(-0.012, 0.012), 0, rng.randf_range(-0.012, 0.012)), Vector3(0.013, 0.026, 0.013), 5, 3, leaf * rng.randf_range(0.8, 1.2))
	return _done("hung", t, "flesh", name)


## Linen over a slab `d` deep whose top is y = 0, hanging `drop` down its front (+Z) with a dark band near the hem.
static func altar_cloth(w: float, d: float, drop: float, name: String) -> Dictionary:
	var t := Tube.new()
	var total: float = d + drop
	var lie := func(u: float, v: float) -> Vector3:
		var run: float = v * total
		var x: float = (u - 0.5) * w
		if run < d:
			return Vector3(x, 0.008, run - d * 0.5)
		var down: float = run - d
		return Vector3(x, 0.008 - down, d * 0.5 + 0.018 + 0.016 * sin(u * 23.0) * clampf(down / drop, 0.0, 1.0))
	var dye := func(_u: float, v: float) -> Color:
		var up: float = (1.0 - v) * total
		var c: Color = Color(0.075, 0.02, 0.018) if up > 0.07 and up < 0.15 else Color(0.33, 0.30, 0.235)
		c.a = 0.0
		return c
	t.sheet(30, 26, Vector2(w, total), lie, dye)
	return _done("altar_cloth", t, "cloth", name)
