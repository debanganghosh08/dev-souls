extends RefCounted
## The bedroom and the bathroom of a home, drawn with kit_pen.gd. Same contract as kit_home_sit.gd: one thing round
## its own origin, a thing for a wall has its back at z = 0 and its front to +Z. A bed's head is at z = 0.

const Pen := preload("res://scripts/systems/structures/kit_pen.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Sit := preload("res://scripts/systems/structures/kit_home_sit.gd")
const LONG := 2.08


## A bed made up for the night: carved head, two pillows, a patchwork quilt turned down over a sheet, a blanket folded
## at its foot. `canopy` gives it four turned posts, a tester and curtains tied back.
static func bed(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.5)
	var canopy: bool = bool(p.get("canopy", false))
	var hw: float = w * 0.5
	var tall: float = 2.12 if canopy else 1.12
	for side: float in [-1.0, 1.0]:
		var x: float = side * (hw - 0.02)
		if canopy:
			for z: float in [0.07, LONG - 0.05]:
				n.turned(Vector3(x, 0.0, z), PackedVector2Array([Vector2(0.05, 0), Vector2(0.055, 0.12), Vector2(0.05, 0.7), Vector2(0.036, 0.76), Vector2(0.056, 0.9), Vector2(0.034, 1.0),
						Vector2(0.03, 1.8), Vector2(0.05, 1.9), Vector2(0.034, 1.96), Vector2(0.034, tall)]), 10)
		else:
			n.wood(x, tall * 0.5, 0.05, Vector3(0.09, tall, 0.09), 0.0, 0.016)
			n.turned(Vector3(x, tall, 0.05), PackedVector2Array([Vector2(0.03, 0), Vector2(0.052, 0.04), Vector2(0.04, 0.08), Vector2(0, 0.1)]))
			n.wood(x, 0.33, LONG - 0.04, Vector3(0.09, 0.66, 0.09), 0.0, 0.016)
		n.wood(x, 0.33, LONG * 0.5, Vector3(0.05, 0.2, LONG - 0.12), 0.02, 0.012)
	n.dyed(Forms.at(0, 0.8, 0.04), Vector3(w - 0.1, 0.62, 0.035), n.paint, 0.008)
	n.wood(0, 1.12, 0.05, Vector3(w - 0.06, 0.09, 0.07), 0.05, 0.02)
	for k: int in 3:
		n.wood((float(k) - 1.0) * w * 0.3, 0.8, 0.062, Vector3(0.05, 0.56, 0.02), 0.05)
	n.wood(0, 0.4, LONG - 0.04, Vector3(w - 0.1, 0.36, 0.045), 0.0, 0.012)
	n.dyed(Forms.at(0, 0.41, LONG * 0.5), Vector3(w - 0.1, 0.2, LONG - 0.14), n.linen, 0.05, "wicker")
	for side: float in [-1.0, 1.0]:
		var lean := Transform3D(Basis(Vector3.UP, side * 0.05) * Basis(Vector3.RIGHT, 0.32), Vector3(side * w * 0.235, 0.53, 0.3))
		n.cushion(lean, Vector3(w * 0.45, 0.17, 0.42), Color(0.40, 0.37, 0.31), 10)
	n.cushion(Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0.0, 0.60, 0.46)), Vector3(0.38, 0.13, 0.3), n.c, 8)
	_quilt(n, w)
	for k: int in 3: # the folded blanket
		n.cushion(Forms.at(0.01 * float(k), 0.56 + 0.042 * float(k), LONG - 0.35 + 0.012 * float(k), 0.02 * float(k)), Vector3(w * 0.72, 0.058, 0.38), n.c * (1.0 - 0.1 * float(k)), 8)
	if canopy:
		_canopy(n, w, tall)
	n.body(0, 0, LONG * 0.5, w, 0.56, LONG)
	n.body(0, 0.56, 0.05, w, 0.6, 0.1)


