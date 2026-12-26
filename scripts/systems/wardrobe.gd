class_name Wardrobe
extends Node3D
## What the player is wearing (W9-C). The owner asked for the simplest thing that works: "if I just press E
## and pick it up, I will automatically wear it". So this listens to Inventory.item_added, and the moment a
## garment arrives it is on: the last one found wins, which is also what a player expects after walking up
## to a better coat.
##
## The garment hangs off the chest bone when one can be found, so it moves with the body. The character
## model is a downloaded glTF whose bone names are not ours to rely on, so BONES lists the usual spellings
## and the first that exists is used; failing all of them the cloth hangs off this node at `fallback_height`
## and still looks right standing still. Which way the cloth faces and how high it sits are data
## (data/garments.json), so the owner can turn a cloak the right way round without touching code.

const DATA_PATH := "res://data/garments.json"
const WEAR_SLOT := "wear"
## Tried in order. Quaternius, Mixamo and Blender rigs between them use all of these for the upper spine.
const BONES: Array[String] = ["Chest", "Spine2", "Spine_02", "spine_02", "UpperChest", "Spine1", "Spine_01",
		"Spine", "spine", "Torso"]

@export var skeleton_path: NodePath = ^"../Body/Model/RootNode/CharacterArmature/Skeleton3D"
## Bone space is not metres. The character glTF is authored in centimetres, so every bone under the
## armature carries a scale of about 100 and anything parented to one inherits it: PlayerWeapons has always
## divided its props by HAND_METRE (0.01) for the same reason. The first cut of this file did not, and the
## owner's recording showed the result -- an 86 m sheet of cloth standing behind the player like a wall,
## growing taller the higher they climbed. The factor is measured from the host's own chain of scales
## rather than assumed, so a rig in metres (and every test) gets 1.0 and is left alone.
## Where the cloth hangs when no bone matched: metres above this node.
@export var fallback_height: float = 1.25
## Turned off by the tests that build a player without a model.
@export var auto_equip: bool = true

const ArmourKit := preload("res://scripts/systems/armour_kit.gd")
const Models := preload("res://scripts/systems/item_models.gd")
const Knight := preload("res://scripts/systems/knight_kit.gd")

var _definitions: Dictionary = {}
## piece -> the item definition it was cut for, and the meshes that show it (I-ITEMS).
var _armour: Dictionary = {}
var _armour_nodes: Dictionary = {}
var _worn: StringName = &""
var _node: Node3D = null
var _attach: Node3D = null
var _inventory: Node = null


func _ready() -> void:
	_definitions = load_from()
	_definitions.merge(Knight.capes())
	_attach = _find_attachment()
	_dress()
	if _inventory == null and is_inside_tree():
		_inventory = get_node_or_null(^"/root/Inventory")
	if _inventory != null:
		if not _inventory.item_added.is_connected(_on_item_added):
			_inventory.item_added.connect(_on_item_added)
		if auto_equip:
			# A loaded save may already be carrying one.
			for id: Variant in _inventory.items():
				if is_garment(StringName(str(id))):
					wear(StringName(str(id)))


## The traveller's own clothes (C-BODY): road-worn wool with the mud of the valley to the shin. Shaders and what
## their numbers mean are in human.gdshaderinc.
const OWN_LOOK := {
	"grime": 0.5, "mud_line": 0.62, "bump": 0.75, "shade": 0.72,
	"Skin": {"grime": 0.3, "bump": 0.8, "lift": 1.12},
	"Boots": {"grime": 0.6, "mud_line": 0.3, "fuzz": 0.0, "bump": 1.0},
	"Straps": {"grime": 0.3, "mud_line": 0.1, "fuzz": 0.0, "bump": 1.0},
}


## Parts of the traveller that a suit may cover (`hides` in data/items_gear.json).
const COVERED: Array[String] = ["Robe", "Hood", "Straps", "Trousers", "Boots", "Hair", "Beard", "Brows", "Lashes", "Eyes"]


func _dress() -> void:
	var skeleton: Node = get_node_or_null(skeleton_path)
	if skeleton != null and HumanLook.is_human(skeleton):
		HumanLook.dress(skeleton, OWN_LOOK, "player")


## Tests hand in a fake inventory the same way the melee and weapon tests do.
func _inject(inventory: Node) -> void:
	_inventory = inventory


func worn() -> StringName:
	return _worn


func worn_node() -> Node3D:
	return _node


func definitions() -> Dictionary:
	return _definitions


func is_garment(id: StringName) -> bool:
	return _definitions.has(String(id))


