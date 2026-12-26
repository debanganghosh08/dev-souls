class_name CastLook
extends RefCounted
## Dresses a downloaded character for C-CAST from a `look` dictionary (data/enemies.json, data/npcs.json):
##   model, scale        the glb (path under assets/models/) and the size of the whole figure
##   paint               source material name (or "Mesh/Material") -> "#hex"; what is not named keeps MUTED
##   shrink              bone name -> size of the flesh on it (a toy's big head on a grown body)
##   drop                parts left out: a crown, a pair of earrings
##   hat, hat_colour     one of the built hats and hoods in CastWear
##   wear                drapes of CastWear and their colours: {"cloak": "#3a3a33", "skirt": "#4a4030 leather"}
##   right, left, back   gear ids of data/enemies.json "gear", held in a fist or slung
##   parts               only for the textured people (characters/folk_*.glb), see FolkLook, which dresses them
##   grime damp rust rim lift tint eye_glow   uniforms of cast.gdshader
##
## Every surface of a mesh is folded into one, with colour and material class in COLOR and the resting
## position in CUSTOM0, so a figure is four or five draws instead of fifteen. Meshes and materials are cached
## per look and shared by every figure that wears it; nothing is built twice.

const SHADER := preload("res://scripts/systems/enemies/cast.gdshader")
const GHOST := preload("res://scripts/systems/enemies/cast_ghost.gdshader")
const CoatLook := preload("res://scripts/systems/coat_look.gd")
const DressBook := preload("res://scripts/systems/dress_book.gd")
const MODELS := "res://assets/models/"
const CLOTH := 0.0
const SKIN := 0.25
const LEATHER := 0.5
const BONE := 0.75
const METAL := 1.0
## sRGB replacements for the bright flat colours the models come with, by material name.
const MUTED: Dictionary = {
	"Skin": "#8a7260", "Skin_Darker": "#78614f", "Eye": "#0a0908", "Eyebrows": "#2b241e", "Hair": "#2e2620",
	"Hair_White": "#8d8a84", "Hair_Brown": "#3a2e25", "Hair_Blond": "#77684c", "Metal": "#6b6d70",
	"Metal_Dark": "#46484b", "Steel": "#6a6c6e", "LightSteel": "#85878a", "DarkSteel": "#4b4d4f", "Gold": "#6b5a3a",
	"DarkWood": "#3a2d22", "LightWood": "#57432f", "Wood.001": "#4a3a2b", "DarkRed": "#3d2622", "Red": "#5a3a34",
	"Red_Dark": "#4a332f", "Blue": "#3c4249", "LightBlue": "#3b3f44", "Purple": "#403b44", "Orange": "#5c4a3a",
	"Green": "#3d4034", "LightGreen": "#4b4d3c", "LimeGreen": "#43493f", "White": "#7d776b", "Beige": "#6d6452",
	"LightBrown": "#5c4e3f", "Brown": "#4a3c30", "Brown2": "#3f332a", "Brown_02": "#4e4133", "DarkBrown": "#33291f",
	"Black": "#26241f", "Grey": "#3c3a37", "Earrings": "#6b5a3a", "Skeleton": "#8b8069", "Material": "#26221f",
	"Material.001": "#5b241c", "Pink": "#6a4b46", "Main": "#3a3832", "Main_Light": "#57534a", "Eyes": "#050505",
	"Eyes_Black": "#0a0908", "Nose": "#151312", "Belly": "#4b3f33", "HalloweenBits": "#4d4a44",
}

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
# kept, so that the second body of a kind is not read from the disk again
static var _scenes: Dictionary = {}


## Where a fist holds things, in model space with the arm hanging as the models rest: the wick's own sword,
## read from its glb. Offset is from the Middle1 bone.
const GRIP_UP := Vector3(0.313, 0.247, 0.917)
const GRIP_SIDE := Vector3(0.0, 0.966, -0.26)
const GRIP_OFFSET := Vector3(0.025, -0.09, 0.017)


static func skeleton_of(model: Node) -> Skeleton3D:
	var found: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


static func player_of(model: Node) -> AnimationPlayer:
	var found: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


