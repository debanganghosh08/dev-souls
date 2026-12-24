extends "res://tests/test_case.gd"
## Hand over hand up a ladder, a shield slung on a moving back, and a torch flame that stays on its torch.

const Pose := preload("res://scripts/systems/player_climb_pose.gd")
const Shield := preload("res://scripts/systems/offhand_shield.gd")
const Torch := preload("res://scripts/systems/offhand_torch.gd")


func test_two_opposite_limbs_always_hold() -> void:
	for i: int in 200:
		var t: float = float(i) * 0.037
		var held: Array[bool] = []
		for limb: int in 4:
			var rung: float = Pose.rung_of(limb, t)
			held.append(absf(rung - roundf(rung)) < 0.0001)
		assert_true((held[0] and held[3]) or (held[1] and held[2]), "a hand and the foot across from it hold at %.2f" % t)


func test_a_hand_that_holds_stays_on_its_rung_and_in_reach() -> void:
	for limb: int in 4:
		var last: float = Pose.rung_of(limb, 0.0)
		for i: int in 300:
			var t: float = float(i) * 0.02
			var rung: float = Pose.rung_of(limb, t)
			assert_true(rung >= last - 0.0001, "no limb goes back down while the body goes up")
			last = rung
			var above: float = rung * Pose.RUNG - t
			if limb < 2:
				assert_true(above > 1.15 and above < 2.15, "a hand between chest and full reach, was %.2f" % above)
			else:
				assert_true(above > -0.31 and above < 0.65, "a foot under the body, was %.2f" % above)


func test_a_limb_leaves_the_ladder_only_between_rungs() -> void:
	assert_true(Pose.off_rung(6.0, 0) < 0.001, "on the rung")
	assert_true(Pose.off_rung(7.0, 0) > 0.99, "half way to the next")
	assert_true(Pose.off_rung(8.0, 0) < 0.001, "on the next")


func test_the_pose_follows_the_climb_and_lets_go() -> void:
	var player: PlayerController = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	var bones: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	var pose: SkeletonModifier3D = Pose.on(bones, player)
	assert_not_null(pose, "the figure has every bone it needs")
	var climb: PlayerClimb = player.get_climb()
	climb.begin(PlayerClimb.path_from(Transform3D.IDENTITY, 6.0, 0.0, 0.7), false, 1.0)
	for _i: int in 40:
		pose.follow(climb, 1.0 / 60.0)
	assert_eq(pose.weight, 1.0, "the limbs are on the ladder")
	assert_true(pose.lean() < -0.1, "and the figure leans in to it")
	for limb: int in 4:
		assert_true(Pose.off_rung(pose._on[limb], limb) < 0.001, "one who stops has every limb on a rung")
	climb.release()
	for _i: int in 40:
		pose.follow(climb, 1.0 / 60.0)
	assert_eq(pose.weight, 0.0, "off the ladder the clips have the body again")
	player.free()


func test_the_flame_goes_with_the_torch() -> void:
	var flame: GPUParticles3D = Torch._build_flame()
	assert_true(flame.local_coords, "a sprint must not leave the flame behind")
	flame.free()


func test_a_slung_shield_has_a_place_without_a_figure() -> void:
	var shield: Node3D = Shield.new()
	assert_true(shield._on_back().is_equal_approx(Shield.slung()), "falls back to the standing pose")
	shield.free()
