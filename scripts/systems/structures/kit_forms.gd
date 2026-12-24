extends RefCounted
## Shared forms for the Gothic and burial kits (E-CASTLE): composite pieces that are drawn straight into a KitSkin
## instead of being dressed from boxes afterwards. One tower with its buttresses, crown, merlons and roof is one
## node and two or three surfaces, where the same thing from kit blocks would be a hundred nodes.
##
## What must still show from across the valley (walls, merlons, roofs, broken crowns) goes into the skin's CORE as
## flat faces, because the far index list keeps the core and drops the stones. Stones (`s.stone`) are for what only
## a near eye sees. `piece()` hands StructureKit a finished mesh under "drawn", which kit_dress.gd wears as it is.
##
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Dress := preload("res://scripts/systems/structures/kit_dress.gd")
const Round := preload("res://scripts/systems/structures/kit_skin_round.gd")
const RECT := 0
const CIRCLE := 1
const LANCET := 2

static var _mats: Dictionary = {}


## A skin that knows how high above its site's floor it stands and whether it is buried, as kit_dress.gd tells
## every other skin.
static func skin(label: String) -> KitSkin:
	KitSkin.floor_y = float(Dress.context.get("base", 0.0))
	KitSkin.deep = bool(Dress.context.get("deep", false))
	return KitSkin.new(label)


## `b` carries the collision (and the plain massing nothing draws); `skins` are [KitSkin, material name] pairs.
static func piece(kind: String, b: StructureMeshBuilder, skins: Array, lights: Array = []) -> Dictionary:
	var drawn := ArrayMesh.new()
	for part: Array in skins:
		(part[0] as KitSkin).commit(material(str(part[1])), drawn)
	var out: Dictionary = {"kind": kind, "mesh": b.commit(StructureMaterials.get_material("stone"), false),
			"shapes": b.shapes, "verts": b.vertex_count(), "dress": {"kind": kind}, "drawn": drawn}
	if not lights.is_empty():
		out["lights"] = lights
	return out


## The kit's own surfaces plus the few flat ones only these pieces need.
static func material(name: String) -> Material:
	if not ["glow", "pane", "void", "candle", "banner", "trim", "wax", "deadwood", "daypane", "leather", "leather_red", "leather_dark"].has(name):
		return StructureMaterials.surface_material(name)
	if name == "glow" or name == "pane" or name == "daypane":
		if not _mats.has(name):
			var glass := ShaderMaterial.new()
			glass.shader = preload("res://scripts/systems/structures/window_glass.gdshader")
			if name == "pane": # nobody home
				glass.set_shader_parameter(&"strength", 0.0)
			elif name == "daypane": # from inside the room: the sky through it, and next to nothing at night
				glass.set_shader_parameter(&"fire", Color(0.62, 0.72, 0.88))
				glass.set_shader_parameter(&"strength", 0.05)
				glass.set_shader_parameter(&"by_day", 22.0)
			_mats[name] = glass
		return _mats[name]
	if not _mats.has(name):
		var m := StandardMaterial3D.new()
		m.roughness = 1.0
		m.metallic_specular = 0.1
		match name:
			"void":
				m.albedo_color = Color(0.012, 0.012, 0.014)
			"candle":
				m.albedo_color = Color.BLACK
				m.emission_enabled = true
				m.emission = Color(1.0, 0.36, 0.07)
				m.emission_energy_multiplier = 3.5
			"banner":
				m.albedo_color = Color(0.23, 0.035, 0.04)
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			"trim":
				m.albedo_color = Color(0.42, 0.36, 0.22)
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			"deadwood":
				# Barked like the vale's pines, but weathered to grey; the flat brown stands in where the scan is absent.
				var bark: Texture2D = StructureMaterials._tex(StructureMaterials.TEX_ROOT + "pine_bark/pine_bark_diff_1k.jpg")
				m.albedo_color = Color(0.19, 0.165, 0.14) if bark == null else Color(0.40, 0.44, 0.47)
				m.albedo_texture = bark
				m.normal_texture = StructureMaterials._tex(StructureMaterials.TEX_ROOT + "pine_bark/pine_bark_nor_gl_1k.jpg")
				m.normal_enabled = m.normal_texture != null
				m.normal_scale = 1.4
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 1.4
			"leather", "leather_red", "leather_dark": # the spines of books
				m.albedo_color = {"leather": Color(0.20, 0.125, 0.07), "leather_red": Color(0.135, 0.035, 0.028), "leather_dark": Color(0.05, 0.052, 0.045)}[name]
				m.roughness = 0.7
			"wax":
				m.albedo_color = Color(0.80, 0.74, 0.60)
				m.roughness = 0.6
		_mats[name] = m
	return _mats[name]


## A box as five flat faces (six with `bottom`), in the core.
static func cbox(s: KitSkin, x: Transform3D, size: Vector3, mode: float = KitSkin.MASONRY, tone: float = 0.5,
		bottom: bool = false) -> void:
	var h: Vector3 = size * 0.5
	var c: Array[Vector3] = []
	for sy: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for sx: float in [-1.0, 1.0]:
				c.append(x * Vector3(sx * h.x, sy * h.y, sz * h.z))
	s.quad(c[2], c[3], c[7], c[6], mode, tone)
	s.quad(c[1], c[0], c[4], c[5], mode, tone)
	s.quad(c[3], c[1], c[5], c[7], mode, tone)
	s.quad(c[0], c[2], c[6], c[4], mode, tone)
	s.quad(c[6], c[7], c[5], c[4], mode, tone)
	if bottom:
		s.quad(c[0], c[1], c[3], c[2], mode, tone)


