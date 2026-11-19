extends "res://tests/test_case.gd"
## The water verbs (W22-D). Until now any water 0.5 m deep killed the player in 1.6 s -- a Water kill
## volume at 90 damage a second -- and docs/PLAN_W22.md section 3 replaces that with depth bands: walk
## under 0.5 m, wade 0.5-1.4 m (slower, free), swim over 1.4 m (held at the surface, slower, stamina
## drains), and drowning only once a swimmer's stamina is gone. Every rule here is pure (PlayerSwim,
## Water.Body, CameraRig.clamped_pitch, PlayerStepUp.climb_heights) or reached through a bare
## PlayerController's own frame methods, because the runner has no tree and no physics. Each assertion
## names the broken input it would catch. What none of this can check -- how the swim FEELS, whether the
## camera ever dips, whether a swimmer can haul out of the real sea -- is listed in docs/reports/W22-D.md.

const DT := 1.0 / 60.0
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const BAD_PATH := "user://w22_swim_bad.json"

var _player: PlayerController
var _game: Node
var _nodes: Array[Node] = []
var _falls: Array[float] = []
var _landings: Array[float] = []
var _bands: Array[int] = []
var _drownings: Array[bool] = []


func teardown() -> void:
	_cleanup()


# A bare controller: no scene, so no model needed; _inject replaces the Game autoload as test_player.gd does.
func _fresh_controller() -> void:
	_cleanup()
	_falls.clear()
	_landings.clear()
	_bands.clear()
	_drownings.clear()
	_player = PlayerController.new()
	_game = (load(GAME_SCRIPT) as GDScript).new()
	_game.state = _game.State.PLAYING
	_player._inject(_game)
	_player.took_fall_damage.connect(func(drop: float) -> void: _falls.append(drop))
	_player.landed.connect(func(drop: float) -> void: _landings.append(drop))
	_player.water_state_changed.connect(func(band: int) -> void: _bands.append(band))
	_player.drowning_changed.connect(func(on: bool) -> void: _drownings.append(on))


func _cleanup() -> void:
	if _player != null:
		_player.free()
		_player = null
	if _game != null:
		_game.free()
		_game = null
	for n: Node in _nodes:
		n.free()
	_nodes.clear()


func _frames(count: int, depth: float, on_floor: bool) -> void:
	for i: int in count:
		_player._update_water(depth, on_floor, DT, true)


func _health() -> float:
	return _player.get_health().current


func _stamina() -> Stamina:
	return _player.get_stamina()


func _river() -> Dictionary:
	return {"name": "test_river", "half_width": 5.0, "spread": 5.0, "depth": 6.0, "level": -4.0,
			"points": [[0.0, 0.0, -4.0], [100.0, 0.0, -6.0]]}


func _pool() -> Dictionary:
	return {"name": "test_pool", "radius": 10.0, "level": -5.0, "drains_with": "pond_drained",
			"points": [[100.0, 100.0]]}


func _sea() -> Dictionary:
	return {"name": "sea", "kind": "sea", "level": -12.0}


