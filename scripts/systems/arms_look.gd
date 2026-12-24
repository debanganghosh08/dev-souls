extends RefCounted
## The textured weapons, shields and hand lights of tools/build_arms.py (C-ARMS), dressed for the game: the mesh out of
## assets/models/arms/<name>.glb under the one shader they share. The files stand point up, grip centre at the origin,
## in metres; the player's hand wants the blade running down -Y, so `held` turns them over (and leaves shields, which
## face +Z with the arm behind, as they are). assets/ is not in git (D-005): `has` says whether a thing was built, and
## whoever asks keeps its plain shape for when it was not.

const DIR := "res://assets/models/arms/"
const SURFACE := preload("res://scripts/systems/arms.gdshader")
## Items whose picture has another name than they have.
const NAMES := {"torch": "hand_torch"}
const UPRIGHT: Array[String] = ["shield", "round_shield", "barrel_lid", "sluice_door", "lantern"]
## Point down and the edge toward -X, the side of the hand that leads when the slash comes down.
const TURNED := Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1))
const PART_NAME := &"Arm"

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


static func name_for(id: StringName) -> String:
	return NAMES.get(String(id), String(id))


static func path_of(id: StringName) -> String:
	return DIR + name_for(id) + ".glb"


static func has(id: StringName) -> bool:
	return _meshes.has(name_for(id)) or ResourceLoader.exists(path_of(id))


## Reads the mesh and dresses its surface, once; false when it was not built. Done early it saves a hitch later.
static func warm(id: StringName) -> bool:
	var name: String = name_for(id)
	if _meshes.has(name):
		return true
	if not ResourceLoader.exists(path_of(id)):
		return false
	var scene: Node = (load(path_of(id)) as PackedScene).instantiate()
	var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
	if not found.is_empty():
		_meshes[name] = (found[0] as MeshInstance3D).mesh
		_materials[name] = surface((_meshes[name] as Mesh).surface_get_material(0) as BaseMaterial3D)
	scene.free()
	return _meshes.has(name)


## The thing as its file has it, point up; null when it was not built. Mesh and material are shared by all who hold one.
static func part(id: StringName) -> MeshInstance3D:
	if not warm(id):
		return null
	var out := MeshInstance3D.new()
	out.name = PART_NAME
	out.mesh = _meshes[name_for(id)]
	out.material_override = _materials[name_for(id)]
	return out


## The same in the frame of the player's hand (PlayerWeapons, ItemModels); null when it was not built.
static func held(id: StringName) -> MeshInstance3D:
	var out: MeshInstance3D = part(id)
	if out != null and not UPRIGHT.has(name_for(id)):
		out.transform.basis = TURNED
	return out


## Hangs the built thing on a plain prop and draws the plain one no more; null, and nothing changed, when there is none.
## Layers and not `visible`: the prop's own visibility says what is out, and a hidden parent would hide the new model too.
static func dress(prop: Node3D, id: StringName, metre: float = 1.0) -> MeshInstance3D:
	var arm: MeshInstance3D = held(id) if prop != null else null
	if arm == null:
		return null
	for old: Node in prop.find_children("*", "VisualInstance3D", true, false) + [prop]:
		if old is VisualInstance3D:
			(old as VisualInstance3D).layers = 0
	arm.scale = Vector3.ONE * metre
	prop.add_child(arm)
	return arm


## A light that burns up and dies down needs a glow of its own: a material nobody else has.
static func own_glow(on: MeshInstance3D) -> ShaderMaterial:
	on.material_override = on.material_override.duplicate() as ShaderMaterial
	return on.material_override as ShaderMaterial


## The shared surface of `id` with its coals at one brightness, for lights that never change: one material for all.
static func lit(id: StringName, glow: float) -> ShaderMaterial:
	var key: String = "%s@%.2f" % [name_for(id), glow]
	if not _materials.has(key):
		var made := (_materials[name_for(id)] as ShaderMaterial).duplicate() as ShaderMaterial
		made.set_shader_parameter(&"glow", glow)
		_materials[key] = made
	return _materials[key]


static func surface(from: BaseMaterial3D) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SURFACE
	out.set_shader_parameter(&"albedo_map", from.albedo_texture)
	out.set_shader_parameter(&"normal_map", from.normal_texture)
	out.set_shader_parameter(&"orm_map", from.roughness_texture)
	if from.emission_texture != null:
		out.set_shader_parameter(&"glow_map", from.emission_texture)
	return out
