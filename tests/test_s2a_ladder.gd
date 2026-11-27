extends "res://tests/test_case.gd"
## Ladders (S2-A): the kit piece (StructureKitLadder), the prop (Ladder) and the climb verb (PlayerClimb).
## The climb rules are pure state, or reached through a bare PlayerController the way tests/test_w22_swim.gd
## reaches the swim: the runner has no tree and no physics, so what needs a floor to land on (the capsule
## settling on the landing, a blocked landing refusing the step, the first floor ending a descent) was run
## in a headless physics probe instead and is listed in docs/reports/S2-A.md. Each assertion names the
## broken input it catches; the negative controls that were run against them are in that report.

const Climb := preload("res://scripts/systems/player_climb.gd")
const Kit := preload("res://scripts/systems/structures/kit_ladder.gd")
const LadderScript := preload("res://scripts/systems/interactables/ladder.gd")
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const SCENE := "res://scenes/props/ladder.tscn"
const FIXTURE := "res://tests/fixtures/s2a_ladders.json"
const VALE_SITE := "castle_foot_watch"
const DT := 1.0 / 60.0
const EPS := 0.001

var _player: PlayerController
var _game: Node
var _ladder: LadderScript
var _nodes: Array[Node] = []
var _bands: Array[int] = []
var _drownings: Array[bool] = []


func teardown() -> void:
	_cleanup()


func _cleanup() -> void:
	for n: Node in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	_player = null
	_game = null
	_ladder = null


# A bare controller and a 4 m ladder standing at (3, 1, -2), yawed 0.5 rad, outside any tree.
func _fresh(height: float = 4.0) -> void:
	_cleanup()
	_bands.clear()
	_drownings.clear()
	_player = PlayerController.new()
	_game = (load(GAME_SCRIPT) as GDScript).new()
	_game.state = _game.State.PLAYING
	_player._inject(_game)
	_player.water_state_changed.connect(func(band: int) -> void: _bands.append(band))
	_player.drowning_changed.connect(func(on: bool) -> void: _drownings.append(on))
	_ladder = LadderScript.new()
	_ladder.height = height
	_ladder.position = Vector3(3.0, 1.0, -2.0)
	_ladder.rotation.y = 0.5
	_ladder.build()
	_nodes.append_array([_player, _game, _ladder])
	_player.position = _ladder.transform * Vector3(0.1, 0.0, 0.8)


func _climb() -> Climb:
	return _player.get_climb()


func _near(a: Vector3, b: Vector3, eps: float = EPS) -> bool:
	return a.distance_to(b) <= eps


func _path() -> Dictionary:
	return Climb.path_from(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(10.0, 2.0, 5.0)), 4.0, 3.0, 0.7)


# Frames of `input` until the climb ends or `most` have run; returns the last exit.
func _run(input: float, most: int = 600) -> int:
	var exit: int = Climb.Exit.NONE
	for i: int in most:
		exit = _climb().advance(_player, input, false, DT)
		if not _climb().active:
			break
	return exit


# --- the path and the pure state ------------------------------------------------------------------------

func test_a_yawed_leaning_ladder_gives_a_world_path_to_its_landing() -> void:
	var p: Dictionary = _path()
	assert_true(absf(float(p["length"]) - 5.0) < EPS, "rise 4 and lean 3 is 5 m of ladder (a path that ignored the lean would say 4): %.3f" % float(p["length"]))
	assert_true(_near(p["foot"], Vector3(10.0, 2.0, 5.0)), "the foot is the ladder's origin")
	assert_true(_near(p["direction"], Vector3(-0.6, 0.8, 0.0)), "it climbs up and toward the wall, which a quarter turn puts at -X (a lean applied away from the wall gives +0.6): %s" % str(p["direction"]))
	assert_true(_near(p["normal"], Vector3(0.8, 0.6, 0.0)), "the climber's side is square to the ladder and away from the wall: %s" % str(p["normal"]))
	assert_true(_near(p["landing"], Vector3(6.3, 6.0, 5.0)), "the landing is 0.7 m beyond the top, at the top's height (a landing measured from the foot would be at x 9.3): %s" % str(p["landing"]))
	assert_true(absf(float(p["yaw"]) - PI * 0.5) < EPS, "the climber faces the wall, which is the ladder's own yaw (a flipped atan2 faces them out to sea): %.3f" % float(p["yaw"]))


