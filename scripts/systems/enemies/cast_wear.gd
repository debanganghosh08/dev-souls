class_name CastWear
extends RefCounted
## Hats, hoods and helms for the cast, turned on a small lathe: rings of (height, half width, half depth,
## open angle at the face, forward shift), all in metres from the Head bone of the 62-joint rig, whose skull
## runs from about -0.02 to 0.29 with a radius near 0.12. Vertices carry the same COLOR / CUSTOM0 layout as
## the bodies, so a hood takes the figure's own grime, damp and rim.

const SEGMENTS := 20
## ring: [y, half width, half depth, open half-angle deg, z shift]
const RINGS: Dictionary = {
	"hood": [[0.335, 0.012, 0.02, 0.0, -0.045], [0.322, 0.07, 0.085, 0.0, -0.02], [0.28, 0.125, 0.14, 0.0, 0.0], [0.225, 0.148, 0.16, 34.0, 0.002],
			[0.14, 0.158, 0.17, 44.0, 0.0], [0.05, 0.152, 0.165, 46.0, -0.005], [-0.035, 0.145, 0.155, 38.0, -0.01],
			[-0.085, 0.175, 0.165, 22.0, -0.015], [-0.15, 0.25, 0.19, 8.0, -0.02], [-0.21, 0.275, 0.2, 5.0, -0.025]],
	"kettle": [[0.33, 0.01, 0.01, 0.0, 0.0], [0.322, 0.06, 0.07, 0.0, 0.0], [0.29, 0.115, 0.13, 0.0, 0.0], [0.24, 0.142, 0.158, 0.0, 0.0],
			[0.195, 0.148, 0.165, 0.0, 0.0], [0.188, 0.152, 0.17, 0.0, 0.0], [0.155, 0.235, 0.255, 0.0, 0.0], [0.15, 0.232, 0.252, 0.0, 0.0], [0.18, 0.146, 0.162, 0.0, 0.0]],
	"bucket": [[0.345, 0.01, 0.01, 0.0, 0.0], [0.34, 0.11, 0.125, 0.0, 0.0], [0.318, 0.14, 0.158, 0.0, 0.0], [0.17, 0.152, 0.172, 0.0, 0.0],
			[0.165, 0.147, 0.166, 0.0, 0.0], [0.145, 0.147, 0.166, 0.0, 0.0], [0.14, 0.155, 0.178, 0.0, 0.0], [-0.02, 0.145, 0.172, 0.0, 0.004], [-0.055, 0.12, 0.13, 0.0, 0.0]],
	"cap": [[0.325, 0.01, 0.01, 0.0, -0.02], [0.315, 0.07, 0.08, 0.0, -0.015], [0.28, 0.125, 0.138, 0.0, -0.008], [0.225, 0.145, 0.16, 0.0, -0.004],
			[0.19, 0.147, 0.163, 0.0, 0.0], [0.17, 0.15, 0.166, 30.0, 0.0], [0.11, 0.142, 0.155, 75.0, -0.005]],
	"wide": [[0.37, 0.01, 0.01, 0.0, -0.01], [0.362, 0.07, 0.08, 0.0, -0.01], [0.3, 0.128, 0.142, 0.0, 0.0], [0.225, 0.143, 0.16, 0.0, 0.0],
			[0.212, 0.2, 0.22, 0.0, 0.0], [0.18, 0.315, 0.325, 0.0, 0.0], [0.175, 0.312, 0.322, 0.0, 0.0], [0.208, 0.14, 0.157, 0.0, 0.0]],
	"kerchief": [[0.322, 0.01, 0.01, 0.0, -0.03], [0.31, 0.08, 0.09, 0.0, -0.02], [0.27, 0.13, 0.145, 0.0, -0.01], [0.215, 0.146, 0.163, 32.0, -0.004],
			[0.12, 0.147, 0.162, 62.0, -0.01], [0.03, 0.135, 0.15, 78.0, -0.02], [-0.06, 0.12, 0.14, 105.0, -0.03]],
	"blindfold": [[0.165, 0.128, 0.146, 0.0, 0.004], [0.15, 0.134, 0.152, 0.0, 0.004], [0.115, 0.134, 0.152, 0.0, 0.004], [0.1, 0.127, 0.145, 0.0, 0.004]],
	"wrap": [[0.09, 0.115, 0.14, 0.0, 0.012], [0.07, 0.128, 0.152, 0.0, 0.012], [0.0, 0.122, 0.145, 0.0, 0.01], [-0.05, 0.13, 0.135, 0.0, 0.0], [-0.1, 0.17, 0.155, 0.0, -0.01], [-0.13, 0.2, 0.17, 0.0, -0.015]],
}
## A hat is one of the ring sets, or two joined by "+": "cap+wrap".
const DEFAULT_COLOUR: Dictionary = {"hood": "#3d3a33 cloth", "kettle": "#5e6063 metal", "bucket": "#4c4e51 metal", "cap": "#4b3c2e leather",
		"wide": "#4a4132 leather", "kerchief": "#6b6353 cloth", "blindfold": "#76705f cloth", "wrap": "#4d473c cloth"}


