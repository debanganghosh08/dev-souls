extends RefCounted
## What makes a room somebody's own, drawn with kit_pen.gd: rugs, tapestries, curtains, candles, flowers, plants, the
## cat's basket and the little table. Same contract as kit_home_sit.gd: one thing round its own origin.

const Pen := preload("res://scripts/systems/structures/kit_pen.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")


## `style`: "border" (a woven carpet), "braid" (an oval of plaited rags), "stripe", "fleece".
static func rug(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 2.0)
	var d: float = Forms.f(p, "d", 1.4)
	var style: String = str(p.get("style", "border"))
	var off: float = n.rng.randf() * 9.0
	var round_it: bool = style == "braid" or style == "fleece"
	var lie := func(u: float, v: float) -> Vector3:
		var x: float = u * 2.0 - 1.0
		var z: float = v * 2.0 - 1.0
		if round_it: # a square grid drawn onto an ellipse
			var keep := Vector2(x * sqrt(maxf(0.0, 1.0 - z * z * 0.5)), z * sqrt(maxf(0.0, 1.0 - x * x * 0.5)))
			x = keep.x
			z = keep.y
			if style == "fleece":
				var g: float = 1.0 + 0.09 * sin(atan2(z, x) * 5.0 + off)
				x *= g
				z *= g
		var edge: float = clampf((1.0 - (Vector2(x, z).length() if round_it else maxf(absf(x), absf(z)))) * d * 6.0, 0.0, 1.0)
		var pile: float = 0.03 + 0.012 * sin(x * 31.0 + off) * sin(z * 27.0) if style == "fleece" else 0.012 + 0.004 * sin(x * w * 3.0 + off + z)
		return Vector3(x * w * 0.5, 0.003 + edge * pile, z * d * 0.5)
	var dye := func(u: float, v: float) -> Color:
		var x: float = absf(u * 2.0 - 1.0) * w * 0.5
		var z: float = absf(v * 2.0 - 1.0) * d * 0.5
		var rim: float = minf(w * 0.5 - x, d * 0.5 - z)
		match style:
			"fleece":
				return Pen.flat(Color(0.36, 0.33, 0.27) * (0.82 + 0.18 * sin(u * 40.0 + off) * sin(v * 33.0)))
			"braid":
				var ring: int = int(maxf(x / w, z / d) * 2.0 * 7.0)
				return Pen.flat([n.a, n.linen, n.c, n.linen * 0.7][ring % 4] * (0.85 + 0.15 * sin((u + v) * 90.0)))
			"stripe":
				return Pen.flat([n.a, n.linen, n.a * 0.6, n.c, n.linen * 0.8][int(u * w * 6.0) % 5])
		if rim < 0.05:
			return Pen.flat(n.linen * 0.8)
		if rim < 0.2:
			return Pen.flat(n.c if fmod(x * 8.0 + z * 8.0, 1.0) < 0.5 else n.linen * 0.7)
		if rim < 0.25:
			return Pen.flat(n.linen * 0.75)
		var star: float = absf(fmod(x + 0.001, 0.44) - 0.22) + absf(fmod(z + 0.001, 0.44) - 0.22)
		return Pen.flat(n.a * 1.05 if star > 0.13 else (n.c if star > 0.075 else n.linen * 0.8))
	n.drape(clampi(roundi(w / 0.06), 10, 44), clampi(roundi(d / 0.06), 10, 34), Vector2(w, d), lie, dye)


