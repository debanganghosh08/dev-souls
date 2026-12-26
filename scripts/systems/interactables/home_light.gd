extends Node3D
## The day that comes in at a home's windows: one soft light a window, a step inside the glass, as strong as the sky is
## bright and gone at night, when the hearth and the candles have the rooms to themselves. No shadows, and nothing at
## all from further off than a few houses.

const COLOUR := Color(0.93, 0.95, 1.0)
const LOOK_EVERY := 0.4

## x, y, z of each light in the home's own space, one after another.
@export var windows: Array = []
@export var energy: float = 1.15
@export var reach: float = 6.0

var _lights: Array[OmniLight3D] = []
var _game: Node
var _wait: float = 0.0


func _ready() -> void:
	_game = get_node_or_null(^"/root/Game")
	@warning_ignore("integer_division")
	for k: int in windows.size() / 3:
		var light := OmniLight3D.new()
		light.name = "Day%d" % k
		light.position = Vector3(float(windows[k * 3]), float(windows[k * 3 + 1]), float(windows[k * 3 + 2]))
		light.light_color = COLOUR
		light.omni_range = reach
		light.omni_attenuation = 1.1
		light.light_specular = 0.2
		light.light_bake_mode = Light3D.BAKE_DISABLED
		light.distance_fade_enabled = true
		light.distance_fade_begin = 16.0
		light.distance_fade_length = 6.0
		add_child(light)
		_lights.append(light)
	_shine()


static func share(hour: float) -> float:
	return 1.0 - FireLight.darkness_at(hour)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		_shine()


func _shine() -> void:
	var now: float = energy * share(float(_game.time_of_day) if _game != null else 12.0)
	for light: OmniLight3D in _lights:
		light.light_energy = now
		light.visible = now > 0.01
