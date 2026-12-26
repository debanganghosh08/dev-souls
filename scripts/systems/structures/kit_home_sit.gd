extends RefCounted
## The living room of a home, drawn with kit_pen.gd: somewhere soft to sit, a table to eat at, a desk and shelves.
## Every function draws one thing round its own origin; a thing for a wall has its back at z = 0.

const Pen := preload("res://scripts/systems/structures/kit_pen.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Deco := preload("res://scripts/systems/structures/kit_home_deco.gd")


## A couch: an oak frame, three fat cushions to sit on, three to lean on, and a throw over one arm.
static func settle(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.95)
	var d: float = 0.86
	var hw: float = w * 0.5
	for side: float in [-1.0, 1.0]:
		n.wood(side * (hw - 0.05), 0.34, d - 0.06, Vector3(0.09, 0.68, 0.09), 0.0, 0.014)
		n.wood(side * (hw - 0.05), 0.52, 0.06, Vector3(0.09, 1.04, 0.09), 0.0, 0.014)
		n.wood(side * (hw - 0.05), 0.69, d * 0.5 + 0.02, Vector3(0.12, 0.06, d - 0.02), 0.08, 0.02)
		n.wood(side * (hw - 0.05), 0.4, d * 0.5, Vector3(0.035, 0.46, d - 0.18), -0.06)
		n.turned(Vector3(side * (hw - 0.05), 1.04, 0.06), PackedVector2Array([Vector2(0.03, 0), Vector2(0.05, 0.03), Vector2(0.045, 0.07), Vector2(0.0, 0.09)]), 9)
	n.wood(0.0, 0.25, d - 0.07, Vector3(w - 0.16, 0.13, 0.05), 0.04)
	n.wood(0.0, 0.3, d * 0.5, Vector3(w - 0.16, 0.05, d - 0.14), -0.12)
	for k: int in 3:
		n.wood(0.0, 0.62 + 0.15 * float(k), 0.05, Vector3(w - 0.16, 0.13, 0.03), -0.05)
	n.wood(0.0, 1.03, 0.06, Vector3(w - 0.14, 0.08, 0.07), 0.08, 0.02)
	var seats: int = maxi(1, roundi((w - 0.2) / 0.6))
	var each: float = (w - 0.2) / float(seats)
	for k: int in seats:
		var x: float = -hw + 0.1 + each * (float(k) + 0.5)
		n.cushion(Forms.at(x, 0.325, d * 0.5 + 0.03), Vector3(each * 1.02, 0.17, d - 0.12), n.a, 10)
		var lean := Transform3D(Basis(Vector3.UP, n.rng.randf_range(-0.08, 0.08)) * Basis(Vector3.RIGHT, 1.28), Vector3(x, 0.72 + n.rng.randf_range(-0.01, 0.02), 0.1))
		n.cushion(lean, Vector3(each * 0.92, 0.16, 0.44), n.a if k != 1 else n.c, 9)
	var small := Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 1.05), Vector3(hw - 0.32, 0.66, 0.33))
	n.cushion(small, Vector3(0.36, 0.13, 0.34), n.linen, 8)
	_throw(n, Vector3(-hw + 0.05, 0.725, 0.46), 0.5, 0.36, 0.3)
	n.body(0, 0, d * 0.5, w, 0.46, d)
	n.body(0, 0.46, 0.09, w, 0.6, 0.18)
	for side: float in [-1.0, 1.0]:
		n.body(side * (hw - 0.05), 0.46, d * 0.5, 0.12, 0.26, d)


