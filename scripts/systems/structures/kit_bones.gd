extends RefCounted
## The dead wyrm's bones, drawn over the pillars, slabs and blocks that carry their collision: it lies on its back, so
## the ribs climb out of the spine, bow outward and close again overhead. The piece's name chooses the bone.
##
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const Remains := preload("res://scripts/systems/structures/kit_remains.gd")
const PALE := Color(0.68, 0.70, 0.72)
const OLD := Color(0.40, 0.39, 0.37)
const DARK := Color(0.035, 0.03, 0.028)

static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		var tex: Texture2D = StructureMaterials._tex(StructureMaterials.TEX_ROOT + "rough_plaster_broken/rough_plaster_broken_diff_2k.jpg")
		_mat.albedo_texture = tex
		_mat.albedo_color = Color(0.92, 0.96, 1.08) if tex != null else Color(0.55, 0.52, 0.46)
		_mat.normal_texture = StructureMaterials._tex(StructureMaterials.TEX_ROOT + "rough_plaster_broken/rough_plaster_broken_nor_gl_2k.jpg")
		_mat.normal_enabled = _mat.normal_texture != null
		_mat.normal_scale = 1.3
		_mat.vertex_color_use_as_albedo = true
		_mat.uv1_triplanar = true
		_mat.uv1_scale = Vector3.ONE * 0.9
		_mat.roughness = 0.86
		_mat.metallic_specular = 0.3
	return _mat


static func mesh_of(d: Dictionary) -> ArrayMesh:
	var name: String = str(d["name"]).to_lower()
	var a: Dictionary = d["args"]
	var t := Tube.new()
	var kind: String = d["kind"]
	var parts: Array = d.get("parts", []) # the simple pieces have let go of theirs
	var boxes: Array = [] if parts.is_empty() else (parts[0][0] as StructureMeshBuilder).boxes
	if kind == "parts" and boxes.size() >= 4: # rubble of bone, and not the wyrm's: what the catacomb's shelves are full of
		var reach: float = 0.2
		for box: Array in boxes:
			var o: Vector3 = (box[0] as Transform3D).origin
			reach = maxf(reach, Vector2(o.x, o.z).length())
		return Remains.heap_mesh(roundi(float(boxes.size()) * 1.2), reach, name)
	if kind == "pillar":
		_rib(t, a["h"], a["radius"], -1.0 if name.contains("north") else 1.0)
	elif kind == "block":
		var size: Vector3 = a["size"]
		if name.contains("skull"):
			_skull(t, size)
		elif name.contains("jaw"):
			_jaw(t, size)
		elif name.contains("spine"):
			_vertebra(t, size)
		else:
			_long_bone(t, Vector3(-size.x * 0.5, size.y * 0.5, 0.0), Vector3(size.x * 0.5, size.y * 0.5, 0.0), size.y * 0.42)
	else:
		# Slabs stood on end: a horn or a finger of the wing, tall as the slab was.
		var slab: Vector3 = (boxes[0] as Array)[1]
		var tall: float = slab.y + slab.x * 0.45
		_curve(t, Vector3.ZERO, tall, slab.x * (0.62 if name.contains("horn") else 0.42), 0.34 if name.contains("horn") else 0.12)
	var mesh := ArrayMesh.new()
	t.commit(material(), mesh)
	return mesh


## A rib from the spine (toward -out) up round the chest; `out` is the side it bows to.
static func _rib(t: Tube, h: float, r: float, out: float) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for k: int in 15:
		var u: float = float(k) / 14.0
		var bow: float = -1.25 + 1.72 * sin(minf(u * 1.75, 1.0) * PI * 0.5) - 1.15 * pow(maxf(0.0, u - 0.42) / 0.58, 2.0)
		path.append(Vector3(0.10 * sin(u * 4.0), lerpf(0.12, h, pow(u, 1.08)) + 0.25 * (1.0 - u) * sin(u * PI), out * bow))
		var fat: float = r * lerpf(1.05, 0.34, pow(u, 1.3)) * (1.35 if k == 0 else 1.0)
		radii.append(Vector2(fat, fat * 0.62) if k < 14 else Vector2(fat * 0.4, fat * 0.3))
	t.tube(path, radii, 10, PALE, OLD)
	t.ball(path[0], Vector3(r * 1.35, r * 1.1, r * 1.35), 10, 6, OLD)


## A waisted drum with flared rims, two wings and a crest, its hollow dark.
static func _vertebra(t: Tube, size: Vector3) -> void:
	var y: float = size.y * 0.48
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for q: Vector2 in [Vector2(-0.52, 0.30), Vector2(-0.46, 0.42), Vector2(-0.3, 0.33), Vector2(0.0, 0.29), Vector2(0.3, 0.33), Vector2(0.46, 0.42), Vector2(0.52, 0.30)]:
		path.append(Vector3(q.x * size.x * 1.15, y, 0.0))
		radii.append(Vector2(q.y * size.y, q.y * size.y))
	t.tube(path, radii, 14, PALE, OLD)
	for side: float in [-1.0, 1.0]:
		t.tube(PackedVector3Array([Vector3(0, y + 0.08, side * 0.2), Vector3(0.05, y + 0.18, side * size.z * 0.36), Vector3(0.16, y + 0.12, side * size.z * 0.52)]),
				PackedVector2Array([Vector2(0.24, 0.16), Vector2(0.17, 0.09), Vector2(0.11, 0.06)]), 8, PALE)
	t.tube(PackedVector3Array([Vector3(0, y + 0.1, 0), Vector3(0.1, y + size.y * 0.42, 0), Vector3(0.24, y + size.y * 0.66, 0)]),
			PackedVector2Array([Vector2(0.09, 0.26), Vector2(0.06, 0.18), Vector2(0.05, 0.09)]), 8, PALE)


