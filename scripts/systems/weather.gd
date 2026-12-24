class_name Weather
extends Node3D
## The weather of an area (W-WEATHER). Steps a WeatherModel (data/weather.json), leans it by the island the
## player stands on, and hands the result on: the sky's share to DayNightCycle as WeatherMods (that node stays
## the only writer of lights, sky and Environment), `wetness` and `weather_wind` to the shaders as global
## uniforms, the grass's sway through Grass.apply_wind(), and rain, snow, ash and lightning to WeatherFx.
## Nothing here is saved: every load begins clear and dry. Headless it never drifts (tests, probes), and it
## only drifts while Game is PLAYING, as the clock does; force() is for pictures and tests.

const AREA_PATH := "res://data/areas/%s.json"
const WETNESS := &"wetness"
const WIND := &"weather_wind"
const FLASH := &"flash"
## A change of the sky smaller than this is not worth a repaint; neither is one sooner than REPAINT_SEC.
const REPAINT_STEP := 0.004
const REPAINT_SEC := 0.1
const PLACE_SEC := 0.25
const GLOBAL_STEP := 0.004
const WIND_STEP := 0.02
const Vault := preload("res://scripts/systems/structures/vault.gd")
## Under the ground: the fill there is at the hour, and the seconds the eye takes to get used to it.
const DEEP_FILL := 0.34
const DEEP_SEC := 1.2

@export var area: String = "vale"
@export var sky_path: NodePath = ^"../Sky"
@export var grass_path: NodePath = ^"../Grass"
@export var terrain_path: NodePath = ^"../Terrain"
## 0 takes a new seed every run. Tests name one.
@export var seed_value: int = 0
## Headless nothing drifts unless this is set: the suite and the probes always see a clear sky.
@export var drift_when_headless: bool = false

var model: WeatherModel
var mods := WeatherMods.new()
var fx: WeatherFx
## What falls here and now, 0..1 each, after the island had its say.
var rain: float = 0.0
var snow: float = 0.0
var ash: float = 0.0
var wind: float = 1.0
## The ground's wetness as the shaders are told it.
var wet: float = 0.0

var _data: Dictionary = {}
var _islands: Array[Dictionary] = []
var _sky: DayNightCycle
var _grass: Node
var _terrain: Node
var _game: Node
var _player: Node3D
var _painted := WeatherMods.new()
var _handed: bool = false
var _auto: bool = true
var _headless: bool = false
var _calm: float = 0.28
var _fog_lean: float = 1.0
var _dim_lean: float = 1.0
var _cloud_lean: float = 0.0
var _grey_lean: float = 0.0
var _since_paint: float = 1.0
var _since_place: float = 1.0
var _dry: float = 0.0
var _snow_base: float = 0.0
var _snow_rain: float = 0.0
var _ash: float = 0.0
var _rain_share: float = 1.0
## 0 in the open, 1 under the ground: a vault is lit by its own fires, not by the noon above it.
var _deep: float = 0.0
var _grass_wind: float = -1.0
var _sent_wet: float = 0.0
var _sent_wind: float = 1.0
var _sent_flash: float = 0.0
var _env: Environment
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D


func _ready() -> void:
	_data = WeatherModel.read()
	model = WeatherModel.from_dict(_data, seed_value if seed_value != 0 else int(Time.get_ticks_usec()) ^ 0x5eed)
	_headless = DisplayServer.get_name() == "headless"
	_islands = read_islands(_data, _read_json(AREA_PATH % area))
	if not is_inside_tree():
		return
	_game = get_node_or_null(^"/root/Game")
	_sky = get_node_or_null(sky_path) as DayNightCycle
	_grass = get_node_or_null(grass_path)
	_terrain = get_node_or_null(terrain_path)
	if _sky != null:
		var world: WorldEnvironment = _sky.get_node_or_null(_sky.environment_path) as WorldEnvironment
		_env = world.environment if world != null else null
		_sun = _sky.get_node_or_null(_sky.sun_path) as DirectionalLight3D
		_moon = _sky.get_node_or_null(_sky.moon_path) as DirectionalLight3D
	_send_globals(true)