## A woven throw laid over a rail that runs along Z at `at`, hanging down on both sides.
static func _throw(n: Pen, at: Vector3, deep: float, out: float, back: float) -> void:
	var long: float = out + back + 0.14
	var lie := func(u: float, v: float) -> Vector3:
		var run: float = v * long - back
		var x: float = clampf(run, 0.0, 0.14) - 0.07
		var y: float = 0.012 - maxf(0.0, -run) - maxf(0.0, run - 0.14)
		return at + Vector3(-x - signf(run - 0.07) * 0.012 * absf(sin(u * 9.0)), y - 0.01 * sin(u * 3.1), (u - 0.5) * deep * (1.0 + 0.05 * sin(v * 6.0)))
	var dye := func(u: float, v: float) -> Color:
		var stripe: bool = int(v * 14.0) % 4 == 0
		return Pen.flat((n.c if stripe else n.linen) * (0.86 + 0.14 * sin(u * 60.0)))
	n.drape(8, 16, Vector2(deep, long), lie, dye)


## A deep chair with wings, all cloth but its feet.
static func armchair(n: Pen, _p: Dictionary) -> void:
	var w: float = 0.86
	for side: float in [-1.0, 1.0]:
		for z: float in [0.08, 0.72]:
			n.wood(side * 0.36, 0.09, z, Vector3(0.07, 0.18, 0.07), -0.1, 0.014)
		_pad(n, Vector3(side * 0.36, 0.17, 0.42), Vector3(0.17, 0.47, 0.72), n.paint)
		_pad(n, Vector3(side * 0.35, 0.62, 0.2), Vector3(0.12, 0.5, 0.3), n.paint)
	_pad(n, Vector3(0.0, 0.17, 0.11), Vector3(w - 0.12, 1.0, 0.2), n.paint)
	n.wood(0.0, 0.2, 0.74, Vector3(0.6, 0.1, 0.04), 0.0)
	n.cushion(Forms.at(0.0, 0.24, 0.47), Vector3(0.58, 0.24, 0.6), n.a, 10)
	n.cushion(Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0.0, 0.75, 0.22)), Vector3(0.5, 0.17, 0.48), n.linen, 9)
	n.body(0, 0, 0.4, w, 0.46, 0.78)
	n.body(0, 0.46, 0.12, w, 0.68, 0.22)


## An upholstered block with round shoulders: feet at `at`, `size` over all.
static func _pad(n: Pen, at: Vector3, size: Vector3, col: Color) -> void:
	n.dyed(Forms.at(at.x, at.y + size.y * 0.5, at.z), size, col, minf(size.x, size.z) * 0.32, "wicker")


static func footstool(n: Pen, _p: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			n.wood(sx * 0.19, 0.12, sz * 0.13, Vector3(0.05, 0.24, 0.05), 0.0, 0.01)
	n.wood(0.0, 0.24, 0.0, Vector3(0.48, 0.05, 0.36), 0.05)
	n.cushion(Forms.at(0.0, 0.26, 0.0), Vector3(0.48, 0.13, 0.37), n.a, 8)
	n.body(0, 0, 0, 0.46, 0.34, 0.34)


## A ladder-backed chair with a small cushion, its front to +Z, its middle at the origin.
static func chair(n: Pen, p: Dictionary) -> void:
	for side: float in [-1.0, 1.0]:
		n.wood(side * 0.2, 0.22, 0.19, Vector3(0.045, 0.44, 0.045), 0.0, 0.01)
		n.wood_at(Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(side * 0.2, 0.5, -0.2)), Vector3(0.045, 1.0, 0.045), 0.0, 0.01)
		n.wood(side * 0.2, 0.16, 0.0, Vector3(0.03, 0.03, 0.38), 0.04)
	n.wood(0.0, 0.44, 0.0, Vector3(0.46, 0.04, 0.44), 0.06, 0.012)
	n.wood(0.0, 0.2, 0.19, Vector3(0.38, 0.03, 0.03), 0.04)
	for k: int in 3:
		n.wood(0.0, 0.62 + 0.14 * float(k), -0.21 - 0.008 * float(k), Vector3(0.38, 0.075, 0.022), 0.02)
	n.cushion(Forms.at(0.0, 0.455, 0.01), Vector3(0.4, 0.07, 0.38), n.a if not bool(p.get("alt", false)) else n.c, 7)
	n.body(0, 0, 0, 0.42, 0.46, 0.42)
	n.body(0, 0.46, -0.2, 0.42, 0.5, 0.06)


