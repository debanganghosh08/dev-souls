extends "res://tests/test_case.gd"
## A headless SaveGame never writes the player's real slot (27 Nov): tests launch levels as headless child
## processes, and those children used to autosave a blank game over user://save_slot_0.json on every run.

const SaveScript := preload("res://scripts/autoloads/save_game.gd")


func test_a_headless_save_game_moves_off_the_real_slot() -> void:
	assert_eq(DisplayServer.get_name(), "headless", "the suite runs headless, so _ready's rule applies here")
	var save: Node = SaveScript.new()
	assert_eq(save.slot_path, SaveScript.SAVE_PATH, "negative control: before _ready the slot is the real one")
	save._inject(save, save, save)  # non-null, so _ready does not look up autoloads outside a tree
	save._ready()
	assert_eq(save.slot_path, SaveScript.HEADLESS_SLOT, "after _ready, headless, it is the headless slot")
	assert_ne(save.slot_path, SaveScript.SAVE_PATH, "and not the player's")
	save.free()


func test_a_slot_already_redirected_is_left_alone() -> void:
	var save: Node = SaveScript.new()
	save.use_slot_path("user://some_test_slot.json")
	save._inject(save, save, save)  # non-null, so _ready does not look up autoloads outside a tree
	save._ready()
	assert_eq(save.slot_path, "user://some_test_slot.json", "a test's own redirect wins over the headless default")
	save.free()
