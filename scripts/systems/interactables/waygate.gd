extends Interactable
class_name Waygate
## A waygate out in the world (W-GATES): a stone arch (its site's layout) and this, the thing in the opening.
## Dark until it is touched once; that sets `gate_awake_<gate_id>` through the base's `sets_flag`, which is
## saved like every other flag. Used again, awake, it carries whoever used it to the hub. All it knows about
## the network is its own `gate_id`: where the hub is and what the gate is called come from Waygates.

const FACE_SHADER := preload("res://scripts/systems/waygate.gdshader")
const WAKE_SEC := 1.6
const LIGHT_COLOUR := Color(0.62, 0.74, 1.0)
const LIGHT_ENERGY := 1.5
const LIGHT_RANGE := 9.0

## Which gate this is: the `gate.id` of its site row.
@export var gate_id: StringName
## The opening the film fills, metres.
@export var face_size: Vector2 = Vector2(2.5, 3.9)

var _row: Dictionary = {}
var _face: MeshInstance3D
var _light: OmniLight3D
var _was_awake: bool = false


func _ready() -> void:
	prepare()
	super()
	build()


## Reads the gate's row and names its flag. Split from _ready (with build) so a test, which has no tree,
## can make a whole gate without the base's autoload lookups.
func prepare() -> void:
	_row = Waygates.row_of(String(gate_id))
	if id == &"":
		id = StringName("waygate_" + String(gate_id))
	sets_flag = Waygates.flag_of(String(gate_id))
	glow_range = 0.0


## The film and its light. Called once.
func build() -> void:
	_face = make_face(face_size)
	_face.position = Vector3(0.0, face_size.y * 0.5, 0.0)
	add_child(_face)
	_light = make_light()
	_light.position = Vector3(0.0, face_size.y * 0.55, 0.9)
	add_child(_light)
	show_state(_face, _light, is_awake(), 0.0)
	# A save is loaded after the level is built, and Flags.restore fires no signal per flag.
	if _save != null and _save.has_signal(&"loaded"):
		_save.connect(&"loaded", _on_state_changed)


func is_awake() -> bool:
	return Waygates.is_awake(_row, _flags) or (_row.is_empty() and _has_flag(sets_flag))


func prompt_text() -> String:
	return UiText.text("gate_pass") if is_awake() else UiText.text("gate_wake")


func interact(who: Node) -> bool:
	_was_awake = is_awake()
	return super(who)


func _on_interact(who: Node) -> void:
	if not _was_awake:
		show_state(_face, _light, true, WAKE_SEC)
		return
	var hub: Dictionary = Waygates.hub()
	if hub.is_empty() or not who is Node3D:
		return
	WaygateTravel.begin(who as Node3D, Waygates.arrival(hub, Waygates.heightfield()))


func _on_state_changed() -> void:
	show_state(_face, _light, is_awake(), 0.0)


## The film: one quad facing +Z and seen from both sides. Shared with the hub's arches.
static func make_face(size: Vector2) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var material := ShaderMaterial.new()
	material.shader = FACE_SHADER
	var face := MeshInstance3D.new()
	face.name = "Face"
	face.mesh = quad
	face.material_override = material
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return face


static func make_light() -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = LIGHT_COLOUR
	light.omni_range = LIGHT_RANGE
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.light_energy = 0.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	light.distance_fade_length = 20.0
	return light


## Lit or dark, at once or over `seconds`. Changes material and light values only, never the node tree.
static func show_state(face: MeshInstance3D, light: OmniLight3D, awake: bool, seconds: float) -> void:
	if face == null or light == null:
		return
	var material: ShaderMaterial = face.material_override as ShaderMaterial
	var level: float = 1.0 if awake else 0.0
	if seconds > 0.0 and face.is_inside_tree():
		var tween: Tween = face.create_tween().set_parallel(true)
		tween.tween_property(material, ^"shader_parameter/awake", level, seconds)
		tween.tween_property(light, ^"light_energy", LIGHT_ENERGY * level, seconds)
		return
	material.set_shader_parameter(&"awake", level)
	light.light_energy = LIGHT_ENERGY * level
