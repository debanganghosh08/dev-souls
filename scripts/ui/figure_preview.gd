extends SubViewportContainer
## The inventory's picture of the wearer (W23-D): the player as they stand in the world, whole, from a camera that
## walks round them. Nobody is built twice: a small viewport on the same world draws only what carries this script's
## own layer, and the layer is lent to the player's parts while the panel is open and taken back when it closes. The
## viewport draws nothing while it is shut.

const ItemPicture := preload("res://scripts/ui/item_preview.gd")
const LAYER := 1 << 18
const TURN_PER_SEC := 0.36
const HEIGHT := 0.93
const AWAY := 4.3
## What was put on a moment ago has parts of its own: they are asked for the layer this often.
const LEND_EVERY := 0.15

var _viewport: SubViewport
var _camera: Camera3D
var _lamp: DirectionalLight3D
var _who: Node3D = null
var _angle: float = 0.0
var _wait: float = 0.0


func _init() -> void:
	name = "Figure"
	stretch = true
	custom_minimum_size = Vector2(300, 0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_camera.cull_mask = LAYER
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.66, 0.74)
	environment.ambient_light_energy = 0.55
	environment.sky = ItemPicture._room()
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_camera.environment = environment
	_viewport.add_child(_camera)
	# A directional light, not a lamp: the engine keeps a list of what stands near a lamp, forgets to clear it when a
	# part's layers change, and falls over when the lamp goes (seen 24 Dec, "did not unpair geometries from light").
	_lamp = DirectionalLight3D.new()
	_lamp.light_cull_mask = LAYER
	_lamp.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_lamp.light_volumetric_fog_energy = 0.0
	_lamp.light_color = Color(1.0, 0.86, 0.68)
	_lamp.light_energy = 0.8
	_lamp.visible = false
	_camera.add_child(_lamp)
	_lamp.rotation = Vector3(-0.55, -0.75, 0.0)


## Shows `who`, seen from the front first; null puts it away.
func show_figure(who: Node3D) -> void:
	if _who != null and is_instance_valid(_who):
		_lend(false)
	_who = who if who != null and who.is_inside_tree() else null
	visible = _who != null
	_lamp.visible = _who != null
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if _who != null else SubViewport.UPDATE_DISABLED
	if _who == null:
		return
	_angle = -0.7
	_wait = 0.0
	_place()
	_camera.make_current()


func _process(delta: float) -> void:
	if _who == null:
		return
	if not is_instance_valid(_who):
		show_figure(null)
		return
	_angle += TURN_PER_SEC * delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = LEND_EVERY
		_lend(true)
	_place()


func _place() -> void:
	var middle: Vector3 = _who.global_position + Vector3.UP * HEIGHT
	var way: Vector3 = (-_who.global_basis.z).rotated(Vector3.UP, _angle)
	_camera.look_at_from_position(middle + way.normalized() * AWAY + Vector3.UP * 0.25, middle, Vector3.UP)


## Parts that are hidden by having no layer at all (arms_look.gd) stay hidden.
func _lend(on: bool) -> void:
	for part: Node in _who.find_children("*", "GeometryInstance3D", true, false):
		var seen := part as GeometryInstance3D
		if seen.layers != 0:
			seen.layers = seen.layers | LAYER if on else seen.layers & ~LAYER