static func _quilt(n: Pen, w: float) -> void:
	var from: float = 0.62
	var long: float = LONG - 0.1 - from
	var drop: float = 0.3
	var top: float = 0.535
	var across: float = w + 0.06 + drop * 2.0
	var off: float = n.rng.randf() * 9.0
	var lie := func(u: float, v: float) -> Vector3:
		var s: float = (u - 0.5) * across
		var half: float = (w + 0.06) * 0.5
		var over: float = maxf(0.0, absf(s) - half)
		var x: float = signf(s) * (minf(absf(s), half) + 0.02 * smoothstep(0.0, 0.1, over) + 0.014 * sin(v * 17.0 + off) * over / drop)
		var puff: float = 0.016 * absf(sin(u * across / 0.2 * PI) * sin(v * long / 0.2 * PI))
		var y: float = top + 0.035 * sqrt(maxf(0.0, 1.0 - pow(absf(s) / (half + 0.01), 6.0))) if over == 0.0 else top - over
		var turned: float = 0.03 * smoothstep(0.1, 0.0, v)
		if over > 0.0:
			x += signf(s) * puff
		else:
			y += puff + turned
		return Vector3(x, y, from + v * long)
	var dye := func(u: float, v: float) -> Color:
		if v < 0.11:
			return Pen.flat(Color(0.38, 0.35, 0.29))
		var i: int = int(floorf(u * across / 0.2 + 0.001))
		var j: int = int(floorf(v * long / 0.2 + 0.001))
		if (i + j) % 2 == 0: # a plain patch between any two coloured ones, the colours in slanting rows
			return Pen.flat(n.linen * 0.92)
		return Pen.flat([n.a, n.c, n.a * 0.7, n.paint * 1.1][posmod(floori(float(i - j) * 0.5), 4)])
	n.drape(clampi(roundi(across / 0.05), 24, 52), 28, Vector2(across, long), lie, dye)


static func _canopy(n: Pen, w: float, tall: float) -> void:
	var hw: float = w * 0.5
	for side: float in [-1.0, 1.0]:
		n.wood(side * (hw - 0.02), tall, LONG * 0.5 + 0.01, Vector3(0.07, 0.09, LONG + 0.02), 0.03, 0.014)
	for z: float in [0.07, LONG - 0.05]:
		n.wood(0, tall, z, Vector3(w + 0.05, 0.1, 0.07), 0.03, 0.014)
	var roof := func(u: float, v: float) -> Vector3:
		return Vector3((u - 0.5) * (w - 0.03), tall + 0.05 - 0.09 * sin(u * PI) * sin(v * PI) + 0.012 * sin(u * 26.0), 0.05 + v * (LONG - 0.08))
	n.drape(18, 10, Vector2(w, LONG), roof, func(_u: float, _v: float) -> Color: return Pen.flat(n.linen * 0.85))
	for side: float in [-1.0, 1.0]: # a short valance all round, long curtains at the head
		n.hanging(Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * (hw + 0.025), tall + 0.03, LONG * 0.5)), LONG, 0.24, n.a, n.c, 11.0)
		n.hanging(Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * (hw + 0.012), tall - 0.05, 0.3)), 0.5, 1.72, n.a, n.c, 3.5, 0.55)
		n.hanging(Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * (hw + 0.012), tall - 0.05, LONG - 0.18)), 0.32, 1.6, n.a, n.c, 2.5, 0.5)
	n.hanging(Forms.at(0, tall + 0.03, LONG), w, 0.24, n.a, n.c, 8.0)


