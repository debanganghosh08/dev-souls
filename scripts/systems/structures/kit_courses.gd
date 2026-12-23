extends RefCounted
## The courses a mason lays, shared by every stone skin (G-KIT): plain faces, corner stones, jambs, lintels, bands and
## coping. Faces grow by at most OUT; nothing enters an opening; tops stay level with the collision.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const OUT := 0.035
const HOLE := 0.012     # the core's opening is this much wider, so jamb stones and not the core are the jamb


static func faces(s: KitSkin, xa: float, xb: float, ya: float, yb: float, hz: float) -> void:
	if xb - xa < 0.005 or yb - ya < 0.005:
		return
	s.quad(Vector3(xa, ya, hz), Vector3(xb, ya, hz), Vector3(xb, yb, hz), Vector3(xa, yb, hz))
	s.quad(Vector3(xb, ya, -hz), Vector3(xa, ya, -hz), Vector3(xa, yb, -hz), Vector3(xb, yb, -hz))


## Both faces around one opening, and the four sides of the hole.
static func faces_round(s: KitSkin, hx: float, h: float, hz: float, door: Rect2) -> void:
	var xa: float = maxf(-hx, door.position.x - HOLE)
	var xb: float = minf(hx, door.end.x + HOLE)
	var ya: float = maxf(0.0, door.position.y - HOLE) if door.position.y > 0.01 else 0.0
	var yb: float = minf(h, door.end.y + HOLE)
	faces(s, -hx, xa, 0.0, h, hz)
	faces(s, xb, hx, 0.0, h, hz)
	faces(s, xa, xb, 0.0, ya, hz)
	faces(s, xa, xb, yb, h, hz)
	s.quad(Vector3(xa, ya, hz), Vector3(xa, ya, -hz), Vector3(xa, yb, -hz), Vector3(xa, yb, hz))
	s.quad(Vector3(xb, ya, -hz), Vector3(xb, ya, hz), Vector3(xb, yb, hz), Vector3(xb, yb, -hz))
	if yb < h:
		s.quad(Vector3(xa, yb, -hz), Vector3(xb, yb, -hz), Vector3(xb, yb, hz), Vector3(xa, yb, hz))
	if ya > 0.0:
		s.quad(Vector3(xa, ya, hz), Vector3(xb, ya, hz), Vector3(xb, ya, -hz), Vector3(xa, ya, -hz))


## Ends, top and underside.
static func shell(s: KitSkin, hx: float, ya: float, yb: float, hz: float) -> void:
	s.quad(Vector3(-hx, ya, -hz), Vector3(-hx, ya, hz), Vector3(-hx, yb, hz), Vector3(-hx, yb, -hz))
	s.quad(Vector3(hx, ya, hz), Vector3(hx, ya, -hz), Vector3(hx, yb, -hz), Vector3(hx, yb, hz))
	s.quad(Vector3(-hx, yb, hz), Vector3(hx, yb, hz), Vector3(hx, yb, -hz), Vector3(-hx, yb, -hz))


## Jambs, a sill or none, a lintel, and over a doorway a relieving arch set in the face above it.
static func dress_opening(s: KitSkin, door: Rect2, h: float, hz: float, hx: float) -> void:
	var ow: float = door.size.x
	jamb(s, door.position.x, -1.0, door.position.y, door.end.y, hz, door.position.x + hx)
	jamb(s, door.end.x, 1.0, door.position.y, door.end.y, hz, hx - door.end.x)
	var mid: float = door.get_center().x
	var bear: float = minf(0.28, minf(door.position.x + hx, hx - door.end.x))
	var over: float = h - door.end.y
	if over > 0.12:
		var tall: float = minf(0.3, over)
		s.stone(Basis.IDENTITY, Vector3(mid, door.end.y + tall * 0.5, 0.0), Vector3(ow + 2.0 * bear, tall, 2.0 * (hz + OUT + 0.012)), 0.5)
	if door.position.y > 0.15:
		s.stone(Basis.IDENTITY, Vector3(mid, door.position.y - 0.085, 0.0), Vector3(ow + minf(0.24, 2.0 * bear), 0.17, 2.0 * (hz + 0.075)), 0.55, 0.2)
	var rise: float = ow * 0.24
	if ow < 0.85 or over < 0.3 + rise + 0.42 or bear < 0.2:
		return
	# A shallow arc of wedge stones: chord a little wider than the door, springing from the lintel's top.
	var half: float = ow * 0.5 + 0.16
	var radius: float = (half * half + rise * rise) / (2.0 * rise)
	var spread: float = asin(clampf(half / radius, 0.0, 1.0))
	var centre := Vector2(mid, door.end.y + 0.3 + rise - radius)
	var count: int = maxi(5, roundi(2.0 * spread * radius / 0.24) | 1)
	for i: int in count:
		var a: float = lerpf(-spread, spread, (float(i) + 0.5) / float(count))
		var deep: float = s.rng.randf_range(0.27, 0.32)
		var r: float = radius + deep * 0.5
		s.stone(Basis(Vector3.BACK, -a), Vector3(centre.x + sin(a) * r, centre.y + cos(a) * r, 0.0),
				Vector3(2.0 * spread * r / float(count) * 0.99, deep, 2.0 * (hz + OUT)))


