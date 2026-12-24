extends "res://tests/test_case.gd"
## E-TRAIL: a hunter that loses sight follows the path the player walked, and its own path home.

const Trail := preload("res://scripts/systems/enemies/enemy_trail.gd")
const NONE := Vector3(999, 999, 999)


## A wall along x = 0 from z = -5 to z = 5; the way round is past its ends.
func _wall_between(a: Vector3, b: Vector3) -> bool:
	if signf(a.x) == signf(b.x):
		return false
	var u: float = a.x / (a.x - b.x)
	return absf(lerpf(a.z, b.z, u)) < 5.0


func _walk(trail: Trail, legs: Array[Vector3]) -> void:
	for i: int in legs.size() - 1:
		for k: int in 40:
			trail.mark(legs[i].lerp(legs[i + 1], float(k) / 39.0))


func test_crumbs_lie_a_stride_apart_and_a_leap_starts_afresh() -> void:
	var trail := Trail.new()
	_walk(trail, [Vector3.ZERO, Vector3(20, 0, 0)])
	assert_true(trail.points.size() > 10 and trail.points.size() < 20, "one a stride (%d over 20 m)" % trail.points.size())
	for i: int in 500:
		trail.mark(Vector3(20.0 + float(i) * 2.0, 0, 0))
	assert_true(trail.points.size() <= Trail.KEEP, "the path is not kept for ever (%d)" % trail.points.size())
	trail.mark(Vector3(-400, 0, 0))
	assert_eq(trail.points.size(), 1, "through a gate the old path means nothing")


func test_it_comes_round_the_wall_by_the_way_the_player_went() -> void:
	var trail := Trail.new()
	_walk(trail, [Vector3(-3, 0, 0), Vector3(-3, 0, 7), Vector3(3, 0, 7), Vector3(3, 0, 0)])
	var at := Vector3(-4, 0, 0)
	var prey := Vector3(3, 0, 0)
	assert_true(_wall_between(at, prey), "the wall stands between them")
	var steps: int = 0
	while at.distance_to(prey) > 1.2 and steps < 400:
		var here: Vector3 = at
		var goal: Vector3 = trail.freshest(func(p: Vector3) -> bool: return not _wall_between(here, p), NONE)
		assert_true(goal != NONE, "there is always a crumb to make for")
		var next: Vector3 = at.move_toward(goal, 0.25)
		assert_false(_wall_between(at, next), "it does not walk through the wall")
		at = next
		steps += 1
	assert_true(at.distance_to(prey) <= 1.2, "and it gets there, in %d steps" % steps)


func test_it_goes_home_the_way_it_came() -> void:
	var trail := Trail.new()
	var home := Vector3(-3, 0, 0)
	_walk(trail, [home, Vector3(-3, 0, 7), Vector3(3, 0, 7), Vector3(3, 0, 0)])
	var at := Vector3(3, 0, 0)
	for i: int in 200:
		var here: Vector3 = at
		at = at.move_toward(trail.oldest(func(p: Vector3) -> bool: return not _wall_between(here, p), home), 0.25)
	assert_true(at.distance_to(home) < 1.2, "back at its post (%s)" % at)


func test_with_nothing_in_sight_it_says_so() -> void:
	var trail := Trail.new()
	assert_eq(trail.freshest(func(_p: Vector3) -> bool: return true, NONE), NONE, "no path, no crumb")
	_walk(trail, [Vector3.ZERO, Vector3(9, 0, 0)])
	assert_eq(trail.freshest(func(_p: Vector3) -> bool: return false, NONE), NONE, "a blind hunter has none either")


func test_a_track_keeps_it_hunting_longer_but_not_for_ever() -> void:
	var times: Array[float] = []
	for tracks: bool in [false, true]:
		var brain := EnemyBrain.new()
		brain.setup(EnemyTable.kind("ruined_soldier"), EnemyTable.moves("ruined_soldier"), 11)
		brain.state = EnemyBrain.State.CHASE
		brain.target_up = true
		brain.sees = false
		brain.tracks = tracks
		brain.distance = 10.0
		var t: float = 0.0
		while brain.state == EnemyBrain.State.CHASE and t < 120.0:
			brain.step(1.0 / 60.0)
			t += 1.0 / 60.0
		times.append(t)
	assert_true(times[1] > times[0] * 2.0, "with a track %.1f s, without %.1f s" % [times[1], times[0]])
	assert_true(times[1] < 60.0, "and then it goes home")
