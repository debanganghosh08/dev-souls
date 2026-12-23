extends RefCounted
## The drawn half of a kit piece (G-KIT). StructureKit still builds the plain massing: it carries the collision
## and is what the tests measure. A skin is a second mesh, built only when a piece is placed, that stands on
## that massing: a `core` of flat faces plus `units`, bevelled stones or boards of 24 vertices each.
##
## Two things keep it cheap to build. Units all share one topology, so their indices are one long pre-made run
## that is sliced, and a chipped stone is a pre-made block pushed through PackedVector3Array * Transform3D in
## native code. The far LOD is only another index list over the same vertices: the core alone, or the units
## without their bevels, picked by the engine from the size of the error on screen.
##
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const Units := preload("res://scripts/systems/structures/kit_units.gd")
const MASONRY := 1.0      # the wall's own image, projected in world space
const DRESSED := 0.66     # the second image (cut stone, timber), projected in world space
const DRESSED_UV := 0.33  # the second image, UVs in the mesh (boards and beams: the grain follows the wood)
const MASONRY_UV := 0.0   # the wall's image, UVs in the mesh (round towers)

## Metres of error the far index list stands for; the engine switches where that is about a pixel (~110 m).
const FAR_ERROR := 0.16
## The middle list draws every stone but not its bevels (12 triangles for 44); from about 30 m on.
const MID_ERROR := 0.045
## Vertex colour stores depth below the top in 8 bits over this many metres.
const BELOW_RANGE := 8.0


## How high the piece being dressed stands above its site's floor; kit_dress.gd sets it before each skin.
static var floor_y: float = 0.0
static var deep: bool = false

var rng := RandomNumberGenerator.new()
## Height of the piece's top, for the rain streaks; INF draws none.
var top_y: float = INF
## True keeps the units (without bevels) in the far list: pieces that have no core.
var units_far: bool = false

var _cv := PackedVector3Array()
var _cn := PackedVector3Array()
var _cu := PackedVector2Array()
var _cc := PackedColorArray()
var _ci := PackedInt32Array()
var _uv := PackedVector3Array()
var _un := PackedVector3Array()
var _uu := PackedVector2Array()
var _uc := PackedColorArray()


func _init(seed_from: String) -> void:
	rng.seed = seed_from.hash()
	if Units.signs.is_empty():
		Units.prepare()


func triangles() -> int:
	@warning_ignore("integer_division")
	return _ci.size() / 3 + _uv.size() / Units.UNIT_V * Units.UNIT_I / 3


## A flat face, corners counter-clockwise seen from outside.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, mode: float = MASONRY, tone: float = 0.5, moss: float = 0.0) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	var base: int = _cv.size()
	_cv.append_array(PackedVector3Array([a, b, c, d]))
	_cn.append_array(PackedVector3Array([n, n, n, n]))
	if top_y == INF:
		var one: Color = paint(tone, moss, 1.0, mode)
		_cc.append_array(PackedColorArray([one, one, one, one]))
	else:
		_cc.append_array(PackedColorArray([paint(tone, moss, _below(a.y), mode), paint(tone, moss, _below(b.y), mode),
				paint(tone, moss, _below(c.y), mode), paint(tone, moss, _below(d.y), mode)]))
	_ci.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))


## One band of a turned surface between two radii, smooth around and crisp at its edges. `lo` and `hi` are
## (radius, height); `copies` is how often the image goes round.
func band(xform: Transform3D, lo: Vector2, hi: Vector2, sides: int, copies: float, tile: float, mode: float, tone: float = 0.5) -> void:
	if not Units.rings.has(sides):
		var ring := PackedVector3Array()
		var turn := PackedVector2Array()
		var strip := PackedInt32Array()
		for k: int in sides + 1:
			var a: float = TAU * float(k) / float(sides)
			ring.append(Vector3(cos(a), 0.0, sin(a)))
			turn.append(Vector2(-float(k) / float(sides), 0.0))
			if k < sides:
				strip.append_array(PackedInt32Array([k, k + 1, k + sides + 2, k, k + sides + 2, k + sides + 1]))
		Units.rings[sides] = [ring, turn, strip]
	var parts: Array = Units.rings[sides]
	var base: int = _cv.size()
	_cu.resize(base)
	var out: Vector2 = Vector2(hi.y - lo.y, lo.x - hi.x).normalized()
	var n: PackedVector3Array = Transform3D(xform.basis, Vector3.ZERO) * (Transform3D(Basis.from_scale(Vector3(out.x, 1.0, out.x)), Vector3(0.0, out.y, 0.0)) * (parts[0] as PackedVector3Array))
	for end: Vector2 in [lo, hi]:
		_cv.append_array(xform * Transform3D(Basis.from_scale(Vector3(end.x, 1.0, end.x)), Vector3(0.0, end.y, 0.0)) * (parts[0] as PackedVector3Array))
		_cn.append_array(n)
		_cu.append_array(Transform2D(Vector2(copies, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -end.y / tile)) * (parts[1] as PackedVector2Array))
		var c := PackedColorArray()
		c.resize(sides + 1)
		c.fill(paint(tone, 0.0, _below((xform * Vector3(0.0, end.y, 0.0)).y), mode))
		_cc.append_array(c)
	for i: int in (parts[2] as PackedInt32Array):
		_ci.append(base + i)


## A box face to face with the old massing: bevels of `bevel` metres, sharp faces, soft arrises.
func block(xform: Transform3D, size: Vector3, bevel: float, mode: float, tone: float = 0.5, moss: float = 0.0) -> void:
	_bevelled(xform, size, bevel)
	_paint(tone, moss, _below(xform.origin.y + size.y * 0.5), mode)
	_uu.resize(_uv.size())


