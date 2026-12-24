extends "res://tests/test_case.gd"
## The ledge down into the pit at Wyrdhollow: whoever falls in can walk out, and the houses on the rim
## stand on the ground they were laid out for.

const Graded := preload("res://scripts/systems/graded_path.gd")
const VALE := "res://data/areas/vale.json"
const HOUSES := "res://data/sites/vale_hidden.json"
## The player's floor limit is 45 degrees.
const WALKABLE := 38.0

var _data: Dictionary = {}
var _hf: Heightfield


func setup() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(VALE))
	_hf = Heightfield.from_dict(_data)


func test_the_ledge_can_be_walked_from_the_rim_to_the_floor() -> void:
	var line: PackedVector3Array = _hf.graded().ways()[0]["line"]
	assert_true(line[0].y - line[line.size() - 1].y > 14.0, "it goes all the way down")
	for i: int in line.size() - 1:
		for k: int in 8:
			var at: Vector3 = line[i].lerp(line[i + 1], k / 8.0)
			var across: Vector3 = (line[i + 1] - line[i]).cross(Vector3.UP).normalized()
			for side: float in [-1.2, 0.0, 1.2]:
				var q: Vector3 = at + across * side
				assert_true(_hf.slope_at(q.x, q.z) <= WALKABLE, "%.0f deg at %.1f, %.1f" % [_hf.slope_at(q.x, q.z), q.x, q.z])
			assert_true(absf(_hf.height_at(at.x, at.z) - at.y) < 0.6, "the ledge is where it was drawn at %.1f, %.1f" % [at.x, at.z])


func test_the_top_of_the_ledge_meets_the_rim() -> void:
	var line: PackedVector3Array = _hf.graded().ways()[0]["line"]
	var out: Vector3 = (line[0] - line[1]).normalized()
	for k: int in 12:
		var q: Vector3 = line[0] + out * float(k)
		assert_true(_hf.slope_at(q.x, q.z) <= WALKABLE, "%.0f deg %d m beyond the top" % [_hf.slope_at(q.x, q.z), k])


func test_the_floor_is_level() -> void:
	for k: int in 16:
		var q: Vector2 = Vector2(220, 170) + Vector2.from_angle(TAU * k / 16.0) * 6.0
		assert_true(absf(_hf.height_at(q.x, q.y)) < 0.35, "floor at %s is %.2f" % [q, _hf.height_at(q.x, q.y)])


func test_the_houses_stand_on_the_ground_they_had() -> void:
	var bare: Dictionary = _data.duplicate(true)
	bare.erase("graded")
	var before: Heightfield = Heightfield.from_dict(bare)
	var sites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOUSES))
	for site: Dictionary in sites["sites"]:
		if site["id"] == "wyrdhollow_stones":
			continue
		var at := Vector2(site["at"][0], site["at"][1])
		for k: int in 12:
			var q: Vector2 = at + Vector2.from_angle(TAU * k / 12.0) * 4.5
			assert_true(absf(before.height_at(q.x, q.y) - _hf.height_at(q.x, q.y)) < 0.05, "%s keeps its ground at %s" % [site["id"], q])


func test_ground_no_way_reaches_is_left_alone() -> void:
	var way := Graded.new()
	way.read([{"half_width": 2.0, "bank": 3.0, "points": [[0, 0, 5.0], [10, 0, 7.0]]}])
	assert_eq(way.apply(5.0, 5.1, 1.0), 1.0, "past the bank nothing changes")
	assert_true(is_equal_approx(way.apply(5.0, 0.0, 1.0), 6.0), "on the line the ground is the line's")
	assert_true(way.apply(5.0, 3.5, 1.0) > 1.0 and way.apply(5.0, 3.5, 1.0) < 6.0, "between the two it eases")
	var none := Graded.new()
	none.read([])
	assert_true(none.is_empty(), "an area without ways has none")
