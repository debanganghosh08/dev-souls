extends "res://tests/test_case.gd"
## The Vale does things by itself (world_events.gd): what may happen when, what it brings, and that the data names
## only things there are.

const Events := preload("res://scripts/systems/world_events.gd")
const DATA := "res://data/events.json"

var _rows: Array = []


func setup() -> void:
	_rows = EnemyTable.read(DATA).get("events", [])


func test_every_row_names_things_there_are() -> void:
	assert_true(_rows.size() >= 5, "at least five things can happen")
	var known: Dictionary = {}
	for path: String in ["res://data/items.json", "res://data/items_gear.json"]:
		var data: Dictionary = EnemyTable.read(path)
		known.merge(data.get("items", data))
	var ids: Dictionary = {}
	for row: Dictionary in _rows:
		assert_false(ids.has(row["id"]), "%s is there once" % row["id"])
		ids[row["id"]] = true
		assert_true(["rescue", "hunt", "raid", "star"].has(row["kind"]), "%s is a kind the script knows" % row["kind"])
		assert_true(float(row["near"]) < float(row["far"]), "%s: near is nearer than far" % row["id"])
		assert_false((row["say"] as Array).is_empty(), "%s is told of" % row["id"])
		for kind: String in row.get("enemies", {}):
			assert_false(EnemyTable.kind(kind).is_empty(), "%s is an enemy" % kind)
		for gift: String in row.get("gifts", []):
			assert_true(known.has(gift), "%s is an item" % gift)


func test_the_hour_and_the_rest_decide_what_may_happen() -> void:
	var ids := func(rows: Array) -> Array: return rows.map(func(row: Dictionary) -> String: return row["id"])
	var noon: Array = ids.call(Events.possible(_rows, 12.0, 0.0, {}, 500.0))
	assert_eq(noon, ["road"], "by day there is only trouble on the road")
	var night: Array = ids.call(Events.possible(_rows, 23.5, 0.0, {}, 500.0))
	assert_true(night.has("rising") and night.has("wolves") and night.has("star"), "the night has more")
	assert_false(night.has("raid"), "nobody raids an empty field")
	assert_true((ids.call(Events.possible(_rows, 19.0, 0.0, {}, 30.0)) as Array).has("raid"), "but a village at dusk")
	assert_false((ids.call(Events.possible(_rows, 12.0, 1.0, {"road": 4.0}, 500.0)) as Array).has("road"), "not twice in a row")
	assert_true((ids.call(Events.possible(_rows, 12.0, 4.5, {"road": 4.0}, 500.0)) as Array).has("road"), "later it may again")


func test_picking_follows_the_weights() -> void:
	var rows: Array = [{"id": "a", "weight": 1}, {"id": "b", "weight": 3}]
	assert_eq(Events.pick(rows, 0.1)["id"], "a", "a low roll")
	assert_eq(Events.pick(rows, 0.3)["id"], "b", "past the first weight")
	assert_eq(Events.pick(rows, 1.0)["id"], "b", "the highest roll")
	assert_true(Events.pick([], 0.5).is_empty(), "nothing to pick from")


func test_a_muster_stays_within_its_numbers() -> void:
	var rng := RandomNumberGenerator.new()
	for i: int in 40:
		rng.seed = i
		for row: Dictionary in _rows:
			var count: int = Events.muster(row, rng).size()
			assert_true(count <= 5, "%s brings %d, never a crowd" % [row["id"], count])
			assert_true(count >= 1 or row["kind"] == "star", "%s brings somebody" % row["id"])


func test_directions_are_the_maps() -> void:
	assert_eq(Events.bearing(Vector2.ZERO, Vector2(0, -10)), "north", "up the map")
	assert_eq(Events.bearing(Vector2.ZERO, Vector2(10, 0)), "east", "right on the map")
	assert_eq(Events.bearing(Vector2(5, 5), Vector2(-5, 15)), "south-west", "from where one stands")


func test_there_are_paths_to_happen_on() -> void:
	var spots: PackedVector2Array = Events.spots_of(EnemyTable.read("res://data/areas/vale_paths.json"))
	assert_true(spots.size() > 1000, "%d points of paths" % spots.size())