## Long and short stones up one side of an opening; `side` points away from the opening, into the wall.
static func jamb(s: KitSkin, x: float, side: float, ya: float, yb: float, hz: float, room: float = 9.0) -> void:
	var y: float = ya
	var long: bool = side > 0.0
	while y < yb - 0.02:
		var tall: float = s.rng.randf_range(0.26, 0.4)
		if yb - y - tall < 0.16:
			tall = yb - y
		var deep: float = minf(0.42 if long else 0.24, room)
		s.stone(Basis.IDENTITY, Vector3(x + side * deep * 0.5, y + tall * 0.5, 0.0),
				Vector3(deep, tall * 0.99, 2.0 * (hz + OUT * s.rng.randf_range(0.6, 1.0))))
		long = not long
		y += tall


## Corner stones on a free end, alternately long and short, standing proud of the end and of both faces.
static func quoins(s: KitSkin, x: float, side: float, ya: float, yb: float, hz: float) -> void:
	var y: float = ya
	var long: bool = true
	while y < yb - 0.05:
		var tall: float = minf(s.rng.randf_range(0.28, 0.42), yb - y)
		var deep: float = 0.56 if long else 0.32
		s.stone(Basis.IDENTITY, Vector3(x + side * (OUT - deep * 0.5), y + tall * 0.5, 0.0), Vector3(deep, tall * 0.99, 2.0 * (hz + OUT)))
		long = not long
		y += tall


## Where two walls meet: stones laid across both by turns, filling the notch the two massings leave between them.
static func corner_pile(s: KitSkin, side: float, hx: float, hz: float, corner: Vector3, h: float) -> void:
	var y: float = 0.0
	var along: bool = true
	while y < h - 0.03:
		var tall: float = s.rng.randf_range(0.28, 0.42)
		if h - y - tall < 0.15:
			tall = h - y
		var x0: float = corner.x - 2.0 * corner.y - (0.32 if along else OUT)
		var z1: float = hz + (OUT if along else 0.34)
		var x1: float = corner.x + OUT
		s.stone(Basis.IDENTITY, Vector3(side * (hx + (x0 + x1) * 0.5), y + tall * 0.5, corner.z * (z1 - hz - OUT) * 0.5),
				Vector3(x1 - x0, tall * 0.99, z1 + hz + OUT))
		along = not along
		y += tall


static func corner_stone(s: KitSkin, side: float, hx: float, hz: float, corner: Vector3, ya: float, yb: float, out: float) -> void:
	var x0: float = corner.x - 2.0 * corner.y
	var x1: float = corner.x + out
	s.stone(Basis.IDENTITY, Vector3(side * (hx + (x0 + x1) * 0.5), (ya + yb) * 0.5, -corner.z * out * 0.5), Vector3(x1 - x0, yb - ya, 2.0 * hz + out))


static func stack(s: KitSkin, corner: Vector3, out: Vector3, tall: float, wide: float, deep: float) -> void:
	var y: float = 0.0
	var long: bool = out.x > 0.0
	while y < tall - 0.05:
		var th: float = minf(s.rng.randf_range(0.28, 0.42), tall - y)
		var lx: float = wide if long else wide * 0.6
		var lz: float = deep * 0.6 if long else deep
		s.stone(Basis.IDENTITY, corner + Vector3(out.x * (OUT - lx * 0.5), y + th * 0.5, OUT - lz * 0.5), Vector3(lx, th * 0.99, lz))
		long = not long
		y += th


