extends RefCounted
## W24-F. What the player's home gains as the family grows, drawn with the homes kit's own pen (W23-C, kit_pen.gd) so
## it is wood and cloth of the same house: the banner and a lantern by the door, a cradle under the bedroom window,
## and for children out of it a toy chest, small cloaks on low pegs, toys on the rug, bedrolls by the hearth (laid out
## and slept in at night: a sleeping child is a quilt and a tuft of hair, never a figure), a leaf on the kitchen table
## and a stool each. data/family.json `things` says where; `when` says for whom. Two nodes, a few draws.

const Pen := preload("res://scripts/systems/structures/kit_pen.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const SCHEME := "sea"
const QUILTS: Array[Color] = [Color(0.20, 0.07, 0.05), Color(0.06, 0.10, 0.15), Color(0.10, 0.13, 0.06), Color(0.19, 0.13, 0.05), Color(0.13, 0.07, 0.12), Color(0.07, 0.12, 0.12)]
const SKIN := {"w_fair": Color(0.62, 0.40, 0.30), "w_rose": Color(0.63, 0.38, 0.30), "w_olive": Color(0.48, 0.29, 0.18), "w_amber": Color(0.36, 0.18, 0.09),
		"w_brown": Color(0.22, 0.10, 0.05), "w_umber": Color(0.11, 0.045, 0.025), "w_ebony": Color(0.06, 0.028, 0.018), "w_ivory": Color(0.66, 0.44, 0.31), "w_gold": Color(0.53, 0.31, 0.18)}


## `state`: {"babes": [child], "children": [child], "night": bool, "banner": {...}, "founded": bool}.
## -> [inside, outside]; either may be null when it would be empty.
static func build(things: Array, state: Dictionary) -> Array[Node3D]:
	var babes: Array = state.get("babes", [])
	var young: Array = state.get("children", [])
	var inside := Pen.new("house_inside", SCHEME, 24 + babes.size() * 7 + young.size())
	var outside := Pen.new("house_outside", SCHEME, 24)
	var drawn := [0, 0]
	var deep: bool = Pen.KitSkin.deep
	for thing: Dictionary in things:
		var when: String = str(thing.get("when", ""))
		if (when == "babe" and babes.is_empty()) or (when == "child" and young.is_empty()) or (when == "family" and not bool(state.get("founded", false))):
			continue
		if when == "kin":
			continue # no guest room in the house as it stands: see the report
		var out: bool = str(thing.get("k", "")) == "night_light"
		var n: Pen = outside if out else inside
		Pen.KitSkin.deep = not out
		var at: Array = thing.get("at", [0, 0, 0])
		n.place(Forms.at(float(at[0]), float(at[1]), float(at[2]), deg_to_rad(float(thing.get("yaw", 0.0)))))
		match str(thing.get("k", "")):
			"cradle": _cradle(n, babes)
			"toy_chest": _toy_chest(n)
			"toys":
				if not bool(state.get("night", false)): # put away in the chest when the bedrolls are laid out
					_toys(n, young.size())
			"small_pegs": _pegs(n, young)
			"pallets": _pallets(n, young, bool(state.get("night", false)))
			"leaf": _leaf(n)
			"stools": _stools(n, young.size())
			"night_light": _lantern(n)
		n.done()
		drawn[1 if out else 0] += 1
	if bool(state.get("founded", false)):
		var house: Dictionary = state.get("house", {})
		var at: Array = house.get("banner_at", [1.05, 0.3, 4.02])
		Pen.KitSkin.deep = false
		outside.place(Forms.at(float(at[0]), float(at[1]), float(at[2]), deg_to_rad(float(house.get("banner_yaw", 0.0)))))
		_banner(outside, state.get("banner", {}))
		outside.done()
		drawn[1] += 1
	Pen.KitSkin.deep = deep
	var nodes: Array[Node3D] = [null, null]
	if drawn[0] > 0:
		nodes[0] = _node(inside, "HouseInside", 26.0)
	if drawn[1] > 0:
		nodes[1] = _node(outside, "HouseOutside", 80.0)
	return nodes


static func _node(n: Pen, name: String, far: float) -> Node3D:
	var node: Node3D = StructureKit.make_node(n.piece("room"), name)
	var seen: GeometryInstance3D = node.get_child(0) as GeometryInstance3D
	if seen != null:
		seen.visibility_range_end = far
		seen.visibility_range_end_margin = far * 0.12
		seen.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return node


static func skin_of(child: Dictionary) -> Color:
	return SKIN.get(str((child.get("look", {}) as Dictionary).get("skin", "w_fair")), SKIN["w_fair"])


static func hair_of(child: Dictionary) -> Color:
	return Color(str((child.get("look", {}) as Dictionary).get("hair", "#3a2c20"))).srgb_to_linear()


static func _ball(n: Pen, at: Vector3, r: float, col: Color, mat: String = "cloth", squash: float = 1.0) -> void:
	var profile := PackedVector2Array()
	for k: int in 8:
		var q: float = PI * float(k) / 7.0
		profile.append(Vector2(maxf(sin(q) * r, 0.0005), (1.0 - cos(q)) * r * squash))
	n.turn(mat, at, profile, 10, Pen.flat(col))


# A rocking cradle with a hood, its head to -X; the babe in it is a swaddled bundle and a small round head in a cap.
static func _cradle(n: Pen, babes: Array) -> void:
	var w: float = 0.44
	var l: float = 0.86
	for end: float in [-1.0, 1.0]:
		n.wood(end * (l * 0.5 - 0.06), 0.045, 0.0, Vector3(0.05, 0.07, w + 0.24), -0.05, 0.02)
		n.wood(end * (l * 0.5 - 0.015), 0.32, 0.0, Vector3(0.03, 0.36 + (0.2 if end < 0.0 else 0.0), w), 0.0)
	for side: float in [-1.0, 1.0]:
		n.wood(0.0, 0.29, side * (w * 0.5 - 0.012), Vector3(l - 0.04, 0.3, 0.024), 0.03)
		n.wood(-l * 0.5 + 0.16, 0.52, side * (w * 0.5 - 0.012), Vector3(0.3, 0.17, 0.024), 0.03)
	n.wood(0.0, 0.13, 0.0, Vector3(l - 0.06, 0.025, w - 0.04), -0.04)
	n.wood(-l * 0.5 + 0.16, 0.62, 0.0, Vector3(0.3, 0.022, w), 0.03)
	n.cushion(Forms.at(0.0, 0.14, 0.0), Vector3(l - 0.1, 0.1, w - 0.07), Color(0.40, 0.37, 0.31), 8)
	if babes.is_empty():
		return
	var babe: Dictionary = babes[0]
	n.cushion(Forms.at(0.09, 0.2, 0.0), Vector3(0.5, 0.15, 0.3), QUILTS[int(babe.get("n", 0)) % QUILTS.size()] * 1.6, 9)
	_ball(n, Vector3(-0.23, 0.215, 0.0), 0.062, skin_of(babe), "cloth", 0.92)
	_ball(n, Vector3(-0.245, 0.228, 0.0), 0.066, Color(0.42, 0.39, 0.33), "cloth", 0.72)


static func _toy_chest(n: Pen) -> void:
	n.wood(0.0, 0.17, 0.0, Vector3(0.62, 0.3, 0.34), -0.02, 0.012)
	n.wood(0.0, 0.34, 0.0, Vector3(0.66, 0.045, 0.37), 0.06, 0.016)
	for side: float in [-1.0, 1.0]:
		n.dyed(Forms.at(side * 0.2, 0.2, 0.172), Vector3(0.035, 0.3, 0.008), Pen.STEEL, 0.002)
	n.dyed(Forms.at(0.0, 0.26, 0.176), Vector3(0.06, 0.07, 0.01), Pen.STEEL, 0.003)
	n.body(0, 0, 0, 0.62, 0.36, 0.34)


# A horse on wheels, a ball, blocks: more of them the more children there are.
static func _toys(n: Pen, count: int) -> void:
	n.wood(0.0, 0.085, 0.0, Vector3(0.2, 0.07, 0.06), 0.05, 0.02)
	n.wood(0.085, 0.15, 0.0, Vector3(0.05, 0.1, 0.05), 0.05, 0.015)
	n.wood(0.115, 0.2, 0.0, Vector3(0.09, 0.05, 0.045), 0.05, 0.015)
	n.wood(0.0, 0.03, 0.0, Vector3(0.24, 0.016, 0.085), -0.06, 0.004)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			n.turned(Vector3(sx * 0.085, 0.0, sz * 0.05), PackedVector2Array([Vector2(0.001, 0), Vector2(0.024, 0.004), Vector2(0.024, 0.016), Vector2(0.001, 0.02)]), 8)
	_ball(n, Vector3(-0.32, 0.0, 0.22), 0.055, n.c * 1.5)
	for k: int in mini(2 + count * 2, 9):
		var a: float = float(k) * 1.9
		var r: float = 0.3 + 0.06 * float(k % 3)
		n.dyed(Forms.at(cos(a) * r + 0.1, 0.03 + (0.06 if k == 4 else 0.0), sin(a) * r - 0.25, a), Vector3(0.06, 0.06, 0.06), QUILTS[k % QUILTS.size()] * 1.8, 0.006)


# A low rail with a small cloak for each child.
static func _pegs(n: Pen, young: Array) -> void:
	n.wood(0.0, 0.98, 0.02, Vector3(0.16 + 0.19 * float(young.size()), 0.06, 0.025), 0.02)
	for k: int in young.size():
		var x: float = (float(k) - float(young.size() - 1) * 0.5) * 0.19
		n.wood(x, 0.98, 0.05, Vector3(0.018, 0.018, 0.06), -0.1, 0.004)
		n.hanging(Forms.at(x, 0.975, 0.072), 0.15, 0.44, QUILTS[(int((young[k] as Dictionary).get("n", k)) + 2) % QUILTS.size()] * 1.3, n.linen * 0.6, 1.5, 0.75)


# By day a roll each beside the hearth rug; at night laid out, with whoever sleeps under the quilt.
static func _pallets(n: Pen, young: Array, night: bool) -> void:
	for k: int in young.size():
		var child: Dictionary = young[k]
		var quilt: Color = QUILTS[int(child.get("n", k)) % QUILTS.size()] * 1.5
		if not night:
			var z: float = -0.62 - 0.2 * float(k / 2)
			var x: float = (-0.5 if k % 2 == 0 else 0.5) + 0.03 * float(k)
			n.cushion(Forms.at(x, 0.0, z), Vector3(0.62, 0.2, 0.22), quilt, 7)
			n.dyed(Forms.at(x, 0.11, z), Vector3(0.03, 0.225, 0.235), n.linen * 0.5, 0.01, "wicker")
			continue
		var row: float = float(k % 3) - 1.0
		var back: float = float(k / 3)
		var at := Forms.at(row * 0.74, 0.0, -0.1 + back * 1.5 - 0.5, 0.0)
		n.cushion(at * Forms.at(0.0, 0.0, 0.0), Vector3(0.64, 0.07, 1.36), Color(0.36, 0.33, 0.27), 7)
		n.cushion(at * Forms.at(0.0, 0.05, 0.16), Vector3(0.6, 0.2, 1.0), quilt, 9)
		n.cushion(at * Forms.at(0.0, 0.05, -0.52), Vector3(0.44, 0.09, 0.26), Color(0.42, 0.39, 0.33), 7)
		_ball(n, at * Vector3(0.0, 0.1, -0.5), 0.085, skin_of(child), "cloth", 0.85)
		_ball(n, at * Vector3(0.0, 0.112, -0.53), 0.09, hair_of(child), "cloth", 0.82)


# The kitchen table made longer by a board on trestles.
static func _leaf(n: Pen) -> void:
	for k: int in 5:
		n.wood(0.0, 0.735, 0.9 * ((float(k) + 0.5) / 5.0 - 0.5), Vector3(0.62, 0.05, 0.9 / 5.0 - 0.004), 0.06, 0.008)
	for z: float in [-1.0, 1.0]:
		n.wood(0.14, 0.36, z * 0.3, Vector3(0.06, 0.72, 0.06), -0.03)
	n.wood(0.14, 0.2, 0.0, Vector3(0.05, 0.06, 0.6), -0.03)


static func _stools(n: Pen, count: int) -> void:
	for k: int in mini(count, 6):
		var side: float = -1.0 if k % 2 == 0 else 1.0
		var x: float = -0.12 + 0.34 * float(k / 2) - (1.3 if k >= 2 else 0.0)
		var z: float = side * 0.72
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				n.wood(x + sx * 0.1, 0.17, z + sz * 0.1, Vector3(0.035, 0.34, 0.035), 0.0, 0.008)
		n.wood(x, 0.355, z, Vector3(0.3, 0.035, 0.3), 0.06, 0.012)


# An iron lantern on a bracket; the light itself is the House's (family.gd), lit from dusk to dawn.
static func _lantern(n: Pen) -> void:
	n.dyed(Forms.at(0.0, 0.2, -0.13), Vector3(0.03, 0.03, 0.26), Pen.STEEL, 0.004)
	n.dyed(Forms.at(0.0, 0.1, 0.0), Vector3(0.012, 0.2, 0.012), Pen.STEEL, 0.002)
	n.dyed(Forms.at(0.0, 0.0, 0.0), Vector3(0.15, 0.02, 0.15), Pen.STEEL, 0.004)
	n.dyed(Forms.at(0.0, -0.24, 0.0), Vector3(0.14, 0.02, 0.14), Pen.STEEL, 0.004)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			n.dyed(Forms.at(sx * 0.06, -0.12, sz * 0.06), Vector3(0.012, 0.24, 0.012), Pen.STEEL, 0.002)
	n.candle(Vector3(0.0, -0.23, 0.0), 0.1)


# The House's banner on a pole from the wall beside the door: the field, a border and the sign in the second colour.
static func _banner(n: Pen, banner: Dictionary) -> void:
	var field: Color = Color(str(banner.get("field", "#5a2a1e"))).srgb_to_linear()
	var device: Color = Color(str(banner.get("device", "#d9a441"))).srgb_to_linear()
	var top: float = 2.55
	var out: float = 0.62
	n.wood_at(Transform3D(Basis(Vector3.RIGHT, -0.3), Vector3(0.0, top - 0.12, out * 0.5)), Vector3(0.045, 0.045, out + 0.12), -0.1, 0.012)
	n.dyed(Forms.at(0.0, top - 0.22, 0.0), Vector3(0.11, 0.2, 0.02), Pen.STEEL, 0.004)
	n.wood(0.0, top - 0.02, out, Vector3(0.74, 0.035, 0.035), 0.0, 0.012)
	var w: float = 0.62
	var h: float = 1.3
	var lie := func(u: float, v: float) -> Vector3:
		var tail: float = 0.22 * (1.0 - absf(u - 0.5) * 2.0) * smoothstep(0.7, 1.0, v) # a swallow-tail
		return Vector3((u - 0.5) * w, top - 0.04 - v * h + tail, out + 0.02 * sin(u * 9.0 + v * 5.0) * v)
	var sign: String = str(banner.get("sign", "flame"))
	var dye := func(u: float, v: float) -> Color:
		var p := Vector2((u - 0.5) * w, (v - 0.42) * h)
		var rim: bool = u < 0.07 or u > 0.93 or v < 0.035
		return Pen.flat(device if rim or _in_sign(sign, p) else field)
	n.drape(24, 36, Vector2(w, h), lie, dye)
	var back := func(u: float, v: float) -> Vector3:
		var q: Vector3 = lie.call(1.0 - u, v)
		return q - Vector3(0.0, 0.0, 0.004)
	var dye_back := func(u: float, v: float) -> Color:
		return dye.call(1.0 - u, v)
	n.drape(24, 36, Vector2(w, h), back, dye_back)


# The House's sign, in metres about the middle of the cloth (y down).
static func _in_sign(sign: String, p: Vector2) -> bool:
	match sign:
		"flame":
			var t: float = clampf((p.y + 0.26) / 0.43, 0.0, 1.0)
			var wide: float = 0.15 * pow(t, 1.3) * sqrt(1.0 - t * t * t * t)
			return absf(p.x - 0.04 * (1.0 - t) * (1.0 - t)) < wide
		"lamp":
			return p.length() < 0.11 or (absf(p.x) < 0.15 and absf(p.y - 0.15) < 0.022) or (absf(p.x) < 0.02 and p.y < -0.1 and p.y > -0.22)
		"leaf":
			return absf(p.x) / 0.11 + absf(p.y) / 0.23 < 1.0 and absf(p.x) > 0.008
		"star":
			var a: float = atan2(p.y, p.x)
			return p.length() < 0.085 + 0.085 * pow(absf(cos(a * 2.5)), 3.0)
		"key":
			var ring: float = (p - Vector2(0.0, -0.14)).length()
			return (ring < 0.085 and ring > 0.045) or (absf(p.x) < 0.02 and p.y > -0.07 and p.y < 0.22) or (p.x > 0.0 and p.x < 0.08 and (absf(p.y - 0.2) < 0.018 or absf(p.y - 0.13) < 0.018))
	return false