func test_taking_hold_starts_at_the_bodys_own_height_and_the_top_starts_below_it() -> void:
	var c := Climb.new()
	c.begin(_path(), false, 2.0 + 1.6)
	assert_true(c.active, "begin takes the ladder")
	assert_true(absf(c.t - 2.0) < EPS, "a body 1.6 m above the foot of a ladder climbing 0.8 per metre is 2 m along it (t taken as raw height would be 1.6): %.3f" % c.t)
	assert_true(_near(c.body_position(), Vector3(10.0, 2.0, 5.0) + Vector3(-0.6, 0.8, 0.0) * 2.0 + Vector3(0.8, 0.6, 0.0) * c.standoff), "the body hangs `standoff` off the ladder's line on the climber's side")
	c.begin(_path(), false, -30.0)
	assert_eq(c.t, 0.0, "a swimmer below the foot takes hold at the foot (unclamped, they would hang under the ladder)")
	c.begin(_path(), false, 99.0)
	assert_true(absf(c.t - (5.0 - c.top_start)) < EPS, "a body above the top takes hold `top_start` below it, never past the end: %.3f" % c.t)
	c.begin(_path(), true, 2.0)
	assert_true(absf(c.t - (5.0 - c.top_start)) < EPS, "mounting from the landing starts `top_start` below the top whatever the body's height (starting AT the top steps straight back off): %.3f" % c.t)


func test_forward_climbs_back_descends_and_the_keys_are_ignored_just_after_mounting() -> void:
	var c := Climb.new()
	c.begin(_path(), false, 2.0 + 1.6)
	assert_eq(c.step(1.0, false, 0.2), Climb.Exit.NONE, "a frame inside the input lock ends nothing")
	assert_true(absf(c.t - 2.0) < EPS, "and does not move the climber: the key that walked them here is still down (no lock would have climbed 0.32 m): %.3f" % c.t)
	c.step(1.0, false, 0.2)
	c.step(1.0, false, 0.5)
	assert_true(absf(c.t - (2.0 + c.climb_speed * 0.5)) < EPS, "once the lock has run out, forward climbs at climb_speed: %.3f" % c.t)
	c.step(-1.0, false, 0.5)
	assert_true(absf(c.t - (2.0 + c.climb_speed * 0.5 - c.descend_speed * 0.5)) < EPS, "back descends at descend_speed, which is the faster (swapped speeds would leave t at %.2f): %.3f" % [2.0 + c.descend_speed * 0.5 - c.climb_speed * 0.5, c.t])
	c.step(0.0, false, 0.5)
	assert_true(absf(c.t - (2.0 + c.climb_speed * 0.5 - c.descend_speed * 0.5)) < EPS, "no input holds still: there is no gravity on a ladder")


func test_the_ends_of_the_ladder_and_letting_go_each_end_the_climb_their_own_way() -> void:
	var c := Climb.new()
	c.input_lock = 0.0
	c.begin(_path(), false, 2.0 + 1.6)
	assert_eq(c.step(1.0, false, 60.0), Climb.Exit.TOP, "climbing past the top is the TOP exit")
	assert_eq(c.t, 5.0, "and t stops at the top, not beyond it")
	assert_eq(c.step(0.0, false, 1.0), Climb.Exit.NONE, "hanging at the top without pressing forward does not step off")
	assert_true(c.active, "an exit only reports: the climber is on until released (a refused landing must leave them on)")
	assert_eq(c.step(-1.0, false, 60.0), Climb.Exit.BOTTOM, "descending past the foot is the BOTTOM exit")
	assert_eq(c.t, 0.0, "and t stops at the foot (unclamped, the body would be driven into the ground)")
	assert_eq(c.step(1.0, true, DT), Climb.Exit.LET_GO, "jump or dodge lets go, whatever else is pressed")
	c.release()
	assert_eq(c.step(1.0, true, DT), Climb.Exit.NONE, "nothing happens to a body that is not climbing")