## A painted wardrobe, one door ajar on the gowns inside.
static func wardrobe(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.3)
	var h: float = 2.05
	var d: float = 0.56
	n.wood(0, 0.06, d * 0.5, Vector3(w + 0.04, 0.12, d + 0.02), -0.06, 0.014)
	n.wood(0, h - 0.02, d * 0.5 + 0.01, Vector3(w + 0.12, 0.08, d + 0.08), 0.06, 0.022)
	n.wood(0, h * 0.5, 0.015, Vector3(w - 0.04, h - 0.1, 0.02), -0.16)
	for side: float in [-1.0, 1.0]:
		n.dyed(Forms.at(side * (w * 0.5 - 0.02), h * 0.5 + 0.02, d * 0.5), Vector3(0.04, h - 0.16, d - 0.02), n.paint, 0.01)
	var leaf: float = w * 0.5 - 0.03
	for side: float in [-1.0, 1.0]:
		var turn: float = 0.0 if side < 0.0 else deg_to_rad(42.0)
		var x := Transform3D(Basis(Vector3.UP, turn), Vector3(side * (w * 0.5 - 0.025), h * 0.5 + 0.02, d - 0.01)) * Forms.at(-side * leaf * 0.5, 0, 0)
		Sit.panel(n, x * Forms.at(0, 0.42, 0), leaf, 0.95, n.paint)
		Sit.panel(n, x * Forms.at(0, -0.5, 0), leaf, 0.84, n.paint)
		n.soft("brass").ball(x * Vector3(-side * (leaf * 0.5 - 0.05), -0.02, 0.035), Vector3.ONE * 0.018, 7, 5, Color.WHITE)
		if turn > 0.0: # the open leaf stops a body, and the camera behind it
			n.b.add_box(n._under * n._at * x, Vector3(leaf, h - 0.16, 0.05))
	n.soft("flesh").rod(Vector3(-w * 0.5, h - 0.2, d * 0.5), Vector3(w * 0.5, h - 0.2, d * 0.5), 0.014, 0.014, 6, Color(0.13, 0.08, 0.04))
	for k: int in 5:
		var x: float = lerpf(0.02, w * 0.5 - 0.1, float(k) / 4.0)
		gown(n, Vector3(x, h - 0.2, d * 0.5), [n.a, n.linen, n.c, n.paint, n.a * 0.6][k], 1.35, 0.34, 1.5)
	n.body(0, 0, d * 0.5, w, h, d)


## A gown on a wooden hanger; `turn` is how it hangs on its rail.
static func gown(n: Pen, at: Vector3, col: Color, long: float, wide: float, turn: float) -> void:
	var x := Transform3D(Basis(Vector3.UP, turn), at)
	var off: float = n.rng.randf() * 9.0
	n.soft("flesh").rod(x * Vector3(0, 0.02, 0), x * Vector3(0, -0.06, 0), 0.005, 0.005, 4, Pen.STEEL)
	var lie := func(u: float, v: float) -> Vector3:
		var g: float = u * TAU
		var r: float = wide * (0.5 if v < 0.12 else lerpf(0.36, 0.62, smoothstep(0.32, 1.0, v)))
		r = lerpf(0.05, r, smoothstep(0.0, 0.10, v))
		var fold: float = 1.0 + 0.13 * sin(g * 6.0 + off) * smoothstep(0.3, 0.7, v)
		return x * Vector3(cos(g) * r * fold, -0.05 - v * long, sin(g) * r * 0.36 * fold)
	var dye := func(u: float, v: float) -> Color:
		if (v > 0.33 and v < 0.37) or v > 0.965:
			return Pen.flat(n.linen * 0.7)
		return Pen.flat(col * (0.8 + 0.2 * sin(u * TAU * 6.0 + off)))
	n.drape(22, 14, Vector2(wide * 2.0, long), lie, dye)
	for side: float in [-1.0, 1.0]:
		n.soft("cloth").tube(PackedVector3Array([x * Vector3(side * wide * 0.4, -0.13, 0), x * Vector3(side * wide * 0.56, -0.36, 0.02), x * Vector3(side * wide * 0.55, -0.62, 0.03)]),
				PackedVector2Array([Vector2(0.05, 0.045), Vector2(0.05, 0.035), Vector2(0.065, 0.03)]), 8, Pen.flat(col * 0.85))