## A board or beam: the grain runs along its longest side and its face shows one whole board of the image.
func beam(xform: Transform3D, size: Vector3, bevel: float, tone: float = 0.5, moss: float = 0.0) -> void:
	_bevelled(xform, size, bevel)
	_paint(tone, moss, _below(xform.origin.y + size.y * 0.5), DRESSED_UV)
	var axis: int = size.max_axis_index()
	var boards: Array = StructureMaterials.boards()
	var pitch: float = float(boards[1])
	var tile: float = float(boards[2])
	var wide: float = maxf(size[(axis + 1) % 3], size[(axis + 2) % 3])
	var u: float = minf(0.47 * pitch, wide * 0.8 / tile)
	_uu.append_array(Transform2D(Vector2(u, 0.0), Vector2(0.0, size[axis] * 0.5 / tile),
			Vector2(float(boards[0]) + pitch * float(rng.randi() % 7), rng.randf())) * (Units.grain[axis] as PackedVector2Array))


## One chipped stone filling `size`, from the pre-made blocks. The cheapest unit there is.
func stone(basis: Basis, at: Vector3, size: Vector3, tone: float = -1.0, moss: float = 0.0, mode: float = DRESSED) -> void:
	var chip: Array = Units.chips[rng.randi() % Units.CHIPS]
	_uv.append_array(Transform3D(basis * Basis.from_scale(size), at) * (chip[0] as PackedVector3Array))
	_un.append_array(Transform3D(basis * Basis.from_scale(Vector3.ONE / size), Vector3.ZERO) * (chip[1] as PackedVector3Array))
	_paint(tone if tone >= 0.0 else rng.randf_range(0.28, 0.72), moss, _below(at.y + size.y * 0.5), mode)
	_uu.resize(_uv.size())


func is_empty() -> bool:
	return _cv.is_empty() and _uv.is_empty()


## One surface: core first, then the units. Appended to `mesh` when one is given.
func commit(material: Material, mesh: ArrayMesh = null) -> ArrayMesh:
	var out: ArrayMesh = mesh if mesh != null else ArrayMesh.new()
	if is_empty():
		return out
	@warning_ignore("integer_division")
	var units: int = _uv.size() / Units.UNIT_V
	var core: int = _cv.size()
	@warning_ignore("integer_division")
	var first: int = (core + Units.UNIT_V - 1) / Units.UNIT_V
	if units > 0 and core > 0:
		# Units index in whole steps of 24, so the core is padded to one; the padding repeats a real vertex and
		# is never indexed.
		var pad: int = first * Units.UNIT_V - core
		for _i: int in pad:
			_cv.append(_cv[0]); _cn.append(_cn[0]); _cc.append(_cc[0])
	_cu.resize(_cv.size())
	var far: PackedInt32Array = _ci.duplicate()
	var mid: PackedInt32Array = _ci.duplicate()
	_cv.append_array(_uv)
	_cn.append_array(_un)
	_cc.append_array(_uc)
	_cu.append_array(_uu)
	if units > 0:
		Units.grow_runs(first + units)
		_ci.append_array(Units.run.slice(first * Units.UNIT_I, (first + units) * Units.UNIT_I))
		mid.append_array(Units.far_run.slice(first * Units.UNIT_FAR_I, (first + units) * Units.UNIT_FAR_I))
		if units_far:
			far = mid
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _cv
	arrays[Mesh.ARRAY_NORMAL] = _cn
	arrays[Mesh.ARRAY_TEX_UV] = _cu
	arrays[Mesh.ARRAY_COLOR] = _cc
	arrays[Mesh.ARRAY_INDEX] = _ci
	var lods: Dictionary = {}
	if units > 0:
		lods[MID_ERROR] = mid
		if not far.is_empty() and far.size() < mid.size():
			lods[FAR_ERROR] = far
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	out.surface_set_material(out.get_surface_count() - 1, material)
	return out


## One vertex colour, as masonry.gdshader reads it.
static func paint(tone: float, moss: float, below: float, mode: float) -> Color:
	return Color(tone, 0.0 if deep else clampf((floor_y + 24.0) / 32.0, 0.01, 1.0), below, (roundf(mode * 3.0) + 0.97 * (1.0 - minf(moss, 0.95))) * 0.25)


func _below(y: float) -> float:
	return clampf((top_y - y) / BELOW_RANGE, 0.0, 1.0)


func _paint(tone: float, moss: float, below: float, mode: float) -> void:
	var c := PackedColorArray()
	c.resize(Units.UNIT_V)
	c.fill(paint(tone, moss, below, mode))
	_uc.append_array(c)


func _bevelled(xform: Transform3D, size: Vector3, bevel: float) -> void:
	var h: Vector3 = size * 0.5
	var key: int = Units.level(bevel / h.x) * 36 + Units.level(bevel / h.y) * 6 + Units.level(bevel / h.z)
	if not Units.cuts.has(key):
		@warning_ignore("integer_division")
		var f := Vector3(Units.LEVELS[key / 36], Units.LEVELS[key / 6 % 6], Units.LEVELS[key % 6])
		var shape := PackedVector3Array()
		for i: int in Units.UNIT_V:
			shape.append(Units.signs[i] - (Units.signs[i] - Units.norms[i]) * f)
		Units.cuts[key] = shape
	_uv.append_array(Transform3D(xform.basis * Basis.from_scale(h), xform.origin) * (Units.cuts[key] as PackedVector3Array))
	_un.append_array(Transform3D(xform.basis, Vector3.ZERO) * Units.norms)
