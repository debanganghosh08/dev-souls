extends SubViewportContainer
## The inventory's picture of an item (I-ITEMS): its own model, turning slowly under a warm key light on
## nothing. One small viewport with its own world, drawn only while the panel is open.

const Models := preload("res://scripts/systems/item_models.gd")
const TURN_PER_SEC := 0.55

var _viewport: SubViewport
var _stand: Node3D
var _item: Node3D = null
var _id: StringName = &""


func _init() -> void:
	name = "Preview"
	stretch = true
	custom_minimum_size = Vector2(0, 230)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_stand = Node3D.new()
	_viewport.add_child(_stand)
	var camera := Camera3D.new()
	camera.fov = 32.0
	camera.position = Vector3(0.0, 0.0, 2.3)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.6, 0.7)
	environment.ambient_light_energy = 0.55
	# steel is nothing without something to see in it: a sky that only reflections know of
	environment.sky = _room()
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	camera.environment = environment
	_viewport.add_child(camera)
	_lamp(Vector3(-1.4, 1.5, 1.8), Color(1.0, 0.82, 0.6), 3.2)
	_lamp(Vector3(1.6, 0.4, -1.2), Color(0.6, 0.72, 1.0), 2.6)


func shown() -> StringName:
	return _id


func show_item(id: StringName, definition: Dictionary) -> void:
	if id == _id:
		return
	_id = id
	if _item != null:
		_item.free()
		_item = null
	if id != &"":
		_item = Models.display(id, definition, 1.0)
		_item.rotation = Vector3(0.0, 0.0, lean_for(definition))
		_stand.add_child(_item)
		_stand.rotation.y = -0.5
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if id != &"" else SubViewport.UPDATE_DISABLED


## Arms are authored point down; they are shown point up and leaning, the way a rack would hold them.
static func lean_for(definition: Dictionary) -> float:
	return PI - 0.7 if str(definition.get("slot", "")) == "weapon" else 0.0


func _process(delta: float) -> void:
	if _item != null and is_visible_in_tree():
		_stand.rotation.y += TURN_PER_SEC * delta


static func _room() -> Sky:
	var paint := ProceduralSkyMaterial.new()
	paint.sky_top_color = Color(0.62, 0.66, 0.74)
	paint.sky_horizon_color = Color(0.34, 0.32, 0.30)
	paint.ground_horizon_color = Color(0.20, 0.17, 0.14)
	paint.ground_bottom_color = Color(0.05, 0.045, 0.04)
	paint.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = paint
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	return sky


func _lamp(at: Vector3, colour: Color, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.omni_range = 6.0
	_viewport.add_child(lamp)