func test_depth_bands_select_the_state_at_their_boundaries() -> void:
	var walk: int = PlayerSwim.Band.WALK
	var wade: int = PlayerSwim.Band.WADE
	var swim: int = PlayerSwim.Band.SWIM
	assert_eq(PlayerSwim.band_for(-INF, true, false), walk, "no water at all is walking (a -INF that read as deep would drown the whole Vale)")
	assert_eq(PlayerSwim.band_for(0.0, true, false), walk, "dry ground is walking")
	assert_eq(PlayerSwim.band_for(0.49, true, false), walk, "ankle-deep (0.49) is still walking (a <= at the wade line would slow every puddle)")
	assert_eq(PlayerSwim.band_for(0.5, true, false), wade, "exactly 0.5 m is wading (the contract's lower bound is inclusive; a < would make it walking)")
	assert_eq(PlayerSwim.band_for(1.0, true, false), wade, "waist-deep is wading")
	assert_eq(PlayerSwim.band_for(1.4, true, false), wade, "exactly 1.4 m is still wading (a >= at the swim line would swim a metre early)")
	assert_eq(PlayerSwim.band_for(1.41, true, false), swim, "over 1.4 m swims")
	assert_eq(PlayerSwim.band_for(6.4, false, false), swim, "the deep sea swims whether or not anything is underfoot")
	# Hysteresis: a swimmer keeps swimming until the floor takes them, so a bob through the line never flickers.
	assert_eq(PlayerSwim.band_for(1.0, false, true), swim, "a swimmer off the floor at 1.0 m is still swimming (without hysteresis a bob would flicker wade/swim)")
	assert_eq(PlayerSwim.band_for(0.3, false, true), swim, "a swimmer hauling up a wall at 0.3 m is still swimming")
	assert_eq(PlayerSwim.band_for(1.0, true, true), wade, "the floor under a swimmer at 1.0 m ends the swim: wading (hysteresis that ignored the floor would never let you wade ashore)")
	assert_eq(PlayerSwim.band_for(-0.2, false, true), walk, "a swimmer lifted clear of the water is walking (or falling), not swimming in air")
	assert_eq(PlayerSwim.band_for(0.49, false, false), walk, "a body falling toward ankle water is not wading yet")


func test_the_band_thresholds_are_the_plan_contract_and_not_tuning() -> void:
	assert_eq(PlayerSwim.WADE_DEPTH, 0.5, "the wade line is 0.5 m (PLAN_W22 section 3)")
	assert_eq(PlayerSwim.SWIM_DEPTH, 1.4, "the swim line is 1.4 m (PLAN_W22 section 3)")
	assert_eq(Water.WADE_DEPTH, PlayerSwim.WADE_DEPTH, "Water and PlayerSwim agree on the wade line (placement filters read Water's)")
	assert_eq(Water.SWIM_DEPTH, PlayerSwim.SWIM_DEPTH, "Water and PlayerSwim agree on the swim line")
	var s := PlayerSwim.new()
	s.apply({"swim_depth": 3.0, "wade_depth": 0.1, "float_depth": 2.0})
	assert_eq(PlayerSwim.band_for(1.41, true, false), PlayerSwim.Band.SWIM, "tuning cannot move the swim line: 1.41 m still swims after a file asked for 3.0")
	assert_eq(PlayerSwim.band_for(0.3, true, false), PlayerSwim.Band.WALK, "tuning cannot move the wade line: 0.3 m still walks after a file asked for 0.1")
	assert_true(is_equal_approx(s.float_depth, 2.0), "but the float depth IS tuning, and the file set it")
	assert_false(PlayerSwim.DEFAULTS.has("swim_depth"), "the swim line is not even a tuning key (a key would invite a silent edit)")


func test_water_answers_the_surface_over_a_point_and_nothing_beside_it() -> void:
	var water := Water.new()
	_nodes.append(water)
	water.rebuild([_river(), _pool()])
	assert_eq(water.stats()["volumes"], 2, "two bodies of water were built")
	assert_true(is_equal_approx(water.surface_level_at(50.0, 0.0), -5.0), "mid-river the surface is the blend of its two levels (-5); a lookup that took the first point's level would say -4")
	assert_true(is_equal_approx(water.surface_level_at(50.0, 9.9), -5.0), "9.9 m off the line is inside a 10 m sheet")
	assert_eq(water.surface_level_at(50.0, 10.1), -INF, "10.1 m off the line is the bank: no water (a sheet that used half_width alone would already have ended at 5 m, one that ignored it would flood the field)")
	assert_true(is_equal_approx(water.surface_level_at(-5.0, 0.0), -4.0), "5 m before the source is still in the round end of the sheet, at the source's level")
	assert_eq(water.surface_level_at(500.0, 500.0), -INF, "the open field is dry")
	assert_true(is_equal_approx(water.surface_level_at(105.0, 100.0), -5.0), "inside the pool's radius the pool's level stands")
	assert_eq(water.surface_level_at(111.0, 100.0), -INF, "a metre past the pool's rim is dry")
	assert_true(is_equal_approx(water.depth_at(50.0, -7.0, 0.0), 2.0), "feet at -7 under a -5 surface are 2 m down")
	assert_eq(water.depth_at(500.0, 0.0, 500.0), -INF, "depth where there is no water is -INF, not a huge negative that something could compare")
	assert_eq(water.drain(&"pond_drained"), 1, "draining the pond's flag empties one thing")
	assert_eq(water.surface_level_at(105.0, 100.0), -INF, "a drained pool reports no water (a drain that only hid the mesh would still swim you over the Hearth stair)")
	assert_true(is_equal_approx(water.surface_level_at(50.0, 0.0), -5.0), "and the river, which drains with nothing, is untouched")
	water.rebuild([_river(), _pool(), _sea()])
	assert_eq(water.stats()["volumes"], 3, "the sea is a third body")
	assert_true(bool(water.stats()["sea"]), "and is known as the sea")
	assert_true(is_equal_approx(water.surface_level_at(500.0, 500.0), -12.0), "the sea is everywhere: the open field now reads sea level")
	assert_true(is_equal_approx(water.sea_level(), -12.0), "sea_level() reports it")
	assert_true(is_equal_approx(water.surface_level_at(50.0, 0.0), -5.0), "where the river runs over the sea the higher surface wins (a min would sink the river to -12)")
	assert_true(water.is_physics_processing(), "a sea follows the player, so the node ticks")
	water.rebuild([_river()])
	assert_false(water.is_physics_processing(), "without a sea nothing needs a tick (the old kill volumes ticked every frame)")


