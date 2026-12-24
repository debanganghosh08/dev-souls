extends Node
## Eyes under trees. A wood by day stands in its own shade, and the fixed exposure that suits a meadow leaves
## it a brown murk; a person's eyes open up in there within a second or two, and so does this. It counts the
## trunks round the camera, not the brightness of the picture, so a dark room or a dark night is left as dark
## as it was lit and the torch still earns its place. Writes only Environment.tonemap_exposure.

## Trunks within REACH metres: at FEW the canopy begins to close, at MANY it has.
const REACH := 11.0
const FEW := 3.0
const MANY := 11.0
## How much brighter the deepest shade is seen, by day.
const LIFT := 0.85
## Seconds to get used to it; coming out into the light is quicker.
const OPEN_S := 1.6
const CLOSE_S := 0.8
const LOOK_EVERY := 0.2

@export var forest_path: NodePath = ^"../Forest"
@export var world_path: NodePath = ^"../Sky/WorldEnvironment"
@export var sky_path: NodePath = ^"../Sky"

var _forest: Forest
var _env: Environment
var _sky: DayNightCycle
var _base: float = 1.0
var _shade: float = 0.0
var _goal: float = 0.0
var _wait: float = 0.0


func _ready() -> void:
	_forest = get_node_or_null(forest_path) as Forest
	_sky = get_node_or_null(sky_path) as DayNightCycle
	var world: WorldEnvironment = get_node_or_null(world_path) as WorldEnvironment
	if world != null:
		_env = world.environment
	if _env == null or _forest == null:
		set_process(false)
		return
	_base = _env.tonemap_exposure


func _exit_tree() -> void:
	# The Environment is a shared resource: the next level must not start from this one's shade.
	if _env != null:
		_env.tonemap_exposure = _base


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			_goal = shade_of(_forest.near_trees(cam.global_position, REACH).size())
	if is_equal_approx(_shade, _goal):
		_shade = _goal
	else:
		_shade = lerpf(_shade, _goal, 1.0 - exp(-delta / (OPEN_S if _goal > _shade else CLOSE_S)))
	var day: float = 1.0 if _sky == null else DayNightCycle.daylight_at((_sky.hour() - 6.0) * 15.0)
	var to: float = _base * lift(_shade, day)
	if absf(_env.tonemap_exposure - to) > 0.002:
		_env.tonemap_exposure = to


## 0 in the open, 1 under a closed canopy.
static func shade_of(trunks: int) -> float:
	return smoothstep(FEW, MANY, float(trunks))


static func lift(shade: float, day: float) -> float:
	return 1.0 + LIFT * clampf(shade, 0.0, 1.0) * clampf(day, 0.0, 1.0)
