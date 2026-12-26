extends RefCounted
## Armour cut from the body it is worn on (I-ITEMS). A piece is the triangles of the character's own meshes
## inside a box, pushed out along their smoothed normals and given the piece's material, with the bones and
## weights kept: so it fits by construction and bends exactly as the body does. Nothing is rigged or imported.
##
## The boxes are in the character mesh's bind pose, in metres: arms out along X, height up, -front to the
## front (the glb's own axes: x, front-is-minus-y, z up, all in hundredths of a metre).

const Knight := preload("res://scripts/systems/knight_kit.gd")
const METRE := 0.01
## piece -> {"from": mesh node, "boxes": [[min, max]], "grow": metres}; min and max are (|x|, y, z).
const CUTS := {
	"head": {"from": ["Medieval_Head"], "min": Vector3(0.0, -0.13, 1.70), "max": Vector3(0.3, 0.3, 2.0), "grow": 0.020},
	"head_iron": {"from": ["Medieval_Head"], "min": Vector3(0.0, -0.30, 1.735), "max": Vector3(0.3, 0.3, 2.0), "grow": 0.026},
	"chest": {"from": ["Medieval_Body"], "min": Vector3(0.0, -0.4, 1.08), "max": Vector3(0.215, 0.4, 1.475), "grow": 0.017},
	"hands": {"from": ["Medieval_Body"], "min": Vector3(0.44, -0.4, 1.0), "max": Vector3(0.70, 0.4, 1.7), "grow": 0.012},
	"legs": {"from": ["Medieval_Legs", "Medieval_Feet"], "min": Vector3(0.0, -0.4, 0.10), "max": Vector3(0.4, 0.4, 0.60), "grow": 0.014},
}


## The meshes for one worn piece, ready to hang beside the ones they were cut from. Empty when the character
## model is not there.
static func make(skeleton: Skeleton3D, piece: String, definition: Dictionary, material: Material) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	# a suit of its own (W23-D), when it was built and the body is the one it was built on
	if definition.has("set") and HumanLook.is_human(skeleton):
		var suit: MeshInstance3D = Knight.worn(definition, piece)
		if suit != null:
			suit.name = "Armour_" + piece
			out.append(suit)
			return out
	var key: String = piece
	if piece == "head" and str(definition.get("cloth", "")) == "iron":
		key = "head_iron"
	var ready: MeshInstance3D = _fitted(skeleton, piece, key)
	if ready != null:
		var own := ready.duplicate() as MeshInstance3D
		own.name = "Armour_" + piece
		own.visible = true
		var painted: Material = HumanLook.armour(skeleton, definition)
		own.material_override = painted if painted != null else material
		out.append(own)
		return out
	var cut: Dictionary = CUTS.get(key, {})
	for name: String in cut.get("from", []):
		var source: MeshInstance3D = skeleton.get_node_or_null(NodePath(name)) as MeshInstance3D
		if source == null or source.mesh == null:
			continue
		var mesh: ArrayMesh = shell(source.mesh, cut["min"], cut["max"], float(cut["grow"]))
		if mesh == null:
			continue
		var worn := MeshInstance3D.new()
		worn.name = "Armour_%s_%s" % [piece, name]
		worn.mesh = mesh
		worn.skin = source.skin
		worn.transform = source.transform
		worn.material_override = material
		worn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		out.append(worn)
	return out


## The textured people carry armour made for them (C-BODY, tools/humans/plate.py); then nothing has to be cut.
static func _fitted(skeleton: Skeleton3D, piece: String, key: String) -> MeshInstance3D:
	for name: String in [HumanLook.FIT + key, HumanLook.FIT + piece]:
		var found: MeshInstance3D = skeleton.get_node_or_null(NodePath(name)) as MeshInstance3D
		if found != null and found.mesh != null:
			return found
	return null


## Every triangle of `mesh` whose centre lies in the box, moved out by `grow` metres. Null when none does.
static func shell(mesh: Mesh, low: Vector3, high: Vector3, grow: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var smooth: Dictionary = {}
	for s: int in mesh.get_surface_count():
		var a: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i: int in v.size():
			var spot: Vector3i = _spot(v[i])
			smooth[spot] = (smooth.get(spot, Vector3.ZERO) as Vector3) + n[i]
	for s: int in mesh.get_surface_count():
		var a: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		if a[Mesh.ARRAY_BONES] == null:
			continue
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per: int = b.size() / v.size()
		for t: int in range(0, index.size() - 2, 3):
			var c: Vector3 = (v[index[t]] + v[index[t + 1]] + v[index[t + 2]]) / (3.0 * METRE)
			if absf(c.x) < low.x or absf(c.x) > high.x or c.y < low.y or c.y > high.y or c.z < low.z or c.z > high.z:
				continue
			for k: int in 3:
				var i: int = index[t + k]
				var out: Vector3 = (smooth[_spot(v[i])] as Vector3).normalized()
				verts.append(v[i] + out * grow * METRE)
				normals.append(n[i])
				for j: int in 4:
					bones.append(b[i * per + j])
					weights.append(w[i * per + j])
	if verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


static func _spot(v: Vector3) -> Vector3i:
	return Vector3i((v * 2000000.0 * 0.05).round())