static func clothes_rail(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.3)
	for side: float in [-1.0, 1.0]:
		n.wood(side * w * 0.5, 0.86, 0.25, Vector3(0.05, 1.72, 0.05), 0.0, 0.012)
		n.wood(side * w * 0.5, 0.03, 0.25, Vector3(0.06, 0.06, 0.46), 0.0, 0.014)
	n.wood(0, 1.68, 0.25, Vector3(w + 0.12, 0.045, 0.045), 0.05, 0.012)
	n.wood(0, 0.14, 0.25, Vector3(w, 0.05, 0.05), 0.0, 0.01)
	var k: int = 0
	var x: float = -w * 0.5 + 0.2
	while x < w * 0.5 - 0.12:
		gown(n, Vector3(x, 1.66, 0.25), [n.a, n.linen * 0.9, n.paint, n.c, n.a * 0.6][k % 5], n.rng.randf_range(1.15, 1.38), 0.36, n.rng.randf_range(0.9, 1.35))
		x += 0.23
		k += 1
	for s: float in [-0.22, 0.12]: # shoes under it
		for q: float in [-0.05, 0.05]:
			n.soft("flesh").ball(Vector3(s + q, 0.035, 0.33), Vector3(0.036, 0.034, 0.1), 8, 5, Color(0.07, 0.035, 0.02))
	n.body(0, 0, 0.25, w, 1.7, 0.42)


## A small painted table with a tilted mirror, combs, a scent bottle and a stool pushed under it.
static func dressing_table(n: Pen, _p: Dictionary) -> void:
	var w: float = 1.05
	n.wood(0, 0.74, 0.23, Vector3(w, 0.04, 0.48), 0.06, 0.012)
	for side: float in [-1.0, 1.0]:
		for z: float in [0.05, 0.41]:
			n.dyed(Forms.at(side * (w * 0.5 - 0.06), 0.36, z), Vector3(0.05, 0.72, 0.05), n.paint, 0.014)
		n.dyed(Forms.at(side * 0.25, 0.65, 0.45), Vector3(0.44, 0.13, 0.03), n.paint, 0.008)
		n.soft("brass").ball(Vector3(side * 0.25, 0.65, 0.475), Vector3.ONE * 0.014, 7, 5, Color.WHITE)
	mirror(n, Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 1.12, 0.1)), 0.27, 0.34)
	n.wood(0, 0.785, 0.1, Vector3(0.36, 0.05, 0.14), 0.04, 0.014)
	comb(n, Vector3(0.22, 0.765, 0.32), 0.4)
	comb(n, Vector3(0.32, 0.765, 0.26), 1.2)
	for k: int in 3:
		n.turn("flesh", Vector3(-0.38 + 0.09 * float(k), 0.76, 0.16 + 0.05 * float(k % 2)), PackedVector2Array([Vector2(0.018, 0), Vector2(0.032, 0.03), Vector2(0.012, 0.06), Vector2(0.018, 0.085), Vector2(0, 0.09)]), 10, [n.a * 1.4, n.paint * 1.4, n.c * 1.3][k])
	n.dyed(Forms.at(-0.26, 0.768, 0.34, 0.2), Vector3(0.24, 0.012, 0.16), n.linen, 0.004, "wicker")
	n.candle(Vector3(0.42, 0.76, 0.12), 0.12)
	n.light(Vector3(0.36, 1.2, 0.3), 0.5, 3.2)
	n.body(0, 0, 0.23, w, 0.76, 0.46)


static func mirror(n: Pen, x: Transform3D, rx: float, ry: float) -> void:
	var glass := n.soft("mirror")
	glass.tube(PackedVector3Array([x * Vector3(0, 0, 0.0), x * Vector3(0, 0, 0.008)]), PackedVector2Array([Vector2(rx, ry), Vector2(rx, ry)]), 24, Color.WHITE)
	var path := PackedVector3Array()
	var girth := PackedVector2Array()
	for k: int in 25:
		var g: float = TAU * float(k) / 24.0
		path.append(x * Vector3(cos(g) * rx, sin(g) * ry, 0.006))
		girth.append(Vector2.ONE * 0.022)
	n.soft("brass").tube(path, girth, 7, Color.WHITE)


static func comb(n: Pen, at: Vector3, turn: float) -> void:
	var bone := Color(0.33, 0.27, 0.17)
	var x := Forms.at(at.x, at.y + 0.004, at.z, turn)
	n.dyed(x, Vector3(0.13, 0.008, 0.022), bone, 0.003)
	for k: int in 9:
		n.dyed(x * Forms.at(-0.056 + 0.014 * float(k), 0, 0.03), Vector3(0.006, 0.005, 0.045), bone, 0.001)


