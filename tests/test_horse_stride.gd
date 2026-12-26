extends "res://tests/test_case.gd"
## The rule that keeps a horse's hooves on the ground: how much longer a step has to be for its speed, and where a
## hoof goes for it. The look of it is a matter for the pictures.

const Stride := preload("res://scripts/systems/horse_stride.gd")
const Horse := preload("res://scripts/systems/horse.gd")


func _tune() -> Dictionary:
	var out: Dictionary = Horse.DEFAULTS.duplicate()
	out.merge((JSON.parse_string(FileAccess.get_file_as_string("res://data/horses.json")) as Dictionary)["ride"], true)
	return out


func test_a_planted_hoof_goes_back_as_fast_as_the_horse_goes_on() -> void:
	var t: Dictionary = _tune()
	for pace: String in ["walk", "canter", "gallop"]:
		var speed: float = float(t[pace])
		var clip: StringName = Horse.gait_clip(speed, t)
		var rate: float = Horse.gait_rate(speed, t)
		var by: Vector2 = Stride.lengthen(clip, speed, rate)
		for i: int in 2:
			var row: Array = Stride.STEPS[clip][i]
			var step: float = float(row[0]) * rate * 0.01
			var middle: float = float(row[1])
			var made: float = Stride.place(middle + step, by[i], middle, float(row[2])) - Stride.place(middle, by[i], middle, float(row[2]))
			assert_true(absf(made / 0.01 - speed) < speed * 0.08, "%s, pair %d: %.2f m/s under %.2f" % [pace, i, made / 0.01, speed])


func test_a_step_grows_with_the_speed_and_has_its_limits() -> void:
	assert_true(Stride.lengthen(&"Gallop", 13.0, 1.4).x > Stride.lengthen(&"Gallop", 8.0, 1.4).x, "faster is longer")
	assert_eq(Stride.lengthen(&"Gallop", 90.0, 1.0), Vector2.ONE * Stride.LONGEST, "never past what a leg can reach")
	assert_eq(Stride.lengthen(&"Walk", 0.1, 1.0), Vector2.ONE * Stride.SHORTEST, "nor to nothing")
	assert_eq(Stride.lengthen(&"Idle", 1.0, 1.0), Vector2.ONE, "standing is left alone")
	assert_eq(Stride.lengthen(&"Walk", 1.0, 0.0), Vector2.ONE, "and a stopped clip")


func test_a_hoof_in_the_air_does_not_fly_out_and_never_jumps() -> void:
	var last: float = Stride.place(-1.2, 2.0, -0.58, 0.17)
	var z: float = -1.2
	while z < 0.0:
		z += 0.01
		var now: float = Stride.place(z, 2.0, -0.58, 0.17)
		assert_true(now > last and now - last < 0.021, "one way and without a jump at %.2f" % z)
		last = now
	assert_true(absf(Stride.place(-1.2, 2.0, -0.58, 0.17) + 1.2) < 0.12, "the farthest reach stays near what it was")