func test_the_kill_volume_is_gone() -> void:
	var water := Water.new()
	_nodes.append(water)
	water.rebuild([_river(), _pool()])
	var areas: int = 0
	for child: Node in water.get_children():
		if child is Area3D:
			areas += 1
	assert_eq(areas, 0, "no Area3D is built under the water: nothing can drown you by touch any more")
	assert_eq(water.get_child_count(), 2, "two surfaces and nothing else (a surface and a volume per water would be four)")
	assert_false(water.has_method(&"_on_entered"), "the body_entered drowning hook is gone")
	assert_false("drown_damage_per_sec" in water, "the 90-a-second damage export is gone; the rate lives in PlayerSwim / data/swim.json")


func test_stamina_drains_only_while_swimming_and_recovers_on_land() -> void:
	_fresh_controller()
	_player.unlimited_stamina = true
	_player._sync_stamina_tuning()
	_frames(60, 1.0, true)
	assert_eq(_player.water_band(), PlayerSwim.Band.WADE, "waist-deep on the floor is wading")
	assert_true(is_equal_approx(_stamina().current, 100.0), "a second of wading costs nothing (a drain keyed on in_water() instead of swimming() would charge it)")
	assert_true(_stamina().drain(18.0, DT), "and the sprint drain while wading is the owner's free one")
	assert_true(is_equal_approx(_stamina().current, 100.0), "so wading left the gauge full")
	_frames(60, 2.0, false)
	assert_eq(_player.water_band(), PlayerSwim.Band.SWIM, "2 m of water swims")
	assert_true(absf(_stamina().current - 97.5) < 0.01, "a second of swimming costs stamina_drain_per_sec (2.5) even with unlimited_stamina on (the owner's free gauge must not make the sea free)")
	assert_false(_player.is_drowning(), "with stamina left this is a swim, not a drowning")
	assert_true(is_equal_approx(_health(), 100.0), "and it costs no health")
	# A second more of floating, ticked frame by frame as the controller does: the gauge keeps falling and
	# never climbs, because every swim frame re-arms the regen delay.
	for i: int in 60:
		_player._update_water(2.0, false, DT, true)
		_stamina().tick(DT)
	assert_true(absf(_stamina().current - 95.0) < 0.01, "stamina does not regenerate in the water, however long you float: another 2.5 gone, nothing back (without the spend(0) hold a swimmer would recover 30/s after 0.6 s)")
	_player._update_water(1.0, true, DT, true)
	_player._sync_stamina_tuning()
	assert_eq(_player.water_band(), PlayerSwim.Band.WADE, "the floor under the swimmer ends the swim")
	# The delay runs from the last swim frame, which re-armed it and then ticked one frame of it away in
	# the loop above, so 0.6 s - DT is left: a wade frame does not re-arm it (wading is free and may
	# recover). This used to tick exactly 0.6 s and expect nothing back -- one frame past the delay, which
	# rightly pays 30/s x DT = 0.5 (S0-W; Stamina.tick holds while `delta <= _delay_left`). So the hold is
	# asserted well inside the delay and the delay's length is pinned by what the next tick pays back.
	_stamina().tick(0.5)
	assert_true(absf(_stamina().current - 95.0) < 0.01, "the ordinary regen delay still applies ashore: half a second on the floor pays nothing back (a landing that cleared the delay would already be at 100)")
	_stamina().tick(0.2)
	assert_true(absf(_stamina().current - 98.5) < 0.01, "and it is the ordinary 0.6 s, counted from the last swim frame: 0.7 s + DT after it the gauge has had 0.1 s + DT of regen, 3.5 (%.3f; a wade frame that re-armed the delay would give 98.0, a longer delay less)" % _stamina().current)
	_stamina().tick(1.0)
	assert_true(is_equal_approx(_stamina().current, 100.0), "then the gauge refills at regen_per_sec (30) and clamps at max: the swim is paid back on land")
	assert_eq(_bands, [PlayerSwim.Band.WADE, PlayerSwim.Band.SWIM, PlayerSwim.Band.WADE], "water_state_changed fired once per change, in order")