## A tub to lie in, long side along X: `mat` "copper", beaten and rolled at the rim, or "oak", staves and hoops.
static func tub(n: Pen, p: Dictionary) -> void:
	var oak: bool = str(p.get("mat", "copper")) == "oak"
	var wide := Vector2(1.0, 0.56) if not oak else Vector2(1.0, 0.74)
	var r: float = 0.84 if not oak else 0.76
	var h: float = 0.62
	if oak:
		for k: int in 26:
			var g: float = TAU * float(k) / 26.0
			var at := Vector3(cos(g) * (r - 0.03) * wide.x, h * 0.5, sin(g) * (r - 0.03) * wide.y)
			var face: float = atan2(cos(g) / wide.x, sin(g) / wide.y)
			n.wood_at(Transform3D(Basis(Vector3.UP, face), at), Vector3(0.19 * lerpf(wide.y, 1.0, absf(sin(g))), h, 0.045), 0.08 * float(k % 2), 0.008)
		for y: float in [0.1, 0.48]:
			n.turn("brass", Vector3(0, y, 0), PackedVector2Array([Vector2(r, 0), Vector2(r + 0.012, 0), Vector2(r + 0.012, 0.04), Vector2(r, 0.04)]), 26, Color.WHITE, wide)
		n.turn("wicker", Vector3.ZERO, PackedVector2Array([Vector2(r - 0.05, h - 0.01), Vector2(r - 0.05, 0.06), Vector2(0, 0.05)]), 26, Color(0.12, 0.075, 0.035), wide)
	else:
		n.turn("copper", Vector3.ZERO, PackedVector2Array([Vector2(r * 0.74, 0.0), Vector2(r * 0.8, 0.04), Vector2(r * 0.78, 0.09), Vector2(r * 0.9, 0.3), Vector2(r * 0.97, h - 0.05), Vector2(r * 1.03, h - 0.02),
				Vector2(r * 1.05, h + 0.01), Vector2(r * 1.02, h + 0.03), Vector2(r * 0.96, h), Vector2(r * 0.86, 0.3), Vector2(r * 0.7, 0.08), Vector2(0, 0.07)]), 30, Color.WHITE, wide)
		for side: float in [-1.0, 1.0]: # a ring at either end
			n.soft("brass").tube(PackedVector3Array([Vector3(side * r * 0.95, 0.42, -0.09), Vector3(side * (r + 0.08), 0.38, -0.05), Vector3(side * (r + 0.09), 0.36, 0.03), Vector3(side * r * 0.95, 0.42, 0.09)]), PackedVector2Array([Vector2.ONE * 0.011, Vector2.ONE * 0.011, Vector2.ONE * 0.011, Vector2.ONE * 0.011]), 6, Color.WHITE)
	n.turn("water", Vector3(0, 0.46, 0), PackedVector2Array([Vector2(r * 0.9 if not oak else r - 0.05, 0), Vector2(0, 0.001)]), 26, Color.WHITE, wide)
	for k: int in 9: # petals on the water
		var g: float = float(k) * 2.4
		n.soft("flesh").ball(Vector3(cos(g) * 0.08 * float(k) * wide.x, 0.463, sin(g) * 0.08 * float(k) * wide.y), Vector3(0.02, 0.003, 0.014), 6, 3, Color(0.36, 0.09, 0.1))
	var towel := func(u: float, v: float) -> Vector3: # laid over the rim
		var run: float = v * 0.8 - 0.42
		var z: float = r * wide.y * 1.02 + clampf(run, -0.03, 0.045) + 0.02 * signf(run) * absf(run)
		return Vector3(0.28 + (u - 0.5) * 0.4, h + 0.045 - maxf(0.0, absf(run) - 0.03) * (1.0 if run > 0.0 else 0.45), z + 0.006 * sin(u * 19.0))
	n.drape(12, 16, Vector2(0.4, 0.8), towel, func(_u: float, v: float) -> Color: return Pen.flat(n.a if v > 0.86 and v < 0.93 else Color(0.38, 0.35, 0.29)))
	n.body(0, 0, 0, r * 2.0 * wide.x, h, r * 2.0 * wide.y)


