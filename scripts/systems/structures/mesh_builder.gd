class_name StructureMeshBuilder
extends RefCounted
## Accumulates boxes, wedges and lathes into one ArrayMesh with flat per-face normals, and records a matching
## collision shape for every solid added. UVs are the face's model-space position in metres divided by
## metres_per_tile: a 4 m wall of a 1 m texture shows four stone tiles instead of one image stretched across
## it, and two boxes butted together continue the same tiling without a seam. The scale belongs to the
## texture (data/structures/materials.json), so the kit passes it in; 1.0 is kept as the default so a
## caller that passes nothing gets the old one-tile-per-metre result. uv_offset shifts every UV by a
## fraction of a tile so identical pieces side by side do not repeat the image pixel for pixel. Normals
## are faceted on purpose (cut stone).

var shapes: Array[Dictionary] = []
var metres_per_tile: float = 1.0
var uv_offset: Vector2 = Vector2.ZERO

## What was added, for the skin that is drawn instead of this massing (kit_dress.gd): [Transform3D, size] per box,
## [Transform3D, profile, sides] per lathe, and the four corners of every face that belongs to neither.
var boxes: Array[Array] = []
var lathes: Array[Array] = []
var flats: Array[Array] = []

## The six faces of a box as signs, corner by corner in add_quad's order, so a box is one native transform.
static var _box_signs := PackedVector3Array()
static var _box_normals := PackedVector3Array()
static var _box_indices := PackedInt32Array()

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()


func _init(tile_metres: float = 1.0, offset: Vector2 = Vector2.ZERO) -> void:
	metres_per_tile = tile_metres if tile_metres > 0.001 else 1.0
	uv_offset = offset


func vertex_count() -> int:
	return _verts.size()


## A fixed fraction of a tile for a piece name, so a given wall looks the same every run and in every save
## (String.hash() is a pure function of the characters, never seeded). Empty names get no shift, which keeps
## direct kit calls bit-identical to the old builder.
static func uv_offset_for(name: String) -> Vector2:
	if name.is_empty():
		return Vector2.ZERO
	var h: int = name.hash()
	return Vector2(float(h & 0xFF) / 256.0, float((h >> 8) & 0xFF) / 256.0)


## A quad whose corners run counter-clockwise seen from the outside. Godot's front face is the CLOCKWISE one, so
## the indices are written in reverse: emitting them in corner order left every piece inside-out (the far
## faces drawn from within, their normals pointing away from the eye, black in shade).
func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	var base: int = _verts.size()
	for p: Vector3 in [a, b, c, d]:
		_verts.append(p)
		_normals.append(n)
		_uvs.append(_uv_for(p, n))
	_indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))


## A box of `size` whose centre sits at xform.origin, with a BoxShape3D recorded when collide is true.
func add_box(xform: Transform3D, size: Vector3, collide: bool = true) -> void:
	if _box_signs.is_empty():
		_prepare_box()
	boxes.append([xform, size])
	var base: int = _verts.size()
	var p: PackedVector3Array = Transform3D(xform.basis * Basis.from_scale(size * 0.5), xform.origin) * _box_signs
	var n: PackedVector3Array = Transform3D(xform.basis, Vector3.ZERO) * _box_normals
	_verts.append_array(p)
	_normals.append_array(n)
	for f: int in range(0, 24, 4):
		var across := Vector3.RIGHT
		var down := Vector3.BACK
		if absf(n[f].y) <= 0.9:
			across = n[f].cross(Vector3.UP).normalized()
			down = Vector3.DOWN
		across /= metres_per_tile
		down /= metres_per_tile
		for i: int in range(f, f + 4):
			_uvs.append(Vector2(p[i].dot(across), p[i].dot(down)) + uv_offset)
	for i: int in _box_indices:
		_indices.append(base + i)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = size
		shapes.append({"shape": shape, "transform": xform})


## A triangular prism: right-angled cross-section in the local Y/Z plane (vertical back face at -Z, sloped
## front from the top of the back face down to +Z), extruded along X. Origin is the bottom of the back face.
## Collision is a thin box lying on the slope so the player slides off it instead of standing inside it.
func add_wedge(xform: Transform3D, width: float, height: float, depth: float, collide: bool = true) -> void:
	var hw: float = width * 0.5
	var a: Vector3 = xform * Vector3(-hw, 0.0, 0.0)
	var b: Vector3 = xform * Vector3(hw, 0.0, 0.0)
	var c: Vector3 = xform * Vector3(hw, height, 0.0)
	var d: Vector3 = xform * Vector3(-hw, height, 0.0)
	var e: Vector3 = xform * Vector3(-hw, 0.0, depth)
	var f: Vector3 = xform * Vector3(hw, 0.0, depth)
	flats.append_array([[a, d, c, b], [e, f, c, d], [a, b, f, e], [a, e, d, d], [b, c, f, f]])
	add_quad(a, d, c, b) # back (faces -Z)
	add_quad(e, f, c, d) # slope
	add_quad(a, b, f, e) # bottom
	_add_tri(a, e, d) # left end (faces -X)
	_add_tri(b, c, f) # right end (faces +X)
	if collide:
		var slope_len: float = sqrt(height * height + depth * depth)
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, 0.1, slope_len)
		var tilt := Transform3D(Basis(Vector3.RIGHT, atan2(height, depth)), Vector3(0.0, height * 0.5, depth * 0.5))
		shapes.append({"shape": shape, "transform": xform * tilt})


