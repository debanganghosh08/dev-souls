extends "res://tests/test_case.gd"
## Arriving somewhere new (a gate, a death, a loaded game): the grass round the player stands before the screen
## clears, and one call makes the ground, the streams and the grass ready in that order.

const FAR := Vector3(-300.0, 0.0, 790.0)

var _grass: Grass


class LevelStub extends Node3D:
	var log: PackedStringArray = []

	func _settle_streams(_at: Vector3) -> void:
		log.append("streams")

	func settle_grass(_at: Vector3) -> void:
		log.append("grass")


func setup() -> void:
	_grass = Grass.new()
	_grass.auto_build = false
	_grass.data_path = "res://data/grass/vale.json"
	_grass.radius = 60.0
	_grass.cell_size = 15.0
	_grass.density = 1.3
	_grass.bind_heightfield(Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json"))))
	_grass.rebuild()


func teardown() -> void:
	_grass.free()


func test_a_frame_of_play_leaves_new_ground_bare_and_settling_does_not() -> void:
	_grass.step(FAR)
	assert_true(_grass.unfilled_within(FAR, 45.0) > 10, "one frame plants next to nothing (%d cells bare)" % _grass.unfilled_within(FAR, 45.0))
	_grass.settle(FAR)
	assert_eq(_grass.unfilled_within(FAR, 45.0), 0, "every cell the player can see is planted (delete the loop in settle: caught)")
	assert_true(_grass.instance_count() > 5000, "and it is a field, not a few blades (%d)" % _grass.instance_count())


func test_settling_twice_and_moving_on_still_works() -> void:
	var next: Vector3 = FAR + Vector3(120.0, 0.0, 0.0)
	_grass.settle(FAR)
	_grass.settle(next)
	assert_eq(_grass.unfilled_within(next, 45.0), 0, "a second journey is planted too")


func test_the_level_is_made_ready_streams_first_then_grass() -> void:
	var level := LevelStub.new()
	var player := Node3D.new()
	level.add_child(player)
	WaygateTravel.make_ready(player, FAR)
	assert_eq(",".join(level.log), "streams,grass", "the trees come first: grass clusters round them")
	level.free()


func test_every_long_move_asks_for_it() -> void:
	assert_true(FileAccess.get_file_as_string("res://scripts/main.gd").count("WaygateTravel.make_ready(") == 2, "a new game and a loaded one")
	assert_true(FileAccess.get_file_as_string("res://scenes/levels/vale.gd").contains("_game.respawned.connect(_on_respawned)"), "a death")