## Woven pictures on a pole: hills, a tree and a sun in the household's own wools.
static func tapestry(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.3)
	var h: float = Forms.f(p, "h", 1.5)
	n.soft("flesh").rod(Vector3(-w * 0.5 - 0.07, 0, 0.05), Vector3(w * 0.5 + 0.07, 0, 0.05), 0.016, 0.016, 7, Color(0.13, 0.08, 0.04))
	var lie := func(u: float, v: float) -> Vector3:
		return Vector3((u - 0.5) * w, -v * h, 0.045 + 0.012 * sin(u * 16.0) * (0.3 + v))
	var woven: bool = n.rng.randf() < 0.6
	var dye := func(u: float, v: float) -> Color:
		var rim: float = minf(minf(u, 1.0 - u) * w, minf(v, 1.0 - v) * h)
		if rim < 0.075:
			return Pen.flat(n.c * 0.8)
		if rim < 0.115:
			return Pen.flat(n.linen * 0.7)
		if woven: # chevrons, five colours down the cloth
			var zig: float = absf(fposmod(u * w / 0.3 + 0.5, 1.0) * 2.0 - 1.0) * 0.12
			var band: int = int(floorf((v * h + zig) / 0.1))
			return Pen.flat([n.a, n.linen * 0.85, n.c, n.a * 0.55, n.paint * 1.2, n.linen * 0.6][posmod(band, 6)])
		var up: float = 1.0 - v
		if Vector2((u - 0.72) * w, (up - 0.74) * h).length() < 0.13:
			return Pen.flat(Color(0.33, 0.19, 0.04))
		if Vector2((u - 0.34) * w, (up - 0.62) * h * 0.8).length() < 0.21 + 0.03 * sin(u * 60.0):
			return Pen.flat(Color(0.04, 0.075, 0.03))
		if absf(u - 0.34) * w < 0.03 and up > 0.2 and up < 0.6:
			return Pen.flat(Color(0.07, 0.04, 0.02))
		if up < 0.28 + 0.07 * sin(u * 5.0):
			return Pen.flat(Color(0.075, 0.095, 0.035))
		if up < 0.44 + 0.08 * sin(u * 7.0 + 2.0):
			return Pen.flat(n.a * 0.8)
		return Pen.flat(n.linen * 0.8)
	n.drape(38, 42, Vector2(w, h), lie, dye)


## A rail over a window `w` wide whose top is y = 0, and a curtain drawn back to either side of it.
static func curtains(n: Pen, p: Dictionary) -> void:
	var w: float = Forms.f(p, "w", 1.0)
	var h: float = Forms.f(p, "h", 1.5)
	n.soft("brass").rod(Vector3(-w * 0.5 - 0.34, 0.03, 0.1), Vector3(w * 0.5 + 0.34, 0.03, 0.1), 0.012, 0.012, 7, Color.WHITE)
	for side: float in [-1.0, 1.0]:
		n.soft("brass").ball(Vector3(side * (w * 0.5 + 0.36), 0.03, 0.1), Vector3.ONE * 0.026, 8, 6, Color.WHITE)
		n.soft("brass").rod(Vector3(side * (w * 0.5 + 0.3), 0.03, 0.0), Vector3(side * (w * 0.5 + 0.3), 0.03, 0.1), 0.008, 0.008, 5, Color.WHITE)
		n.hanging(Forms.at(side * (w * 0.5 + 0.1), 0.02, 0.1), 0.42, h, n.a if not bool(p.get("alt", false)) else n.linen, n.c, 3.5, 0.72)


static func candelabra(n: Pen, p: Dictionary) -> void:
	n.turn("brass", Vector3.ZERO, PackedVector2Array([Vector2(0.15, 0), Vector2(0.15, 0.02), Vector2(0.05, 0.05), Vector2(0.018, 0.09), Vector2(0.016, 0.7), Vector2(0.032, 0.73), Vector2(0.016, 0.76), Vector2(0.015, 1.3), Vector2(0.03, 1.32), Vector2(0.0, 1.33)]), 12, Color.WHITE)
	for k: int in 3:
		var side: float = float(k) - 1.0
		if side != 0.0:
			n.soft("brass").tube(PackedVector3Array([Vector3(0, 1.1, 0), Vector3(side * 0.12, 1.06, 0), Vector3(side * 0.19, 1.14, 0), Vector3(side * 0.19, 1.27, 0)]), PackedVector2Array([Vector2.ONE * 0.011, Vector2.ONE * 0.011, Vector2.ONE * 0.011, Vector2.ONE * 0.011]), 6, Color.WHITE)
		n.turn("brass", Vector3(side * 0.19, 1.27 if side != 0.0 else 1.33, 0), PackedVector2Array([Vector2(0.012, 0), Vector2(0.04, 0.012), Vector2(0.042, 0.02), Vector2(0.0, 0.018)]), 10, Color.WHITE)
		n.candle(Vector3(side * 0.19, 1.285 if side != 0.0 else 1.345, 0), 0.15)
	n.light(Vector3(0, 1.75, 0), Forms.f(p, "energy", 0.8), 4.4)
	n.body(0, 0, 0, 0.26, 1.3, 0.26)