## A stand with a basin and a jug, a mirror over it and a towel on its rail.
static func washstand(n: Pen, _p: Dictionary) -> void:
	var w: float = 0.86
	for side: float in [-1.0, 1.0]:
		for z: float in [0.05, 0.43]:
			n.wood(side * (w * 0.5 - 0.04), 0.4, z, Vector3(0.055, 0.8, 0.055), 0.0, 0.012)
		n.wood(side * (w * 0.5 + 0.03), 0.66, 0.24, Vector3(0.028, 0.028, 0.44), 0.05, 0.008)
	n.wood(0, 0.81, 0.24, Vector3(w + 0.03, 0.04, 0.5), 0.06, 0.012)
	n.wood(0, 0.2, 0.24, Vector3(w - 0.06, 0.03, 0.42), 0.0)
	n.wood(0, 0.9, 0.02, Vector3(w, 0.16, 0.025), 0.03, 0.01)
	n.turn("flesh", Vector3(-0.1, 0.832, 0.26), PackedVector2Array([Vector2(0.07, 0), Vector2(0.09, 0.015), Vector2(0.16, 0.07), Vector2(0.195, 0.11), Vector2(0.18, 0.112), Vector2(0.14, 0.07), Vector2(0.06, 0.03), Vector2(0, 0.028)]), 20, Pen.GLAZE)
	n.turn("water", Vector3(-0.1, 0.905, 0.26), PackedVector2Array([Vector2(0.142, 0), Vector2(0, 0.001)]), 18, Color.WHITE)
	jug(n, Vector3(0.27, 0.832, 0.22), 1.15, Pen.GLAZE)
	n.dyed(Forms.at(0.12, 0.845, 0.4, 0.3), Vector3(0.08, 0.026, 0.055), Color(0.33, 0.3, 0.2), 0.011)
	mirror(n, Forms.at(0, 1.5, 0.03), 0.23, 0.3)
	jug(n, Vector3(-0.2, 0.215, 0.24), 1.5, n.paint)
	for k: int in 3:
		n.dyed(Forms.at(0.18, 0.235 + 0.035 * float(k), 0.24), Vector3(0.32, 0.034, 0.28), [n.linen, Color(0.38, 0.35, 0.29), n.a][k], 0.013, "wicker")
	n.hanging(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(w * 0.5 + 0.035, 0.68, 0.24)), 0.34, 0.5, Color(0.38, 0.35, 0.29), n.a, 2.0)
	n.body(0, 0, 0.24, w, 0.84, 0.48)


static func jug(n: Pen, at: Vector3, by: float, col: Color) -> void:
	n.turn("flesh", at, PackedVector2Array([Vector2(0.045, 0) * by, Vector2(0.08, 0.05) * by, Vector2(0.078, 0.11) * by, Vector2(0.04, 0.18) * by, Vector2(0.05, 0.23) * by, Vector2(0.042, 0.228) * by, Vector2(0, 0.18) * by]), 14, col)
	n.soft("flesh").tube(PackedVector3Array([at + Vector3(0.042, 0.21, 0) * by, at + Vector3(0.1, 0.2, 0) * by, at + Vector3(0.115, 0.13, 0) * by, at + Vector3(0.075, 0.07, 0) * by]),
			PackedVector2Array([Vector2(0.012, 0.007) * by, Vector2(0.012, 0.007) * by, Vector2(0.012, 0.007) * by, Vector2(0.01, 0.006) * by]), 6, col)


