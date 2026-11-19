extends "res://tests/test_case.gd"
## The skiff (W22-D): the safe, fast way over deep water. The runner has no tree and no physics, so the
## hull's floating and its collisions with banks cannot be stepped here; what is pinned is every rule the
## boat is built from -- throttle from the move input, speed under acceleration and drag, the land refusal,
## the seat carried by the hull, the choice of a shore to step onto -- plus the mount/dismount hand-off
## with a bare PlayerController and the scene's body setup. Each assertion names the broken input it
## catches. The feel of steering, and whether the rider ever slides or sinks, are UNVERIFIED and listed in
## docs/reports/W22-D.md.

const DT := 1.0 / 60.0
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const SCENE := "res://scenes/props/boat.tscn"

var _player: PlayerController
var _game: Node
var _nodes: Array[Node] = []


func teardown() -> void:
	_cleanup()


func _fresh_controller() -> void:
	_cleanup()
	_player = PlayerController.new()
	_game = (load(GAME_SCRIPT) as GDScript).new()
	_game.state = _game.State.PLAYING
	_player._inject(_game)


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


# A boat with its tuning applied but no _ready (no tree): no hull meshes, no probe, no mount.
func _bare_boat() -> Boat:
	var boat := Boat.new()
	boat.apply(Boat.load_tuning())
	_nodes.append(boat)
	return boat


func test_tuning_comes_from_data_with_sane_defaults() -> void:
	var loaded: Dictionary = Boat.load_tuning()
	for key: Variant in Boat.DEFAULTS.keys():
		assert_true(loaded.has(key), "data/boat.json yields %s" % str(key))
	assert_true(loaded["hull"] is Array and (loaded["hull"] as Array).size() == 3, "hull is three numbers")
	assert_true(loaded["seat"] is Array and (loaded["seat"] as Array).size() == 3, "seat is three numbers")
	assert_true(loaded["prompt"] is String and str(loaded["prompt"]) != "", "the E prompt is a non-empty string")
	assert_false(loaded.has("_comment"), "the file's _comment is not configuration")
	assert_eq(Boat.load_tuning("res://data/does_not_exist.json", false), Boat.DEFAULTS, "a missing file yields the defaults, so a lost file never takes the boat out of the game")
	var boat: Boat = _bare_boat()
	assert_true(is_equal_approx(boat.max_speed, float(loaded["max_speed"])), "apply() takes the speed from the data")
	assert_eq(boat.hull, Vector3(float(loaded["hull"][0]), float(loaded["hull"][1]), float(loaded["hull"][2])), "and the hull")
	assert_eq(boat.seat, Vector3(float(loaded["seat"][0]), float(loaded["seat"][1]), float(loaded["seat"][2])), "and the seat")
	boat.apply({"hull": [1.0, 2.0], "seat": "wrong"})
	assert_eq(boat.hull, Vector3(float(loaded["hull"][0]), float(loaded["hull"][1]), float(loaded["hull"][2])), "a two-number hull is ignored (the default stands)")
	assert_eq(boat.seat, Vector3(float(loaded["seat"][0]), float(loaded["seat"][1]), float(loaded["seat"][2])), "a string seat is ignored")
	# The numbers the design hangs on.
	var swim := PlayerSwim.new()
	swim.apply(PlayerSwim.load_tuning(PlayerSwim.PATH, PlayerSwim.DEFAULTS, "PlayerSwim"))
	var p := PlayerController.new()
	_nodes.append(p)
	assert_true(boat.max_speed > swim.swim_speed * 2.0, "the boat (%.1f) is at least twice the swim (%.1f): the reward for finding it" % [boat.max_speed, swim.swim_speed])
	assert_true(boat.max_speed < p.sprint_speed, "and under the sprint (%.1f): a skiff, not a speedboat" % p.sprint_speed)
	assert_true(boat.min_depth >= Water.WADE_DEPTH and boat.min_depth <= Water.SWIM_DEPTH, "min_depth (%.1f) lies in the wade band, so the hull stops where the rider can step out and wade; under 0.5 it would beach, over 1.4 the rider would step into a swim" % boat.min_depth)
	assert_true(boat.draft < boat.hull.y, "the hull sits shallower than it is tall (%.2f of %.2f): the gunwales stay dry" % [boat.draft, boat.hull.y])
	assert_true(boat.draft < boat.min_depth, "and shallower than the water it stops in, so it never grounds")
	assert_true(absf(boat.seat.x) < boat.hull.x * 0.5 and absf(boat.seat.z) < boat.hull.z * 0.5, "the seat is inside the hull's footprint")
	assert_true(boat.seat.y > 0.0 and boat.seat.y < boat.hull.y, "and inside the hull's height: the rider stands in the boat, not on or under it")
	assert_true(boat.hull.z > boat.hull.x, "the hull is longer than it is wide, along Z (the heading axis); a hull longer in X would probe land abeam")