static func bench(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.4)
	n.wood(0.0, 0.43, 0.0, Vector3(w, 0.055, 0.34), 0.05, 0.014)
	for side: float in [-1.0, 1.0]:
		n.wood(side * (w * 0.5 - 0.16), 0.2, 0.0, Vector3(0.06, 0.41, 0.28), 0.0, 0.012)
	n.wood(0.0, 0.2, 0.0, Vector3(w - 0.34, 0.07, 0.035), -0.04)
	n.cushion(Forms.at(0.0, 0.455, 0.0), Vector3(w - 0.1, 0.06, 0.33), n.a, 10)
	n.body(0, 0, 0, w, 0.46, 0.34)


## A dining table with a runner, laid for as many as it seats: glazed plates, cups, a loaf, a bowl of apples, candles.
static func table(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.7)
	var d: float = Forms.f(p, "d", 0.9)
	var top: float = 0.76
	for k: int in 5:
		n.wood(0.0, top - 0.025, d * ((float(k) + 0.5) / 5.0 - 0.5), Vector3(w, 0.05, d / 5.0 - 0.004), 0.06, 0.008)
	for side: float in [-1.0, 1.0]:
		var x: float = side * (w * 0.5 - 0.16)
		n.wood(x, 0.68, 0.0, Vector3(0.09, 0.07, d - 0.08), -0.04)
		n.wood(x, 0.045, 0.0, Vector3(0.1, 0.09, d - 0.14), -0.04, 0.016)
		for z: float in [-1.0, 1.0]:
			n.turned(Vector3(x, 0.09, z * d * 0.27), PackedVector2Array([Vector2(0.05, 0), Vector2(0.036, 0.05), Vector2(0.055, 0.18), Vector2(0.06, 0.26), Vector2(0.036, 0.38),
					Vector2(0.044, 0.44), Vector2(0.05, 0.56)]), 10)
	n.wood(0.0, 0.2, 0.0, Vector3(w - 0.3, 0.08, 0.05), 0.0)
	var runner := func(u: float, v: float) -> Vector3:
		var run: float = (u - 0.5) * (w + 0.44)
		var over: float = maxf(0.0, absf(run) - w * 0.5)
		return Vector3(signf(run) * (minf(absf(run), w * 0.5) + 0.01 * signf(over)), top + 0.006 - over, (v - 0.5) * 0.34 + 0.006 * sin(run * 7.0))
	n.drape(26, 6, Vector2(w + 0.44, 0.34), runner, func(u: float, v: float) -> Color:
		var rim: bool = absf(v - 0.5) > 0.36 or absf(u - 0.5) > 0.47
		return Pen.flat(n.c if rim else n.linen))
	if bool(p.get("bare", false)):
		pass
	else:
		var places: int = maxi(1, roundi(w / 0.75))
		for k: int in places:
			for side: float in [-1.0, 1.0]:
				_place(n, Vector3(lerpf(-w * 0.5, w * 0.5, (float(k) + 0.5) / float(places)), top, side * d * 0.32), side)
		loaf(n, Vector3(-w * 0.2, top + 0.008, 0.0))
		apples(n, Vector3(w * 0.22, top + 0.006, 0.0))
	for x: float in [-0.07, 0.07]:
		n.turn("brass", Vector3(x, top + 0.006, 0.0), PackedVector2Array([Vector2(0.05, 0), Vector2(0.045, 0.012), Vector2(0.014, 0.025), Vector2(0.012, 0.1 + absf(x)), Vector2(0.026, 0.11 + x), Vector2(0.0, 0.112 + x)]), 10, Color.WHITE)
		n.candle(Vector3(x, top + 0.115 + x, 0.0))
	n.light(Vector3(0.0, top + 0.42, 0.0), Forms.f(p, "energy", 0.9), 4.6)
	n.body(0, 0, 0, w, top, d)