## Towels on a wooden horse.
static func towel_rail(n: Pen, _p: Dictionary) -> void:
	for side: float in [-1.0, 1.0]:
		n.wood(side * 0.36, 0.47, 0.17, Vector3(0.04, 0.94, 0.04), 0.0, 0.01)
		n.wood(side * 0.36, 0.025, 0.17, Vector3(0.045, 0.05, 0.32), 0.0, 0.012)
	for y: float in [0.92, 0.6]:
		n.soft("flesh").rod(Vector3(-0.38, y, 0.17), Vector3(0.38, y, 0.17), 0.015, 0.015, 7, Color(0.14, 0.09, 0.05))
	n.hanging(Forms.at(-0.12, 0.94, 0.2), 0.42, 0.62, Color(0.38, 0.35, 0.29), n.a, 2.0)
	n.hanging(Forms.at(-0.12, 0.94, 0.14), 0.42, 0.5, Color(0.38, 0.35, 0.29), n.a, 2.0)
	n.hanging(Forms.at(0.2, 0.62, 0.2), 0.3, 0.42, n.a, n.linen, 1.5)
	n.body(0, 0, 0.17, 0.76, 0.95, 0.2)


## A privy seat: a boarded box with a lid, a bucket of ash, a rack of moss and a sprig of lavender against the wall.
static func privy(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.1)
	for k: int in 3:
		n.wood(0, 0.08 + 0.145 * float(k), 0.55, Vector3(w, 0.14, 0.03), -0.02)
	n.wood(0, 0.455, 0.29, Vector3(w + 0.02, 0.04, 0.58), 0.08, 0.012)
	n.turn("planks", Vector3(-0.05, 0.476, 0.31), PackedVector2Array([Vector2(0.19, 0), Vector2(0.19, 0.022), Vector2(0.17, 0.03), Vector2(0, 0.03)]), 18, Pen.KitSkin.paint(n.tone + 0.12, 0, 1.0, Pen.KitSkin.DRESSED))
	n.wood(-0.05, 0.52, 0.31, Vector3(0.14, 0.028, 0.035), 0.0, 0.01)
	n.turn("flesh", Vector3(w * 0.5 - 0.14, 0.476, 0.2), PackedVector2Array([Vector2(0.06, 0), Vector2(0.085, 0.12), Vector2(0.08, 0.12), Vector2(0, 0.08)]), 12, Pen.CLAY)
	for k: int in 9:
		n.soft("flesh").ball(Vector3(w * 0.5 - 0.14 + n.rng.randf_range(-0.05, 0.05), 0.58, 0.2 + n.rng.randf_range(-0.05, 0.05)), Vector3(0.034, 0.028, 0.034), 6, 4, Pen.LEAF * n.rng.randf_range(1.0, 1.8))
	n.wood(0, 1.3, 0.1, Vector3(0.6, 0.03, 0.18), 0.04)
	n.candle(Vector3(-0.2, 1.315, 0.1), 0.1)
	jug(n, Vector3(0.12, 1.315, 0.1), 0.8, n.paint)
	n.light(Vector3(-0.1, 1.6, 0.4), 0.5, 3.0)
	n.body(0, 0, 0.29, w, 0.48, 0.58)


## A cluster of candles of all heights on a tray.
static func candles(n: Pen, p: Dictionary) -> void:
	n.turn("brass", Vector3.ZERO, PackedVector2Array([Vector2(0.13, 0), Vector2(0.15, 0.012), Vector2(0.14, 0.014), Vector2(0, 0.006)]), 16, Color.WHITE)
	for k: int in 5:
		var g: float = TAU * float(k) / 5.0
		n.candle(Vector3(cos(g) * 0.085, 0.01, sin(g) * 0.085), n.rng.randf_range(0.05, 0.17))
	n.light(Vector3(0, 0.42, 0), Forms.f(p, "energy", 0.7), 3.8)


## A cloth across a doorway or a corner, `w` wide, drawn aside by `open` of it. Its rail is at y = 0.
static func screen(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.1)
	var open: float = Forms.f(p, "open", 0.55)
	n.soft("flesh").rod(Vector3(-w * 0.5 - 0.05, 0, 0), Vector3(w * 0.5 + 0.05, 0, 0), 0.016, 0.016, 7, Color(0.13, 0.08, 0.04))
	var still: float = w * (1.0 - open)
	n.hanging(Forms.at(-w * 0.5 + still * 0.5, 0, 0), still, Forms.f(p, "h", 2.1), n.a, n.c, still * 9.0, 0.92)
