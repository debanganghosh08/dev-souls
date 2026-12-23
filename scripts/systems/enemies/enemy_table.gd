class_name EnemyTable
extends RefCounted
## Reads data/enemies.json once and hands out kinds, their moves, clip timings and gear.

const PATH := "res://data/enemies.json"

static var _data: Dictionary = {}
static var _moves: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = read(PATH)
	return _data


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("EnemyTable: %s missing" % path)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		push_warning("EnemyTable: %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	return json.data


static func kinds() -> Array:
	return (data().get("kinds", {}) as Dictionary).keys()


static func has_kind(id: String) -> bool:
	return (data().get("kinds", {}) as Dictionary).has(id)


static func kind(id: String) -> Dictionary:
	return (data().get("kinds", {}) as Dictionary).get(id, {})


static func gear() -> Dictionary:
	return data().get("gear", {})


## {hold, hit, native, mps} of a clip; empty when it needs nothing said.
static func clip(name: String) -> Dictionary:
	return (data().get("clips", {}) as Dictionary).get(name, {})


## The kind's moves, shared by every enemy of it (moves hold no state).
static func moves(id: String) -> Array[EnemyMove]:
	if not _moves.has(id):
		_moves[id] = parse_moves(kind(id).get("moves", []))
	return _moves[id]


static func parse_moves(raw: Array) -> Array[EnemyMove]:
	var out: Array[EnemyMove] = []
	for entry: Dictionary in raw:
		out.append(EnemyMove.from_dict(entry, clip(str(entry.get("clip", "")))))
	for move: EnemyMove in out:
		for i: int in out.size():
			if move.next != "" and out[i].id == move.next:
				move.next_index = i
	return out
