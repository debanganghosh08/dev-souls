extends RefCounted
## Dresses the riding horse of tools/build_horse.py (animals/horse_coat.glb): one mesh, every coat of data/horses.json
## laid on by the shader, mane and tail as swaying cards, and the tack as meshes of its own that are shown or not.
## Preloaded, not a class_name.

const COAT := preload("res://scripts/systems/horse_coat.gdshader")
const HAIR := preload("res://scripts/systems/horse_hair.gdshader")
const GEAR := preload("res://scripts/systems/horse_gear.gdshader")
const MODEL := "res://assets/models/animals/horse_coat.glb"
## Metres per unit of the glb: the scale its Model node must have.
const SIZE := 0.42
const PIECES: Array[String] = ["Tack", "Bags", "Barding"]
const COLOURS: Array[String] = ["body", "points", "pale", "dapple_colour", "patch_colour"]
const NUMBERS: Array[String] = ["points_amount", "pale_amount", "dapple", "patches", "patch_seed", "socks", "blaze", "lift", "grime"]

static var _made: Dictionary = {}


## `coat` is a row of data/horses.json "coats"; `wear` says which pieces are on ({"Tack": true, "Bags": true,
## "Barding": false, "cloth": "#5a1f1f"}). Returns the mane's MeshInstance3D, whose `rush` the horse sets as it runs.
static func dress(model: Node, coat: Dictionary, key: String, wear: Dictionary) -> MeshInstance3D:
	var mane: MeshInstance3D = null
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var piece: String = String(part.name)
		if piece == "Mane":
			part.material_override = _hair(coat, key)
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mane = part
		elif PIECES.has(piece):
			part.visible = bool(wear.get(piece, false))
			for i: int in part.mesh.get_surface_count():
				part.set_surface_override_material(i, _gear(_surface(part.mesh, i), str(wear.get("cloth", "#6a5a44"))))
		else:
			for i: int in part.mesh.get_surface_count():
				part.set_surface_override_material(i, _hide(_surface(part.mesh, i), coat, key))
			part.set_meta(&"coat", true)
	return mane


static func _hide(surface: String, coat: Dictionary, key: String) -> ShaderMaterial:
	var id: String = "hide|%s|%s" % [key, surface]
	if _made.has(id):
		return _made[id]
	var out := ShaderMaterial.new()
	out.shader = COAT
	out.set_shader_parameter(&"hair", 1.0 if surface == "Coat" else 0.0)
	out.set_shader_parameter(&"wet_eye", 1.0 if surface == "Eye" else 0.0)
	out.set_shader_parameter(&"masks", 1.0 if surface == "Coat" else 0.0)
	out.set_shader_parameter(&"grime", 0.12)
	out.set_shader_parameter(&"lift", 0.8)
	out.set_shader_parameter(&"dense", 520.0)
	if surface == "Coat":
		for name: String in COLOURS:
			if coat.has(name):
				out.set_shader_parameter(name, Color(str(coat[name])))
		for name: String in NUMBERS:
			if coat.has(name):
				out.set_shader_parameter(name, float(coat[name]))
	_made[id] = out
	return out


static func _hair(coat: Dictionary, key: String) -> ShaderMaterial:
	var id: String = "hair|" + key
	if not _made.has(id):
		var out := ShaderMaterial.new()
		out.shader = HAIR
		out.set_shader_parameter(&"colour", Color(str(coat.get("mane", "#0e0b0a"))))
		out.set_shader_parameter(&"tip", Color(str(coat.get("mane_tip", coat.get("mane", "#0e0b0a")))))
		_made[id] = out
	return _made[id]


static func _gear(surface: String, cloth: String) -> ShaderMaterial:
	var id: String = "gear|%s|%s" % [surface, cloth if surface == "Cloth" else ""]
	if not _made.has(id):
		var out := ShaderMaterial.new()
		out.shader = GEAR
		out.set_shader_parameter(&"rough", 0.55 if surface == "Leather" else (0.36 if surface == "Steel" else 0.92))
		out.set_shader_parameter(&"metal", 0.85 if surface == "Steel" else 0.0)
		out.set_shader_parameter(&"weave", 1.0 if surface == "Cloth" else 0.0)
		out.set_shader_parameter(&"tint", Color(cloth) if surface == "Cloth" else Color.WHITE)
		_made[id] = out
	return _made[id]


static func _surface(mesh: Mesh, i: int) -> String:
	var worn: Material = mesh.surface_get_material(i)
	return worn.resource_name if worn != null else "Coat"
