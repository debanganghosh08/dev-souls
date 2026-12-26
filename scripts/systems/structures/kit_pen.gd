extends RefCounted
## The hand that draws the furniture of the homes (kit_home_rooms.gd): one skin or tube a material, however many
## things are drawn, so a whole furnished room is a handful of surfaces and one node. Each thing is drawn round its own
## origin (base centre, a wall behind it at z = 0, its front to +Z) between `place()` and `done()`, which moves what was
## drawn to where it stands. Colours are linear, dark and few: kit_furniture.gd's rule.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const Furniture := preload("res://scripts/systems/structures/kit_furniture.gd")

## What a household likes: a, b and c are its cloths, `paint` its painted wood, `wood` how pale its oak is.
const SCHEMES: Dictionary = {
	"rose": {"a": Color(0.19, 0.045, 0.055), "b": Color(0.33, 0.27, 0.20), "c": Color(0.075, 0.095, 0.06), "paint": Color(0.20, 0.09, 0.075), "wood": 0.42},
	"sea": {"a": Color(0.035, 0.085, 0.13), "b": Color(0.34, 0.31, 0.25), "c": Color(0.24, 0.13, 0.045), "paint": Color(0.05, 0.10, 0.125), "wood": 0.60},
	"moss": {"a": Color(0.055, 0.085, 0.032), "b": Color(0.29, 0.24, 0.15), "c": Color(0.20, 0.07, 0.03), "paint": Color(0.085, 0.11, 0.06), "wood": 0.34},
	"honey": {"a": Color(0.27, 0.145, 0.03), "b": Color(0.36, 0.31, 0.21), "c": Color(0.10, 0.03, 0.025), "paint": Color(0.27, 0.19, 0.09), "wood": 0.54},
	"plum": {"a": Color(0.095, 0.03, 0.085), "b": Color(0.30, 0.26, 0.24), "c": Color(0.21, 0.15, 0.055), "paint": Color(0.10, 0.065, 0.09), "wood": 0.26},
	"ash": {"a": Color(0.10, 0.105, 0.11), "b": Color(0.35, 0.33, 0.29), "c": Color(0.15, 0.035, 0.03), "paint": Color(0.17, 0.17, 0.155), "wood": 0.66},
	"rust": {"a": Color(0.20, 0.065, 0.022), "b": Color(0.30, 0.25, 0.17), "c": Color(0.035, 0.065, 0.075), "paint": Color(0.155, 0.055, 0.03), "wood": 0.38},
	"lilac": {"a": Color(0.17, 0.115, 0.21), "b": Color(0.37, 0.34, 0.30), "c": Color(0.075, 0.105, 0.075), "paint": Color(0.21, 0.19, 0.23), "wood": 0.58},
	"teal": {"a": Color(0.03, 0.105, 0.095), "b": Color(0.33, 0.27, 0.18), "c": Color(0.24, 0.075, 0.045), "paint": Color(0.05, 0.12, 0.105), "wood": 0.46},
	"wine": {"a": Color(0.125, 0.018, 0.028), "b": Color(0.30, 0.235, 0.14), "c": Color(0.03, 0.045, 0.085), "paint": Color(0.10, 0.03, 0.03), "wood": 0.30},
	"meadow": {"a": Color(0.12, 0.15, 0.05), "b": Color(0.38, 0.34, 0.24), "c": Color(0.25, 0.09, 0.075), "paint": Color(0.16, 0.19, 0.11), "wood": 0.56},
}
const STEEL := Color(0.075, 0.07, 0.068)
const CLAY := Color(0.105, 0.062, 0.041)
const GLAZE := Color(0.24, 0.215, 0.17)
const LEAF := Color(0.045, 0.075, 0.025)
const CRUST := Color(0.13, 0.066, 0.026)
const TWINE := Color(0.16, 0.12, 0.07)

static var _mats: Dictionary = {}

var b: StructureMeshBuilder
var lights: Array = []
var rng := RandomNumberGenerator.new()
var a: Color
var c: Color
var linen: Color
var paint: Color
var tone: float = 0.45

var _label: String
var _skins: Dictionary = {}
var _tubes: Dictionary = {}
var _marks: Dictionary = {}
var _at := Transform3D.IDENTITY
var _under := Transform3D.IDENTITY
var _lit: int = 0