## Instances and dresses the model of `look`; null when the asset is not on this machine.
static func build(look: Dictionary, key: String, gear: Dictionary = {}) -> Node3D:
	var path: String = MODELS + DressBook.model_path(str(look.get("model", "")))
	if not ResourceLoader.exists(path):
		push_warning("CastLook: %s is missing; run tools/fetch-assets.mjs" % path)
		return null
	var model: Node3D = _scene(path).instantiate() as Node3D
	model.name = "Model"
	if FolkLook.is_folk(path):
		FolkLook.dress(model, look, key, gear)
		return model
	if CoatLook.is_coat(path):
		CoatLook.dress(model, look, key)
		return model
	var material: ShaderMaterial = material_for(look, key)
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.name == &"Sword":
			part.visible = false
			part.queue_free()
			continue
		part.mesh = _folded(part, model, look, key)
		if part.mesh == null:
			part.visible = false
			continue
		part.material_override = material
	_add_wear(model, look, key, gear, material)
	return model


static func material_for(look: Dictionary, key: String) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var material := ShaderMaterial.new()
	material.shader = GHOST if bool(look.get("ghost", false)) else SHADER
	for name: String in ["grime", "damp", "rust", "rim", "lift", "bump", "eye_glow", "body"]:
		if look.has(name):
			material.set_shader_parameter(name, float(look[name]))
	for name: String in ["tint", "grime_colour", "eye_colour"]:
		if look.has(name):
			material.set_shader_parameter(name, Color(str(look[name])))
	_materials[key] = material
	return material


static func class_of(name: String) -> float:
	if name.begins_with("Metal") or name.contains("Steel") or name == "Gold" or name == "Earrings":
		return METAL
	if name.begins_with("Skin"):
		return SKIN
	if name.begins_with("Hair") or name.begins_with("Eye") or name == "Skeleton" or name.contains("Wood"):
		return BONE
	if name.contains("Brown") or name.begins_with("Material") or name == "Black":
		return LEATHER
	return CLOTH


## "#rrggbb" or "#rrggbb metal|skin|leather|bone|cloth", so a T-shirt can become a mail shirt in data.
static func paint_of(look: Dictionary, mesh_name: String, material_name: String) -> Color:
	var paint: Dictionary = look.get("paint", {})
	var raw: String = str(paint.get(mesh_name + "/" + material_name, paint.get(material_name, "")))
	var kind: float = class_of(material_name)
	if raw == "":
		raw = str(MUTED.get(material_name, "#4a453d"))
	var words: PackedStringArray = raw.split(" ", false)
	if words.size() > 1:
		match words[1]:
			"metal": kind = METAL
			"skin": kind = SKIN
			"leather": kind = LEATHER
			"bone": kind = BONE
			"cloth": kind = CLOTH
	var colour := Color(words[0])
	colour.a = kind
	return colour


# One surface out of all of them. The resting position is taken through the part's own transform chain (the
# rigs are in centimetres and lie on their backs), so the shader works in upright metres.
static func _folded(part: MeshInstance3D, model: Node, look: Dictionary, key: String) -> ArrayMesh:
	var cache: String = key + "|" + String(part.name)
	if _meshes.has(cache):
		return _meshes[cache]
	var source: Mesh = part.mesh
	var to_model: Transform3D = chain(part, model)
	var drop: Array = look.get("drop", [])
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	for s: int in source.get_surface_count():
		var material: Material = source.surface_get_material(s)
		var name: String = material.resource_name if material != null else ""
		if drop.has(name) or drop.has(String(part.name) + "/" + name):
			continue
		var arrays: Array = source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var first: int = verts.size()
		if look.has("shrink") and arrays[Mesh.ARRAY_BONES] != null and part.skin != null:
			_shrink(points, arrays[Mesh.ARRAY_BONES], arrays[Mesh.ARRAY_WEIGHTS], part.skin, look["shrink"])
		verts.append_array(points)
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		var fill := PackedColorArray()
		fill.resize(points.size())
		fill.fill(paint_of(look, String(part.name), name))
		colours.append_array(fill)
		if arrays[Mesh.ARRAY_BONES] != null:
			bones.append_array(arrays[Mesh.ARRAY_BONES])
			weights.append_array(arrays[Mesh.ARRAY_WEIGHTS])
		for i: int in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
			indices.append(i + first)
	var out: ArrayMesh = null
	if not verts.is_empty():
		if bool(look.get("smooth", false)):
			_round_off(verts, normals)
		out = pack(verts, normals, colours, to_model * verts, indices, bones, weights)
		out.custom_aabb = source.get_aabb()
	_meshes[cache] = out
	return out