func _exit_tree() -> void:
	# The globals outlive the level: the title screen and the next area begin dry and still.
	wet = 0.0
	wind = 1.0
	_send_globals(true)
	if _handed and _sky != null and is_instance_valid(_sky):
		_sky.set_weather(null)


## Goes to a state now (pictures, tests). It holds until force() or release() is called again.
func force(id: String, instant: bool = true) -> void:
	_auto = false
	model.force(id, instant)
	_since_paint = REPAINT_SEC
	_since_place = PLACE_SEC


func release() -> void:
	_auto = true


func _process(delta: float) -> void:
	step(delta, _game.time_of_day if _game != null else 12.0, _where())


## One frame of weather for somebody standing at `at`. _process calls it; tests call it by hand.
func step(delta: float, hour: float, at: Vector3) -> void:
	# A menu, a pause or a death holds the sky as it is, the way they hold the clock.
	model.drift = _auto and (drift_when_headless or not _headless) and (_game == null or _game.state == _game.State.PLAYING)
	model.advance(delta, hour)
	_since_place += delta
	if _since_place >= PLACE_SEC:
		_since_place = 0.0
		_lean_by_place(at)
	_deep = move_toward(_deep, 1.0 if _under(at) else 0.0, delta / DEEP_SEC)
	_blend()
	_since_paint += delta
	if _sky != null and _since_paint >= REPAINT_SEC and mods.distance_to(_painted) > REPAINT_STEP:
		_since_paint = 0.0
		_painted.copy_from(mods)
		var plain: bool = mods.is_identity()
		if not plain and not _handed:
			_handed = true
			_sky.set_weather(mods)
		elif plain and _handed:
			_handed = false
			_sky.set_weather(null)
		else:
			_sky.repaint()
	_send_globals(false)
	_blow()
	_fall(delta, at)


func _where() -> Vector3:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		return camera.global_position
	return _player.global_position if _player != null else global_position


