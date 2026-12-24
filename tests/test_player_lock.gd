extends "res://tests/test_case.gd"
## Keeping an eye on one enemy: whom it falls on, where the camera and the legs go, and the wiring in the scene.

const PLAYER := "res://scenes/player/player.tscn"
const AHEAD := Vector3(0.0, 0.0, -1.0)

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func test_the_key_is_bound_and_the_scene_carries_it() -> void:
	assert_true(InputMap.has_action(PlayerLock.ACTION), "project.godot binds the lock")
	var player: Node = (load(PLAYER) as PackedScene).instantiate()
	_nodes.append(player)
	var lock: PlayerLock = player.get_node_or_null(^"Lock") as PlayerLock
	assert_not_null(lock, "the player has one")
	if lock != null:
		assert_false(lock.locked(), "and begins with an eye on nobody")


func test_the_eye_falls_on_whoever_is_nearest_the_middle() -> void:
	var middle: float = PlayerLock.cost_of(Vector3(0.5, 0.0, -9.0), AHEAD, 0.0, 55.0)
	var edge: float = PlayerLock.cost_of(Vector3(5.0, 0.0, -5.0), AHEAD, 0.0, 55.0)
	assert_true(middle < edge, "the one looked at, though farther off")
	assert_eq(PlayerLock.cost_of(Vector3(0.0, 0.0, 6.0), AHEAD, 0.0, 55.0), INF, "never one behind the camera")


func test_a_flick_passes_it_to_that_side_only() -> void:
	var right := Vector3(2.0, 0.0, -6.0)
	var left := Vector3(-2.0, 0.0, -6.0)
	assert_true(PlayerLock.cost_of(right, AHEAD, 1.0, 55.0) < INF, "a flick to the right finds the one on the right")
	assert_eq(PlayerLock.cost_of(left, AHEAD, 1.0, 55.0), INF, "and not the one on the left")
	assert_true(PlayerLock.cost_of(left, AHEAD, -1.0, 55.0) < INF, "the other way finds the other")


func test_the_legs_go_with_the_walk_and_the_chest_stays() -> void:
	var on: Array = PlayerStrafe.stance(AHEAD, AHEAD * 4.0)
	assert_true(absf(on[0]) < 0.001 and on[1] == 1.0, "straight ahead is a plain walk")
	var back: Array = PlayerStrafe.stance(AHEAD, -AHEAD * 4.0)
	assert_true(absf(back[0]) < 0.001 and on[1] != back[1], "straight back is the same walk backward")
	var left: Array = PlayerStrafe.stance(AHEAD, Vector3(-4.0, 0.0, 0.0))
	var right: Array = PlayerStrafe.stance(AHEAD, Vector3(4.0, 0.0, 0.0))
	assert_true(left[0] > 0.5 and right[0] < -0.5, "sideways turns the hips that way (%.2f, %.2f)" % [left[0], right[0]])
	assert_true(absf(left[0]) <= deg_to_rad(PlayerStrafe.MOST_DEG) + 0.001, "never past what a back can do")
	assert_eq(PlayerStrafe.stance(AHEAD, Vector3.ZERO), [0.0, 1.0], "standing is square on")


func test_the_camera_looks_down_on_a_man_and_up_at_a_giant() -> void:
	var man: float = CameraRig.held_pitch(3.0, -0.4, -13.0)
	var giant: float = CameraRig.held_pitch(3.0, 1.6, -13.0)
	assert_true(man < deg_to_rad(-10.0), "down on level ground")
	assert_true(giant > man + 0.15, "higher for something tall")
	assert_true(CameraRig.held_pitch(0.3, 40.0, -13.0) <= deg_to_rad(14.01) and CameraRig.held_pitch(0.3, -40.0, -13.0) >= deg_to_rad(-38.01), "inside its limits")


func test_the_camera_gives_way_to_a_wall_at_the_shoulder() -> void:
	assert_eq(CameraRig.side_step(1.0, 0.25, 0.016), 0.25, "in at once, or it is inside the wall for a moment")
	var out: float = CameraRig.side_step(0.25, 1.0, 0.016)
	assert_true(out > 0.25 and out < 0.35, "out again gently (%.2f)" % out)
	assert_eq(CameraRig.side_step(1.0, 1.0, 0.016), 1.0, "and not at all in the open")