# --- the controller on a ladder --------------------------------------------------------------------------

func test_interacting_at_the_foot_pins_the_body_to_the_ladder_and_hides_the_prompt() -> void:
	_fresh()
	var stood: Vector3 = _player.position
	_player.velocity = Vector3(1.0, -5.0, 2.0)
	assert_eq(_ladder.prompt_text(), "Climb", "a free ladder offers the climb")
	assert_true(_ladder.interact(_player), "E at the foot is taken")
	assert_true(_climb().active, "and the player is climbing (a ladder that did not reach the player's climb state leaves them standing)")
	assert_true(_near(_player.position, _climb().body_position()), "the body is put on the ladder at once, not next frame: %s" % str(_player.position))
	assert_true(absf(_player.position.y - stood.y) < EPS, "at the height it stood at (foot mount keeps the body's own height)")
	assert_eq(_player.velocity, Vector3.ZERO, "with no velocity carried onto the rungs")
	assert_true(absf(_player.rotation.y - 0.5) < EPS, "facing the wall the ladder faces: %.3f" % _player.rotation.y)
	assert_eq(_ladder.prompt_text(), "", "a ladder being climbed shows no prompt at its foot (E would try to mount again)")
	assert_eq((_ladder.get_node(^"Top") as Interactable).prompt_text(), "", "nor at its top")
	assert_false(_ladder.mount(_player), "and cannot be mounted twice")


func test_climbing_to_the_top_steps_off_onto_the_landing() -> void:
	_fresh()
	_ladder.interact(_player)
	var exit: int = _run(1.0)
	assert_eq(exit, Climb.Exit.TOP, "holding forward ends at the top")
	assert_false(_climb().active, "and the climb is over")
	var landing: Vector3 = _ladder.transform * _ladder.landing_local()
	assert_true(_near(_player.position, landing), "the body stands on the landing, 0.7 m past the top (left at the top it hangs in front of the wall and falls): %s vs %s" % [str(_player.position), str(landing)])
	assert_true(absf(_player.position.y - 5.0) < EPS, "which is the foot's height plus the ladder's: %.3f" % _player.position.y)
	assert_eq(_ladder.prompt_text(), "Climb", "the ladder offers itself again")
	assert_true(_near(_game.player_position, landing), "and the game knows where the player really is again")


func test_mounting_at_the_top_and_descending_lets_go_at_the_foot() -> void:
	_fresh()
	# From the ground the detector can pick the top prompt of a short ladder: that must not skip the climb.
	_player.position = _ladder.transform * Vector3(0.0, 0.6, 0.8)
	assert_true((_ladder.get_node(^"Top") as Interactable).interact(_player), "E on the top prompt from the ground is taken")
	assert_true(absf(_climb().t - 0.6) < EPS, "and takes hold where the body is, not near the top (a top prompt that always started at the top would put them at 3.1): %.3f" % _climb().t)
	_climb().release()
	_player.position = _ladder.transform * _ladder.landing_local()
	assert_true((_ladder.get_node(^"Top") as Interactable).interact(_player), "E at the top is taken")
	assert_true(_climb().active, "and the player is on the ladder")
	assert_true(absf(_player.position.y - (1.0 + 4.0 - _climb().top_start)) < EPS, "just below the top: %.3f" % _player.position.y)
	_player.position += Vector3(0.0, -1.0, 0.3)
	_player.velocity = Vector3(0.0, -9.0, 0.0)
	_climb().advance(_player, 0.0, false, DT)
	assert_true(_near(_player.position, _climb().body_position()) and _player.velocity == Vector3.ZERO, "a body shoved off the line is put back each frame with no velocity: nothing but the keys moves a climber (an idle frame that did not pin would leave the shove)")
	var exit: int = _run(-1.0)
	assert_eq(exit, Climb.Exit.BOTTOM, "holding back ends at the foot")
	assert_false(_climb().active, "and lets go there")
	assert_true(_near(_player.position, _ladder.transform * Vector3(0.0, 0.0, _climb().standoff)), "standing off the foot, on the climber's side: %s" % str(_player.position))
	assert_eq(_player.velocity, Vector3.ZERO, "at rest")


