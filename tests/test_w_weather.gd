extends "res://tests/test_case.gd"
## W-WEATHER. The model is walked by hand (it is pure and seeded); the sky's share is checked on a real
## sky.tscn with a Game injected, the way tests/test_daynight.gd does; the node is stepped outside the tree.

const SKY := "res://scenes/environment/sky.tscn"
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const AREA := "res://data/areas/vale.json"

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _model(seed_value: int = 7) -> WeatherModel:
	return WeatherModel.from_dict(WeatherModel.read(), seed_value)


func _sky() -> DayNightCycle:
	var sky: DayNightCycle = (load(SKY) as PackedScene).instantiate() as DayNightCycle
	var game: Node = (load(GAME_SCRIPT) as GDScript).new()
	game.state = game.State.PLAYING
	_nodes.append(sky)
	_nodes.append(game)
	sky._inject(game)
	sky._ready()
	return sky


func _weather() -> Weather:
	var weather := Weather.new()
	weather.seed_value = 11
	_nodes.append(weather)
	weather._ready()
	return weather


func _walk(model: WeatherModel, seconds: float, dt: float, hour: float = 14.0) -> void:
	for i: int in ceili(seconds / dt):
		model.advance(dt, hour)


# --- data

func test_every_state_is_whole() -> void:
	var data: Dictionary = WeatherModel.read()
	var states: Dictionary = data.get("states", {})
	for id: String in ["clear", "overcast", "mist", "rain", "storm"]:
		assert_true(states.has(id), "there is a state '%s'" % id)
	assert_true(states.has(str(data.get("start", ""))), "the first state exists")
	for id: String in states:
		var row: Dictionary = states[id]
		for key: String in row:
			assert_true(WeatherModel.DEFAULTS.has(key) or key in ["seconds", "next", "hours"], "%s.%s is a known key" % [id, key])
		var span: Array = row.get("seconds", [])
		assert_true(span.size() == 2 and float(span[0]) >= 60.0 and float(span[1]) >= float(span[0]), "%s holds for minutes" % id)
		var next: Dictionary = row.get("next", {})
		assert_true(not next.is_empty(), "%s leads somewhere" % id)
		for to: String in next:
			assert_true(states.has(to), "%s -> %s exists" % [id, to])
	assert_true(not (states["clear"] as Dictionary).has("cloud"), "clear names nothing: it is the hour's own sky")


# --- the model

func test_the_same_seed_is_the_same_weather() -> void:
	var a: WeatherModel = _model(42)
	var b: WeatherModel = _model(42)
	var c: WeatherModel = _model(43)
	var same: bool = true
	var differs: bool = false
	var trail: Array[String] = []
	for i: int in 7200:
		var hour: float = fposmod(8.0 + float(i) * 0.5 / 50.0, 24.0)
		a.advance(0.5, hour)
		b.advance(0.5, hour)
		c.advance(0.5, hour)
		same = same and a.state == b.state and a.value("fog") == b.value("fog") and a.wetness == b.wetness and a.flashes == b.flashes
		differs = differs or a.state != c.state
		if trail.is_empty() or trail[-1] != a.state:
			trail.append(a.state)
	assert_true(same, "two models with one seed never part in an hour of play")
	assert_true(differs, "another seed is other weather")
	assert_true(trail.size() >= 5, "it drifts: %d states in an hour (%s)" % [trail.size(), ", ".join(trail)])
	assert_eq(trail[0], "clear", "every load begins clear")