# The beasts come flat-shaded, every face with its own corners. Corners that share a place get one normal.
static func _round_off(points: PackedVector3Array, normals: PackedVector3Array) -> void:
	var extent: float = 0.0
	for p: Vector3 in points:
		extent = maxf(extent, p.length())
	var grid: float = maxf(extent * 0.0005, 0.0000001)
	var sums: Dictionary = {}
	for i: int in points.size():
		var key := Vector3i((points[i] / grid).round())
		sums[key] = (sums.get(key, Vector3.ZERO) as Vector3) + normals[i]
	for i: int in points.size():
		var sum: Vector3 = sums[Vector3i((points[i] / grid).round())]
		if sum.length_squared() > 0.0001:
			normals[i] = sum.normalized()


# A toy's head on grown shoulders: {"Head": 0.6} draws that bone's flesh in toward its joint.
static func _shrink(points: PackedVector3Array, bones: PackedInt32Array, weights: PackedFloat32Array, skin: Skin, sizes: Dictionary) -> void:
	var per: int = bones.size() / maxi(points.size(), 1)
	for b: int in skin.get_bind_count():
		if not sizes.has(String(skin.get_bind_name(b))):
			continue
		var size: float = float(sizes[String(skin.get_bind_name(b))])
		var joint: Vector3 = skin.get_bind_pose(b).affine_inverse().origin
		for v: int in points.size():
			for k: int in per:
				if bones[v * per + k] == b:
					points[v] = points[v].lerp(joint + (points[v] - joint) * size, weights[v * per + k])


static func pack(verts: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, rest: PackedVector3Array,
		indices: PackedInt32Array, bones := PackedInt32Array(), weights := PackedFloat32Array()) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_CUSTOM0] = rest.to_byte_array().to_float32_array()
	arrays[Mesh.ARRAY_INDEX] = indices
	var flags: int = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if not bones.is_empty():
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		if bones.size() == verts.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return mesh


## Transform of `node` in the space of `top`, by walking up, so it works before either is in a tree.
static func chain(node: Node, top: Node) -> Transform3D:
	var out := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != top:
		if at is Node3D:
			out = (at as Node3D).transform * out
		at = at.get_parent()
	return out


## A node riding `bone` whose children are placed in upright model metres, as if the figure stood at rest.
static func ride(model: Node3D, bone: String) -> Node3D:
	var skeleton: Skeleton3D = skeleton_of(model)
	if skeleton == null:
		return null
	var index: int = skeleton.find_bone(bone)
	if index < 0:
		return null
	var attach := BoneAttachment3D.new()
	attach.name = "Ride_" + bone.replace(".", "_")
	attach.bone_name = bone
	skeleton.add_child(attach)
	attach.bone_idx = index
	var upright := Node3D.new()
	upright.name = "Upright"
	upright.transform = (chain(skeleton, model) * skeleton.get_bone_global_rest(index)).affine_inverse()
	attach.add_child(upright)
	return upright


## Where a bone sits at rest, in model metres.
static func rest_of(model: Node3D, bone: String) -> Vector3:
	var skeleton: Skeleton3D = skeleton_of(model)
	var index: int = skeleton.find_bone(bone) if skeleton != null else -1
	if index < 0:
		return Vector3.ZERO
	return (chain(skeleton, model) * skeleton.get_bone_global_rest(index)).origin


static func _add_wear(model: Node3D, look: Dictionary, key: String, gear: Dictionary, material: ShaderMaterial) -> void:
	var hat: String = str(look.get("hat", ""))
	if hat != "":
		var head: Node3D = ride(model, "Head")
		if head != null:
			var mesh: ArrayMesh = _cached(key + "|hat", func() -> ArrayMesh: return CastWear.hat(hat, look))
			_hang(head, mesh, Transform3D(Basis.IDENTITY, rest_of(model, "Head")), material, "Hat")
	for drape: Variant in look.get("wear", {}):
		var ride_on: Node3D = ride(model, str(CastWear.DRAPE_BONE.get(drape, "Chest")))
		if ride_on != null:
			var tone: String = str(look["wear"][drape])
			var cut: ArrayMesh = _cached("%s|%s" % [drape, tone], func() -> ArrayMesh: return CastWear.drape(str(drape), tone))
			_hang(ride_on, cut, Transform3D(Basis.IDENTITY, rest_of(model, str(CastWear.DRAPE_BONE.get(drape, "Chest")))), material, "Wear_" + str(drape))
	for slot: String in ["right", "left", "back"]:
		var id: String = str(look.get(slot, ""))
		if id != "" and gear.has(id):
			hold(model, slot, id, gear[id], material, look, key)


