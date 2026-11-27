extends "res://tests/test_case.gd"
## S1-C: the skiffs live at berths (data/boat.json `moorings`, scripts/systems/moorings.gd), not on a site.
## Pinned: a berth streams its boat by distance with hysteresis; a ridden or loose boat is never freed,
## never moved and never doubled; a respawn or a loaded game sends every boat home, so a skiff left at sea
## by a rider who drowned cannot soft-lock the islands. The runner has no tree: boats are built out of it,
## as sites are in test_w22_stream.gd. Where the berths are is tests/test_s1c_berths.gd. The mutations run
## against the negative controls named here are listed in docs/reports/S1-C.md.

const MooringsScript := preload("res://scripts/systems/moorings.gd")
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const AREA := "res://data/areas/vale.json"
const BOAT_SCENE := "res://scenes/props/boat.tscn"
## Where the river meets the sea (data/areas/vale.json, the river's last point).
const RIVER_MOUTH := Vector2(-594.6, -208.2)
const FAR_OFF := Vector3(0.0, 0.0, 5000.0)

var _water: Water
var _nodes: Array[Node] = []


## A rider with the two verbs the boat and the moorings use, and a count of the times it was put off.
class Rider extends Node:
	var boat: Boat = null
	var stepped_off: int = 0
	func board(b: Boat) -> bool:
		boat = b
		return true
	func disembark() -> bool:
		stepped_off += 1
		if boat != null:
			boat.leave()
		boat = null
		return true


class FakeSave extends Node:
	signal loaded()


func setup() -> void:
	_water = Water.new()
	_water.build_area(AREA)


func teardown() -> void:
	for n: Node in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	_water.free()


func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n


func _moorings(path: String = MooringsScript.PATH) -> MooringsScript:
	var m: MooringsScript = MooringsScript.new()
	m.auto_bind = false
	m.data_path = path
	m.surface_at = _water.surface_level_at
	m.prepare()
	_keep(m)
	return m


func _berth(m: MooringsScript, id: String) -> Vector3:
	for b: Dictionary in m.berths():
		if b["id"] == id:
			return Vector3((b["at"] as Vector2).x, 0.0, (b["at"] as Vector2).y)
	return Vector3.INF


func test_a_berth_builds_and_frees_by_distance_with_hysteresis() -> void:
	var m: MooringsScript = _moorings()
	var at: Vector3 = _berth(m, "wide_water")
	m.settle(at + Vector3(m.build_radius + 1.0, 0.0, 0.0))
	assert_null(m.boat_of("wide_water"), "1 m outside the build radius: not built")
	assert_true(m.settle(at + Vector3(m.build_radius - 1.0, 0.0, 0.0)), "1 m inside: built")
	var first: Boat = m.boat_of("wide_water")
	assert_not_null(first, "the berth has its boat")
	var home: Transform3D = first.transform
	assert_eq(home, m.home_of("wide_water"), "on the berth's own transform")
	assert_false(m.is_loose("wide_water"), "a boat on its berth is not loose")
	assert_false(m.settle(at + Vector3(m.free_radius - 1.0, 0.0, 0.0)), "between the radii nothing changes")
	assert_eq(m.boat_of("wide_water"), first, "the same boat")
	assert_false(m.update(at + Vector3(m.free_radius + 1.0, 0.0, 0.0)), "update() ignores a centre that moved under stream_step")
	assert_true(m.settle(at + Vector3(m.free_radius + 1.0, 0.0, 0.0)), "1 m beyond the free radius: freed")
	assert_null(m.boat_of("wide_water"), "the berth is empty")
	assert_eq(m.get_child_count(), 0, "and nothing is left under the moorings")
	assert_false(m.settle(at + Vector3(m.free_radius - 1.0, 0.0, 0.0)), "hysteresis: stepping back inside the free radius does not rebuild")
	m.settle(at)
	assert_eq(m.boat_of("wide_water").transform, home, "rebuilt in the same place")
	assert_eq([int(m.stats()["builds"]), int(m.stats()["frees"]), int(m.stats()["boats"])], [2, 1, 1], "two builds, one free, one boat")


func test_a_ridden_or_loose_boat_is_never_freed_and_never_doubled() -> void:
	var m: MooringsScript = _moorings()
	var at: Vector3 = _berth(m, "wide_water")
	m.settle(at)
	var skiff: Boat = m.boat_of("wide_water")
	var rider := Rider.new()
	_keep(rider)
	assert_true(skiff.board(rider), "boarded on the berth")
	assert_true(m.is_loose("wide_water"), "a ridden boat is loose even on its berth")
	assert_false(m.settle(FAR_OFF), "5 km away with a rider aboard: nothing is freed")
	assert_eq(m.boat_of("wide_water"), skiff, "the hull under the rider is the same hull")
	assert_eq(skiff.get_parent(), m as Node, "still a child of the moorings (never out of the tree)")
	# Sailed out of the Vale and beached off the Keel's shoulder, 1.1 km from the berth.
	var left_at := Vector3(-470.0, -12.3, 660.0)
	skiff.position = left_at
	rider.disembark()
	assert_false(skiff.is_ridden(), "the rider stepped off")
	assert_true(m.is_loose("wide_water"), "a boat left away from its berth is loose")
	m.settle(FAR_OFF)
	m.settle(left_at)
	assert_eq(m.boat_of("wide_water"), skiff, "walked away from and come back to: the same boat")
	assert_eq(skiff.position, left_at, "exactly where it was left")
	# Back at the berth while its boat is loose elsewhere: no second skiff.
	m.settle(at)
	assert_eq(m.boat_of("wide_water"), skiff, "the berth still owns the loose boat")
	assert_eq([m.get_child_count(), int(m.stats()["builds"]), int(m.stats()["boats"]), int(m.stats()["loose"])], [1, 1, 1, 1], "one boat built, one alive, loose: the berth did not build a duplicate")
	# Negative control: the same boat set back within the tolerance is at home, and distance frees it.
	skiff.position = m.home_of("wide_water").origin + Vector3(2.0, 0.0, 0.0)
	assert_true(m.is_loose("wide_water"), "2 m off the berth is loose")
	skiff.position = m.home_of("wide_water").origin + Vector3(1.0, 0.2, 0.0)
	assert_false(m.is_loose("wide_water"), "negative control: 1 m off the berth (and bobbing in y) is home")
	assert_true(m.settle(FAR_OFF), "negative control: an unridden boat at home is freed by distance")
	assert_null(m.boat_of("wide_water"), "so the hold above was the loose rule, not a stream that never frees")


