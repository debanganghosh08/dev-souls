extends RefCounted
## The unit every bevelled stone and board is (G-KIT): a box of 24 vertices whose faces keep their own normals, joined
## by bevels. All units share one topology, so their index lists are one long run made once and sliced, and their
## shapes are templates made once and placed by PackedVector3Array * Transform3D in native code.

const UNIT_V := 24
const UNIT_I := 132
const UNIT_FAR_I := 36
const CHIPS := 14
static var signs := PackedVector3Array()
static var norms := PackedVector3Array()
static var unit := PackedInt32Array()
static var run := PackedInt32Array()
static var far_run := PackedInt32Array()
static var chips: Array = []
## Per longest axis: each unit vertex's place across the board and along its grain, -1..1.
static var grain: Array = []
## Sharp boxes with bevels, made once per combination of LEVELS: how much of each half-size the bevel takes.
static var cuts: Dictionary = {}
const LEVELS: Array[float] = [0.004, 0.012, 0.035, 0.1, 0.25, 0.5]
static var rings: Dictionary = {}


static func prepare() -> void:
	var faces: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for f: int in 6:
		var axis: int = faces[f].abs().max_axis_index()
		var a: int = (axis + 1) % 3
		var b: int = (axis + 2) % 3
		for k: int in 4:
			var s := Vector3.ZERO
			s[axis] = faces[f][axis]
			s[a] = -1.0 if k == 0 or k == 3 else 1.0
			s[b] = -1.0 if k < 2 else 1.0
			signs.append(s)
			norms.append(faces[f])
	for f: int in 6:
		_tri(f * 4, f * 4 + 1, f * 4 + 2)
		_tri(f * 4, f * 4 + 2, f * 4 + 3)
	var corner: Dictionary = {}
	for i: int in UNIT_V:
		var key: Vector3 = signs[i]
		if not corner.has(key):
			corner[key] = []
		(corner[key] as Array).append(i)
	var keys: Array = corner.keys()
	for i: int in keys.size():
		for j: int in range(i + 1, keys.size()):
			var d: Vector3 = (keys[i] as Vector3) - (keys[j] as Vector3)
			if absf(d.x) + absf(d.y) + absf(d.z) > 2.1:
				continue
			# An edge of the box: the two faces that share it are the ones not along it.
			var skip: int = d.abs().max_axis_index()
			var ends: Array[int] = []
			for key: Vector3 in [keys[i], keys[j]]:
				for v: int in corner[key]:
					if norms[v].abs().max_axis_index() != skip:
						ends.append(v)
			# ends = [i on face P, i on face Q, j on P', j on Q'], P' matched to P by its normal.
			if norms[ends[0]] != norms[ends[2]]:
				var swap: int = ends[2]
				ends[2] = ends[3]
				ends[3] = swap
			_tri(ends[0], ends[1], ends[3])
			_tri(ends[0], ends[3], ends[2])
	for key: Vector3 in keys:
		_tri(corner[key][0], corner[key][1], corner[key][2])
	for axis: int in 3:
		var lay := PackedVector2Array()
		for i: int in UNIT_V:
			var face: int = norms[i].abs().max_axis_index()
			var a: int = (axis + 1) % 3 if face == axis else 3 - face - axis
			var b: int = (axis + 2) % 3 if face == axis else axis
			# An end shows a hand's breadth of grain, not the whole length squeezed onto it.
			lay.append(Vector2(signs[i][a], signs[i][b] * (0.05 if face == axis else 1.0)))
		grain.append(lay)
	var dice := RandomNumberGenerator.new()
	dice.seed = 4127
	for _i: int in CHIPS:
		chips.append(_chip(dice))


## One triangle of the unit, wound so it faces out (Godot's front is clockwise).
static func _tri(a: int, b: int, c: int) -> void:
	var pa: Vector3 = signs[a] * 0.8 + norms[a] * 0.2
	var pb: Vector3 = signs[b] * 0.8 + norms[b] * 0.2
	var pc: Vector3 = signs[c] * 0.8 + norms[c] * 0.2
	var out: bool = (pb - pa).cross(pc - pa).dot(pa + pb + pc) > 0.0
	unit.append_array(PackedInt32Array([a, c, b] if out else [a, b, c]))


## A hewn block in a unit cube: every corner pulled in by its own amount, every bevel its own width, and one or
## two corners knocked off. It never reaches outside the cube, so a stone never outgrows its massing.
static func _chip(dice: RandomNumberGenerator) -> Array:
	var pull: Dictionary = {}
	var cut: Dictionary = {}
	for v: Vector3 in signs:
		if not pull.has(v):
			pull[v] = Vector3(dice.randf_range(0.0, 0.05), dice.randf_range(0.0, 0.07), dice.randf_range(0.0, 0.05))
			cut[v] = dice.randf_range(0.05, 0.13) if dice.randf() > 0.16 else dice.randf_range(0.18, 0.3)
	var p := PackedVector3Array()
	for i: int in UNIT_V:
		var s: Vector3 = signs[i]
		var c: float = cut[s]
		p.append(s * 0.5 - s * (pull[s] as Vector3) - (s - norms[i]) * c * 0.5)
	var n := PackedVector3Array()
	for f: int in 6:
		var flat: Vector3 = (p[f * 4 + 2] - p[f * 4]).cross(p[f * 4 + 3] - p[f * 4 + 1]).normalized()
		if flat.dot(norms[f * 4]) < 0.0:
			flat = -flat
		for _k: int in 4:
			n.append(flat)
	return [p, n]


static func grow_runs(units: int) -> void:
	@warning_ignore("integer_division")
	var have: int = run.size() / UNIT_I
	if have >= units:
		return
	var want: int = maxi(units, maxi(256, have * 2))
	run.resize(want * UNIT_I)
	far_run.resize(want * UNIT_FAR_I)
	for u: int in range(have, want):
		var v: int = u * UNIT_V
		var at: int = u * UNIT_I
		for i: int in UNIT_I:
			run[at + i] = unit[i] + v
		at = u * UNIT_FAR_I
		for i: int in UNIT_FAR_I:
			far_run[at + i] = unit[i] + v


static func level(f: float) -> int:
	for i: int in 5:
		if f < LEVELS[i] * 1.7:
			return i
	return 5