func test_it_comes_round_to_everything_and_mist_keeps_to_the_morning() -> void:
	var model: WeatherModel = _model(5)
	var seen: Dictionary = {}
	var mist_out_of_hours: int = 0
	var shortest: float = INF
	var held: float = 0.0
	var was: String = model.state
	for i: int in 172800:
		var hour: float = fposmod(8.0 + float(i) / 50.0, 24.0)
		model.advance(1.0, hour)
		seen[model.state] = true
		if model.state == "mist" and (hour < 4.5 or hour > 9.55):
			mist_out_of_hours += 1
		held += 1.0
		if model.state != was:
			if was != "mist":
				shortest = minf(shortest, held)
			held = 0.0
			was = model.state
	for id: String in ["clear", "overcast", "mist", "rain", "storm"]:
		assert_true(seen.has(id), "two days of play saw '%s'" % id)
	assert_eq(mist_out_of_hours, 0, "mist never stands outside the morning")
	assert_true(shortest >= 100.0, "nothing but a burnt-off mist changes in under minutes (shortest %.0f s)" % shortest)


func test_a_change_is_eased_never_a_jump() -> void:
	var model: WeatherModel = _model()
	model.drift = false
	model.force("storm")
	assert_eq(model.value("fog"), 1.0, "nothing has moved in the frame it is called")
	var biggest: float = 0.0
	var before: float = model.value("fog")
	var falls: bool = true
	for i: int in 60 * 70:
		model.advance(1.0 / 60.0, 14.0)
		biggest = maxf(biggest, absf(model.value("fog") - before))
		falls = falls and model.value("fog") >= before
		before = model.value("fog")
	assert_true(biggest < 0.004, "the fog thickens by a hair a frame (%.5f at most)" % biggest)
	assert_true(falls, "and only ever thickens on the way to a storm")
	assert_eq(model.value("fog"), model.target("fog"), "and has arrived after the easing time")
	assert_true(model.value("rain") == 1.0 and model.value("sun") < 0.1, "a storm is all rain and no sun")


func test_the_ground_soaks_in_rain_and_dries_slowly_after() -> void:
	var model: WeatherModel = _model()
	model.drift = false
	_walk(model, 120.0, 0.1)
	assert_eq(model.wetness, 0.0, "dry under a clear sky")
	model.force("rain")
	_walk(model, 20.0, 0.1)
	var early: float = model.wetness
	assert_true(early > 0.0 and early < 0.3, "the first drops barely wet it (%.2f)" % early)
	_walk(model, 300.0, 0.1)
	assert_eq(model.wetness, 1.0, "minutes of rain soak it")
	model.force("clear")
	_walk(model, 90.0, 0.1)
	assert_true(model.wetness > 0.6, "it is still wet a minute after the rain eased off (%.2f)" % model.wetness)
	_walk(model, 600.0, 0.1)
	assert_eq(model.wetness, 0.0, "and dry ten minutes on")


func test_lightning_is_rare_and_only_in_a_storm() -> void:
	var model: WeatherModel = _model(3)
	model.drift = false
	model.force("rain", true)
	_walk(model, 600.0, 1.0 / 30.0)
	assert_eq(model.flashes, 0, "rain alone never flashes")
	model.force("storm", true)
	var starts: Array[float] = []
	var count: int = model.flashes
	var peak: float = 0.0
	var lit: float = 0.0
	for i: int in 30 * 1200:
		model.advance(1.0 / 30.0, 2.0)
		peak = maxf(peak, model.flash)
		lit += (1.0 / 30.0) if model.flash > 0.0 else 0.0
		if model.flashes != count:
			count = model.flashes
			starts.append(float(i) / 30.0)
	assert_true(starts.size() >= 20 and starts.size() <= 110, "twenty minutes of storm flash now and then (%d times)" % starts.size())
	var closest: float = INF
	for i: int in range(1, starts.size()):
		closest = minf(closest, starts[i] - starts[i - 1])
	assert_true(closest >= 8.0, "never two flashes within eight seconds (closest %.1f s)" % closest)
	assert_true(peak > 0.8 and peak <= 1.0, "a flash is a flash (%.2f)" % peak)
	assert_true(lit / 1200.0 < 0.08, "and the sky is dark between them (lit %.1f%% of the time)" % (lit / 12.0))
	var rising: bool = true
	var turned: int = 0
	var last: float = 0.0
	for i: int in 200:
		var now: float = WeatherModel.flash_shape(float(i) * 0.005, 0.07, 0.6)
		if rising and now < last:
			rising = false
			turned += 1
		elif not rising and now > last:
			turned += 1
		last = now
	assert_eq(turned, 1, "one flash rises once and falls once: no strobe")