static func vase(n: Pen, _p: Dictionary) -> void:
	n.turn("flesh", Vector3.ZERO, PackedVector2Array([Vector2(0.04, 0), Vector2(0.075, 0.05), Vector2(0.07, 0.12), Vector2(0.035, 0.18), Vector2(0.045, 0.21), Vector2(0.037, 0.208), Vector2(0.0, 0.17)]), 14, n.paint * 1.2)
	var petals: Array[Color] = [Color(0.36, 0.06, 0.07), Color(0.42, 0.38, 0.3), Color(0.38, 0.22, 0.03), Color(0.16, 0.11, 0.26)]
	for k: int in 13:
		var g: float = float(k) * 2.4
		var out: float = n.rng.randf_range(0.03, 0.14)
		var tip := Vector3(cos(g) * out, n.rng.randf_range(0.3, 0.44) - out * 0.4, sin(g) * out)
		n.soft("flesh").rod(Vector3(cos(g) * 0.015, 0.18, sin(g) * 0.015), tip, 0.003, 0.002, 4, Pen.LEAF)
		var col: Color = petals[(k * 7) % 4]
		for q: int in 5:
			var h: float = TAU * float(q) / 5.0 + g
			n.soft("flesh").ball(tip + Vector3(cos(h) * 0.017, 0.0, sin(h) * 0.017), Vector3(0.014, 0.007, 0.014), 5, 3, col)
		n.soft("flesh").ball(tip + Vector3(0, 0.006, 0), Vector3.ONE * 0.009, 5, 3, Color(0.3, 0.18, 0.03))
		n.soft("flesh").ball(tip * Vector3(0.7, 0.75, 0.7), Vector3(0.022, 0.005, 0.012), 5, 3, Pen.LEAF)


## A bushy plant in a clay pot on the floor.
static func plant(n: Pen, p: Dictionary) -> void:
	var r: float = Forms.f(p, "r", 0.17)
	n.turn("flesh", Vector3.ZERO, PackedVector2Array([Vector2(r * 0.7, 0), Vector2(r, r * 1.5), Vector2(r * 1.1, r * 1.5), Vector2(r * 1.1, r * 1.8), Vector2(r * 0.95, r * 1.8), Vector2(r * 0.9, r * 1.6), Vector2(0, r * 1.6)]), 14, Pen.CLAY)
	for k: int in 26:
		var g: float = float(k) * 2.4
		var out: float = r * n.rng.randf_range(0.6, 1.9)
		var up: float = r * n.rng.randf_range(2.6, 5.0)
		var root := Vector3(cos(g) * r * 0.3, r * 1.6, sin(g) * r * 0.3)
		var mid := Vector3(cos(g) * out * 0.6, up, sin(g) * out * 0.6)
		var tip := Vector3(cos(g) * out, up - r * 0.5, sin(g) * out)
		n.soft("flesh").tube(PackedVector3Array([root, mid, mid.lerp(tip, 0.6), tip]), PackedVector2Array([Vector2(0.004, 0.003), Vector2(0.02, 0.003), Vector2(0.026, 0.003), Vector2(0.002, 0.001)]), 5, Pen.LEAF * n.rng.randf_range(0.7, 1.5))
	n.body(0, 0, 0, r * 2.0, r * 1.8, r * 2.0)


