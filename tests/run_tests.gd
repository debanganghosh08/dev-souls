extends SceneTree
## Headless runner: godot --headless --script tests/run_tests.gd. No autoloads exist here; tests instance scripts.

const TESTS_DIR := "res://tests"


## _initialize, not _init: the autoloads are added to root after the main loop is constructed, so in _init
## SaveGame does not exist yet and cannot be redirected.
func _initialize() -> void:
	# The autoloads exist under --script, and every Interactable.interact() autosaves through SaveGame. Before
	# 27 Nov this runner wrote a blank new-game state over the player's real user://save_slot_0.json on every
	# run. Point SaveGame at a scratch slot first, and say so, so the suite can never touch the owner's save.
	var save: Node = root.get_node_or_null(^"SaveGame")
	if save != null and save.has_method(&"use_slot_path"):
		save.call(&"use_slot_path", "user://test_runner_slot.json")
		print("run_tests: SaveGame slot redirected to %s" % str(save.get(&"slot_path")))
	else:
		print("run_tests: SaveGame autoload not found; the real slot is not redirected")
	var passed: int = 0
	var failed: int = 0
	var later: Array[String] = [] # a file with `const NEEDS_TREE := true` runs after all others, when nodes can enter the tree
	for path: String in _find_test_files():
		if (load(path) as GDScript).get_script_constant_map().has("NEEDS_TREE"):
			later.append(path)
			continue
		var result: Vector2i = _run_file(path)
		passed += result.x
		failed += result.y
	if not later.is_empty():
		await process_frame
	for path: String in later:
		var result: Vector2i = _run_file(path)
		passed += result.x
		failed += result.y
	print("PASS %d / FAIL %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _find_test_files() -> Array[String]:
	var out: Array[String] = []
	for name: String in DirAccess.get_files_at(TESTS_DIR):
		if name.begins_with("test_") and name.ends_with(".gd") and name != "test_case.gd":
			out.append(TESTS_DIR + "/" + name)
	out.sort()
	return out


func _run_file(path: String) -> Vector2i:
	var script: GDScript = load(path)
	var case: TestCase = script.new()
	if case.has_method("setup"):
		case.call("setup")
	var passed: int = 0
	var failed: int = 0
	for method: Dictionary in script.get_script_method_list():
		var name: String = method["name"]
		if not name.begins_with("test_"):
			continue
		var before: int = case.failures.size()
		case._begin(name)
		case.call(name)
		# A test that reached no assertion did not test anything. Usually that means a GDScript runtime
		# error aborted it part-way, which raises nothing this runner can catch and used to count as a pass.
		if case.assertions == 0:
			case._fail("reached no assertion — it errored, or it asserts nothing")
		if case.failures.size() == before:
			passed += 1
		else:
			failed += 1
	if case.has_method("teardown"):
		case.call("teardown")
	print("%s: %d passed, %d failed" % [path.get_file(), passed, failed])
	for msg: String in case.failures:
		print("  FAIL %s" % msg)
	return Vector2i(passed, failed)