func test_the_throttle_follows_the_heading() -> void:
	var forward := Vector3(0.0, 0.0, -1.0)
	assert_true(is_equal_approx(Boat.throttle_for(forward, Vector3(0.0, 0.0, -1.0)), 1.0), "a wish straight ahead is full throttle")
	assert_true(is_equal_approx(Boat.throttle_for(forward, Vector3(0.0, 0.0, 1.0)), -1.0), "a wish straight astern is full reverse")
	assert_true(is_equal_approx(Boat.throttle_for(forward, Vector3(1.0, 0.0, 0.0)), 0.0), "a wish abeam is no throttle: the hull turns before it runs (a throttle from the wish's length alone would drive it sideways)")
	assert_true(is_equal_approx(Boat.throttle_for(forward, Vector3.ZERO), 0.0), "no input is no throttle")
	assert_true(absf(Boat.throttle_for(forward, Vector3(1.0, 0.0, -1.0)) - 0.7071) < 0.001, "a diagonal wish is cos 45")
	assert_true(is_equal_approx(Boat.throttle_for(forward, Vector3(0.0, 0.0, -0.3)), 1.0), "a soft push ahead is still full throttle: the wish's direction, not its length (an analog stick would otherwise crawl)")
	assert_true(is_equal_approx(Boat.throttle_for(Vector3(1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0)), 1.0), "the heading is whatever way the hull points, not world -Z")


func test_speed_builds_with_throttle_and_dies_with_drag() -> void:
	var v: float = Boat.next_speed(0.0, 1.0, 6.0, 2.0, 3.0, 3.0, 1.0)
	assert_true(is_equal_approx(v, 3.0), "a second of full throttle from rest gains acceleration (3)")
	v = Boat.next_speed(v, 1.0, 6.0, 2.0, 3.0, 3.0, 1.0)
	assert_true(is_equal_approx(v, 6.0), "the second second reaches max_speed")
	v = Boat.next_speed(v, 1.0, 6.0, 2.0, 3.0, 3.0, 1.0)
	assert_true(is_equal_approx(v, 6.0), "and never exceeds it")
	v = Boat.next_speed(6.0, 0.0, 6.0, 2.0, 3.0, 3.0, 1.0)
	assert_true(is_equal_approx(v, 3.0), "a second without throttle loses drag (3)")
	v = Boat.next_speed(1.0, 0.0, 6.0, 2.0, 3.0, 3.0, 1.0)
	assert_true(is_equal_approx(v, 0.0), "and stops at rest, never through it into reverse")
	v = Boat.next_speed(0.0, -1.0, 6.0, 2.0, 3.0, 3.0, 1.0)
	assert_true(is_equal_approx(v, -2.0), "full reverse is capped at reverse_speed (2), not -max_speed (a sign flip on max would back up at 6)")
	v = Boat.next_speed(0.0, 0.5, 6.0, 2.0, 3.0, 3.0, 1.0)
	assert_true(is_equal_approx(v, 3.0), "half throttle aims at half speed (3)")