func test_jump_lets_go_with_a_push_and_the_fall_is_measured_from_there() -> void:
	_fresh()
	# Falling from 30 m when the ladder is grabbed: the grab must forgive that fall.
	_player._update_fall_tracking(false, 30.0)
	_ladder.interact(_player)
	for i: int in 90:
		_climb().advance(_player, 1.0, false, DT)
	var hung: Vector3 = _player.position
	assert_true(hung.y > 2.0 and _climb().active, "part way up (y %.2f)" % hung.y)
	assert_eq(_climb().advance(_player, 1.0, true, DT), Climb.Exit.LET_GO, "jump or dodge lets go")
	assert_false(_climb().active, "the climb is over")
	assert_true(_near(_player.position, hung), "the body is left where it hung")
	var away: Vector3 = _ladder.transform.basis.z
	assert_true(_near(_player.velocity, away * _climb().let_go_push), "pushed off the rungs away from the wall, not up or down: %s" % str(_player.velocity))
	var drops: Array[float] = []
	_player.landed.connect(func(drop: float) -> void: drops.append(drop))
	_player._update_fall_tracking(false, hung.y)
	_player._update_fall_tracking(true, 1.0)
	assert_eq(drops.size(), 1, "the landing after letting go is reported")
	assert_true(drops.size() == 1 and absf(drops[0] - (hung.y - 1.0)) < EPS, "as a drop from where the hands opened (a fall remembered from before the grab would be 29 m and kill): %s" % str(drops))


func test_a_ladder_costs_no_stamina_and_gives_none_back() -> void:
	_fresh()
	_player.unlimited_stamina = false
	_player.get_stamina().current = 30.0
	_ladder.interact(_player)
	for i: int in 60:
		_climb().advance(_player, 1.0, false, DT)
	assert_eq(_player.get_stamina().current, 30.0, "a second of climbing drains nothing (a climb that charged like a swim would leave less)")
	for i: int in 240:
		_climb().advance(_player, 0.0, false, DT)
	assert_eq(_player.get_stamina().current, 30.0, "and four seconds of hanging regenerate nothing: the rest is at the top (a ticked gauge would be full)")
	assert_true(_climb().active, "still on the ladder")


func test_a_drowning_swimmer_who_takes_the_foot_stops_swimming() -> void:
	_fresh()
	_player.get_stamina().current = 0.2
	for i: int in 30:
		_player._update_water(3.0, false, DT, true)
	assert_true(_player.is_swimming() and _player.is_drowning(), "set-up: a swimmer out of stamina, drowning")
	# The foot is 1.5 m under the surface; the swimmer's feet hang 0.1 m above it.
	_player.position = _ladder.transform * Vector3(0.2, 0.1, 0.9)
	_bands.clear()
	_drownings.clear()
	assert_true(_ladder.interact(_player), "E in the water at the foot is taken")
	assert_true(_climb().active, "the swimmer is on the ladder")
	assert_true(absf(_climb().t - 0.1) < EPS, "at the height their feet hung at: %.3f" % _climb().t)
	assert_false(_player.is_swimming(), "no longer swimming (a mount that kept the swim would go on draining and drowning on the rungs)")
	assert_false(_player.is_drowning(), "nor drowning")
	assert_eq(_bands, [PlayerSwim.Band.WALK] as Array[int], "the HUD is told the water let go")
	assert_eq(_drownings, [false] as Array[bool], "and that the drowning stopped")
	assert_true(_player.get_stamina().current < 1.0, "the gauge is still empty on the ladder: %.2f" % _player.get_stamina().current)