func test_respawn_and_load_send_every_loose_boat_home() -> void:
	var m: MooringsScript = _moorings()
	var game: Node = _keep((load(GAME_SCRIPT) as GDScript).new())
	var save := FakeSave.new()
	_keep(save)
	game.state = game.State.PLAYING
	m.bind(game, save)
	var at: Vector3 = _berth(m, "wide_water")
	var home: Vector3 = m.home_of("wide_water").origin
	m.settle(at)
	var skiff: Boat = m.boat_of("wide_water")
	var rider := Rider.new()
	_keep(rider)
	skiff.board(rider)
	var at_sea := Vector3(-380.0, -12.3, 620.0)
	skiff.position = at_sea
	# The rider drowns beside the hull and wakes at a fire near the hanging bridge.
	game.respawn_point = at + Vector3(20.0, 3.0, 30.0)
	game.kill_player()
	assert_eq(skiff.position, at_sea, "negative control: dying alone moves nothing; the skiff is still at sea")
	game.respawn()
	assert_eq(m.boat_of("wide_water"), skiff, "after the respawn the berth has its boat")
	assert_true(skiff.position.is_equal_approx(home), "back on the berth (%s)" % str(skiff.position))
	assert_false(skiff.is_ridden(), "with nobody aboard")
	assert_eq(rider.stepped_off, 1, "the rider was put off once, through its own step off")
	assert_false(m.is_loose("wide_water"), "and it is at home again")
	# Left at sea again; this time the respawn point is out of the berth's range: the boat is freed, and
	# walking back to the berth finds exactly one, at home.
	skiff.position = at_sea
	game.respawn_point = at + Vector3(0.0, 0.0, m.free_radius + 100.0)
	game.kill_player()
	game.respawn()
	assert_null(m.boat_of("wide_water"), "respawned out of range: the stranded boat is gone, not left at sea")
	assert_eq(m.get_child_count(), 0, "nothing loose remains anywhere")
	m.settle(at)
	assert_true(m.boat_of("wide_water") != null and m.boat_of("wide_water").position.is_equal_approx(home) and m.get_child_count() == 1, "walking back to the berth finds one skiff on it")
	# A loaded game: the save holds no boats, so wherever one was, it is home when the save is applied.
	m.boat_of("wide_water").position = at_sea
	game.player_position = Vector3(RIVER_MOUTH.x, -11.0, RIVER_MOUTH.y)
	assert_true(m.is_loose("wide_water"), "negative control: loose until the save is loaded")
	save.loaded.emit()
	assert_null(m.boat_of("wide_water"), "loaded at the river mouth: the river skiff is not left at sea")
	assert_true(m.boat_of("river_mouth") != null and not m.is_loose("river_mouth"), "and the mouth skiff is on its berth for the player who loaded there")


func test_a_real_player_is_put_off_cleanly_when_its_boat_goes_home() -> void:
	var m: MooringsScript = _moorings()
	var game: Node = _keep((load(GAME_SCRIPT) as GDScript).new())
	game.state = game.State.PLAYING
	var player := PlayerController.new()
	_keep(player)
	player._inject(game)
	var at: Vector3 = _berth(m, "wide_water")
	m.settle(at)
	var skiff: Boat = m.boat_of("wide_water")
	assert_true(skiff.board(player), "the player boards the moored skiff")
	skiff.position = Vector3(-380.0, -12.3, 620.0)
	assert_false(m.settle(FAR_OFF), "the stream never takes the hull from under the player")
	assert_false(player._check_boat(), "so the player is never put overboard by streaming")
	assert_true(player.is_aboard(), "negative control: still aboard before the reset")
	m.reset(FAR_OFF)
	assert_false(player.is_aboard(), "reset far from the berth: the player is off the boat")
	assert_null(player.current_boat(), "holding no hull")
	assert_false(player._check_boat(), "and was stepped off, not found overboard on the next frame")
	assert_null(m.boat_of("wide_water"), "the hull is freed")


func test_no_site_carries_a_boat_any_more() -> void:
	var with_boat: Array[String] = []
	var props: int = 0
	for site: Dictionary in SiteRegistry.load_area("vale"):
		for raw: Variant in site.get("props", []):
			props += 1
			if raw is Dictionary and str((raw as Dictionary).get("scene", "")) == BOAT_SCENE:
				with_boat.append(str(site.get("id", "")))
	assert_true(props > 0, "the Vale's sites still carry props (the scan is looking at something)")
	assert_eq(with_boat, [] as Array[String], "no site lists the boat scene: a skiff on a site would be a second one, freed with its site")
	assert_true(ResourceLoader.exists(BOAT_SCENE) and ResourceLoader.exists(MooringsScript.SCENE) and MooringsScript.SCENE == BOAT_SCENE, "the moorings build the one boat scene")