func test_drowning_starts_only_at_zero_stamina_and_stops_in_the_shallows() -> void:
	_fresh_controller()
	_stamina().current = 1.0
	_frames(24, 2.0, false)
	assert_false(_player.is_drowning(), "24 frames at 2.5/s spend the last 1.0 of stamina without drowning (a drowning keyed on 'low' instead of 'empty' would already have started)")
	assert_true(is_equal_approx(_health(), 100.0), "and no health is lost before the gauge is empty")
	_frames(3, 2.0, false)
	assert_true(_player.is_drowning(), "with the gauge empty the swimmer is drowning")
	assert_true(_stamina().is_empty(), "the gauge is empty")
	assert_true(_health() < 100.0, "drowning costs health")
	_frames(60, 2.0, false)
	var lost: float = 100.0 - _health()
	assert_true(lost > 10.0 and lost < 10.6, "a second of drowning costs drown_damage_per_sec (10) and the few frames before it (%.2f lost); 90/s, the old rate, would be dead by now" % lost)
	assert_eq(_drownings, [true], "drowning_changed fired once, on")
	assert_true(is_equal_approx(_player.get_swim().speed(), _player.get_swim().exhausted_speed), "a drowning swimmer still moves, at the exhausted pace")
	_frames(1, 1.0, true)
	assert_false(_player.is_drowning(), "the floor under them in 1.0 m of water ends the drowning at once")
	assert_eq(_drownings, [true, false], "drowning_changed fired off")
	var health_ashore: float = _health()
	_frames(60, 1.0, true)
	assert_true(is_equal_approx(_health(), health_ashore), "wading costs no more health")
	assert_eq(_game.state, _game.State.PLAYING, "and nobody died: a bad crossing turned back in time is survived")
	# The other ending: a swimmer who never turns back dies in health / drown_damage_per_sec seconds.
	_fresh_controller()
	_stamina().current = 0.0
	_frames(int(100.0 / 10.0 / DT) + 2, 3.0, false)
	assert_true(_player.get_health().is_dead(), "10 s of drowning at 10/s spends 100 health")
	assert_eq(_game.state, _game.State.DEAD, "and the Game was asked to kill the player, as a lethal fall does")