## The island rows of the weather file, each with the circle of the biome it is named after.
static func read_islands(data: Dictionary, area_data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rows: Dictionary = data.get("islands", {})
	for biome: Dictionary in (area_data.get("material", {}) as Dictionary).get("biomes", []):
		var id: String = str(biome.get("name", ""))
		if not rows.has(id):
			continue
		var row: Dictionary = (rows[id] as Dictionary).duplicate()
		var centre: Array = biome.get("centre", [0.0, 0.0])
		row["name"] = id
		row["centre"] = Vector2(float(centre[0]), float(centre[1]))
		row["radius"] = float(biome.get("radius", 100.0))
		row["feather"] = maxf(float(biome.get("feather", 25.0)), 1.0)
		out.append(row)
	return out


## 0..1: how much of an island's weather holds at `at`. Whole inside its circle, gone a feather outside it.
static func island_share(island: Dictionary, at: Vector3) -> float:
	var away: float = (island["centre"] as Vector2).distance_to(Vector2(at.x, at.z))
	return 1.0 - smoothstep(float(island["radius"]), float(island["radius"]) + float(island["feather"]) * 2.0, away)


func _lean_by_place(at: Vector3) -> void:
	_fog_lean = 1.0
	_dim_lean = 1.0
	_cloud_lean = 0.0
	_grey_lean = 0.0
	_dry = 0.0
	_snow_base = 0.0
	_snow_rain = 0.0
	_ash = 0.0
	_rain_share = 1.0
	for island: Dictionary in _islands:
		var share: float = island_share(island, at)
		if share <= 0.0:
			continue
		_fog_lean *= lerpf(1.0, float(island.get("fog", 1.0)), share)
		_dim_lean *= lerpf(1.0, float(island.get("dim", 1.0)), share)
		_cloud_lean = maxf(_cloud_lean, share * float(island.get("cloud", 0.0)))
		_grey_lean = maxf(_grey_lean, share * float(island.get("grey", 0.0)))
		_dry = maxf(_dry, share * (1.0 - float(island.get("wet", 1.0))))
		_snow_base = maxf(_snow_base, share * float(island.get("snow", 0.0)))
		_ash = maxf(_ash, share * float(island.get("ash", 0.0)))
		var turns: String = str(island.get("rain_as", "rain"))
		if turns != "rain":
			_rain_share = minf(_rain_share, 1.0 - share)
			if turns == "snow":
				_snow_rain = maxf(_snow_rain, share)


func _blend() -> void:
	mods.cloud = maxf(model.value("cloud"), _cloud_lean)
	mods.cloud_dim = model.value("cloud_dim")
	mods.sun = model.value("sun")
	mods.moon = model.value("moon")
	mods.ambient = model.value("ambient")
	if _deep > 0.0 and _env != null:
		# What the hour gives before any weather, so that a vault is as dark at noon as at midnight.
		var open_fill: float = _env.ambient_light_energy / maxf(_painted.ambient if _handed else 1.0, 0.01)
		mods.ambient = lerpf(mods.ambient, minf(1.0, DEEP_FILL / maxf(open_fill, 0.01)), _deep)
	mods.fog = model.value("fog") * _fog_lean
	mods.grey = maxf(model.value("grey"), _grey_lean)
	mods.dim = model.value("dim") * _dim_lean
	var falling: float = model.value("rain")
	rain = falling * _rain_share
	snow = clampf(_snow_base + falling * _snow_rain * (1.0 - _snow_base), 0.0, 1.0)
	ash = _ash
	wind = model.value("wind")
	wet = model.wetness * (1.0 - _dry)


func _send_globals(always: bool) -> void:
	if always or absf(wet - _sent_wet) > GLOBAL_STEP or (wet == 0.0) != (_sent_wet == 0.0):
		_sent_wet = wet
		RenderingServer.global_shader_parameter_set(WETNESS, wet)
	if always or absf(wind - _sent_wind) > WIND_STEP:
		_sent_wind = wind
		RenderingServer.global_shader_parameter_set(WIND, wind)


func _blow() -> void:
	if _grass == null or absf(wind - _grass_wind) <= WIND_STEP:
		return
	if _grass_wind < 0.0:
		_calm = float(_grass.get(&"wind_strength"))
	_grass_wind = wind
	# Strength only: the speed and the direction are phases in the shader, and easing a phase makes the
	# whole meadow jump.
	_grass.set(&"wind_strength", _calm * (0.6 + 0.4 * wind))
	_grass.call(&"apply_wind")


func _under(at: Vector3) -> bool:
	return Vault.holds(at) or _terrain != null and at.y < float(_terrain.call(&"height_at", at.x, at.z)) - 2.5


func _fall(delta: float, at: Vector3) -> void:
	var flash: float = model.flash
	if fx == null:
		if rain <= 0.001 and snow <= 0.001 and ash <= 0.001 and flash <= 0.0:
			return
		fx = WeatherFx.new()
		fx.name = "Fx"
		fx.build(_data.get("lightning", {}))
		add_child(fx)
	var under: bool = _under(at)
	fx.blow(delta, at, 0.0 if under else rain, 0.0 if under else snow, 0.0 if under else ash, wind, light_now(), flash)
	if absf(flash - _sent_flash) > 0.001 and _env != null and _env.sky != null:
		_sent_flash = flash
		var sky_mat: ShaderMaterial = _env.sky.sky_material as ShaderMaterial
		if sky_mat != null:
			sky_mat.set_shader_parameter(FLASH, flash * float((_data.get("lightning", {}) as Dictionary).get("sky", 0.5)))


## The colour of the light that falls on a drop or a wisp of fog right now: read from what DayNightCycle
## wrote, never written. Unshaded particles are tinted by it, or rain would glow at midnight.
func light_now() -> Color:
	if _env == null:
		return Color(0.5, 0.5, 0.5)
	var out: Color = _env.ambient_light_color * _env.ambient_light_energy
	if _sun != null and _sun.visible:
		out += _sun.light_color * _sun.light_energy * 0.35
	if _moon != null and _moon.visible:
		out += _moon.light_color * _moon.light_energy * 0.5
	out.a = 1.0
	return out


static func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