func test_who_may_not_take_a_ladder_and_what_a_climber_may_not_do() -> void:
	_fresh()
	_player.is_dodging = true
	assert_false(_ladder.mount(_player), "mid-roll the ladder is refused")
	_player.is_dodging = false
	_game.state = _game.State.DEAD
	assert_false(_ladder.mount(_player), "the dead do not climb")
	_game.state = _game.State.PLAYING
	assert_false(_ladder.mount(_game), "something that is not a climber is refused, not crashed on")
	assert_true(_ladder.mount(_player), "set-up: on the ladder")
	var hull := Node3D.new()
	_nodes.append(hull)
	assert_false(_player.board(hull), "a climber cannot board a boat from the rungs")


func test_a_save_sees_the_mount_point_and_death_lets_go() -> void:
	_fresh()
	var stood: Vector3 = _player.position
	_ladder.interact(_player)
	for i: int in 90:
		_climb().advance(_player, 1.0, false, DT)
	assert_true(_player.position.y > stood.y + 1.5, "set-up: well above where they stood")
	assert_true(_near(_game.player_position, stood), "while climbing the game holds the place they mounted from: a save loaded from the rung would drop them (%s)" % str(_game.player_position))
	_game.state = _game.State.PAUSED
	var hung: Vector3 = _player.position
	_climb().drive(_player, DT)
	assert_true(_climb().active and _near(_player.position, hung), "a paused climber hangs where they are")
	_game.state = _game.State.PLAYING
	_game.kill_player()
	_climb().drive(_player, DT)
	assert_false(_climb().active, "a dead climber lets go (held on, the corpse would hang on the ladder through the respawn)")
	assert_eq(_ladder.prompt_text(), "Climb", "and the ladder is free again")


# --- the piece ---------------------------------------------------------------------------------------------

func test_the_spec_fills_every_parameter_and_the_styles_pick_their_own_material() -> void:
	var wood: Dictionary = Kit.spec_of({})
	assert_eq(wood["h"], 4.0, "default rise 4 m")
	assert_eq(wood["style"], "wood", "default style wood")
	assert_eq(wood["mat"], "planks", "wood is planks")
	assert_eq(wood["over"], 0.9, "wooden rails run 0.9 m past the landing to hold while stepping off")
	var iron: Dictionary = Kit.spec_of({"style": "iron", "h": 9})
	assert_eq(iron["mat"], "iron", "iron rungs are iron (a stone face with plank staples is the bug)")
	assert_eq(iron["over"], 0.0, "and stop at the landing: there are no rails to run on")
	assert_eq(iron["h"], 9.0, "an integer height from JSON is taken")
	assert_eq(Kit.spec_of({"rung": 2.0})["rung"], Kit.MAX_SPACING, "rungs are never farther apart than 0.4 m, whatever the data says")
	assert_eq(Kit.spec_of({"mat": "timber"})["mat"], "timber", "a named material overrides the style's")
	assert_true(StructureMaterials.kinds().has("planks") and StructureMaterials.kinds().has("iron"), "both are materials the kit already has")


func test_rungs_run_from_one_step_above_the_foot_to_the_top_of_the_rails() -> void:
	var spec: Dictionary = Kit.spec_of({"h": 4.0})
	var rungs: PackedFloat32Array = Kit.rung_heights(spec)
	assert_eq(rungs.size(), 16, "4 m of ladder and 0.9 m of overrun at 0.3 m is sixteen rungs")
	assert_true(absf(rungs[0] - 0.3) < EPS, "the first is one spacing above the foot (one at 0 would lie on the ground): %.2f" % rungs[0])
	var widest: float = 0.0
	for i: int in range(1, rungs.size()):
		widest = maxf(widest, rungs[i] - rungs[i - 1])
	assert_true(absf(widest - 0.3) < EPS, "evenly spaced: %.3f" % widest)
	assert_true(rungs[rungs.size() - 1] > 4.9 - 0.3 - EPS and rungs[rungs.size() - 1] < 4.9, "the last is within a spacing of the rail tops and under them: %.2f" % rungs[rungs.size() - 1])
	assert_eq(Kit.rung_heights(Kit.spec_of({"h": 4.0, "lean": 3.0, "over": 0.0})).size(), 16, "a leaning ladder is rung along its 5 m length, not its 4 m rise (by rise it would have 13)")


