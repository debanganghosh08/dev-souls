extends RefCounted
## What divides, floors and lines a home: a "partition" (the kit's timbered wall, limewashed in the household's own
## colour), scrubbed "boards", a "house_stair" and the "lining" of a plaster storey. The bodies are those of `wall`,
## `floor_slab` and `stairs`; only the skin is that of a room somebody keeps: no rain, no moss, no plaster fallen off
## the laths. One material a wash.
##
##   {"kind": "partition", "at": [0, 0, 1], "yaw": 90, "params": {"w": 3.2, "h": 2.9, "wash": "sea", "opening": {...}}}

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Wood := preload("res://scripts/systems/structures/kit_skin_wood.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const THICK := 0.16
## Limewash: most of it lime, a little of whatever was stirred in.
const WASH: Dictionary = {
	"rose": Color(0.60, 0.46, 0.41), "sea": Color(0.55, 0.56, 0.53), "moss": Color(0.52, 0.53, 0.42), "honey": Color(0.63, 0.53, 0.36), "plum": Color(0.51, 0.45, 0.50), "ash": Color(0.56, 0.55, 0.52),
	"rust": Color(0.59, 0.48, 0.38), "lilac": Color(0.54, 0.51, 0.58), "teal": Color(0.45, 0.54, 0.50), "wine": Color(0.56, 0.45, 0.40), "meadow": Color(0.57, 0.58, 0.45)}
const LIME := "res://assets/textures/shared/snow_02/snow_02"

static var _mats: Dictionary = {}


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	var out: Dictionary = {}
	var outside: bool = KitSkin.deep
	KitSkin.deep = true
	match kind:
		"partition":
			var hole: Dictionary = p.get("opening", {})
			var w: float = Forms.f(p, "w", 3.0)
			var h: float = Forms.f(p, "h", 2.9)
			var t: float = Forms.f(p, "t", THICK)
			out = StructureKit.wall(w, h, t, "plaster", hole, {}, {}, name)
			out["drawn"] = Wood.plaster_wall(w, h, t, hole, {}, name).commit(washed(str(p.get("wash", "ash"))))
		"boards":
			var size := Vector3(Forms.f(p, "w", 4.0), Forms.f(p, "t", 0.12), Forms.f(p, "d", 4.0))
			out = StructureKit.floor_slab(size.x, size.z, size.y, "planks", name)
			out["drawn"] = Wood.floor_boards(size, name).commit(scrubbed())
		"house_stair":
			var rise: float = Forms.f(p, "rise", 3.0)
			var wide: float = Forms.f(p, "w", 1.2)
			var tread: float = Forms.f(p, "tread", 0.3)
			out = StructureKit.stairs(wide, rise, "planks", Forms.f(p, "riser", 0.25), tread, name)
			out["drawn"] = Wood.step_boards(wide, tread, int(out["steps"]), rise, 0.0, name).commit(scrubbed())
		"lining":
			out = Forms.piece("lining", StructureKit.builder("plaster", name), [])
			out["drawn"] = lining(p.get("panels", []), name).commit(washed(str(p.get("wash", "ash"))))
	KitSkin.deep = outside
	if not out.is_empty():
		out["kind"] = kind
		out["shadow"] = false
	return out


## Limewash over the inner face of a storey's outer walls, between their timbers. A panel is [x, z, yaw, width, height]
## and, where a window is, its [offset, sill, width, height]; it faces +Z at yaw 0.
static func lining(panels: Array, name: String) -> KitSkin:
	var s := KitSkin.new("lining" + name)
	for q: Array in panels:
		var x: Transform3D = Forms.at(float(q[0]), 0.0, float(q[1]), deg_to_rad(float(q[2])))
		var hx: float = float(q[3]) * 0.5
		var h: float = float(q[4])
		if q.size() < 9:
			_sheet(s, x, -hx, hx, 0.0, h)
			continue
		var l: float = float(q[5]) - float(q[7]) * 0.5
		var r: float = float(q[5]) + float(q[7]) * 0.5
		var top: float = float(q[6]) + float(q[8])
		_sheet(s, x, -hx, l, 0.0, h)
		_sheet(s, x, r, hx, 0.0, h)
		_sheet(s, x, l, r, 0.0, float(q[6]))
		_sheet(s, x, l, r, top, h)
	return s


static func _sheet(s: KitSkin, x: Transform3D, xa: float, xb: float, ya: float, yb: float) -> void:
	if xb - xa > 0.01 and yb - ya > 0.01:
		s.quad(x * Vector3(xa, ya, 0), x * Vector3(xb, ya, 0), x * Vector3(xb, yb, 0), x * Vector3(xa, yb, 0))


static func washed(scheme: String) -> Material:
	if not _mats.has(scheme):
		var m: ShaderMaterial = _dry("plaster")
		if m == null:
			return StructureMaterials.surface_material("plaster")
		m.set_shader_parameter(&"albedo_tex", load(LIME + "_diff_2k.jpg"))
		m.set_shader_parameter(&"normal_tex", load(LIME + "_nor_gl_2k.jpg"))
		m.set_shader_parameter(&"ao_tex", null)
		m.set_shader_parameter(&"tile", 1.7)
		m.set_shader_parameter(&"normal_strength", 0.35)
		m.set_shader_parameter(&"saturation", 0.0)
		m.set_shader_parameter(&"macro", 0.12)
		var c: Color = WASH.get(scheme, WASH["ash"])
		m.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b))
		_mats[scheme] = m
	return _mats[scheme]


static func scrubbed() -> Material:
	if not _mats.has("boards"):
		var m: ShaderMaterial = _dry("planks")
		if m == null:
			return StructureMaterials.surface_material("planks")
		for key: StringName in [&"tint", &"dressed_tint"]:
			m.set_shader_parameter(key, Vector3(0.98, 0.84, 0.70))
		_mats["boards"] = m
	return _mats["boards"]


## One of the kit's surfaces with the weather taken out of it.
static func _dry(surface: String) -> ShaderMaterial:
	var worn: ShaderMaterial = StructureMaterials.surface_material(surface) as ShaderMaterial
	if worn == null:
		return null
	var m: ShaderMaterial = worn.duplicate()
	for key: StringName in [&"moss", &"damp", &"streaks"]:
		m.set_shader_parameter(key, 0.0)
	return m