## A wicker basket with a cushion in it, and whoever sleeps there: `who` "cat", "dog" or "" for nobody.
static func basket(n: Pen, p: Dictionary) -> void:
	var who: String = str(p.get("who", "cat"))
	var by: float = 1.35 if who == "dog" else 1.0
	var straw := Color(0.19, 0.125, 0.055)
	for k: int in 5:
		n.turn("wicker", Vector3(0, 0.03 * float(k) * by, 0), PackedVector2Array([Vector2(0.24 + 0.012 * float(k), 0), Vector2(0.262 + 0.012 * float(k), 0.016), Vector2(0.24 + 0.012 * float(k), 0.032), Vector2(0.21 + 0.012 * float(k), 0.016), Vector2(0.22, 0)]), 20, straw * (0.8 + 0.14 * float(k % 2)), Vector2(by, by * 0.8))
	n.cushion(Forms.at(0, 0.05, 0), Vector3(0.34 * by, 0.09, 0.27 * by), n.a, 8)
	if who == "":
		return
	var fur: Color = Color(p["fur"]) if p.has("fur") else (Color(0.23, 0.11, 0.04) if who == "cat" else Color(0.11, 0.08, 0.055))
	var t := n.soft("wicker")
	var path := PackedVector3Array()
	var girth := PackedVector2Array()
	for k: int in 11: # curled round: rump, back, shoulders, head on its own tail
		var g: float = lerpf(-0.6, 4.1, float(k) / 10.0)
		path.append(Vector3(cos(g) * 0.105, 0.115 + 0.008 * sin(float(k)), sin(g) * 0.085) * by)
		girth.append(Vector2.ONE * by * [0.012, 0.055, 0.075, 0.08, 0.08, 0.078, 0.074, 0.066, 0.052, 0.044, 0.012][k])
	t.tube(path, girth, 11, fur)
	var head: Vector3 = Vector3(-0.03, 0.15, -0.045) * by
	t.ball(head, Vector3(0.05, 0.042, 0.047) * by, 10, 7, fur * 1.08)
	t.ball(head + Vector3(0.035, -0.012, 0.03) * by, Vector3(0.024, 0.018, 0.022) * by, 7, 5, fur * 1.5)
	for side: float in [-1.0, 1.0]:
		var ear: Vector3 = head + Vector3(-0.012 + side * 0.022, 0.03, -side * 0.02) * by
		t.tube(PackedVector3Array([ear, ear + Vector3(0, 0.036 if who == "cat" else 0.006, 0) * by]), PackedVector2Array([Vector2(0.018, 0.012) * by, Vector2(0.002, 0.002)]), 5, fur * 0.8)
	t.tube(PackedVector3Array([Vector3(0.09, 0.1, -0.06) * by, Vector3(0.14, 0.1, 0.03) * by, Vector3(0.08, 0.11, 0.115) * by, Vector3(-0.03, 0.12, 0.12) * by]), PackedVector2Array([Vector2.ONE * 0.022, Vector2.ONE * 0.02, Vector2.ONE * 0.018, Vector2.ONE * 0.008]), 7, fur * 0.75)


## A little round table to stand a candle or a cup on.
static func side_table(n: Pen, _p: Dictionary) -> void:
	n.turned(Vector3(0, 0.56, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.23, 0.0), Vector2(0.245, 0.012), Vector2(0.245, 0.03), Vector2(0.235, 0.04), Vector2(0.0, 0.04)]), 18)
	n.turned(Vector3(0, 0.1, 0), PackedVector2Array([Vector2(0.03, 0.0), Vector2(0.045, 0.06), Vector2(0.028, 0.12), Vector2(0.036, 0.26), Vector2(0.024, 0.34), Vector2(0.045, 0.46)]), 9)
	for k: int in 3:
		var g: float = TAU * float(k) / 3.0
		n.wood_at(Transform3D(Basis(Vector3.UP, -g) * Basis(Vector3.BACK, -0.42), Vector3(cos(g) * 0.11, 0.075, sin(g) * 0.11)), Vector3(0.25, 0.04, 0.045), 0.0, 0.012)
	n.body(0, 0, 0, 0.4, 0.6, 0.4)
