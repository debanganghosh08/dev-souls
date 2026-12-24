extends "res://tests/test_case.gd"
## Eyes under trees (eye_adapt.gd): brighter in a wood by day, untouched in the open and at night.

const Eyes := preload("res://scripts/systems/eye_adapt.gd")


func test_open_ground_and_night_are_left_alone() -> void:
	assert_eq(Eyes.shade_of(0), 0.0, "no trees, no shade")
	assert_eq(Eyes.lift(0.0, 1.0), 1.0, "a meadow at noon keeps the tuned exposure")
	assert_eq(Eyes.lift(1.0, 0.0), 1.0, "a wood at night keeps the tuned exposure: that is what the torch is for")


func test_a_wood_by_day_is_brighter_but_never_doubled() -> void:
	assert_eq(Eyes.shade_of(40), 1.0, "a thicket is closed canopy")
	assert_true(Eyes.shade_of(6) > 0.0 and Eyes.shade_of(6) < 1.0, "the edge of a wood is between the two")
	var deep: float = Eyes.lift(1.0, 1.0)
	assert_true(deep > 1.5 and deep < 2.0, "deep shade is lifted by something a person would believe (%.2f)" % deep)


func test_the_vale_has_eyes_wired_to_real_nodes() -> void:
	var text: String = FileAccess.get_file_as_string("res://scenes/levels/vale.tscn")
	assert_true(text.contains("res://scripts/systems/eye_adapt.gd"), "the Vale carries the node")
	assert_true(FileAccess.get_file_as_string("res://scenes/environment/sky.tscn").contains("type=\"WorldEnvironment\""), "and there is an environment for it to write")