func test_a_fall_into_deep_water_does_not_kill() -> void:
	_fresh_controller()
	_player.velocity.y = -40.0
	_player._update_water(3.0, false, DT, true)
	assert_true(is_equal_approx(_player.velocity.y, -_player.get_swim().plunge_speed), "the frame a falling body starts to swim its plunge is capped at plunge_speed (4): 40 m/s would carry it metres under before buoyancy caught it")
	_player._update_fall_tracking(false, 30.0)
	_player._update_fall_tracking(false, 0.0)
	_player._update_fall_tracking(true, -1.5)
	assert_eq(_landings.size(), 0, "a swimmer never lands: the water took the fall")
	assert_eq(_falls.size(), 0, "so a 30 m fall into deep water hurts nothing")
	assert_true(is_equal_approx(_health(), 100.0), "health untouched")
	assert_eq(_game.state, _game.State.PLAYING, "and nobody died (the same 30 m onto ground is lethal: see below)")
	_player.velocity.y = -2.0
	_player._update_water(1.0, true, DT, true)
	_player._update_water(3.0, false, DT, true)
	assert_true(is_equal_approx(_player.velocity.y, -2.0), "a gentler entry keeps its own speed (the cap is a maximum, not a set)")
	# Negative control: the same drop on dry ground kills, exactly as before.
	_fresh_controller()
	_player._update_fall_tracking(false, 30.0)
	_player._update_fall_tracking(true, 0.0)
	assert_eq(_game.state, _game.State.DEAD, "30 m onto ground is still a killing fall: the water rule changed nothing on land")
	# The shallows cushion a landing by their depth: 1 m of water forgives 6 m of drop.
	_fresh_controller()
	_player._update_water(1.0, true, DT, true)
	_player._update_fall_tracking(false, 12.0)
	_player._update_fall_tracking(true, 0.0)
	assert_eq(_landings.size(), 1, "a landing in the shallows is still a landing")
	assert_true(is_equal_approx(_landings[0], 6.0), "12 m into 1 m of water lands as 6 m (12 - 1 * fall_cushion_per_metre 6)")
	assert_eq(_falls.size(), 0, "6 m is under the 8 m damage height: no damage")
	_fresh_controller()
	_player._update_fall_tracking(false, 12.0)
	_player._update_fall_tracking(true, 0.0)
	assert_eq(_falls.size(), 1, "the same 12 m onto dry ground hurts (a cushion applied with no water would be a free fall everywhere)")
	assert_true(is_equal_approx(PlayerSwim.cushioned_drop(12.0, -INF, 6.0), 12.0), "no water: nothing forgiven")
	assert_true(is_equal_approx(PlayerSwim.cushioned_drop(12.0, 0.0, 6.0), 12.0), "zero depth: nothing forgiven")
	assert_true(is_equal_approx(PlayerSwim.cushioned_drop(5.0, 1.4, 6.0), 0.0), "a cushion never goes negative")


func test_buoyancy_returns_a_plunging_body_to_the_float_line_and_holds_it() -> void:
	var surface: float = -12.0
	var hang: float = 1.4
	var y: float = surface - 4.0
	var vy: float = -4.0
	var highest: float = -INF
	var arrived_at: int = -1
	for frame: int in 300:
		vy = PlayerSwim.float_speed(vy, y, surface, hang, 3.0, 2.5, 1.5, 12.0, DT)
		y += vy * DT
		highest = maxf(highest, y)
		if arrived_at < 0 and absf(y - (surface - hang)) < 0.05:
			arrived_at = frame
	assert_true(absf(y - (surface - hang)) < 0.05, "after 5 s the feet hang float_depth under the surface (%.3f off)" % absf(y - (surface - hang)))
	assert_true(arrived_at >= 0 and arrived_at < 240, "and got there within 4 s (frame %d); a gain of 0 never arrives" % arrived_at)
	assert_true(highest < surface - hang + 0.2, "the body never popped above its float line by more than 0.2 m (highest %.2f against %.2f)" % [highest, surface - hang])
	assert_true(vy <= 2.5 + 0.001 and vy >= -1.5 - 0.001, "vertical speed stayed inside the rise/sink caps")
	# Pushed above the line (a wave, a ledge, a clamber that failed) it sinks back the same way.
	y = surface - 0.3
	vy = 0.0
	for frame: int in 300:
		vy = PlayerSwim.float_speed(vy, y, surface, hang, 3.0, 2.5, 1.5, 12.0, DT)
		y += vy * DT
	assert_true(absf(y - (surface - hang)) < 0.05, "a body held high sinks back to the float line (%.3f off)" % absf(y - (surface - hang)))
	# Negative control: no gain, no pull.
	assert_true(is_equal_approx(PlayerSwim.float_speed(0.0, surface - 4.0, surface, hang, 0.0, 2.5, 1.5, 12.0, DT), 0.0), "a gain of 0 produces no vertical speed at all")
	var s := PlayerSwim.new()
	s.surface = surface
	assert_true(is_equal_approx(s.float_speed_for(0.0, surface - 4.0, DT), PlayerSwim.float_speed(0.0, surface - 4.0, surface, s.float_depth, s.buoyancy_gain, s.rise_speed, s.sink_speed, s.water_drag, DT)), "the instance method uses its own tuning")