func test_the_bow_refuses_land() -> void:
	assert_true(Boat.may_advance(1.0, 0.7), "a metre of water ahead is open")
	assert_true(Boat.may_advance(0.7, 0.7), "exactly min_depth is still open")
	assert_false(Boat.may_advance(0.69, 0.7), "a hair under min_depth stops the hull: it never beaches")
	assert_false(Boat.may_advance(-0.5, 0.7), "ground above the surface is land")
	assert_false(Boat.may_advance(-INF, 0.7), "no water at all is land (a -INF that compared as 'not less than' would drive onto the field)")
	assert_true(Boat.may_advance(INF, 0.7), "water with no bed in reach of the probe is the open sea")


func test_the_seat_follows_the_hull() -> void:
	var seat := Vector3(0.0, 0.45, 0.3)
	assert_eq(Boat.seat_of(Transform3D.IDENTITY, seat), seat, "at the origin the seat is the seat")
	var moved := Transform3D(Basis.IDENTITY, Vector3(10.0, -12.3, 5.0))
	assert_true(Boat.seat_of(moved, seat).is_equal_approx(Vector3(10.0, -11.85, 5.3)), "a hull at (10, -12.3, 5) carries its seat there (a seat computed from the identity, the bug of forgetting the hull, would leave the rider behind at the origin)")
	var turned := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var carried: Vector3 = Boat.seat_of(turned, seat)
	assert_true(carried.is_equal_approx(Vector3(0.3, 0.45, 0.0)), "a hull turned 90 deg carries the seat round with it (%s)" % str(carried))
	var boat: Boat = _bare_boat()
	boat.position = Vector3(10.0, -12.3, 5.0)
	assert_true(boat.seat_position().is_equal_approx(boat.position + boat.seat), "seat_position() is the hull's transform applied to the tuned seat")
	boat.position = Vector3(20.0, -12.3, 5.0)
	assert_true(boat.seat_position().is_equal_approx(Vector3(20.0, -12.3, 5.0) + boat.seat), "and follows when the hull moves: the rider is pinned to this every frame")


func test_pick_landing_prefers_the_shallowest_shore_and_refuses_deep_or_high_ground() -> void:
	var swim_depth: float = Water.SWIM_DEPTH
	var spots: Array[Dictionary] = [
		{"at": Vector3(1.0, -13.0, 0.0), "depth": 0.9, "rise": -0.7},
		{"at": Vector3(-1.0, -12.5, 0.0), "depth": 0.2, "rise": -0.2},
		{"at": Vector3(0.0, -18.0, 1.0), "depth": 6.0, "rise": -5.7},
		{"at": Vector3(0.0, -9.0, -1.0), "depth": -INF, "rise": 3.3},
	]
	var pick: Dictionary = Boat.pick_landing(spots, swim_depth, Boat.MAX_LANDING_RISE)
	assert_eq(pick.get("at", Vector3.ZERO), Vector3(-1.0, -12.5, 0.0), "the ankle-deep side wins over the knee-deep one")
	var deep: Array[Dictionary] = [{"at": Vector3.ZERO, "depth": 6.0, "rise": -5.7}, {"at": Vector3.ONE, "depth": 2.0, "rise": -1.7}]
	assert_true(Boat.pick_landing(deep, swim_depth, Boat.MAX_LANDING_RISE).is_empty(), "deep water all round is no landing (a pick that took the shallowest regardless would drop the rider into 2 m and call it a shore)")
	var cliff: Array[Dictionary] = [{"at": Vector3(0.0, -9.0, 0.0), "depth": -INF, "rise": 3.3}]
	assert_true(Boat.pick_landing(cliff, swim_depth, Boat.MAX_LANDING_RISE).is_empty(), "dry ground 3.3 m up is a cliff, not a landing: the rider is not teleported up it")
	var step: Array[Dictionary] = [{"at": Vector3(0.0, -11.5, 0.0), "depth": -INF, "rise": 0.8}, {"at": Vector3(1.0, -12.7, 0.0), "depth": 0.4, "rise": -0.4}]
	assert_eq(Boat.pick_landing(step, swim_depth, Boat.MAX_LANDING_RISE).get("at", Vector3.ZERO), Vector3(0.0, -11.5, 0.0), "dry ground within the rise limit beats wading water: step onto the quay, not into the shallows")
	var none: Array[Dictionary] = []
	assert_eq(Boat.pick_landing(none, swim_depth, Boat.MAX_LANDING_RISE), {}, "no probes, no landing")
	assert_true(Boat.MAX_LANDING_RISE >= 0.4 and Boat.MAX_LANDING_RISE <= 1.5, "the rise limit (%.1f) is a step up, not a climb" % Boat.MAX_LANDING_RISE)