## Slabs along a bare top, their upper faces level with the collision to within a centimetre and a half. A wide
## top is edged on both sides and its middle is the core.
static func coping(s: KitSkin, xa: float, xb: float, h: float, hz: float) -> void:
	var tall: float = minf(0.15, h * 0.35)
	var rows: Array[float] = [0.0]
	var deep: float = 2.0 * (hz + 0.05)
	if hz > 0.42:
		deep = 0.42
		rows = [-(hz + 0.05 - deep * 0.5), hz + 0.05 - deep * 0.5]
	for z: float in rows:
		var x: float = xa
		while x < xb - 0.01:
			var wide: float = s.rng.randf_range(0.5, 0.95)
			if xb - x - wide < 0.35:
				wide = xb - x
			var top: float = h - s.rng.randf_range(0.0, 0.015)
			s.stone(Basis.IDENTITY, Vector3(x + wide * 0.5, top - tall * 0.5, z + s.rng.randf_range(-0.012, 0.012)),
					Vector3(wide * 0.99, tall, deep), -1.0, 0.15)
			x += wide


## A plinth or string course laid as separate stones, broken where the massing breaks it.
static func band(s: KitSkin, hx: float, hz: float, ya: float, yb: float, out: float, door: Rect2) -> void:
	if yb - ya < 0.02 or out <= 0.0:
		return
	var spans: Array[Vector2] = [Vector2(-hx, hx)]
	if door.size.x > 0.0 and ya < door.end.y and yb > door.position.y:
		spans = [Vector2(-hx, door.position.x), Vector2(door.end.x, hx)]
	for span: Vector2 in spans:
		for face: float in [-1.0, 1.0]:
			var x: float = span.x
			while x < span.y - 0.01:
				var wide: float = s.rng.randf_range(0.7, 1.25)
				if span.y - x - wide < 0.45:
					wide = span.y - x
				var deep: float = out + 0.12
				s.stone(Basis.IDENTITY, Vector3(x + wide * 0.5, (ya + yb) * 0.5, face * (hz + out - deep * 0.5)),
						Vector3(wide * 0.995, yb - ya, deep))
				x += wide


static func ring_band(s: KitSkin, hx: float, hz: float, ya: float, yb: float, out: float) -> void:
	for f: int in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * float(f))
		var half: float = (hx if f % 2 == 0 else hz) + out
		var z: float = hz if f % 2 == 0 else hx
		var n: int = maxi(1, roundi(2.0 * half / 0.95))
		var wide: float = 2.0 * half / float(n)
		for i: int in n:
			s.stone(turn, turn * Vector3(-half + wide * (float(i) + 0.5), (ya + yb) * 0.5, z + out - (out + 0.12) * 0.5),
					Vector3(wide * 0.995, yb - ya, out + 0.12))


## Single stones standing a finger proud of the face: what a raking light catches on an old wall.
static func proud(s: KitSkin, hx: float, h: float, hz: float, door: Rect2, per_metre: float) -> void:
	var keep_off: Rect2 = door.grow(0.5)
	for _i: int in mini(90, roundi(2.0 * hx * h * per_metre * 2.0)):
		var x: float = s.rng.randf_range(-hx + 0.35, hx - 0.35)
		var y: float = s.rng.randf_range(0.3, h - 0.35)
		var side: float = 1.0 if s.rng.randf() < 0.5 else -1.0
		if hx > 0.5 and h > 0.8 and (door.size.x <= 0.0 or not keep_off.has_point(Vector2(x, y))):
			one_proud(s, x, y, hz, side)


static func one_proud(s: KitSkin, x: float, y: float, hz: float, side: float) -> void:
	var deep: float = 0.16
	s.stone(Basis(Vector3.BACK, s.rng.randf_range(-0.03, 0.03)), Vector3(x, y, side * (hz + s.rng.randf_range(0.008, 0.03) - deep * 0.5)),
			Vector3(s.rng.randf_range(0.34, 0.7), s.rng.randf_range(0.13, 0.22), deep), s.rng.randf_range(0.12, 0.42))
