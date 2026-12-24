extends Interactable
class_name LoreStone
## An inscription. Re-readable; emits the text from data/lore.json and draws nothing (a UI system listens).

signal reading_requested(title: String, body: String)

const LORE_PATH := "res://data/lore.json"
const MISSING_KEY := "_missing"
const Slab := preload("res://scripts/systems/interactables/lore_slab.gd")

@export var lore_key: String

static var _lore: Dictionary = {}
static var _lore_loaded: bool = false


func _ready() -> void:
	_carve()
	super()


## The slab and the writing on it (lore_slab.gd). The glow is the writing: it is what the base class lights.
func _carve() -> void:
	var body := get_node_or_null(^"Stone") as MeshInstance3D
	var lines := get_node_or_null(^"%Glow") as MeshInstance3D
	if body == null or lines == null:
		return
	body.mesh = Slab.mesh()
	body.material_override = Slab.stone()
	var ink := lines.material_override.duplicate() as StandardMaterial3D
	var writing: Array = Slab.writing(lore_key)
	ink.albedo_texture = writing[0]
	ink.emission_texture = writing[0]
	ink.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	ink.normal_enabled = true
	ink.normal_texture = writing[1]
	lines.mesh = Slab.sheet()
	lines.position = Slab.sheet_at()
	lines.material_override = ink


func _on_interact(_who: Node) -> void:
	var entry: Dictionary = lore_entry(lore_key)
	reading_requested.emit(str(entry.get("title", "")), str(entry.get("body", "")))


static func lore_entry(key: String) -> Dictionary:
	if not _lore_loaded:
		_lore = _load_lore()
		_lore_loaded = true
	if _lore.has(key) and _lore[key] is Dictionary:
		return _lore[key]
	push_warning("LoreStone: no lore entry '%s'" % key)
	return _lore.get(MISSING_KEY, {})


static func _load_lore() -> Dictionary:
	if not FileAccess.file_exists(LORE_PATH):
		push_error("LoreStone: %s missing" % LORE_PATH)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(LORE_PATH)) != OK or not json.data is Dictionary:
		push_error("LoreStone: %s is not a valid JSON object" % LORE_PATH)
		return {}
	return json.data