func test_mount_and_dismount_leave_the_player_in_a_valid_state() -> void:
	_fresh_controller()
	var boat: Boat = _bare_boat()
	boat.position = Vector3(10.0, -12.3, 5.0)
	_player.velocity = Vector3(3.0, -1.0, 0.0)
	var boarded: Array[Node] = []
	var left: Array[Node] = []
	boat.boarded.connect(func(who: Node) -> void: boarded.append(who))
	boat.left.connect(func(who: Node) -> void: left.append(who))
	# Arrays, not counters: a GDScript lambda captures an int by value, so `+= 1` would count on a copy.
	var player_events: Array[String] = []
	_player.boarded.connect(func(_b: Node) -> void: player_events.append("boarded"))
	_player.disembarked.connect(func() -> void: player_events.append("left"))
	# A rolling player cannot board (the i-frames would carry into the seat).
	_player.is_dodging = true
	assert_false(boat.board(_player), "a player mid-roll is refused")
	assert_null(boat.rider(), "and the boat has no rider")
	assert_false(_player.is_aboard(), "nor does the player think so")
	_player.is_dodging = false
	assert_true(boat.board(_player), "a standing player boards")
	assert_true(_player.is_aboard(), "the player knows it is aboard")
	assert_true(_player.is_afloat(), "and counts as afloat (the animator must not play the fall pose)")
	assert_eq(_player.current_boat(), boat, "it is this boat")
	assert_eq(boat.rider(), _player, "the boat knows its rider")
	assert_eq(_player.velocity, Vector3.ZERO, "boarding clears the body's own velocity (a 3 m/s carry-over would slide the pin)")
	assert_false(_player.is_sprinting(), "not sprinting aboard")
	assert_eq(_player.water_band(), PlayerSwim.Band.WALK, "the water band resets aboard: a swimmer who climbs in is no longer swimming")
	assert_false(_player.is_drowning(), "and not drowning")
	assert_eq(boarded, [_player], "the boat announced the boarding once")
	assert_eq(player_events, ["boarded"], "and so did the player")
	var other := PlayerController.new()
	_nodes.append(other)
	other._inject(_game)
	assert_false(boat.board(other), "a second rider is refused while the seat is taken")
	assert_false(boat.board(_player), "and the rider cannot board twice")
	assert_eq(boarded.size(), 1, "no second boarding was announced")
	# Step off. With no tree there is no ground and no water, so the boat lands the rider at the seat.
	assert_true(_player.disembark(), "the rider steps off")
	assert_false(_player.is_aboard(), "and is no longer aboard")
	assert_false(_player.is_afloat(), "nor afloat")
	assert_null(_player.current_boat(), "the boat reference is cleared (a stale one would pin the body to a hull it left)")
	assert_null(boat.rider(), "the boat is empty again")
	assert_eq(_player.velocity, Vector3.ZERO, "the body starts still")
	assert_false(_player.is_dodging, "not dodging")
	assert_false(_player.is_invulnerable, "not invulnerable")
	assert_true(_player.position.is_equal_approx(boat.position + boat.seat), "with nothing under or around the hull the rider stands at the seat, on the deck, as an ordinary body")
	assert_eq(left, [_player], "the boat announced the leaving once")
	assert_eq(player_events, ["boarded", "left"], "and so did the player")
	assert_false(_player.disembark(), "a second step-off does nothing (no boat to leave)")
	assert_eq(player_events, ["boarded", "left"], "and announces nothing")
	assert_true(is_equal_approx(boat.speed(), 0.0), "the hull is at rest after the rider leaves")
	assert_true(boat.board(_player), "the same player can board again")
	_fresh_controller()
	_game.state = _game.State.MENU
	assert_false(_bare_boat().board(_player), "a player outside PLAYING (menu, paused, dead) cannot board")


