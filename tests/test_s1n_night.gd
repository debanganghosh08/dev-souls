extends "res://tests/test_case.gd"
## S1-N: a night you can navigate, and a day that did not move to pay for it.
##
## The owner said twice that night was "very hard to see and completely dark". It measured as that: the
## fill light at midnight was 1/126 of noon's, so everything the moon did not strike was black. Night now
## has its own fill colour (`ambient_color`) and a brighter moon (`moon_energy`), both per keyframe in
## data/daynight.json. This file holds the two halves of that promise apart:
##  - tests/fixtures/daynight_before_s1n.json is the palette file as it was before the change, frozen.
##    From 06:00 to 18:00 the live Vale must sample identically to it, key for key, and the two areas
##    S1-N did not touch must do so round the clock.
##  - at night the live Vale must be measurably lit, and still measurably night.
## Light is compared in linear luminance (colour converted from sRGB, times its energy), because that is
## what the renderer adds up; the hex values in the file are not proportional to anything.
## Seen to fail: docs/reports/S1-N.md quotes both negative controls.

const BEFORE := "res://tests/fixtures/daynight_before_s1n.json"
const SKY := "res://scenes/environment/sky.tscn"
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const MOON_COLOUR := Color(0.62, 0.7, 0.86)
const NIGHT_HOURS: Array[float] = [20.0, 22.0, 0.0, 3.0, 4.5]
## The least fill a night hour may have, as linear luminance. The old midnight was 0.0019.
const NIGHT_FILL_FLOOR := 0.03
const STEP := 0.25

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _lum(c: Color) -> float:
	var l: Color = c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _fill(s: Dictionary) -> float:
	return _lum(s["ambient_color"]) * float(s["ambient_energy"])


func _moon(s: Dictionary) -> float:
	return DayNightCycle.moon_light_energy(s) * _lum(MOON_COLOUR)


## How many keys differ between two samples; `first` gets the name of one of them.
func _differences(a: Dictionary, b: Dictionary, first: Array[String]) -> int:
	var n: int = 0
	for key: String in SkyProfile.COLOR_KEYS:
		if not (a[key] as Color).is_equal_approx(b[key]):
			n += 1
			first.append(key)
	for key: String in SkyProfile.FLOAT_KEYS:
		if not is_equal_approx(float(a[key]), float(b[key])):
			n += 1
			first.append(key)
	return n


## The day palette itself was replaced on 24 Dec 2026 (the owner: "our graphics are too bad"), so "exactly
## what it was" is retired. What must hold instead: a strong key over a cooler fill, and air you can see through.
func test_the_vale_by_day_has_a_strong_key_a_cooler_fill_and_clear_air() -> void:
	var live: SkyProfile = DayNightCycle.load_profiles(DayNightCycle.DATA_PATH)[&"vale"]
	for hour: float in [9.0, 12.0, 15.0]:
		var s: Dictionary = live.sample(hour)
		var key: float = float(s["sun_energy"]) * _lum(s["sun_color"])
		assert_true(key > 5.0 * _fill(s), "at %05.2f the sun is over five times the fill (%.2f against %.3f)" % [hour, key, _fill(s)])
		assert_true((s["sun_color"] as Color).r > (s["sun_color"] as Color).b, "the sun is warm at %05.2f" % hour)
		assert_true((s["ambient_color"] as Color).b > (s["ambient_color"] as Color).r, "the fill is cool at %05.2f" % hour)
		assert_true(exp(-100.0 * float(s["fog_density"])) > 0.8, "four fifths of the scene survives 100 m of air at %05.2f" % hour)


func test_the_areas_s1n_left_alone_are_untouched_round_the_clock() -> void:
	var live: Dictionary = DayNightCycle.load_profiles(DayNightCycle.DATA_PATH)
	var before: Dictionary = DayNightCycle.load_profiles(BEFORE)
	assert_eq(live.size(), before.size(), "no area was added or dropped")
	# The barrens left this list on 24 Dec 2026: its air has to stay clearer than the Vale's new air.
	for id: StringName in [&"wood"]:
		var differing: int = 0
		var hour: float = 0.0
		while hour < 24.0:
			var names: Array[String] = []
			differing += _differences((live[id] as SkyProfile).sample(hour), (before[id] as SkyProfile).sample(hour), names)
			hour += STEP
		assert_eq(differing, 0, "%s samples identically at all 96 quarter hours" % id)


func test_the_vale_night_has_fill_light_and_a_moon_that_reaches_the_ground() -> void:
	var live: SkyProfile = DayNightCycle.load_profiles(DayNightCycle.DATA_PATH)[&"vale"]
	var before: SkyProfile = DayNightCycle.load_profiles(BEFORE)[&"vale"]
	for hour: float in NIGHT_HOURS:
		var now: Dictionary = live.sample(hour)
		var then: Dictionary = before.sample(hour)
		assert_true(_fill(now) >= NIGHT_FILL_FLOOR, "fill at %05.2f is %.4f, at least %.2f" % [hour, _fill(now), NIGHT_FILL_FLOOR])
		assert_true(_fill(now) >= 10.0 * _fill(then), "fill at %05.2f is at least ten times the old %.4f (now %.4f)"
				% [hour, _fill(then), _fill(now)])
		assert_true(_moon(now) >= 2.0 * _moon(then), "the moon at %05.2f is at least twice the old %.4f (now %.4f)"
				% [hour, _moon(then), _moon(now)])
	var midnight: Dictionary = live.sample(0.0)
	print("NIGHT midnight fill=%.4f (was %.4f) moon=%.4f (was %.4f) noon fill=%.4f" % [_fill(midnight),
			_fill(before.sample(0.0)), _moon(midnight), _moon(before.sample(0.0)), _fill(live.sample(12.0))])