func test_the_wooden_ladder_is_two_rails_and_its_rungs_behind_one_thin_collider() -> void:
	var piece: Dictionary = Kit.ladder(Kit.spec_of({"h": 4.0, "sink": 0.5}))
	var mesh: ArrayMesh = piece["mesh"]
	var box: AABB = mesh.get_aabb()
	assert_eq(int(piece["verts"]), (2 + 16) * 24, "two rails and sixteen rungs, a box each (no rails would be 384)")
	assert_true(absf(box.size.x - (0.5 + Kit.RAIL)) < EPS, "0.5 m between rail centres: %.3f wide" % box.size.x)
	assert_true(absf(box.position.y + 0.5) < EPS and absf(box.end.y - 4.9) < EPS, "rails from `sink` below the foot to 0.9 above the landing: %.2f to %.2f" % [box.position.y, box.end.y])
	assert_true(box.position.z > 0.0 and box.end.z < 0.15, "all of it just proud of the z = 0 line on the climber's side, so it can stand against a wall face: %.3f to %.3f" % [box.position.z, box.end.z])
	assert_eq(mesh.surface_get_material(0), StructureMaterials.get_material("planks"), "wearing the kit's own planks material, not one of its own")
	var shapes: Array = piece["shapes"]
	assert_eq(shapes.size(), 1, "one collider for the whole ladder: a body must not snag on eighteen bars")
	assert_true(shapes.size() == 1 and absf(((shapes[0]["shape"] as BoxShape3D).size.y) - 5.4) < EPS, "as tall as the rails")
	assert_true(shapes.size() == 1 and ((shapes[0]["shape"] as BoxShape3D).size.z) < 0.12, "and thinner than the gap the climber's capsule keeps (standoff 0.5 less radius 0.35)")
	assert_eq((Kit.ladder(Kit.spec_of({"collide": false}))["shapes"] as Array).size(), 0, "`collide` off leaves a ladder a body passes through")
	assert_eq(piece["kind"], "ladder", "the piece says what it is")
	assert_eq((piece["climb"] as Dictionary)["h"], 4.0, "and carries the climb spec its mounts are made from")


func test_the_iron_ladder_is_staples_and_a_lean_tips_the_whole_ladder_to_the_wall() -> void:
	var iron: Dictionary = Kit.ladder(Kit.spec_of({"h": 4.0, "style": "iron"}))
	var rungs: int = Kit.rung_heights(Kit.spec_of({"h": 4.0, "style": "iron"})).size()
	assert_eq(rungs, 13, "4 m with no overrun is thirteen rungs")
	assert_eq(int(iron["verts"]), rungs * 3 * 24, "each a bar and two legs back to the stone, and no rails")
	var box: AABB = (iron["mesh"] as ArrayMesh).get_aabb()
	assert_true(absf(box.position.z) < EPS, "the legs reach the wall face at z = 0 (a floating staple holds nothing): %.3f" % box.position.z)
	assert_eq((iron["mesh"] as ArrayMesh).surface_get_material(0), StructureMaterials.get_material("iron"), "in the kit's iron")
	var leaning: AABB = (Kit.ladder(Kit.spec_of({"h": 4.0, "lean": 3.0, "over": 0.0}))["mesh"] as ArrayMesh).get_aabb()
	assert_true(leaning.position.z < -2.9 and leaning.position.z > -3.1, "a 3 m lean carries the top 3 m toward the wall at -Z (leaned the other way it would reach +3): %.2f" % leaning.position.z)
	assert_true(absf(leaning.end.y - 4.0) < 0.1, "and the top is still at the rise: %.2f" % leaning.end.y)