# --- the sky's share

func test_weather_that_says_nothing_changes_nothing() -> void:
	var mods := WeatherMods.new()
	assert_true(mods.is_identity(), "new mods are the hour's own sky")
	var profiles: Dictionary = DayNightCycle.load_profiles(DayNightCycle.DATA_PATH)
	var profile: SkyProfile = profiles[&"vale"]
	var same: bool = true
	for step: int in 48:
		var sample: Dictionary = profile.sample(float(step) * 0.5)
		var over: Dictionary = mods.over(sample)
		for key: String in sample:
			same = same and sample[key] == over[key]
	assert_true(same, "every key of every half hour comes back exactly as it went in")


func test_a_storm_is_relative_to_the_hour() -> void:
	var mods := WeatherMods.new()
	mods.cloud = 1.0
	mods.cloud_dim = 0.4
	mods.sun = 0.06
	mods.fog = 2.9
	mods.grey = 0.9
	mods.dim = 0.52
	var profile: SkyProfile = DayNightCycle.load_profiles(DayNightCycle.DATA_PATH)[&"vale"]
	for hour: float in [0.0, 6.5, 12.0, 19.0]:
		var sample: Dictionary = profile.sample(hour)
		var over: Dictionary = mods.over(sample).duplicate()
		assert_eq(over["cloud_cover"], 1.0, "%.1f h: the sky is closed" % hour)
		assert_true(float(over["fog_density"]) > float(sample["fog_density"]) * 2.5, "%.1f h: thicker air" % hour)
		assert_true(float(over["sun_energy"]) <= float(sample["sun_energy"]) * 0.07, "%.1f h: hardly a sun" % hour)
		assert_true((over["fog_color"] as Color).get_luminance() <= (sample["fog_color"] as Color).get_luminance() * 0.56,
				"%.1f h: the fog is darker than the hour's own, never a pale glow" % hour)
		assert_true((over["sky_top"] as Color).get_luminance() <= maxf((sample["sky_top"] as Color).get_luminance(), (sample["sky_horizon"] as Color).get_luminance()) * 0.56,
				"%.1f h: so is the sky" % hour)
		var fog: Color = over["fog_color"]
		assert_true(maxf(fog.r, maxf(fog.g, fog.b)) - minf(fog.r, minf(fog.g, fog.b)) <= 0.03, "%.1f h: and grey" % hour)


func test_the_cycle_stays_the_only_painter() -> void:
	var sky: DayNightCycle = _sky()
	var env: Environment = (sky.get_node(sky.environment_path) as WorldEnvironment).environment
	var sun: DirectionalLight3D = sky.get_node(sky.sun_path) as DirectionalLight3D
	var sky_mat: ShaderMaterial = env.sky.sky_material as ShaderMaterial
	sky._apply(12.0)
	var fog: float = env.fog_density
	var fog_colour: Color = env.fog_light_color
	var energy: float = sun.light_energy
	var cover: float = sky_mat.get_shader_parameter(&"cloud_cover")
	var raw: Dictionary = sky.current().duplicate()
	var mods := WeatherMods.new()
	sky.set_weather(mods)
	assert_true(env.fog_density == fog and sun.light_energy == energy and env.fog_light_color == fog_colour, "weather that says nothing leaves noon exactly as it was")
	mods.fog = 2.0
	mods.sun = 0.25
	mods.cloud = 1.0
	sky.repaint()
	assert_true(is_equal_approx(env.fog_density, fog * 2.0), "the fog is the hour's, doubled (%.5f -> %.5f)" % [fog, env.fog_density])
	assert_true(is_equal_approx(env.volumetric_fog_density, fog * 2.0 * sky.volumetric_fog_ratio), "both fog layers still move as one")
	assert_true(is_equal_approx(sun.light_energy, energy * 0.25), "the sun is the hour's, quartered")
	assert_eq(float(sky_mat.get_shader_parameter(&"cloud_cover")), 1.0, "the sky closes")
	assert_true(sky.current()["fog_density"] == raw["fog_density"] and sky.current()["sun_energy"] == raw["sun_energy"], "current() is still the profile's own sample")
	sky._apply(18.5)
	var dusk: Dictionary = sky.current()
	assert_true(is_equal_approx(env.fog_density, float(dusk["fog_density"]) * 2.0), "the clock repaints with the weather in it, not over it")
	sky._apply(12.0)
	sky.set_weather(null)
	assert_true(env.fog_density == fog and sun.light_energy == energy and float(sky_mat.get_shader_parameter(&"cloud_cover")) == cover, "and clear again is noon again, to the bit")


