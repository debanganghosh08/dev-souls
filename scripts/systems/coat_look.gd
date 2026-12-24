extends RefCounted
## Dresses the beasts of tools/build_beasts.py (animals/<name>_coat.glb): hide, horn and eyes on the body, and within a few
## steps a second body of nothing but hair. Preloaded, not a class_name: a new global class is unknown to a --script run
## until an editor has scanned.

const SHADER := preload("res://scripts/systems/coat.gdshader")
const SHELLS := 6
## Metres beyond which the hair no longer stands out of the hide.
const HAIR_FAR := 13.0

static var _materials: Dictionary = {}
static var _fur: Dictionary = {}


static func is_coat(path: String) -> bool:
	return path.ends_with("_coat.glb")


static func is_dressed(part: GeometryInstance3D) -> bool:
	return part.has_meta(&"coat")


## `look` may give lift, dye, grime, dense and eye_glow; `key` tells one look from another.
static func dress(model: Node, look: Dictionary, key: String) -> void:
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		if body.mesh == null:
			continue
		for i: int in body.mesh.get_surface_count():
			body.set_surface_override_material(i, material(_surface(body.mesh, i), 0, look, key))
		body.set_meta(&"coat", true)
		var hair: ArrayMesh = _hair_of(body.mesh)
		if hair == null:
			continue
		var fur := MeshInstance3D.new()
		fur.name = "Fur"
		fur.set_meta(&"coat", true)
		fur.mesh = hair
		fur.skin = body.skin
		fur.material_override = material("Coat", 1, look, key)
		fur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fur.visibility_range_end = HAIR_FAR
		body.get_parent().add_child(fur)
		fur.transform = body.transform
		fur.skeleton = body.skeleton


## Hide is shell 0. Shell 1 carries the ones above it, each as the next pass of the one below.
static func material(surface: String, shell: int, look: Dictionary, key: String) -> ShaderMaterial:
	var id: String = "%s|%s|%d" % [key, surface, shell]
	if _materials.has(id):
		return _materials[id]
	var out := ShaderMaterial.new()
	out.shader = SHADER
	for name: String in ["lift", "dye", "grime", "dense", "eye_glow"]:
		if look.has(name):
			out.set_shader_parameter(name, float(look[name]))
	out.set_shader_parameter(&"hair", 1.0 if surface == "Coat" else 0.0)
	out.set_shader_parameter(&"wet_eye", 1.0 if surface == "Eye" else 0.0)
	out.set_shader_parameter(&"shell", float(shell) / float(SHELLS))
	if shell > 0 and shell < SHELLS:
		out.next_pass = material(surface, shell + 1, look, key)
	_materials[id] = out
	return out


static func _surface(mesh: Mesh, i: int) -> String:
	var worn: Material = mesh.surface_get_material(i)
	return worn.resource_name if worn != null else "Coat"


## The coat's surface alone, shared by every beast of its kind.
static func _hair_of(mesh: Mesh) -> ArrayMesh:
	if not _fur.has(mesh):
		var out: ArrayMesh = null
		for i: int in mesh.get_surface_count():
			if _surface(mesh, i) == "Coat":
				out = ArrayMesh.new()
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i), [], {}, (mesh as ArrayMesh).surface_get_format(i) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
				out.custom_aabb = mesh.get_aabb()
		_fur[mesh] = out
	return _fur[mesh]