static func _long_bone(t: Tube, a: Vector3, b: Vector3, r: float) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for k: int in 11:
		var u: float = float(k) / 10.0
		path.append(a.lerp(b, u) + Vector3(0.0, sin(u * PI) * r * 0.9, sin(u * PI) * r * 1.4))
		var fat: float = r * (0.62 + 0.55 * pow(absf(u - 0.5) * 2.0, 5.0))
		radii.append(Vector2(fat, fat))
	t.tube(path, radii, 12, PALE, OLD)
	for end: Vector3 in [a, b]:
		for side: float in [-1.0, 1.0]:
			t.ball(end + Vector3(0.0, 0.0, side * r * 0.55), Vector3(r, r * 0.95, r * 0.85), 10, 6, OLD)


static func _curve(t: Tube, foot: Vector3, tall: float, r: float, bend: float) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for k: int in 11:
		var u: float = float(k) / 10.0
		path.append(foot + Vector3(bend * tall * 0.5 * u * u, tall * u, bend * tall * 0.6 * sin(u * PI * 0.5) * u))
		radii.append(Vector2(1.0, 0.8) * r * lerpf(1.0, 0.12, pow(u, 0.85)) * (1.0 + 0.05 * float(k % 2)))
	t.tube(path, radii, 10, PALE.lerp(OLD, 0.4), OLD)


## The skull lies along Z, its snout to +Z: a cranium, a long muzzle, brows over dark sockets, nostrils and teeth.
static func _skull(t: Tube, size: Vector3) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for q: Array in [[-0.5, 0.52, 0.16, 0.14], [-0.44, 0.58, 0.34, 0.28], [-0.3, 0.62, 0.44, 0.37], [-0.14, 0.60, 0.42, 0.36], [0.02, 0.52, 0.31, 0.30],
			[0.2, 0.45, 0.24, 0.25], [0.36, 0.41, 0.22, 0.22], [0.46, 0.38, 0.19, 0.18], [0.52, 0.35, 0.09, 0.09]]:
		path.append(Vector3(0.0, float(q[1]) * size.y, float(q[0]) * size.z))
		radii.append(Vector2(float(q[2]) * size.x, float(q[3]) * size.y))
	t.tube(path, radii, 18, PALE, OLD)
	for side: float in [-1.0, 1.0]:
		t.ball(Vector3(side * size.x * 0.345, size.y * 0.66, size.z * -0.04), Vector3(0.17, 0.21, 0.30), 12, 8, DARK)
		t.tube(PackedVector3Array([Vector3(side * size.x * 0.40, size.y * 0.78, -size.z * 0.22), Vector3(side * size.x * 0.40, size.y * 0.90, -size.z * 0.06), Vector3(side * size.x * 0.27, size.y * 0.80, size.z * 0.12), Vector3(side * size.x * 0.17, size.y * 0.64, size.z * 0.26)]),
				PackedVector2Array([Vector2(0.10, 0.08), Vector2(0.15, 0.11), Vector2(0.12, 0.09), Vector2(0.05, 0.04)]), 9, PALE)
		t.tube(PackedVector3Array([Vector3(side * size.x * 0.36, size.y * 0.42, -size.z * 0.34), Vector3(side * size.x * 0.46, size.y * 0.36, -size.z * 0.14), Vector3(side * size.x * 0.33, size.y * 0.38, size.z * 0.10)]),
				PackedVector2Array([Vector2(0.10, 0.14), Vector2(0.08, 0.12), Vector2(0.06, 0.09)]), 9, PALE)
		t.ball(Vector3(side * size.x * 0.10, size.y * 0.53, size.z * 0.44), Vector3(0.075, 0.07, 0.15), 9, 6, DARK)
		_teeth(t, side, size, size.y * 0.24, -0.36)


static func _teeth(t: Tube, side: float, size: Vector3, y: float, reach: float) -> void:
	for k: int in 8:
		var u: float = float(k) / 7.0
		var root := Vector3(side * size.x * lerpf(0.255, 0.13, u), y, size.z * lerpf(0.04, 0.47, u))
		var long: float = reach * (1.0 if k == 6 or k == 3 else 0.62)
		t.tube(PackedVector3Array([root, root + Vector3(side * 0.02, long * 0.55, -0.02), root + Vector3(0.0, long, -0.09)]),
				PackedVector2Array([Vector2(0.055, 0.055), Vector2(0.04, 0.04), Vector2(0.004, 0.004)]), 6, PALE)


## Two bars that meet at the chin, teeth up.
static func _jaw(t: Tube, size: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		t.tube(PackedVector3Array([Vector3(side * size.x * 0.42, size.y * 1.3, -size.z * 0.5), Vector3(side * size.x * 0.42, size.y * 0.7, -size.z * 0.34), Vector3(side * size.x * 0.33, size.y * 0.42, 0.0), Vector3(side * size.x * 0.17, size.y * 0.42, size.z * 0.36), Vector3(0.0, size.y * 0.46, size.z * 0.5)]),
				PackedVector2Array([Vector2(0.07, 0.16), Vector2(0.09, 0.22), Vector2(0.10, 0.17), Vector2(0.11, 0.14), Vector2(0.10, 0.12)]), 10, PALE, OLD)
		_teeth(t, side, Vector3(size.x * 1.25, size.y, size.z), size.y * 0.62, 0.3)