func test_the_scene_is_a_floating_world_body_with_the_boat_script() -> void:
	var packed: PackedScene = load(SCENE) as PackedScene
	assert_not_null(packed, "scenes/props/boat.tscn loads")
	var node: Node = packed.instantiate()
	_nodes.append(node)
	var boat: Boat = node as Boat
	assert_not_null(boat, "its root is a Boat (CharacterBody3D with boat.gd)")
	assert_eq(boat.collision_layer, 1, "the hull is on the world layer: the player bumps into it instead of walking through it")
	assert_eq(boat.collision_mask, 1, "and collides with the world (banks), not with the player it carries")
	assert_eq(boat.motion_mode, CharacterBody3D.MOTION_MODE_FLOATING, "it moves in floating mode: no floor, no gravity of its own")
	assert_true(boat.is_in_group(&"boat"), "it is in the boat group")
	assert_eq(boat.tuning_path, Boat.PATH, "it reads data/boat.json")
	assert_eq(boat.get_child_count(), 0, "the scene holds no meshes or shapes: the hull is built from the tuning at _ready, so the file carries no binary and the hull size is data")


# Degrees between the hull's heading and the world direction asked for after 10 s of one wish, under a parent
# yawed `parent_deg`, bow starting west. drive()'s own loop (turn while throttle > -0.5). `world` picks the
# rule: Boat.turn, or the old one, which eased the hull's LOCAL rotation.y toward a world-space wish.
func _degrees_off_the_helm(parent_deg: float, wish: Vector3, world: bool) -> float:
	var site := Node3D.new()
	site.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(parent_deg)), Vector3(120.9, 1.54, -315.1))
	_nodes.append(site)
	var boat := Boat.new()
	boat.apply(Boat.load_tuning())
	boat.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0 - parent_deg)), Vector3(8.0, -7.55, -27.5))
	site.add_child(boat)
	for i: int in range(600):
		if Boat.throttle_for(boat.heading(), wish) > -0.5:
			if world:
				boat.turn(wish, DT)
			else:
				boat.rotation.y = PlayerMotion.turn_toward(boat.rotation.y, wish, boat.turn_rate, DT)
	var h: Vector3 = boat.heading()
	return absf(rad_to_deg(Vector2(h.x, h.z).angle_to(Vector2(wish.x, wish.z))))