func test_the_crossing_budget_invites_a_risky_swim_and_rewards_a_boat() -> void:
	var s := PlayerSwim.new()
	s.apply(PlayerSwim.load_tuning(PlayerSwim.PATH, PlayerSwim.DEFAULTS, "PlayerSwim"))
	var p := PlayerController.new()
	_nodes.append(p)
	var budget: Dictionary = PlayerSwim.reach(p.stamina_max, s.stamina_drain_per_sec, s.swim_speed, p.max_health, s.drown_damage_per_sec, s.exhausted_speed)
	assert_true(s.swim_speed < p.walk_speed, "swimming (%.1f) is slower than walking (%.1f)" % [s.swim_speed, p.walk_speed])
	assert_true(s.wade_speed < p.walk_speed, "wading (%.1f) is slower than walking" % s.wade_speed)
	assert_true(s.exhausted_speed < s.swim_speed, "a drowning swimmer (%.1f) is slower than a fresh one" % s.exhausted_speed)
	assert_true(s.exhausted_speed > 0.0, "but still moves: a crossing can be turned back from")
	assert_true(float(budget["swim_seconds"]) >= 30.0 and float(budget["swim_seconds"]) <= 60.0, "a full gauge swims for 30-60 s (%.0f s): shorter and the sea is a moat, longer and it is a lake" % float(budget["swim_seconds"]))
	assert_true(float(budget["swim_metres"]) >= 60.0 and float(budget["swim_metres"]) <= 200.0, "which is 60-200 m of open water (%.0f m): a channel to lay out against" % float(budget["swim_metres"]))
	assert_true(float(budget["drown_seconds"]) >= 6.0, "drowning takes at least 6 s to kill (%.0f s): time to see the gauge and turn (1.6 s, the old death, is not)" % float(budget["drown_seconds"]))
	assert_true(float(budget["total_metres"]) < 300.0, "but nobody swims 300 m (%.0f m): the boat matters" % float(budget["total_metres"]))
	assert_true(s.climb_out_height > s.float_depth, "a swimmer hanging %.1f m down can reach a lip over the water (climb %.1f); a climb under the float depth could never leave the sea by a wall" % [s.float_depth, s.climb_out_height])
	assert_true(s.swim_pitch_max_deg < 0.0, "the swim camera cap is below level (%.0f deg), so the camera stays above its pivot and the pivot above the water" % s.swim_pitch_max_deg)