# --- placing one -----------------------------------------------------------------------------------------

func test_a_site_prop_ladder_takes_every_parameter_from_data() -> void:
	assert_true(ResourceLoader.exists(SCENE), "the prop scene exists")
	var node: Node = Settlements.spawn_prop({"scene": SCENE, "at": [1.0, -0.5, 2.0], "yaw": 90.0,
			"set": {"id": "test_ladder", "height": 6, "lean": 1.0, "style": "iron", "landing": 0.9, "width": 0.6, "solid": false}})
	_nodes.append(node)
	var ladder: LadderScript = node as LadderScript
	assert_not_null(ladder, "it is a Ladder")
	if ladder == null:
		return
	assert_eq(ladder.height, 6.0, "height came through as a float")
	assert_eq(ladder.style, "iron", "style came through")
	assert_eq(ladder.id, &"test_ladder", "the id is a StringName like every interactable's")
	assert_eq(ladder.prompt, "Climb", "the prompt is Climb")
	ladder.build()
	assert_true(_near(ladder.landing_local(), Vector3(0.0, 6.0, -1.9)), "the landing is the rise up, the lean and the landing depth toward the wall: %s" % str(ladder.landing_local()))
	var top: Node3D = ladder.get_node_or_null(^"Top") as Node3D
	assert_true(top != null and top is Interactable, "it has a second E target at the top")
	assert_true(top != null and _near(top.position, Vector3(0.0, 6.0, -1.45)), "standing between the ladder's top and the landing, where someone about to climb down stands: %s" % (str(top.position) if top != null else ""))
	var piece: Node = ladder.get_node_or_null(^"Piece")
	assert_true(piece != null and piece.get_node_or_null(^"Mesh") is MeshInstance3D, "and its rails, built by the kit")
	assert_null(piece.get_node_or_null(^"Body") if piece != null else null, "with no collider, as the data asked")
	var path: Dictionary = ladder.path()
	assert_true(_near(path["foot"], Vector3(1.0, -0.5, 2.0)) and _near(path["landing"], Vector3(1.0 - 1.9, 5.5, 2.0)), "the path is in the placed ladder's space, yaw and all: %s" % str(path["landing"]))


func test_the_kit_kind_builds_in_a_layout_and_every_placement_is_climbable() -> void:
	assert_eq(StructureBuilder.make_piece("ladder", {"h": 3.0}).get("kind", ""), "ladder", "the structure kit knows the kind `ladder`")
	assert_true(Kit.make("no_such_piece", {}).is_empty(), "and the ladder kit claims no other kind")
	var builder := StructureBuilder.new()
	_nodes.append(builder)
	builder.layout_path = FIXTURE
	builder.build()
	assert_eq(int(builder.stats()["pieces"]), 2, "both fixture entries built")
	var one: Node3D = builder.get_node_or_null(^"one") as Node3D
	var pair: Node3D = builder.get_node_or_null(^"pair") as Node3D
	assert_true(one != null and pair != null, "under their names")
	if one == null or pair == null:
		return
	var mount: LadderScript = one.get_node_or_null(^"Climb0") as LadderScript
	assert_not_null(mount, "the single ladder has its Climb mount (a kit ladder with no mount is scenery nobody can climb)")
	assert_true(mount != null and mount.height == 3.0 and mount.transform == Transform3D.IDENTITY, "at the piece's own origin, with the piece's height")
	assert_true(mount != null and mount.get_node_or_null(^"Piece") == null and mount.get_node_or_null(^"Top") != null, "drawing no second set of rails, but with a top to mount from")
	assert_true(pair.get_node_or_null(^"Multi") is MultiMeshInstance3D, "two placements are one MultiMesh")
	var second: LadderScript = pair.get_node_or_null(^"Climb1") as LadderScript
	assert_true(pair.get_node_or_null(^"Climb0") is LadderScript and second != null, "and each has a mount of its own")
	assert_true(second != null and _near(second.position, Vector3(6.0, 1.0, 3.0)) and absf(absf(second.rotation.y) - PI) < EPS, "standing where its placement stands (both at the first placement would leave the second unclimbable): %s" % (str(second.position) if second != null else ""))
	assert_true(second != null and second.style == "iron" and second.lean == 1.0 and second.height == 5.0, "with the piece's style, lean and height")