## Cloaks hang from the Chest bone, skirts from Body; same ring format, heights from that bone.
const DRAPES: Dictionary = {
	"cloak": [[0.2, 0.075, 0.085, 25.0, -0.01], [0.155, 0.17, 0.125, 32.0, -0.01], [0.1, 0.25, 0.165, 44.0, -0.01], [0.0, 0.29, 0.195, 58.0, -0.01],
			[-0.3, 0.3, 0.215, 70.0, -0.025], [-0.65, 0.325, 0.255, 74.0, -0.055], [-0.98, 0.355, 0.3, 76.0, -0.09]],
	"mantle": [[0.2, 0.075, 0.085, 18.0, -0.01], [0.155, 0.17, 0.13, 20.0, -0.005], [0.1, 0.255, 0.175, 22.0, 0.0], [0.0, 0.3, 0.21, 26.0, 0.0],
			[-0.14, 0.31, 0.225, 32.0, -0.005], [-0.26, 0.315, 0.235, 38.0, -0.01]],
	"halfcloak": [[0.2, 0.075, 0.085, 25.0, -0.01], [0.155, 0.17, 0.125, 34.0, -0.01], [0.1, 0.25, 0.165, 48.0, -0.01], [0.0, 0.285, 0.195, 64.0, -0.01],
			[-0.25, 0.295, 0.215, 76.0, -0.025], [-0.55, 0.315, 0.25, 82.0, -0.05]],
	"skirt": [[0.13, 0.15, 0.118, 2.0, -0.02], [0.03, 0.178, 0.145, 3.0, -0.01], [-0.12, 0.2, 0.175, 5.0, 0.0], [-0.3, 0.222, 0.21, 9.0, 0.01], [-0.44, 0.24, 0.235, 13.0, 0.015]],
	"robe": [[0.13, 0.15, 0.118, 0.0, -0.02], [0.03, 0.18, 0.148, 0.0, -0.01], [-0.12, 0.205, 0.185, 0.0, 0.01], [-0.4, 0.255, 0.3, 0.0, 0.06], [-0.68, 0.29, 0.35, 0.0, 0.08], [-0.83, 0.3, 0.37, 0.0, 0.08]],
}
const DRAPE_BONE: Dictionary = {"cloak": "Chest", "mantle": "Chest", "halfcloak": "Chest", "skirt": "Body", "robe": "Body"}


static func names() -> Array:
	return RINGS.keys()


static func drape(kind: String, colour: String) -> ArrayMesh:
	if not DRAPES.has(kind):
		push_warning("CastWear: no drape '%s'" % kind)
		return null
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	_lathe(DRAPES[kind], CastLook.paint_of({"paint": {"d": colour}}, "", "d"), false, 0.075, verts, normals, colours, indices)
	return _packed(verts, normals, colours, indices, 1.34 if DRAPE_BONE[kind] == "Chest" else 0.93)


static func hat(kind: String, look: Dictionary) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var tints: PackedStringArray = str(look.get("hat_colour", "")).split("+", false)
	var layer: int = 0
	for name: String in kind.split("+", false):
		if not RINGS.has(name):
			push_warning("CastWear: no hat '%s'" % name)
			continue
		var raw: String = tints[layer] if layer < tints.size() else str(DEFAULT_COLOUR[name])
		_lathe(RINGS[name], CastLook.paint_of({"paint": {"hat": raw.strip_edges()}}, "", "hat"), name == "bucket", 0.05 if float(RINGS[name][RINGS[name].size() - 1][3]) > 0.0 else 0.0, verts, normals, colours, indices)
		layer += 1
	if verts.is_empty():
		return null
	return _packed(verts, normals, colours, indices, 1.55)


static func _packed(verts: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, height: float) -> ArrayMesh:
	return CastLook.pack(verts, normals, colours, Transform3D(Basis.IDENTITY, Vector3(0.0, height, 0.0)) * verts, indices)


static func _lathe(rings: Array, colour: Color, slit: bool, folds: float, verts: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array) -> void:
	var first: int = verts.size()
	var width: int = SEGMENTS + 1
	for r: int in rings.size():
		var ring: Array = rings[r]
		var open: float = deg_to_rad(float(ring[3]))
		for k: int in width:
			# angle 0 is the face (+Z), running round the back and home again, less the opening
			var a: float = lerpf(open, TAU - open, float(k) / float(SEGMENTS))
			# cloth falls in folds toward the hem
			var fold: float = 1.0 + folds * sin(a * 7.0 + float(r) * 0.35) * float(r) / float(rings.size())
			verts.append(Vector3(sin(a) * float(ring[1]) * fold, float(ring[0]), cos(a) * float(ring[2]) * fold + float(ring[4])))
			normals.append(Vector3.ZERO)
			var shade: Color = colour
			if slit and (r == 4 or r == 5) and (a < 1.0 or a > TAU - 1.0):
				shade = Color(0.01, 0.01, 0.01, CastLook.CLOTH)
			colours.append(shade)
	for r: int in rings.size() - 1:
		for k: int in SEGMENTS:
			var a: int = first + r * width + k
			var b: int = a + width
			for tri: Array in [[a, a + 1, b], [a + 1, b + 1, b]]:
				var n: Vector3 = (verts[tri[2]] - verts[tri[0]]).cross(verts[tri[1]] - verts[tri[0]])
				for i: int in tri:
					normals[i] += n
					indices.append(i)
	for i: int in range(first, verts.size()):
		var outward := Vector3(verts[i].x, 0.12, verts[i].z)
		var n: Vector3 = normals[i].normalized() if normals[i].length_squared() > 1e-12 else outward.normalized()
		normals[i] = n if n.dot(outward) >= 0.0 or folds <= 0.0 and float(verts[i].y) < 0.16 else -n
	# close the seam of a full ring so it is not a visible crease
	for r: int in rings.size():
		if float(rings[r][3]) <= 0.0:
			var a: int = first + r * width
			var joined: Vector3 = (normals[a] + normals[a + SEGMENTS]).normalized()
			normals[a] = joined
			normals[a + SEGMENTS] = joined