func test_tuning_comes_from_data_with_sane_defaults() -> void:
	var loaded: Dictionary = PlayerSwim.load_tuning(PlayerSwim.PATH, PlayerSwim.DEFAULTS, "PlayerSwim")
	for key: Variant in PlayerSwim.DEFAULTS.keys():
		assert_true(loaded.has(key), "data/swim.json yields %s" % str(key))
		assert_true(loaded[key] is float, "%s is a number" % str(key))
	assert_true(not loaded.has("_comment"), "the file's _comment is not configuration")
	var missing: Dictionary = PlayerSwim.load_tuning("res://data/does_not_exist.json", PlayerSwim.DEFAULTS, "PlayerSwim", false)
	assert_eq(missing, PlayerSwim.DEFAULTS, "a missing file yields the defaults, so a lost file never takes the swim out of the game")
	var bad: FileAccess = FileAccess.open(BAD_PATH, FileAccess.WRITE)
	bad.store_string('{"swim_speed": "fast", "wade_speed": 1.9, "bogus": 7, "hull": "x"}')
	bad.close()
	var partial: Dictionary = PlayerSwim.load_tuning(BAD_PATH, PlayerSwim.DEFAULTS, "PlayerSwim", false)
	assert_true(is_equal_approx(float(partial["swim_speed"]), float(PlayerSwim.DEFAULTS["swim_speed"])), "a string where a number belongs is ignored, the default stands")
	assert_true(is_equal_approx(float(partial["wade_speed"]), 1.9), "a good key beside it is still taken")
	assert_false(partial.has("bogus"), "an unknown key never becomes configuration")
	bad = FileAccess.open(BAD_PATH, FileAccess.WRITE)
	bad.store_string("[1, 2")
	bad.close()
	assert_eq(PlayerSwim.load_tuning(BAD_PATH, PlayerSwim.DEFAULTS, "PlayerSwim", false), PlayerSwim.DEFAULTS, "malformed JSON yields the defaults")
	DirAccess.remove_absolute(BAD_PATH)
	var s := PlayerSwim.new()
	s.apply(loaded)
	assert_true(is_equal_approx(s.stamina_drain_per_sec, float(loaded["stamina_drain_per_sec"])), "apply() takes the drain from the data")
	assert_true(is_equal_approx(s.drown_damage_per_sec, float(loaded["drown_damage_per_sec"])), "and the drowning rate")
	var p := PlayerController.new()
	_nodes.append(p)
	assert_eq(p.swim_tuning_path, PlayerSwim.PATH, "the controller reads data/swim.json")


func test_swimming_caps_the_camera_pitch_so_it_stays_above_the_water() -> void:
	var up: float = deg_to_rad(20.0)
	assert_true(is_equal_approx(CameraRig.clamped_pitch(up, 25.0, INF), up), "with no ceiling a 20 deg look-up under the 25 deg max stands")
	assert_true(is_equal_approx(CameraRig.clamped_pitch(up, 25.0, -10.0), deg_to_rad(-10.0)), "swimming caps it at -10 deg: the camera is pulled back above the pivot (an uncapped 20 deg puts it 1.5 m below, under the water)")
	var down: float = deg_to_rad(-30.0)
	assert_true(is_equal_approx(CameraRig.clamped_pitch(down, 25.0, -10.0), down), "a pitch already under the cap is untouched")
	assert_true(is_equal_approx(CameraRig.clamped_pitch(up, 15.0, INF), deg_to_rad(15.0)), "the tuning's own max still applies when the ceiling is off")
	var s := PlayerSwim.new()
	var arm: float = 4.5
	var pivot_over_water: float = 1.6 - s.float_depth
	assert_true(pivot_over_water > 0.0, "the rig's 1.6 m pivot sits above the water when the feet hang 1.4 under (%.1f m)" % pivot_over_water)
	assert_true(pivot_over_water + arm * sin(-deg_to_rad(s.swim_pitch_max_deg)) > 0.5, "at the cap the camera is at least half a metre over the surface on a full arm")


func test_climb_out_probes_every_step_up_to_the_lip() -> void:
	var heights: PackedFloat32Array = PlayerStepUp.climb_heights(0.4, 2.4)
	assert_eq(heights.size(), 6, "0.4 m steps up to 2.4 m are six probes")
	assert_true(is_equal_approx(heights[0], 0.4), "the first probe is the ordinary step (lowest free lift wins, so a low bank is not a 2.4 m pop)")
	assert_true(is_equal_approx(heights[5], 2.4), "the last probe is the climb height itself")
	var uneven: PackedFloat32Array = PlayerStepUp.climb_heights(0.4, 1.0)
	assert_eq(uneven.size(), 3, "a climb that is not a multiple of the step ends on the climb height (0.4, 0.8, 1.0)")
	assert_true(is_equal_approx(uneven[2], 1.0), "the lip exactly at the climb height is still reached")
	assert_eq(PlayerStepUp.climb_heights(0.0, 2.4).size(), 0, "a zero step probes nothing (it would loop forever)")
	assert_eq(PlayerStepUp.climb_heights(0.4, 0.0).size(), 0, "a zero climb probes nothing")