## Puts a garment on, replacing whatever was on before. An unknown id takes everything off.
func wear(id: StringName) -> bool:
	if _node != null:
		_node.get_parent().remove_child(_node)
		_node.queue_free()
		_node = null
	_worn = &""
	if not is_garment(id):
		return false
	var entry: Dictionary = _definitions[String(id)]
	var figure: Node = get_node_or_null(skeleton_path)
	if figure != null and HumanLook.is_human(figure):
		if entry.has("set"):
			_node = Knight.cape(entry)
		if _node == null:
			_node = HumanLook.cloak(figure, entry)
	if _node != null:
		_node.name = "Worn_" + String(id)
		figure.add_child(_node)
		_worn = id
		return true
	_node = GarmentKit.make(entry, "Worn_" + String(id))
	var host: Node3D = _attach if _attach != null else self
	if _attach == null:
		_node.position += Vector3(0.0, fallback_height, 0.0)
	host.add_child(_node)
	# Both the size and the offset are in metres, so both are divided by the host's scale.
	var fit: float = fit_factor(host)
	_node.transform = Transform3D(_node.transform.basis.scaled(Vector3.ONE * fit), _node.transform.origin * fit)
	_worn = id
	return true


func take_off() -> void:
	wear(&"")


## Armour under the cloak (I-ITEMS): `pieces` is {head|chest|hands|legs: item definition}, all of what is
## worn. PlayerGear decides; this only dresses the body, and only the pieces that changed are cut again.
func show_armour(pieces: Dictionary) -> void:
	var skeleton: Skeleton3D = get_node_or_null(skeleton_path) as Skeleton3D
	for piece: Variant in _armour.keys():
		if pieces.get(piece, null) != _armour[piece]:
			for node: Node in _armour_nodes.get(piece, []):
				node.queue_free()
			_armour_nodes.erase(piece)
			_armour.erase(piece)
	for piece: Variant in pieces:
		if _armour.has(piece):
			continue
		var definition: Dictionary = pieces[piece]
		_armour[piece] = definition
		if skeleton == null:
			continue
		var made: Array[MeshInstance3D] = ArmourKit.make(skeleton, str(piece), definition, Models.armour_material(definition))
		for node: MeshInstance3D in made:
			skeleton.add_child(node)
			node.skeleton = node.get_path_to(skeleton)
		_armour_nodes[piece] = made
	_tuck()


## What a piece of a suit covers whole is not drawn: a robe under a breastplate would only come through it.
func _tuck() -> void:
	var gone: Array = []
	for piece: Variant in _armour:
		if _armour_nodes.get(piece, []).is_empty() or not Knight.has(Knight.set_of(_armour[piece])):
			continue
		gone.append_array((_armour[piece] as Dictionary).get("hides", []))
	var skeleton: Node = get_node_or_null(skeleton_path)
	for part: String in COVERED:
		var own: MeshInstance3D = skeleton.get_node_or_null(NodePath(part)) as MeshInstance3D if skeleton != null else null
		if own != null:
			own.visible = not gone.has(part)


func armour_pieces() -> Array:
	return _armour.keys()


## What a metre is worth inside `host`: 1.0 under an unscaled node, 0.01 under a bone scaled by 100. Walks
## the parent chain rather than reading global_transform, so it is the same answer in a test, where nothing
## is in a tree. A zero or negative scale falls back to 1.0 instead of dividing by nothing.
static func fit_factor(host: Node3D) -> float:
	var scale: float = 1.0
	var node: Node = host
	while node != null:
		if node is Node3D:
			scale *= absf((node as Node3D).scale.x)
		node = node.get_parent()
	return 1.0 / scale if scale > 0.0001 else 1.0


## data/garments.json: id -> {colour, trim, length, spread_deg, radius, flare, lean, collar, lift, back,
## yaw_deg}. Missing fields fall back to GarmentKit's defaults, so a new garment is three lines.
static func load_from(path: String = DATA_PATH) -> Dictionary:
	var out: Dictionary = {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Wardrobe: cannot open %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return out
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		push_error("Wardrobe: bad JSON in %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return out
	for key: Variant in (json.data as Dictionary).keys():
		var entry: Variant = (json.data as Dictionary)[key]
		if entry is Dictionary:
			out[str(key)] = entry
	return out


## Every item whose definition carries the wear slot, from data/items.json. The two files have to agree:
## tests/test_garments.gd is what holds them together.
static func wearable_ids(definitions: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in definitions:
		var entry: Variant = definitions[id]
		if entry is Dictionary and str((entry as Dictionary).get("slot", "")) == WEAR_SLOT:
			out.append(str(id))
	out.sort()
	return out


func _on_item_added(id: StringName, _amount: int) -> void:
	if auto_equip and is_garment(id):
		wear(id)


## A BoneAttachment3D on the first chest bone the model actually has, or null when the model is not there
## (every test, and any level without the character).
func _find_attachment() -> Node3D:
	var skeleton: Skeleton3D = get_node_or_null(skeleton_path) as Skeleton3D
	if skeleton == null:
		return null
	for bone: String in BONES:
		var index: int = skeleton.find_bone(bone)
		if index < 0:
			continue
		var attach := BoneAttachment3D.new()
		attach.name = "WardrobeAttach"
		attach.bone_name = bone
		attach.bone_idx = index
		skeleton.add_child(attach)
		return attach
	push_warning("Wardrobe: no chest bone in %s; clothes will hang off the player instead" % skeleton.name)
	return null