static func _place(n: Pen, at: Vector3, side: float) -> void:
	n.turn("flesh", at, PackedVector2Array([Vector2(0.05, 0), Vector2(0.115, 0.016), Vector2(0.12, 0.02), Vector2(0.075, 0.008), Vector2(0.0, 0.007)]), 16, Pen.GLAZE)
	n.turn("flesh", at + Vector3(0.17, 0, -side * 0.05), PackedVector2Array([Vector2(0.03, 0), Vector2(0.036, 0.03), Vector2(0.034, 0.085), Vector2(0.028, 0.083), Vector2(0.026, 0.03), Vector2(0.0, 0.028)]), 11, n.paint)
	n.soft("flesh").rod(at + Vector3(-0.155, 0.005, 0.07), at + Vector3(-0.15, 0.005, -0.07), 0.006, 0.004, 5, Pen.STEEL * 2.0)


static func loaf(n: Pen, at: Vector3) -> void:
	n.wood(at.x, at.y + 0.008, at.z, Vector3(0.38, 0.018, 0.2), 0.16, 0.006)
	n.soft("flesh").ball(at + Vector3(-0.04, 0.065, 0.0), Vector3(0.12, 0.055, 0.075), 12, 7, Pen.CRUST)
	for k: int in 3: # the cuts on its crust, and a slice
		n.soft("flesh").rod(at + Vector3(-0.1 + 0.05 * float(k), 0.117 - 0.012 * absf(float(k) - 1.0), -0.03), at + Vector3(-0.08 + 0.05 * float(k), 0.117 - 0.012 * absf(float(k) - 1.0), 0.03), 0.006, 0.006, 5, Pen.CRUST * 2.0)
	n.soft("flesh").rod(at + Vector3(0.13, 0.02, 0.0), at + Vector3(0.132, 0.038, 0.0), 0.055, 0.055, 12, Pen.CRUST, Color(0.34, 0.27, 0.17))


static func apples(n: Pen, at: Vector3) -> void:
	n.turn("flesh", at, PackedVector2Array([Vector2(0.05, 0), Vector2(0.1, 0.03), Vector2(0.14, 0.075), Vector2(0.132, 0.075), Vector2(0.09, 0.035), Vector2(0.0, 0.02)]), 16, Pen.CLAY)
	for k: int in 7:
		var g: float = TAU * float(k) / 6.0
		var r: float = 0.066 if k < 6 else 0.0
		var red: Color = Color(0.21, 0.03, 0.02).lerp(Color(0.17, 0.19, 0.04), n.rng.randf())
		n.soft("flesh").ball(at + Vector3(cos(g) * r, 0.075 + (0.045 if k == 6 else 0.0), sin(g) * r), Vector3(0.036, 0.033, 0.036), 8, 6, red)


## Painted cupboards at hip height with plates stood along the back and a jug of flowers.
static func sideboard(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.5)
	var d: float = 0.46
	n.dyed(Forms.at(0, 0.47, d * 0.5 - 0.01), Vector3(w - 0.04, 0.76, d - 0.04), n.paint * 0.7, 0.01)
	n.wood(0.0, 0.87, d * 0.5, Vector3(w + 0.05, 0.045, d + 0.03), 0.08, 0.012)
	var doors: int = maxi(2, roundi(w / 0.5))
	var each: float = (w - 0.06) / float(doors)
	for k: int in doors:
		var x: float = -w * 0.5 + 0.03 + each * (float(k) + 0.5)
		panel(n, Forms.at(x, 0.38, d - 0.02), each - 0.03, 0.52, n.paint)
		n.dyed(Forms.at(x, 0.75, d - 0.02), Vector3(each - 0.03, 0.14, 0.03), n.paint, 0.008)
		n.soft("brass").ball(Vector3(x, 0.75, d + 0.01), Vector3.ONE * 0.014, 7, 5, Color.WHITE)
		n.soft("brass").ball(Vector3(x + each * 0.36 * (1.0 if k % 2 == 0 else -1.0), 0.42, d + 0.02), Vector3.ONE * 0.014, 7, 5, Color.WHITE)
	for side: float in [-1.0, 1.0]:
		n.wood(side * (w * 0.5 - 0.04), 0.05, d - 0.05, Vector3(0.07, 0.1, 0.07), -0.05, 0.014)
	for k: int in maxi(2, roundi(w / 0.36)):
		var x: float = -w * 0.5 + 0.2 + 0.32 * float(k)
		if x < w * 0.5 - 0.45:
			n.soft("flesh").rod(Vector3(x, 1.02, 0.035), Vector3(x, 1.024, 0.055), 0.12, 0.13, 18, Pen.GLAZE, Pen.GLAZE.lerp(n.a, 0.35 if k % 2 == 0 else 0.0))
	n.place_on(Deco.vase.bind(n, {}), Forms.at(w * 0.5 - 0.24, 0.893, 0.24))
	n.body(0, 0, d * 0.5, w, 0.9, d)