## A surface of revolution around local Y from a (radius, y) profile running bottom to top, closed with flat
## caps at either end when the profile does not already reach the axis. Used for pillars and bells.
func add_lathe(xform: Transform3D, profile: PackedVector2Array, sides: int, collider: Shape3D = null,
		collider_offset: Vector3 = Vector3.ZERO) -> void:
	lathes.append([xform, profile, sides])
	for i: int in range(profile.size() - 1):
		var lo: Vector2 = profile[i]
		var hi: Vector2 = profile[i + 1]
		for s: int in range(sides):
			var a0: float = TAU * float(s) / float(sides)
			var a1: float = TAU * float(s + 1) / float(sides)
			var p0 := Vector3(cos(a0) * lo.x, lo.y, sin(a0) * lo.x)
			var p1 := Vector3(cos(a1) * lo.x, lo.y, sin(a1) * lo.x)
			var p2 := Vector3(cos(a1) * hi.x, hi.y, sin(a1) * hi.x)
			var p3 := Vector3(cos(a0) * hi.x, hi.y, sin(a0) * hi.x)
			# Outward winding: travelling +angle at the bottom then up is clockwise seen from outside, so flip.
			add_quad(xform * p0, xform * p3, xform * p2, xform * p1)
	_cap(xform, profile[0], sides, false)
	_cap(xform, profile[profile.size() - 1], sides, true)
	if collider != null:
		shapes.append({"shape": collider, "transform": xform.translated_local(collider_offset)})


## `tangents` is off for massing that a skin is drawn over; anything drawn as it stands needs them.
func commit(material: Material, tangents: bool = true) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _verts.is_empty():
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	if tangents:
		arrays[Mesh.ARRAY_TANGENT] = _tangents()
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


## U runs along n x UP (or +X on a level face) and V runs down, so the bitangent is -(n x t): w = -1 upright.
## Every textured kit material has a normal map, and a normal map on a mesh without tangents shades as noise.
func _tangents() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_normals.size() * 4)
	for i: int in range(_normals.size()):
		var n: Vector3 = _normals[i]
		var t: Vector3 = Vector3.RIGHT if absf(n.y) > 0.9 else n.cross(Vector3.UP).normalized()
		out[i * 4] = t.x
		out[i * 4 + 1] = t.y
		out[i * 4 + 2] = t.z
		out[i * 4 + 3] = 1.0 if n.y > 0.9 else -1.0
	return out


static func _prepare_box() -> void:
	var faces: Array[Array] = [[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
			[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
			[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP]]
	for f: Array in faces:
		# t1 x t2 == n for every row, so these four corners run counter-clockwise seen from outside.
		var n: Vector3 = f[0]
		var t1: Vector3 = f[1]
		var t2: Vector3 = f[2]
		var base: int = _box_signs.size()
		_box_signs.append_array(PackedVector3Array([n - t1 - t2, n + t1 - t2, n + t1 + t2, n - t1 + t2]))
		_box_normals.append_array(PackedVector3Array([n, n, n, n]))
		_box_indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))


func _add_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	var base: int = _verts.size()
	for p: Vector3 in [a, b, c]:
		_verts.append(p)
		_normals.append(n)
		_uvs.append(_uv_for(p, n))
	_indices.append_array(PackedInt32Array([base, base + 2, base + 1]))


func _cap(xform: Transform3D, ring: Vector2, sides: int, up: bool) -> void:
	if ring.x <= 0.001:
		return
	var centre: Vector3 = xform * Vector3(0.0, ring.y, 0.0)
	for s: int in range(sides):
		var a0: float = TAU * float(s) / float(sides)
		var a1: float = TAU * float(s + 1) / float(sides)
		var p0: Vector3 = xform * Vector3(cos(a0) * ring.x, ring.y, sin(a0) * ring.x)
		var p1: Vector3 = xform * Vector3(cos(a1) * ring.x, ring.y, sin(a1) * ring.x)
		if up:
			_add_tri(centre, p1, p0)
		else:
			_add_tri(centre, p0, p1)


# Planar projection per face: horizontal faces tile on X/Z, everything else on (along-the-wall, up). V is
# negated so a texture's top edge is the wall's top edge.
func _uv_for(p: Vector3, n: Vector3) -> Vector2:
	if absf(n.y) > 0.9:
		return Vector2(p.x, p.z) / metres_per_tile + uv_offset
	var along: Vector3 = n.cross(Vector3.UP).normalized()
	return Vector2(p.dot(along), -p.y) / metres_per_tile + uv_offset