func _init(label: String, scheme: String, seed: int) -> void:
	_label = label
	b = StructureKit.builder("planks", label)
	rng.seed = ("%s%d" % [label, seed]).hash()
	var s: Dictionary = SCHEMES.get(scheme, SCHEMES["rust"])
	a = _aged(s["a"])
	linen = s["b"]
	c = _aged(s["c"])
	paint = _aged(s["paint"])
	tone = s["wood"]


## Dyes and paints that have seen ten summers.
static func _aged(col: Color) -> Color:
	var grey: float = col.get_luminance()
	return Color(grey, grey, grey).lerp(col, 0.74) * 0.86


static func material(name: String) -> Material:
	if ["cloth", "flesh", "bark"].has(name):
		return Furniture.material(name)
	if not ["copper", "brass", "steel", "mirror", "water", "paint", "wicker"].has(name):
		return Forms.material(name)
	if not _mats.has(name):
		var m := StandardMaterial3D.new()
		m.roughness = 0.4
		match name:
			"copper":
				m.albedo_color = Color(0.72, 0.36, 0.2)
				m.metallic = 0.85
				m.roughness = 0.38
			"brass":
				m.albedo_color = Color(0.66, 0.47, 0.2)
				m.metallic = 0.85
				m.roughness = 0.34
			"steel":
				m.albedo_color = Color(0.19, 0.185, 0.18)
				m.metallic = 0.7
				m.roughness = 0.5
			"mirror": # polished tin: bright, never quite clear
				m.albedo_color = Color(0.62, 0.65, 0.66)
				m.metallic = 0.9
				m.roughness = 0.16
			"water":
				m.albedo_color = Color(0.09, 0.13, 0.13)
				m.roughness = 0.06
				m.metallic_specular = 0.7
			"paint", "wicker":
				m.vertex_color_use_as_albedo = true
				m.roughness = 0.62 if name == "paint" else 0.9
				m.metallic_specular = 0.35
				m.normal_texture = StructureMaterials._tex(StructureMaterials.TEX_ROOT + "pine_bark/pine_bark_nor_gl_1k.jpg") if name == "wicker" else null
				m.normal_enabled = m.normal_texture != null
				m.uv1_triplanar = m.normal_enabled
				m.uv1_scale = Vector3.ONE * 5.0
		_mats[name] = m
	return _mats[name]


func skin(mat: String = "planks") -> KitSkin:
	if not _skins.has(mat):
		var indoors: bool = KitSkin.deep
		var s: KitSkin = Forms.skin(_label + mat)
		KitSkin.deep = indoors
		s.units_far = true
		_skins[mat] = s
	return _skins[mat]


func soft(mat: String = "cloth") -> Tube:
	if not _tubes.has(mat):
		_tubes[mat] = Tube.new()
	return _tubes[mat]


func place(x: Transform3D) -> void:
	_at = x
	_lit = lights.size()
	_marks = {}
	for mat: String in _skins:
		var s: KitSkin = _skins[mat]
		_marks[mat] = Vector2i(s._cv.size(), s._uv.size())
	for mat: String in _tubes:
		_marks["~" + mat] = Vector2i((_tubes[mat] as Tube)._v.size(), 0)


func done() -> void:
	var turn := Transform3D(_at.basis, Vector3.ZERO)
	for mat: String in _skins:
		var s: KitSkin = _skins[mat]
		var from: Vector2i = _marks.get(mat, Vector2i.ZERO)
		s._cv = _moved(s._cv, from.x, _at)
		s._cn = _moved(s._cn, from.x, turn)
		s._uv = _moved(s._uv, from.y, _at)
		s._un = _moved(s._un, from.y, turn)
	for mat: String in _tubes:
		var t: Tube = _tubes[mat]
		var from: int = (_marks.get("~" + mat, Vector2i.ZERO) as Vector2i).x
		t._v = _moved(t._v, from, _at)
		t._n = _moved(t._n, from, turn)
	for k: int in range(_lit, lights.size()):
		var at: Vector3 = _at * Vector3(lights[k]["at"][0], lights[k]["at"][1], lights[k]["at"][2])
		lights[k]["at"] = [at.x, at.y, at.z]
	_at = Transform3D.IDENTITY


## Something that stands on the thing being drawn: a vase on a table.
func place_on(draw: Callable, at: Transform3D) -> void:
	var keep: Array = [_at, _lit, _marks, _under]
	_under = _under * _at
	place(at)
	draw.call()
	done()
	_at = keep[0]
	_lit = keep[1]
	_marks = keep[2]
	_under = keep[3]


