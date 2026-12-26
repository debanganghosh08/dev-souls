extends "res://tests/test_case.gd"
## The game waits for what it reads off the main thread before it closes (reading.gd, main.gd _quit).
const Reading := preload("res://scripts/systems/reading.gd")


func test_nothing_new_is_read_once_the_game_closes() -> void:
	Reading.close()
	assert_eq(Reading.request("res://icon.svg"), ERR_UNAVAILABLE, "a closing game reads no more")
	assert_false(Reading.busy(), "and has nothing left to wait for")
	Reading.open_again()


func test_every_reader_asks_through_reading() -> void:
	for path: String in ["res://scripts/main.gd", "res://scripts/systems/hero.gd", "res://scripts/systems/level_dressing.gd", "res://scripts/systems/people/look_ahead.gd"]:
		assert_false(FileAccess.get_file_as_string(path).contains("load_threaded_request"), "%s asks through reading.gd" % path)
		assert_true(FileAccess.get_file_as_string(path).contains("Reading.request("), "%s reads ahead" % path)


func test_the_window_and_the_menu_close_the_same_way() -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	assert_true(main.contains("auto_accept_quit = false"), "the X of the window does not cut the readers off")
	assert_true(main.contains("NOTIFICATION_WM_CLOSE_REQUEST"), "it is answered by the game")
	assert_eq(main.count("get_tree().quit()"), 1, "one way out")
