extends RefCounted
## The player's suits of armour (W23-D): five pieces of each lie on the traveller's bones in
## assets/models/armour/<set>.glb (tools/build_armour.py). An item of the catalogue says {"set": "royal"}, and with
## its `piece` this finds the mesh. Without the built file it says so, and the old pieces stand in. No class_name.

const DIR := "res://assets/models/armour/"
const PLATE := preload("res://scripts/systems/knight.gdshader")
const CLOTH := preload("res://scripts/systems/cape.gdshader")
const Sway := preload("res://scripts/systems/cape_sway.gd")
const CAPES := "res://data/capes.json"
const NODES := {"head": "SuitHead", "chest": "SuitChest", "hands": "SuitHands", "legs": "SuitLegs", "cape": "SuitCape"}
## Numbers a set may give its shaders in data/capes.json under "looks".
const ARRAYS := {&"layers_colour": "layers_colour.png", &"layers_surface": "layers_surface.png"}

static var _files: Dictionary = {}
static var _paints: Dictionary = {}
static var _looks: Dictionary = {}


static func path_of(set_name: String) -> String:
	return "%s%s.glb" % [DIR, set_name]


static func set_of(definition: Dictionary) -> String:
	return str(definition.get("set", ""))


static func has(set_name: String) -> bool:
	return set_name != "" and ResourceLoader.exists(path_of(set_name))


## The meshes of a suit by node name. They are kept: a suit is a few megabytes, and it is put on again and again.
static func _parts(set_name: String) -> Dictionary:
	if _files.has(set_name):
		return _files[set_name]
	var out: Dictionary = {}
	if has(set_name):
		var packed: PackedScene = load(path_of(set_name)) as PackedScene
		if packed != null:
			var whole: Node = packed.instantiate()
			for node: Node in whole.find_children("*", "MeshInstance3D", true, false):
				var part: MeshInstance3D = node as MeshInstance3D
				out[String(part.name)] = {"mesh": part.mesh, "skin": part.skin, "seat": part.transform}
			whole.free()
	_files[set_name] = out
	return out


## One piece, ready to hang under a skeleton with the traveller's bones. Null when the set was never built.
static func worn(definition: Dictionary, piece: String) -> MeshInstance3D:
	var part: Dictionary = _parts(set_of(definition)).get(NODES.get(piece, ""), {})
	if part.is_empty():
		return null
	var own := MeshInstance3D.new()
	own.mesh = part["mesh"]
	own.skin = part["skin"]
	own.transform = part["seat"]
	own.material_override = paint(set_of(definition), piece)
	return own


static func cape(entry: Dictionary) -> MeshInstance3D:
	var own: MeshInstance3D = worn(entry, "cape")
	if own != null:
		# the hem is carried away from where the skeleton puts it
		own.extra_cull_margin = 0.012
		own.skeleton = ^".."
		var sway: Node = Sway.new()
		sway.name = "Sway"
		own.add_child(sway)
	return own


## The same piece as a thing: worn by nobody, in metres, its middle at the origin, its face towards +Z.
static func thing(definition: Dictionary, piece: String) -> Node3D:
	var own: MeshInstance3D = worn(definition, piece)
	if own == null:
		return null
	own.skin = null
	own.name = "Suit"
	# the file keeps the armature's own axes and its hundredths: up is +Z there
	own.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * 100.0), Vector3.ZERO)
	own.position = -(own.transform * own.mesh.get_aabb()).get_center()
	return own


static func paint(set_name: String, piece: String) -> ShaderMaterial:
	var is_cape: bool = piece == "cape"
	var key: String = set_name + ("/cape" if is_cape else "")
	if _paints.has(key):
		return _paints[key]
	var made := ShaderMaterial.new()
	made.shader = CLOTH if is_cape else PLATE
	for map: StringName in ARRAYS:
		var path: String = DIR + str(ARRAYS[map])
		if ResourceLoader.exists(path):
			made.set_shader_parameter(map, load(path))
	var look: Dictionary = looks().get(set_name, {})
	for layer: Dictionary in [looks().get("all", {}), look.get("plate", {}) if not is_cape else look.get("cape", {})]:
		for number: String in layer:
			var value: Variant = layer[number]
			made.set_shader_parameter(StringName(number), Color(str(value)) if value is String else value)
	_paints[key] = made
	return made


static func looks() -> Dictionary:
	if _looks.is_empty():
		var book: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAPES))
		_looks = (book as Dictionary).get("looks", {}) if book is Dictionary else {}
	return _looks


## The capes as Wardrobe's garments: id -> entry, beside those of data/garments.json.
static func capes() -> Dictionary:
	var book: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAPES))
	return (book as Dictionary).get("capes", {}) if book is Dictionary else {}
