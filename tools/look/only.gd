extends "res://tests/run_tests.gd"
## Runs only the files named in env ONLY (comma separated).
func _find_test_files() -> Array[String]:
	var out: Array[String] = []
	for n: String in OS.get_environment("ONLY").split(",", false):
		out.append("res://tests/" + n.strip_edges())
	return out
