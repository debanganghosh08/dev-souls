extends "res://tests/test_case.gd"
## Horses (W23-E). The runner has no tree and no physics, so a gallop cannot be stepped here; what is pinned is every
## rule the ride is built from (the speed asked for, the turning circle, the clip and rate that keep the hooves on
## the ground, the braking distance it looks ahead by), the hand-off with a bare PlayerController, what the saddle
## changes for Melee, what a save's flags say about the horses, and the data. Feel is seen in the level, not here.

const Horse := preload("res://scripts/systems/horse.gd")
const Horses := preload("res://scripts/systems/horses.gd")
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const START := Vector2(48.9, 75.6)

var _nodes: Array[Node] = []


func teardown() -> void:
	for n: Node in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _tune() -> Dictionary:
	var t: Dictionary = Horse.DEFAULTS.duplicate()
	t.merge(Horses.read(Horses.PATH).get("ride", {}), true)
	return t


func _horse(wild: bool = false) -> CharacterBody3D:
	var data: Dictionary = Horses.read(Horses.PATH)
	var made: CharacterBody3D = Horse.new()
	made.setup("test", data["coats"]["bay"], {"Tack": true}, data.get("ride", {}), wild)
	_nodes.append(made)
	return made


func _player() -> PlayerController:
	var player := PlayerController.new()
	var game: Node = (load(GAME_SCRIPT) as GDScript).new()
	game.state = game.State.PLAYING
	player._inject(game)
	_nodes.append(player)
	_nodes.append(game)
	return player


func test_data_has_six_coats_and_a_first_horse_near_the_start() -> void:
	var data: Dictionary = Horses.read(Horses.PATH)
	var coats: Dictionary = data.get("coats", {})
	for id: String in ["bay", "black", "dapple", "chestnut", "palomino", "piebald"]:
		assert_true(coats.has(id), "coat %s is in data/horses.json" % id)
		assert_true(coats.get(id, {}).has("body") and coats.get(id, {}).has("mane"), "coat %s names its body and mane colours" % id)
	var posts: Array = data.get("posts", [])
	assert_true(posts.size() >= 6, "there are horses beyond the first: stables and a wild herd")
	var first: Dictionary = posts[0]
	var at := Vector2(float(first["at"][0]), float(first["at"][1]))
	assert_true(at.distance_to(START) <= 60.0, "the first horse stands within 60 m of where a journey begins (%.0f m)" % at.distance_to(START))
	assert_false(bool(first.get("wild", false)), "the first horse is free to ride, not wild")
	var seen: Dictionary = {}
	var wild: int = 0
	for post: Dictionary in posts:
		assert_false(seen.has(post["id"]), "post id %s is used once" % post["id"])
		seen[post["id"]] = true
		assert_true(coats.has(str(post.get("coat", ""))), "post %s wears a coat that exists" % post["id"])
		wild += 1 if bool(post.get("wild", false)) else 0
	assert_true(wild >= 3, "a wild herd is at least three horses")


func test_gallop_outruns_the_sprint_and_gaits_rise_in_order() -> void:
	var t: Dictionary = _tune()
	var player := PlayerController.new()
	_nodes.append(player)
	assert_true(float(t["gallop"]) >= 12.0 and float(t["gallop"]) > player.sprint_speed * 1.5, "a gallop leaves a sprinter well behind")
	assert_true(float(t["walk"]) < float(t["trot"]) and float(t["trot"]) < float(t["canter"]) and float(t["canter"]) < float(t["gallop"]), "walk < trot < canter < gallop")


func test_wanted_speed() -> void:
	var t: Dictionary = _tune()
	assert_eq(Horse.wanted_speed(false, 0.0, true, false, false, t), 0.0, "no wish, no speed: it comes to a stand")
	assert_eq(Horse.wanted_speed(true, 1.0, false, false, false, t), float(t["canter"]), "straight ahead is a canter")
	assert_eq(Horse.wanted_speed(true, 1.0, true, false, false, t), float(t["gallop"]), "sprint held is a gallop")
	assert_eq(Horse.wanted_speed(true, 1.0, true, true, false, t), float(t["walk"]), "the walk key holds it to a walk even with sprint held")
	assert_eq(Horse.wanted_speed(true, 1.0, true, false, true, t), float(t["trot"]), "in the shallows it wades at no more than a trot")
	assert_true(Horse.wanted_speed(true, 0.0, true, false, false, t) < float(t["gallop"]) * 0.5, "a wish abeam slows it: it does not gallop through a hard turn")
	assert_true(Horse.wanted_speed(true, -1.0, true, false, false, t) <= float(t["walk"]), "a wish astern turns it about at a walk")


func test_turning_circle_grows_with_speed() -> void:
	var t: Dictionary = _tune()
	var slow: float = Horse.turn_rate(float(t["walk"]), float(t["turn_slow"]), float(t["turn_fast"]), float(t["gallop"]))
	var fast: float = Horse.turn_rate(float(t["gallop"]), float(t["turn_slow"]), float(t["turn_fast"]), float(t["gallop"]))
	assert_true(fast < slow, "it turns slower at a gallop than at a walk")
	assert_true(float(t["gallop"]) / fast >= 10.0, "the circle at a gallop is at least 10 m in radius (%.1f)" % (float(t["gallop"]) / fast))
	assert_true(float(t["walk"]) / slow <= 1.0, "at a walk it turns nearly on the spot")