## Gives a loose thing (an arrow in flight) the worn look of everything else.
static func mute(item: Node3D, key: String, paint: Dictionary) -> void:
	for node: Node in item.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		part.mesh = _folded(part, item, {"paint": paint}, key)
		part.material_override = material_for({"grime": 0.35, "rust": 0.35, "rim": 0.3}, "gear_0.35")


## Puts one piece of gear in a hand, on a forearm or across the back.
static func hold(model: Node3D, slot: String, id: String, spec: Dictionary, material: ShaderMaterial, look: Dictionary = {}, key: String = "") -> Node3D:
	var bone: String = str(spec.get("bone", ""))
	if bone == "":
		bone = {"right": "Middle1.R", "left": "Middle1.L", "back": "Chest"}[slot]
	bone = str(look.get(slot + "_bone", bone))
	var seat: Node3D = ride(model, bone)
	var path: String = MODELS + str(spec.get("model", ""))
	if seat == null or not ResourceLoader.exists(path):
		return null
	var item: Node3D = _scene(path).instantiate() as Node3D
	var gear_look: Dictionary = {"paint": spec.get("paint", {})}
	for node: Node in item.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		part.mesh = _folded(part, item, gear_look, "gear_" + id)
		part.material_override = material_for({"grime": 0.35, "rust": float(look.get("rust", 0.35)), "rim": 0.3}, "gear_" + str(look.get("rust", 0.35)))
	var basis := Basis.IDENTITY
	var at: Vector3 = rest_of(model, bone)
	if str(spec.get("grip", "fist")) == "fist":
		var side: float = -1.0 if slot == "left" else 1.0
		var up := Vector3(GRIP_UP.x * side, GRIP_UP.y, GRIP_UP.z).normalized()
		var x: Vector3 = (GRIP_SIDE - up * GRIP_SIDE.dot(up)).normalized()
		basis = Basis(x, up, x.cross(up))
		var off: Vector3 = model.get_meta(&"grip", GRIP_OFFSET)
		at += Vector3(off.x * side, off.y, off.z)
	var turn: Array = spec.get("turn", [0, 0, 0])
	basis = basis * Basis.from_euler(Vector3(deg_to_rad(float(turn[0])), deg_to_rad(float(turn[1])), deg_to_rad(float(turn[2]))))
	# one number, or [across, along, through] to draw a cleaver out into a blade
	var raw: Variant = spec.get("scale", 1.0)
	var size: Vector3 = Vector3(raw[0], raw[1], raw[2]) if raw is Array else Vector3.ONE * float(raw)
	size *= float(look.get(slot + "_scale", 1.0))
	var shift: Array = spec.get("at", [0, 0, 0])
	item.transform = Transform3D(basis.scaled_local(size), at + basis * Vector3(float(shift[0]), float(shift[1]), float(shift[2])))
	item.name = "Held_" + slot
	if str(spec.get("grip", "fist")) == "hang":
		var plumb := Plumb.new()
		plumb.pivot = at
		plumb.drop = Vector3(float(shift[0]), float(shift[1]), float(shift[2]))
		plumb.size = size
		item.add_child(plumb)
	seat.add_child(item)
	return item


static func _hang(seat: Node3D, mesh: ArrayMesh, at: Transform3D, material: ShaderMaterial, name: String) -> void:
	if mesh == null:
		return
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.transform = at
	instance.material_override = material
	seat.add_child(instance)


static func _cached(key: String, make: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]


## Every mesh of a figure, for the instance uniforms (fade, hurt, heat).
static func parts_of(node: Node, into: Array[GeometryInstance3D]) -> void:
	if node is GeometryInstance3D:
		into.append(node as GeometryInstance3D)
	for child: Node in node.get_children():
		parts_of(child, into)