static func _moved(all: PackedVector3Array, from: int, by: Transform3D) -> PackedVector3Array:
	if from >= all.size() or by == Transform3D.IDENTITY:
		return all
	if from == 0:
		return by * all
	var head: PackedVector3Array = all.slice(0, from)
	head.append_array(by * all.slice(from))
	return head


func piece(kind: String) -> Dictionary:
	var out: Dictionary = Forms.piece(kind, b, [], lights)
	for mat: String in _skins:
		(_skins[mat] as KitSkin).commit(material(mat), out["drawn"])
	for mat: String in _tubes:
		(_tubes[mat] as Tube).commit(material(mat), out["drawn"])
	out["shadow"] = false
	return out


## What a body bumps into, in the thing's own space.
func body(x: float, y: float, z: float, w: float, h: float, d: float) -> void:
	b.add_box(_under * _at * Forms.at(x, y + h * 0.5, z), Vector3(w, h, d))


## An oak board or post by its centre; `own` lifts or lowers the household's tone.
func wood(x: float, y: float, z: float, size: Vector3, own: float = 0.0, bevel: float = 0.008) -> void:
	skin().beam(Forms.at(x, y, z), size, bevel, clampf(tone + own + rng.randf_range(-0.05, 0.05), 0.04, 0.95))


func wood_at(x: Transform3D, size: Vector3, own: float = 0.0, bevel: float = 0.008) -> void:
	skin().beam(x, size, bevel, clampf(tone + own + rng.randf_range(-0.05, 0.05), 0.04, 0.95))


## A bevelled board in a colour of its own.
func dyed(x: Transform3D, size: Vector3, col: Color, bevel: float = 0.01, mat: String = "paint") -> void:
	var s: KitSkin = skin(mat)
	s._bevelled(x, size, bevel)
	var own := PackedColorArray()
	own.resize(KitSkin.Units.UNIT_V)
	own.fill(Color(col.r, col.g, col.b) * rng.randf_range(0.92, 1.06))
	s._uc.append_array(own)
	s._uu.resize(s._uv.size())


func plain(x: Transform3D, size: Vector3, mat: String, bevel: float = 0.006) -> void:
	skin(mat).block(x, size, bevel, KitSkin.DRESSED, 0.5)


## Turned on a wheel or beaten round: `profile` is (radius, height) from the foot, up the outside and, for a bowl, down
## the inside again. `wide` squashes it to an oval.
func turn(mat: String, at: Vector3, profile: PackedVector2Array, sides: int, col: Color, wide := Vector2.ONE) -> void:
	var t: Tube = soft(mat)
	var ring: int = sides + 1
	for k: int in profile.size() - 1:
		var lo: Vector2 = profile[k]
		var hi: Vector2 = profile[k + 1]
		var prev: Vector2 = (lo - profile[k - 1]).normalized() if k > 0 else (hi - lo).normalized()
		var next: Vector2 = (profile[k + 2] - hi).normalized() if k + 2 < profile.size() else (hi - lo).normalized()
		var run: Vector2 = (hi - lo).normalized()
		var base: int = t._v.size()
		for end: int in 2:
			var p: Vector2 = lo if end == 0 else hi
			var beside: Vector2 = prev if end == 0 else next
			var way: Vector2 = (run + beside).normalized() if run.dot(beside) > 0.5 else run # soft bends, crisp arrises
			for j: int in ring:
				var g: float = TAU * float(j) / float(sides)
				t._v.append(at + Vector3(cos(g) * p.x * wide.x, p.y, sin(g) * p.x * wide.y))
				t._n.append(Vector3(cos(g) * way.y / wide.x, -way.x, sin(g) * way.y / wide.y).normalized())
				t._u.append(Vector2(float(j) / float(sides), p.y))
				t._c.append(col)
		for j: int in sides:
			var q: int = base + j
			t._i.append_array(PackedInt32Array([q, q + 1, q + ring, q + 1, q + ring + 1, q + ring]))


## Cloth over anything: (nx + 1) x (ny + 1) points, each asked for once, the normals read off the grid itself.
func drape(nx: int, ny: int, size: Vector2, point: Callable, dye: Callable, mat: String = "cloth") -> void:
	var t: Tube = soft(mat)
	var base: int = t._v.size()
	var row: int = nx + 1
	for y: int in ny + 1:
		for x: int in row:
			var uv := Vector2(float(x) / float(nx), float(y) / float(ny))
			t._v.append(point.call(uv.x, uv.y))
			t._u.append(uv * size)
			t._c.append(dye.call(uv.x, uv.y))
	for y: int in ny + 1:
		for x: int in row:
			var i: int = base + y * row + x
			var du: Vector3 = t._v[i + (1 if x < nx else 0)] - t._v[i - (1 if x > 0 else 0)]
			var dv: Vector3 = t._v[i + (row if y < ny else 0)] - t._v[i - (row if y > 0 else 0)]
			t._n.append(dv.cross(du).normalized())
	for y: int in ny:
		for x: int in nx:
			var i: int = base + y * row + x
			t._i.append_array(PackedInt32Array([i, i + 1, i + row, i + 1, i + row + 1, i + row]))