func test_stride_keeps_the_hooves_on_the_ground() -> void:
	var t: Dictionary = _tune()
	assert_eq(Horse.gait(0.0, t)[0], &"Idle", "standing is the idle clip")
	var walk: Array = Horse.gait(float(t["walk"]), t)
	assert_eq(walk[0], &"Walk", "a walk plays the walk")
	assert_true(absf(float(walk[1]) * float(t["walk_mps"]) - float(t["walk"])) < 0.01, "the walk clip runs at the rate its hooves need")
	for pace: String in ["canter", "gallop"]:
		var how: Array = Horse.gait(float(t[pace]), t)
		assert_eq(how[0], &"Gallop", "%s plays the gallop clip" % pace)
		var planted: float = float(how[1]) * float(t["gallop_mps"])
		assert_true(absf(planted - float(t[pace])) / float(t[pace]) < 0.12, "at a %s the hooves slide by under 12%% (clip %.1f m/s for %.1f)" % [pace, planted, float(t[pace])])


func test_it_looks_ahead_by_its_braking_distance() -> void:
	var t: Dictionary = _tune()
	assert_eq(Horse.braking(0.0, float(t["brake"])), 0.0, "a standing horse needs no room")
	var room: float = Horse.braking(float(t["gallop"]), float(t["brake"]))
	assert_true(room > 6.0 and room < 16.0, "from a gallop it pulls up in %.1f m: far enough to have weight, near enough to trust" % room)


func test_mount_and_dismount_hand_off() -> void:
	var player: PlayerController = _player()
	var horse: CharacterBody3D = _horse()
	horse.position = Vector3(10.0, 2.0, -4.0)
	assert_true(horse.board(player), "a tame horse takes a rider")
	assert_true(player.is_aboard() and player.is_riding(), "the controller knows it is in a saddle")
	assert_eq(horse.rider(), player, "the horse knows its rider")
	assert_false(horse.board(player), "nobody mounts a horse that is ridden")
	var seat: Vector3 = horse.seat_position()
	assert_true(seat.y > horse.position.y + 0.4 and seat.y < horse.position.y + 1.0, "the rider's feet hang between the ground and the saddle")
	assert_true(horse.saddle().has("stirrup") and horse.saddle().has("hands"), "the saddle says where feet and hands go")
	assert_true(player.disembark(), "the rider steps down")
	assert_false(player.is_aboard(), "and is on foot again")
	assert_null(horse.rider(), "the horse is free")
	assert_true(Vector2(player.position.x - 10.0, player.position.z + 4.0).length() > 0.8, "the rider lands beside the horse, not inside it")


func test_a_wild_horse_must_be_calmed_first() -> void:
	var player: PlayerController = _player()
	var horse: CharacterBody3D = _horse(true)
	assert_false(horse.board(player), "a wild horse takes no rider")
	for i: int in int(_tune()["calm_presses"]):
		horse._calm_wait = 0.0
		horse.use(player)
	assert_false(horse.wild, "after enough quiet touches it is calm")
	assert_true(horse.board(player), "and can be ridden")


func test_badly_hurt_riders_fall() -> void:
	assert_false(PlayerController.thrown_by(8.0, 0.9, 100.0), "a scratch does not unseat a healthy rider")
	assert_true(PlayerController.thrown_by(30.0, 0.7, 100.0), "a heavy blow does")
	assert_true(PlayerController.thrown_by(5.0, 0.25, 100.0), "any blow unseats a rider who is badly hurt")


func test_melee_from_the_saddle() -> void:
	var melee := Melee.new()
	_nodes.append(melee)
	var horse := Damageable.new()
	var foe := Damageable.new()
	_nodes.append(horse)
	_nodes.append(foe)
	foe.position = Vector3(1.4, -0.55, 0.0)
	melee.mount = horse
	melee.mounted_drop = 0.55
	melee._hit_this_swing.clear()
	assert_eq(melee.apply_hits([horse, foe], Vector3(0.0, -0.55, 0.0), Vector3.RIGHT), 1, "a blow to the side meets the foe there and never the mount")
	assert_true(foe.health_fraction() < 1.0, "the foe beside the horse is hurt")
	assert_eq(horse.health_fraction(), 1.0, "the mount is not")
	assert_false(melee.try_attack(true), "no heavy blow from the saddle")


func test_flags_carry_the_horses_through_a_save() -> void:
	var flag: StringName = Horses.at_flag("first", Vector3(-123.44, 7.0, 56.78), deg_to_rad(90.0))
	var said: Dictionary = Horses.from_flags([&"door/open", &"horse/mine/first", flag, &"horse/tame/wild_bay"])
	assert_eq(said["mine"], "first", "whose horse it is")
	assert_true(said["at"].has("first"), "where it was left")
	assert_true(absf(float(said["at"]["first"][0]) + 123.4) < 0.06 and absf(float(said["at"]["first"][1]) - 56.8) < 0.06, "to a tenth of a metre")
	assert_eq(float(said["at"]["first"][2]), 90.0, "and which way it faced")
	assert_eq(said["tame"], ["wild_bay"], "and which wild ones were calmed")
	assert_eq(Horses.from_flags([])["mine"], "", "a new journey has no horse of its own yet")


func test_posts_stream_with_hysteresis() -> void:
	assert_true(Horses.wanted(100.0, false, 120.0, 160.0), "a horse is built inside the near radius")
	assert_false(Horses.wanted(140.0, false, 120.0, 160.0), "not between the radii")
	assert_true(Horses.wanted(140.0, true, 120.0, 160.0), "but one already standing stays until the far radius")
	assert_false(Horses.wanted(170.0, true, 120.0, 160.0), "and goes beyond it")