func test_the_vale_night_is_still_night() -> void:
	# The owner asked not to be blind; he did not ask for daylight. Three ceilings, each of which a
	# well-meant "just make it brighter" would break.
	var live: SkyProfile = DayNightCycle.load_profiles(DayNightCycle.DATA_PATH)[&"vale"]
	var noon: Dictionary = live.sample(12.0)
	var noon_ground: float = _fill(noon) + float(noon["sun_energy"]) * _lum(noon["sun_color"])
	var sunset_fill: float = _fill(live.sample(18.0))
	for hour: float in NIGHT_HOURS:
		var s: Dictionary = live.sample(hour)
		assert_true(_fill(s) < sunset_fill, "fill at %05.2f (%.4f) stays under the 18:00 sunset's (%.4f): shadow never gets lighter after dark"
				% [hour, _fill(s), sunset_fill])
		assert_true(_fill(s) < 0.3 * _fill(noon), "fill at %05.2f (%.4f) is under 30%% of noon's (%.4f)" % [hour, _fill(s), _fill(noon)])
		assert_true(_fill(s) + _moon(s) < 0.2 * noon_ground, "open ground at %05.2f gets %.4f at most, under a fifth of noon's %.4f"
				% [hour, _fill(s) + _moon(s), noon_ground])
		assert_true(_lum(s["sky_top"]) < 0.01, "the sky overhead at %05.2f is still black (%.4f)" % [hour, _lum(s["sky_top"])])
	var last: float = sunset_fill
	for hour: float in [18.75, 20.0, 22.0, 0.0]:
		var fill: float = _fill(live.sample(hour))
		assert_true(fill <= last + 0.0001, "fill only falls from sunset to midnight (%.4f at %05.2f after %.4f)" % [fill, hour, last])
		last = fill


func test_a_keyframe_without_an_ambient_colour_keeps_its_horizon() -> void:
	var p: SkyProfile = SkyProfile.new()
	p.add_keyframe(12.0, {"sky_horizon": "#808890"})
	p.add_keyframe(0.0, {"sky_horizon": "#101010", "ambient_color": "#405060", "moon_energy": 0.4})
	var noon: Dictionary = p.sample(12.0)
	var midnight: Dictionary = p.sample(0.0)
	assert_true((noon["ambient_color"] as Color).is_equal_approx(Color.html("#808890")), "no ambient_color means the keyframe's own sky_horizon")
	assert_true((midnight["ambient_color"] as Color).is_equal_approx(Color.html("#405060")), "a named ambient_color is used as written")
	assert_false((midnight["ambient_color"] as Color).is_equal_approx(midnight["sky_horizon"]), "and it is not the horizon")
	assert_true(is_equal_approx(float(noon["moon_energy"]), 0.12), "no moon_energy means the old 0.12")
	assert_true(is_equal_approx(float(midnight["moon_energy"]), 0.4), "a named moon_energy is used as written")


func test_the_cycle_paints_the_fill_and_the_moon_from_the_profile() -> void:
	var sky: DayNightCycle = (load(SKY) as PackedScene).instantiate() as DayNightCycle
	var game: Node = (load(GAME_SCRIPT) as GDScript).new()
	_nodes.append_array([sky, game])
	game.state = game.State.PLAYING
	sky._inject(game)
	sky._ready()
	var env: Environment = (sky.get_node(sky.environment_path) as WorldEnvironment).environment
	var moon: DirectionalLight3D = sky.get_node(sky.moon_path) as DirectionalLight3D
	game.advance_time(24.0 - game.time_of_day)
	var midnight: Dictionary = sky.current()
	assert_true(env.ambient_light_color.is_equal_approx(midnight["ambient_color"]), "at midnight the Environment's ambient is the profile's ambient_color")
	assert_false(env.ambient_light_color.is_equal_approx(midnight["sky_horizon"]), "which is no longer the near-black horizon")
	assert_true(is_equal_approx(moon.light_energy, float(midnight["moon_energy"]) * float(midnight["star_alpha"])),
			"the moon's energy is the profile's moon_energy times star_alpha (%.3f)" % moon.light_energy)
	assert_true(moon.light_energy >= 0.3, "and at midnight that is a moon that lights the ground (%.3f, was 0.12)" % moon.light_energy)
	sky.moon_energy_scale = 0.5
	sky._apply(0.0)
	assert_true(is_equal_approx(moon.light_energy, 0.5 * float(midnight["moon_energy"]) * float(midnight["star_alpha"])),
			"moon_energy_scale multiplies it")
	sky.moon_energy_scale = 1.0
	game.advance_time(12.0)
	var noon: Dictionary = sky.current()
	assert_true(env.ambient_light_color.is_equal_approx(noon["ambient_color"]), "at noon the ambient is the profile's fill colour")
	assert_true(env.ambient_light_sky_contribution > 0.3, "and by day the sky adds its share (%.2f)" % env.ambient_light_sky_contribution)
	assert_true(is_equal_approx(env.ambient_light_energy, float(noon["ambient_energy"])), "at noon's energy")
	assert_true(is_equal_approx(moon.light_energy, 0.0) and not moon.visible, "and the moon is off")
