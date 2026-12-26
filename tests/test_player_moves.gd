extends "res://tests/test_case.gd"
## The captured moves of the player (PlayerMoves), whom a blow is meant for (PlayerAim) and keeping two bodies apart.

const PLAYER := "res://scenes/player/player.tscn"

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _foe(at: Vector3) -> Damageable:
	var foe := Damageable.new()
	foe.position = at
	foe.max_health = 10.0
	foe.sync_health()
	_nodes.append(foe)
	return foe


func test_every_captured_clip_is_in_the_library() -> void:
	if not ResourceLoader.exists(PlayerMoves.LIBRARY):
		return
	var library: AnimationLibrary = load(PlayerMoves.LIBRARY)
	var wanted: Array = PlayerMoves.SWAP.values() + PlayerMoves.CHAIN + PlayerMoves.BLOWS.keys()
	wanted += [PlayerMoves.SLOW[0], PlayerMoves.READY, PlayerMoves.SWIM, PlayerMoves.FLOAT]
	for name: String in wanted:
		assert_true(library.has_animation(name), "%s is there" % name)
	for name: String in PlayerMoves.BLOWS:
		if library.has_animation(name):
			var blow: Array = PlayerMoves.BLOWS[name]
			assert_true(float(blow[0]) < float(blow[1]) and float(blow[1]) < library.get_animation(name).length, "%s strikes inside its clip" % name)


func test_every_blow_can_be_asked_for() -> void:
	# a name with a slash is refused by the transition, and every swing then plays the first clip
	if not ResourceLoader.exists(PlayerMoves.LIBRARY):
		return
	var model: Node = (load("res://assets/models/characters/wanderer.glb") as PackedScene).instantiate()
	_nodes.append(model)
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	assert_true(PlayerMoves.attach(player), "the library hangs on the player")
	var blows: Array[StringName] = []
	for name: String in PlayerMoves.BLOWS:
		blows.append(PlayerMoves.clip(name))
	var stand: StringName = PlayerMoves.clip("Stand")
	var rig: PlayerAnimRig = PlayerAnimRig.build(player, stand, PlayerMoves.clip("Jog"), PlayerMoves.clip("Sprint"), stand, stand, stand, stand, blows, true)
	_nodes.append(rig.tree)
	var pick: AnimationNodeTransition = (rig.tree.tree_root as AnimationNodeBlendTree).get_node(&"AttackPick")
	assert_true(pick.allow_transition_to_self, "the same blow twice running starts afresh, not frozen on its last frame")
	for i: int in blows.size():
		assert_eq(pick.get_input_name(i), String(PlayerAnimRig.input_of(blows[i])), "%s has its own input" % blows[i])


func test_the_blade_arrives_when_the_blow_does() -> void:
	for name: String in PlayerMoves.BLOWS:
		var blow: Array = PlayerMoves.BLOWS[name]
		for windup: float in [0.1, 0.14, 0.34, 0.6]:
			var how: Dictionary = PlayerMoves.fit(name, 1.5, windup, 0.12, 0.3)
			assert_true(absf(float(how["cut"]) + float(how["rise"]) * windup - float(blow[1])) < 0.001, "%s lands at the end of a %.2f s wind-up" % [name, windup])
			assert_true(float(how["last"]) >= windup + 0.12, "%s is still showing through the hit" % name)


func test_light_blows_follow_one_another_and_start_again() -> void:
	assert_eq(PlayerMoves.chain(-1, INF), 0, "the first is the first")
	assert_eq(PlayerMoves.chain(0, 0.1), 1, "then the second")
	assert_eq(PlayerMoves.chain(1, 0.1), 2, "then the third")
	assert_eq(PlayerMoves.chain(2, 0.1), 0, "and round again")
	assert_eq(PlayerMoves.chain(1, 2.0), 0, "a pause begins it anew")


func test_feet_keep_pace_with_the_ground() -> void:
	assert_true(is_equal_approx(PlayerMoves.stride(1.0), 2.9), "a jog strides its own length")
	assert_true(PlayerMoves.stride(0.2) < PlayerMoves.stride(0.42) and PlayerMoves.stride(0.42) < PlayerMoves.stride(1.5), "faster gaits stride further")
	assert_true(is_equal_approx(PlayerMoves.gait_rate(0.0, 0.0, 0.5, 3.5), 1.0), "standing breathes in real time")
	assert_true(is_equal_approx(PlayerMoves.gait_rate(NAN, 1.0, 0.5, 3.5), 1.0), "no speed at all is standing")
	for speed: float in [1.8, 4.2, 5.5, 7.0]:
		var place: float = PlayerAnimator.locomotion_blend(speed, 4.2, 7.0)
		var rate: float = PlayerMoves.gait_rate(speed, place, 0.5, 3.5)
		assert_true(absf(rate * PlayerMoves.stride(place) - speed) < 0.01, "no slide at %.1f m/s" % speed)
		assert_true(rate < 1.7, "and no scurrying (%.2f)" % rate)


func test_a_blow_is_meant_for_whoever_is_in_front() -> void:
	var near: Damageable = _foe(Vector3(0.4, 0.0, -2.0))
	var far: Damageable = _foe(Vector3(0.0, 0.0, -3.2))
	var behind: Damageable = _foe(Vector3(0.0, 0.0, 1.0))
	var ahead := Vector3(0.0, 0.0, -1.0)
	assert_eq(PlayerAim.pick(Vector3.ZERO, ahead, 2.2, [far, behind, near]), near, "the nearer of two in front")
	assert_null(PlayerAim.pick(Vector3.ZERO, ahead, 2.2, [behind]), "never one behind the back")
	assert_eq(PlayerAim.pick(Vector3.ZERO, -ahead, 2.2, [near, far, behind]), behind, "unless turned that way")
	assert_null(PlayerAim.pick(Vector3.ZERO, ahead, 2.2, [_foe(Vector3(0.0, 0.0, -9.0))]), "nor one out of reach")
	assert_null(PlayerAim.pick(Vector3.ZERO, ahead, 2.2, [_foe(Vector3(0.0, 6.0, -1.0))]), "nor one on the floor above")
	near.take_damage(100.0, null)
	assert_eq(PlayerAim.pick(Vector3.ZERO, ahead, 2.2, [near, far]), far, "the dead are left alone")


func test_two_bodies_do_not_share_a_place() -> void:
	var into := Vector3(0.0, 0.0, -4.0)
	var free: Vector3 = PlayerMotion.apart(into, Vector3(0.0, 0.0, 3.0), 0.95)
	assert_eq(free, into, "nobody near changes nothing")
	var held: Vector3 = PlayerMotion.apart(into, Vector3(0.0, 0.0, 0.9), 0.95)
	assert_true(held.z >= 0.0, "walking into somebody stops (%s)" % held)
	var past: Vector3 = PlayerMotion.apart(Vector3(4.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.9), 0.95)
	assert_true(is_equal_approx(past.x, 4.0), "walking round them does not")
	assert_true(PlayerMotion.apart(Vector3.ZERO, Vector3(0.0, 0.0, 0.1), 0.95).length() <= 3.01, "and nobody is flung")
	assert_eq(PlayerMotion.apart(into, Vector3(0.0, 4.0, 0.2), 0.95), into, "one on the stair above is not in the way")