## Turned oak: a leg, a bedpost.
func turned(at: Vector3, profile: PackedVector2Array, sides: int = 10) -> void:
	turn("planks", at, profile, sides, KitSkin.paint(tone, 0.0, 1.0, KitSkin.DRESSED))


static func flat(col: Color) -> Color:
	return Color(col.r, col.g, col.b, 0.0)


## A stuffed cushion lying on y = 0 of `x`, fat in the middle, drawn in at its corners, creased toward them.
func cushion(x: Transform3D, size: Vector3, col: Color, n: int = 9) -> void:
	var off: float = rng.randf() * 9.0
	var own: Color = flat(col)
	var lie := func(u: float, v: float) -> Vector3:
		var p: float = 2.0 * u - 1.0
		var q: float = 2.0 * v - 1.0
		var rise: float = pow(maxf(0.0, (1.0 - p * p * p * p) * (1.0 - q * q * q * q)), 0.42)
		var pinch := Vector2(1.0 - 0.07 * (1.0 - q * q), 1.0 - 0.07 * (1.0 - p * p))
		var crease: float = 0.035 * sin(p * 7.0 + q * 4.0 + off) * absf(p * q)
		return x * Vector3(p * size.x * 0.5 * pinch.x, size.y * (rise * (1.0 + crease) * (0.88 + 0.12 * (1.0 - p * p))), q * size.z * 0.5 * pinch.y)
	var dye := func(u: float, v: float) -> Color:
		var rim: float = minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
		return flat(own * (0.72 if rim < 0.02 else 0.94 + 0.08 * sin(u * 11.0 + v * 7.0 + off)))
	drape(n, n, Vector2(size.x, size.z), lie, dye)


## Folds of a hanging cloth `w` wide and `h` long from y = 0 down, gathered to `drawn` of its width at the foot.
func hanging(x: Transform3D, w: float, h: float, col: Color, hem: Color, folds: float, drawn: float = 1.0) -> void:
	var off: float = rng.randf() * 9.0
	var lie := func(u: float, v: float) -> Vector3:
		var deep: float = (0.35 + 0.65 * v) * 0.045
		var in_by: float = lerpf(1.0, drawn, smoothstep(0.0, 0.62, v))
		return x * Vector3((u - 0.5) * w * in_by, -v * h, deep * sin(u * TAU * folds + off + 0.4 * sin(v * 4.0)) + 0.012 * sin(u * 31.0 + v * 3.0))
	var dye := func(u: float, v: float) -> Color:
		var k: float = 0.72 + 0.28 * (0.5 + 0.5 * sin(u * TAU * folds + off))
		return flat((hem if v > 0.90 and v < 0.955 else col) * k)
	drape(maxi(8, roundi(folds * 6.0)), 10, Vector2(w, h), lie, dye)


## A candle `tall` standing at `at`; the light is the caller's business.
func candle(at: Vector3, tall: float = 0.14) -> void:
	soft("wax").rod(at, at + Vector3(0.0, tall, 0.0), 0.017, 0.015, 8, Color.WHITE)
	var fire: KitSkin = skin("candle")
	var foot: Vector3 = at + Vector3(0.0, tall, 0.0)
	for k: int in 2:
		var way := Vector3(cos(PI * 0.5 * float(k)), 0.0, sin(PI * 0.5 * float(k))) * 0.011
		for side: float in [-1.0, 1.0]:
			fire.quad(foot - way * side + Vector3(0, 0.035, 0), foot + Vector3(0, 0.008, 0),
					foot + way * side + Vector3(0, 0.035, 0), foot + Vector3(0, 0.085, 0))


func light(at: Vector3, energy: float, reach: float, day: float = 0.7) -> void:
	lights.append({"at": [at.x, at.y, at.z], "energy": energy * 1.35, "range": reach * 1.2, "flame": 0.0, "flicker": 0.16, "day": day,
			"cull": 24.0, "color": [1.0, 0.62, 0.32]})