static func at(x: float, y: float, z: float, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


## Four leaning faces between two rectangles: a batter, a weathering, a band, a pyramid when `hi` is zero.
static func frustum(s: KitSkin, x: Transform3D, lo: Vector2, hi: Vector2, y0: float, y1: float,
		mode: float = KitSkin.MASONRY, tone: float = 0.5) -> void:
	var a: Array[Vector3] = [Vector3(-lo.x, y0, lo.y), Vector3(lo.x, y0, lo.y), Vector3(lo.x, y0, -lo.y), Vector3(-lo.x, y0, -lo.y)]
	var b: Array[Vector3] = [Vector3(-hi.x, y1, hi.y), Vector3(hi.x, y1, hi.y), Vector3(hi.x, y1, -hi.y), Vector3(-hi.x, y1, -hi.y)]
	for i: int in 4:
		var j: int = (i + 1) % 4
		s.quad(x * a[i], x * a[j], x * b[j], x * b[i], mode, tone)


## A level face seen from above.
static func cap(s: KitSkin, x: Transform3D, half: Vector2, y: float, mode: float = KitSkin.MASONRY, tone: float = 0.5) -> void:
	s.quad(x * Vector3(-half.x, y, half.y), x * Vector3(half.x, y, half.y), x * Vector3(half.x, y, -half.y),
			x * Vector3(-half.x, y, -half.y), mode, tone)


## A wall along X, `t` thick, cut into upright strips: `tops` gives each strip's height (a gable, a torn crest) and
## `holes` are [x, y of the centre, width, height, RECT | CIRCLE | LANCET] cut clean through it.
static func screen(s: KitSkin, x: Transform3D, w: float, t: float, y0: float, tops: PackedFloat32Array, holes: Array,
		mode: float = KitSkin.MASONRY) -> void:
	var n: int = tops.size()
	var sw: float = w / float(n)
	for i: int in n:
		var cx: float = -w * 0.5 + sw * (float(i) + 0.5)
		var cuts: Array[Vector2] = []
		for hole: Array in holes:
			var dx: float = absf(cx - float(hole[0]))
			var hw: float = float(hole[2]) * 0.5
			if dx >= hw:
				continue
			var cy: float = float(hole[1])
			var hh: float = float(hole[3]) * 0.5
			match int(hole[4]):
				CIRCLE:
					var chord: float = sqrt(hw * hw - dx * dx)
					cuts.append(Vector2(cy - chord, cy + chord))
				LANCET:
					cuts.append(Vector2(cy - hh, cy + hh - pow(dx / hw, 1.6) * hw * 1.7))
				_:
					cuts.append(Vector2(cy - hh, cy + hh))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var y: float = y0
		for cut: Vector2 in cuts:
			if minf(cut.x, tops[i]) > y + 0.03:
				cbox(s, x * at(cx, (y + minf(cut.x, tops[i])) * 0.5, 0.0), Vector3(sw, minf(cut.x, tops[i]) - y, t), mode, 0.5, y > y0)
			y = maxf(y, cut.y)
		if tops[i] > y + 0.03:
			cbox(s, x * at(cx, (y + tops[i]) * 0.5, 0.0), Vector3(sw, tops[i] - y, t), mode, 0.5, y > y0)


## A pointed window on a wall face at z = 0 looking out along +Z, its sill at the origin: a dark or a lit pane a
## finger proud of the wall, a sill and a hood of dressed stone. No hole is cut; from a few metres off it reads as one.
static func window(stone: KitSkin, pane: KitSkin, x: Transform3D, w: float, h: float) -> void:
	var hw: float = w * 0.5
	var shoulder: float = h - w * 0.9
	var z: float = 0.035
	pane.quad(x * Vector3(-hw, 0.0, z), x * Vector3(hw, 0.0, z), x * Vector3(hw, shoulder, z), x * Vector3(-hw, shoulder, z))
	pane.quad(x * Vector3(-hw, shoulder, z), x * Vector3(hw, shoulder, z), x * Vector3(0.0, h, z), x * Vector3(0.0, h, z))
	cbox(stone, x * at(0.0, -0.07, 0.07), Vector3(w + 0.34, 0.14, 0.2), KitSkin.DRESSED, 0.6, true)
	var rake: float = atan2(h - shoulder, hw)
	var long: float = Vector2(hw, h - shoulder).length() + 0.16
	for side: float in [-1.0, 1.0]:
		cbox(stone, x * Transform3D(Basis(Vector3.BACK, side * rake), Vector3(-side * (hw * 0.5 + 0.05), (shoulder + h) * 0.5 + 0.06, 0.06)),
				Vector3(long, 0.13, 0.17), KitSkin.DRESSED, 0.62, true)
		cbox(stone, x * at(side * (hw + 0.07), shoulder * 0.5, 0.05), Vector3(0.14, shoulder, 0.14), KitSkin.DRESSED, 0.55)
	cbox(stone, x * at(0.0, shoulder, 0.05), Vector3(w, 0.08, 0.1), KitSkin.DRESSED, 0.55)
	if w >= 0.8:
		cbox(stone, x * at(0.0, shoulder * 0.5, 0.05), Vector3(0.1, shoulder, 0.1), KitSkin.DRESSED, 0.55)


## Stones standing round a circle in the piece's XY plane, each turned to face its centre.
static func ring(s: KitSkin, x: Transform3D, r: float, count: int, size: Vector3, from: float = 0.0, to: float = TAU) -> void:
	for i: int in count:
		var a: float = from + (to - from) * (float(i) + 0.5) / float(count)
		s.stone(x.basis * Basis(Vector3.BACK, a - PI * 0.5), x * Vector3(cos(a) * r, sin(a) * r, 0.0), size)


static func f(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if v is float or v is int else fallback