func test_the_vale_has_a_ladder_up_the_back_of_the_castle_foot_watch() -> void:
	var site: Dictionary = {}
	for s: Dictionary in SiteRegistry.load_area("vale"):
		if str(s.get("id", "")) == VALE_SITE:
			site = s
	var entry: Dictionary = {}
	for raw: Variant in site.get("props", []):
		if raw is Dictionary and str((raw as Dictionary).get("scene", "")) == SCENE:
			entry = raw
	assert_false(entry.is_empty(), "%s lists a ladder prop" % VALE_SITE)
	if entry.is_empty():
		return
	var ladder: LadderScript = Settlements.spawn_prop(entry) as LadderScript
	_nodes.append(ladder)
	var landing: Vector3 = ladder.transform * ladder.landing_local()
	# watch_intact.json: lookout_floor is a 3.4 m slab whose top is at 3.12; parapets stand on its edges at +-1.7.
	assert_true(absf(landing.y - 3.12) < 0.02, "it lands at the lookout floor's height, 3.12 m (short, the capsule is put inside the wall; long, it drops onto the floor): %.3f" % landing.y)
	assert_true(absf(landing.x) < 1.7 - 0.45 and absf(landing.z) < 1.7 - 0.45, "inside the parapets with room for the capsule: %s" % str(landing))
	assert_true(ladder.position.z < -1.8, "and stands clear of the foundation's back face at z -1.8: %.2f" % ladder.position.z)
	assert_true(absf(absf(ladder.rotation.y) - PI) < EPS, "facing the back wall (yaw 180: the wall is on the site's +Z side of it)")
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")) as Dictionary)
	var floor_y: float = Settlements.ground_height(site, hf, 1.0)
	var xform: Transform3D = SiteRegistry.site_transform(site, floor_y)
	var foot: Vector3 = xform * ladder.position
	var ground: float = hf.height_at(foot.x, foot.z)
	assert_true(absf(foot.y - ground) < 0.1, "its foot is on the terrain: %.2f against ground %.2f" % [foot.y, ground])
	print("S2A vale ladder: site %s, foot world (%.1f, %.2f, %.1f), landing world %s" % [VALE_SITE, foot.x, foot.y, foot.z, str((xform * landing).snapped(Vector3.ONE * 0.01))])


func test_the_climb_tuning_file_is_read_and_keeps_the_body_clear_of_the_ladder() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(Climb.PATH))
	assert_true(raw is Dictionary, "data/climb.json parses")
	if not raw is Dictionary:
		return
	for key: String in Climb.DEFAULTS:
		assert_true((raw as Dictionary).has(key), "data/climb.json names '%s'" % key)
	var tuning: Dictionary = PlayerSwim.load_tuning(Climb.PATH, Climb.DEFAULTS, "PlayerClimb")
	assert_true(float(tuning["standoff"]) >= 0.35 + Kit.WOOD_FACE + Kit.RAIL * 0.5 + 0.02, "the body hangs clear of the ladder's collider (capsule radius 0.35 + collider depth): standoff %.2f" % float(tuning["standoff"]))
	assert_true(float(tuning["climb_speed"]) > 0.0 and float(tuning["descend_speed"]) >= float(tuning["climb_speed"]), "down is no slower than up")
	var c := Climb.new()
	c.apply({"climb_speed": 9.0, "standoff": 0.8})
	assert_eq(c.climb_speed, 9.0, "tuning reaches the state")
	assert_eq(c.standoff, 0.8, "every key of it")
