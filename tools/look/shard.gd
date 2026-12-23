extends "res://tests/run_tests.gd"
## Half of the suite: file i belongs to shard (i % SHARDS). Each shard has its own APPDATA, so user:// never clashes.
func _find_test_files() -> Array[String]:
	var all: Array[String] = super()
	var n: int = int(OS.get_environment("SHARDS"))
	var k: int = int(OS.get_environment("SHARD"))
	var out: Array[String] = []
	for i: int in all.size():
		if i % n == k:
			out.append(all[i])
	print("SHARD %d/%d files=%d of %d" % [k, n, out.size(), all.size()])
	return out