# --- the node

func test_headless_the_sky_stays_clear() -> void:
	var weather: Weather = _weather()
	for i: int in 7200:
		weather.step(0.5, fposmod(8.0 + float(i) * 0.01, 24.0), Vector3(40.0, 0.0, 90.0))
	assert_eq(weather.model.state, "clear", "an hour of headless frames changed nothing")
	assert_eq(weather.model.changes, 0, "not once")
	assert_true(weather.mods.is_identity(), "the sky's share is nothing")
	assert_true(weather.wet == 0.0 and weather.rain == 0.0 and weather.snow == 0.0 and weather.ash == 0.0, "dry, nothing falls on the mainland")
	assert_null(weather.fx, "and no particle was ever made")


func test_it_drifts_when_it_may() -> void:
	var weather: Weather = _weather()
	weather.drift_when_headless = true
	for i: int in 3600:
		weather.step(1.0, 14.0, Vector3(40.0, 0.0, 90.0))
	assert_true(weather.model.changes >= 3, "an hour of play is several weathers (%d)" % weather.model.changes)


func test_each_island_has_its_own_weather() -> void:
	var area: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AREA))
	var islands: Array[Dictionary] = Weather.read_islands(WeatherModel.read(), area)
	var at: Dictionary = {}
	for island: Dictionary in islands:
		at[island["name"]] = Vector3((island["centre"] as Vector2).x, 0.0, (island["centre"] as Vector2).y)
		assert_eq(Weather.island_share(island, at[island["name"]]), 1.0, "%s: whole at its centre" % island["name"])
		assert_eq(Weather.island_share(island, at[island["name"]] + Vector3(float(island["radius"]) + 120.0, 0.0, 0.0)), 0.0, "%s: gone out at sea" % island["name"])
	for id: String in ["cinder", "hoar", "sallow"]:
		assert_true(at.has(id), "the %s is in data/areas/vale.json and in data/weather.json" % id)
	var weather: Weather = _weather()
	weather.step(0.3, 12.0, at["hoar"])
	assert_true(weather.snow > 0.2 and weather.rain == 0.0, "it snows on the Hoar under a clear sky (%.2f)" % weather.snow)
	var light_snow: float = weather.snow
	weather.step(0.3, 12.0, at["cinder"])
	assert_true(weather.ash > 0.5 and weather.snow == 0.0, "ash falls on the Cinder (%.2f)" % weather.ash)
	assert_true(weather.mods.fog > 1.2 and weather.mods.dim < 1.0, "under a dimmer, thicker sky")
	weather.step(0.3, 12.0, at["sallow"])
	assert_true(weather.mods.fog >= 2.0 and weather.ash == 0.0, "the Sallow's mist is thicker than the mainland's (x%.1f)" % weather.mods.fog)
	weather.step(0.3, 12.0, Vector3(40.0, 0.0, 90.0))
	assert_true(weather.mods.is_identity(), "and the mainland is itself again")
	weather.force("storm")
	weather.step(0.3, 12.0, Vector3(40.0, 0.0, 90.0))
	assert_true(weather.rain == 1.0 and weather.wet == 1.0 and weather.snow == 0.0, "a storm on the mainland is rain on wet ground")
	assert_true(weather.wind > 2.0, "and wind (x%.1f)" % weather.wind)
	weather.step(0.3, 12.0, at["hoar"])
	assert_true(weather.rain == 0.0 and weather.snow > light_snow and weather.wet == 0.0, "on the Hoar the same storm is heavy snow on dry ground")
	weather.step(0.3, 12.0, at["cinder"])
	assert_true(weather.rain == 0.0 and weather.wet == 0.0 and weather.ash > 0.5, "and on the Cinder only ash")


