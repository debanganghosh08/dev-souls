extends "res://tests/test_case.gd"
## The faces of the main women in play: the mouth moves while a line is said, the eyes close in a kiss, and all of
## them wear the close head the loading screen has prepared.

const Life := preload("res://scripts/systems/hero_life.gd")
const Women := preload("res://scripts/systems/people/women.gd")


func test_the_mouth_opens_and_closes_and_stays_in_range() -> void:
	var low: float = 1.0
	var high: float = 0.0
	var turns: int = 0
	var was: float = 0.0
	for i: int in 270:
		var now: float = Life.syllable(float(i) / 60.0)
		low = minf(low, now)
		high = maxf(high, now)
		turns += 1 if (now > 0.2) != (was > 0.2) else 0
		was = now
	assert_true(low >= 0.0 and high <= 0.8, "never wider than speech (%.2f to %.2f)" % [low, high])
	assert_true(high > 0.45 and low < 0.05, "it opens and it closes")
	assert_true(turns >= 14, "several syllables in a line of four and a half seconds (%d)" % turns)


func test_the_six_wear_the_close_head() -> void:
	for id: String in ["aurora", "diya", "riya", "sophie", "maya", "elara"]:
		assert_eq(str((Women.of(id)["look"] as Dictionary).get("hero", "")), id, "%s is seen close" % id)
		assert_true(int(Women.of(id).get("age", 0)) >= 25, "%s is a grown woman" % id)


func test_a_kiss_closes_her_eyes_and_opens_them_again() -> void:
	var source: String = FileAccess.get_file_as_string("res://scripts/systems/romance/embrace.gd")
	assert_true(source.contains("set_meta(&\"shut\", _hers.weight)"), "closed with the pose")
	assert_true(source.get_slice("func _exit_tree", 1).contains("remove_meta(&\"shut\")"), "and open when it is over")