func test_the_hull_turns_to_the_world_direction_asked_under_a_turned_parent() -> void:  # S0-R: a moored skiff hangs under its site
	const BRIDGE := 165.8
	var site := Node3D.new()
	site.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(BRIDGE)), Vector3(120.9, 1.54, -315.1))
	_nodes.append(site)
	var moored := Boat.new()
	moored.apply(Boat.load_tuning())
	moored.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(8.0, -7.55, -27.5))
	site.add_child(moored)
	assert_true(absf(angle_difference(moored.world_yaw(), deg_to_rad(BRIDGE - 90.0))) < 0.001, "the hull's world yaw is its site's plus its own (%.1f deg), not its own -90" % rad_to_deg(moored.world_yaw()))
	assert_true(moored.heading().is_equal_approx(Vector3(-sin(deg_to_rad(BRIDGE - 90.0)), 0.0, -cos(deg_to_rad(BRIDGE - 90.0)))), "and its heading is carried by the site: bow downstream (%s)" % str(moored.heading()))
	assert_true(moored.seat_position().is_equal_approx(site.transform * moored.transform * moored.seat), "the seat is carried by the site too (%s)" % str(moored.seat_position()))
	for wish: Vector3 in [Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0), Vector3(-0.6, 0.0, 0.8)]:
		var off: float = _degrees_off_the_helm(BRIDGE, wish, true)  # each wish within 120 deg of the bow: past that drive() backs up
		assert_true(off < 0.5, "under the bridge's %.1f deg the hull settles on the world direction asked, %s (%.2f deg off)" % [BRIDGE, str(wish), off])
		assert_true(_degrees_off_the_helm(0.0, wish, true) < 0.5, "and still does under an unturned parent, %s" % str(wish))
	# Controls. The old rule is right under an unturned parent, which is why a test that only ever used one could
	# not fail; under the bridge it leaves the hull 120 deg off, where the throttle gate stops the turn.
	var south := Vector3(0.0, 0.0, 1.0)
	assert_true(_degrees_off_the_helm(0.0, south, false) < 0.5, "the old local-yaw rule is correct under an unturned parent (%.2f deg off)" % _degrees_off_the_helm(0.0, south, false))
	assert_true(_degrees_off_the_helm(BRIDGE, south, false) > 100.0, "and wrong under the bridge: %.1f deg off the helm" % _degrees_off_the_helm(BRIDGE, south, false))
	assert_true(absf(_degrees_off_the_helm(11.1, south, false) - 11.1) < 0.5, "by exactly the parent's yaw while that is small (crossing_riverend's 11.1: %.2f)" % _degrees_off_the_helm(11.1, south, false))


func test_a_hull_freed_under_its_rider_puts_them_overboard_swimming() -> void:  # S0-R: Settlements frees a site, props and all
	_fresh_controller()
	var boat := Boat.new()
	boat.apply(Boat.load_tuning())
	boat.position = Vector3(-324.6, -7.5, -201.3)
	var events: Array[String] = []
	_player.disembarked.connect(func() -> void: events.append("left"))
	assert_false(_player._check_boat(), "a player who never boarded has no hull to lose")
	assert_true(boat.board(_player), "the rider boards")
	_player.position = boat.seat_position()
	assert_false(_player._check_boat(), "a live hull is not a lost one (control: or every rider is thrown out every frame)")
	assert_true(_player.is_aboard(), "so the rider is still aboard")
	assert_eq(events, [] as Array[String], "and nothing was announced")
	var seat: Vector3 = _player.position
	boat.free()
	assert_true(_player._check_boat(), "the hull freed under the rider is noticed on the next frame")
	assert_false(_player.is_aboard(), "the rider is no longer aboard")
	assert_false(_player.is_afloat(), "and is not held up by a seat that is not there")
	assert_null(_player.current_boat(), "the dead reference is dropped, not kept to be pinned to")
	assert_eq(events, ["left"] as Array[String], "the step off is announced once, as any other is")
	assert_true(_player.position.is_equal_approx(seat), "the body is left where the seat was, over the water (%s)" % str(_player.position))
	assert_false(_player._check_boat(), "and the check is quiet afterwards")
	_player._update_water(2.4, false, DT, true)
	assert_eq(_player.water_band(), PlayerSwim.Band.SWIM, "in the river's 2.4 m the rider is swimming")
	assert_false(_player.is_drowning(), "not drowning")
	assert_true(is_equal_approx(_player.get_health().current, _player.max_health), "and in one piece (%.1f)" % _player.get_health().current)
	var again: Boat = _bare_boat()
	assert_true(again.board(_player), "and can board another hull: nothing of the lost one is left behind")