func test_what_falls_is_built_once_and_stops_when_it_clears() -> void:
	var weather: Weather = _weather()
	weather.force("rain")
	weather.step(0.1, 1.0, Vector3(40.0, 2.0, 90.0))
	var fx: WeatherFx = weather.fx
	assert_not_null(fx, "the first drop builds the emitters")
	weather.step(0.1, 1.0, Vector3(40.0, 2.0, 90.0))
	assert_true(fx.rain.emitting and fx.splash.emitting, "rain and its splashes fall")
	assert_true(fx.rain.amount_ratio > 0.4 and fx.rain.amount_ratio < 0.7, "a shower is not a storm (%.2f of the drops)" % fx.rain.amount_ratio)
	assert_false(fx.snow.emitting or fx.ash.emitting, "nothing else does")
	assert_true(fx.rain.get_node_or_null(fx.rain.sub_emitter) == fx.splash, "a splash is born where a drop ends")
	assert_true(fx.field.size.y >= 30.0, "over a height field of what stands under the sky")
	assert_false(fx.bolt.visible, "no lightning in a shower")
	weather.force("clear")
	weather.step(0.1, 1.0, Vector3(40.0, 2.0, 90.0))
	assert_false(fx.rain.emitting or fx.rain.visible or fx.splash.visible, "a clear sky stops and hides them")
	assert_true(weather.fx == fx, "and the same emitters wait for the next rain")


func test_the_weather_is_never_saved() -> void:
	var first: Weather = _weather()
	first.force("storm")
	first.step(1.0, 12.0, Vector3.ZERO)
	assert_true(first.wet > 0.9, "a storm is on")
	var again: Weather = _weather()
	again.step(1.0, 12.0, Vector3.ZERO)
	assert_true(again.model.state == "clear" and again.wet == 0.0 and again.mods.is_identity(), "a new level begins clear and dry whatever the last one was")
	var save_source: String = FileAccess.get_file_as_string("res://scripts/autoloads/save_game.gd")
	assert_false(save_source.to_lower().contains("weather"), "and the save file has no word of it")


func test_noon_does_not_reach_a_vault_under_the_ground() -> void:
	var weather: Weather = _weather()
	var ground := GDScript.new()
	ground.source_code = "extends Node\nfunc height_at(_x: float, _z: float) -> float:\n\treturn 0.0\n"
	ground.reload()
	var terrain: Node = ground.new()
	_nodes.append(terrain)
	weather._terrain = terrain
	weather._env = Environment.new()
	weather.force("clear")
	for energy: float in [1.15, 0.6, 0.2]:
		weather._env.ambient_light_energy = energy
		for i: int in 40:
			weather.step(0.05, 12.0, Vector3(0.0, -8.0, 0.0))
		assert_true(energy * weather.mods.ambient < 0.35, "fill underground is low whatever the hour gives (%.2f of %.2f)" % [weather.mods.ambient, energy])
		assert_true(weather.mods.ambient <= 1.0 and weather.mods.ambient > 0.2, "and never more than the hour's, nor none")
	weather._env.ambient_light_energy = 1.15
	for i: int in 40:
		weather.step(0.05, 12.0, Vector3(0.0, 1.7, 0.0))
	assert_true(absf(weather.mods.ambient - weather.model.value("ambient")) < 0.001, "back in the open the day is whole again (%.3f)" % weather.mods.ambient)