## A door of the painted kind: a frame round a sunk panel, its face at z = 0 of `x`.
static func panel(n: Pen, x: Transform3D, w: float, h: float, col: Color) -> void:
	n.dyed(x, Vector3(w - 0.06, h - 0.06, 0.02), col * 0.82, 0.004)
	for side: float in [-1.0, 1.0]:
		n.dyed(x * Forms.at(side * (w * 0.5 - 0.035), 0, 0.01), Vector3(0.07, h, 0.03), col, 0.007)
		n.dyed(x * Forms.at(0, side * (h * 0.5 - 0.035), 0.01), Vector3(w - 0.14, 0.07, 0.03), col, 0.007)


## A writing desk: slope and drawers, a letter begun, a quill in its pot, two books and a candle.
static func desk(n: Pen, _p: Dictionary) -> void:
	var w: float = 1.25
	var d: float = 0.62
	n.wood(0, 0.75, d * 0.5, Vector3(w, 0.045, d), 0.06, 0.01)
	for side: float in [-1.0, 1.0]:
		for z: float in [0.06, d - 0.06]:
			n.wood(side * (w * 0.5 - 0.06), 0.365, z, Vector3(0.07, 0.73, 0.07), 0.0, 0.014)
		n.wood(side * 0.3, 0.66, d - 0.03, Vector3(0.5, 0.12, 0.03), 0.03)
		n.soft("brass").ball(Vector3(side * 0.3, 0.66, d - 0.005), Vector3.ONE * 0.014, 7, 5, Color.WHITE)
	n.wood(0, 0.9, 0.09, Vector3(w - 0.04, 0.025, 0.17), 0.02)
	for x: float in [-0.56, -0.05, 0.56]:
		n.wood(x, 0.835, 0.09, Vector3(0.022, 0.125, 0.16), 0.0)
	var paper := Color(0.42, 0.36, 0.25)
	n.dyed(Forms.at(-0.04, 0.777, 0.38, 0.12), Vector3(0.23, 0.004, 0.31), paper, 0.001)
	n.dyed(Forms.at(0.07, 0.781, 0.36, -0.2), Vector3(0.22, 0.004, 0.3), paper * 0.92, 0.001)
	for k: int in 7: # lines of ink
		n.dyed(Forms.at(0.07, 0.7845, 0.36, -0.2) * Forms.at(-0.02 * float(k % 3), 0, -0.1 + 0.03 * float(k)), Vector3(0.16 - 0.03 * float(k % 3), 0.001, 0.006), Color(0.03, 0.025, 0.03), 0.0004)
	n.turn("flesh", Vector3(0.32, 0.772, 0.3), PackedVector2Array([Vector2(0.03, 0), Vector2(0.034, 0.03), Vector2(0.018, 0.045), Vector2(0.02, 0.052), Vector2(0.0, 0.05)]), 10, Color(0.03, 0.03, 0.04))
	n.soft("cloth").tube(PackedVector3Array([Vector3(0.32, 0.81, 0.3), Vector3(0.35, 0.91, 0.28), Vector3(0.42, 1.03, 0.25)]), PackedVector2Array([Vector2(0.002, 0.002), Vector2(0.018, 0.002), Vector2(0.003, 0.001)]), 5, Color(0.4, 0.38, 0.33, 0.0))
	books(n, Vector3(-0.42, 0.915, 0.09), 0.3, 1.0)
	n.dyed(Forms.at(-0.42, 0.79, 0.36, 0.3), Vector3(0.2, 0.035, 0.27), n.c, 0.006)
	n.dyed(Forms.at(-0.41, 0.823, 0.355, 0.1), Vector3(0.17, 0.03, 0.24), n.a, 0.006)
	n.turn("brass", Vector3(0.5, 0.772, 0.2), PackedVector2Array([Vector2(0.06, 0), Vector2(0.062, 0.012), Vector2(0.02, 0.014), Vector2(0.02, 0.05), Vector2(0.0, 0.05)]), 12, Color.WHITE)
	n.candle(Vector3(0.5, 0.82, 0.2), 0.11)
	n.light(Vector3(0.45, 1.2, 0.4), 0.55, 3.4)
	n.body(0, 0, d * 0.5, w, 0.78, d)


static func books(n: Pen, at: Vector3, long: float, fill: float) -> void:
	var x: float = 0.0
	var dyes: Array[Color] = [n.a * 0.7, n.c * 0.8, n.paint * 0.7, Color(0.09, 0.055, 0.03), Color(0.05, 0.03, 0.022)]
	while x < long:
		var thick: float = n.rng.randf_range(0.025, 0.055)
		if n.rng.randf() < fill:
			var tall: float = n.rng.randf_range(0.19, 0.29)
			var lean: float = n.rng.randf_range(-0.16, 0.0) if n.rng.randf() < 0.15 else 0.0
			n.dyed(Transform3D(Basis(Vector3.BACK, lean), at + Vector3(x + thick * 0.5, tall * 0.5, 0.0)), Vector3(thick * 0.94, tall, n.rng.randf_range(0.14, 0.18)), dyes[n.rng.randi() % dyes.size()], 0.006)
		x += thick


static func shelves(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.2)
	var h: float = Forms.f(p, "h", 2.0)
	for side: float in [-1.0, 1.0]:
		n.wood(side * (w * 0.5 - 0.02), h * 0.5, 0.16, Vector3(0.04, h, 0.32), 0.0)
	n.wood(0, h * 0.5, 0.012, Vector3(w - 0.06, h - 0.04, 0.018), -0.14)
	n.wood(0, h + 0.02, 0.17, Vector3(w + 0.08, 0.05, 0.36), 0.06, 0.014)
	var rows: int = roundi(h / 0.4)
	for r: int in rows:
		var y: float = 0.08 + (h - 0.1) * float(r) / float(rows)
		n.wood(0, y, 0.16, Vector3(w - 0.08, 0.03, 0.29), 0.04)
		if r % 3 == 2:
			books(n, Vector3(-w * 0.5 + 0.06, y + 0.015, 0.15), w * 0.45, 0.95)
			n.turn("flesh", Vector3(w * 0.12, y + 0.015, 0.16), PackedVector2Array([Vector2(0.04, 0), Vector2(0.08, 0.06), Vector2(0.05, 0.14), Vector2(0.055, 0.16), Vector2(0.0, 0.14)]), 12, n.paint)
			n.dyed(Forms.at(w * 0.32, y + 0.055, 0.16), Vector3(0.2, 0.08, 0.15), n.a * 0.8, 0.008)
		else:
			books(n, Vector3(-w * 0.5 + 0.06, y + 0.015, 0.15), w - 0.14, 0.88)
	n.body(0, 0, 0.17, w, h, 0.34)
