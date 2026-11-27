extends "res://tests/test_case.gd"
## S1-C: where the skiffs are moored (data/boat.json `moorings`), measured on the real Heightfield and
## Water: each berth has the hull's min_depth under the keel and the bow probe, no corner on the bed,
## wading water at the berth and walkable ground abeam; the mouth berth streams in for a player standing
## where the river meets the sea, and the river berth is S0-R's mooring. The streaming and the no-soft-lock
## rules are tests/test_s1c_moorings.gd.

const MooringsScript := preload("res://scripts/systems/moorings.gd")
const AREA := "res://data/areas/vale.json"
## Where the river meets the sea (data/areas/vale.json, the river's last point).
const RIVER_MOUTH := Vector2(-594.6, -208.2)

var _hf: Heightfield
var _water: Water
var _m: MooringsScript


func setup() -> void:
	_hf = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(AREA)))
	_water = Water.new()
	_water.build_area(AREA)
	_m = MooringsScript.new()
	_m.auto_bind = false
	_m.surface_at = _water.surface_level_at
	_m.prepare()


func teardown() -> void:
	_m.free()
	_water.free()


func _berth(id: String) -> Vector3:
	for b: Dictionary in _m.berths():
		if b["id"] == id:
			return Vector3((b["at"] as Vector2).x, 0.0, (b["at"] as Vector2).y)
	return Vector3.INF


func _depth(x: float, z: float) -> float:
	var s: float = _water.surface_level_at(x, z)
	return -INF if s == -INF else s - _hf.height_at(x, z)


## x: the water the land rule reads, under the hull's centre and at the bow probe Boat.drive looks through.
## y: the shallowest water under the hull's four corners (over `draft`, no corner sits on the bed).
func _hull_depths(at: Vector2, yaw: float, hull: Vector3, probe_ahead: float) -> Vector2:
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-dir.y, dir.x)
	var bow: Vector2 = at + dir * (hull.z * 0.5 + probe_ahead)
	var corner: float = INF
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			var p: Vector2 = at + side * hull.x * sx + dir * hull.z * sz
			corner = minf(corner, _depth(p.x, p.y))
	return Vector2(minf(_depth(at.x, at.y), _depth(bow.x, bow.y)), corner)


## Metres abeam to ground a body walks on (under WADE_DEPTH of water), never crossing swimming water; INF
## when neither side gets there within `reach`.
func _wade_to_shore(at: Vector2, yaw: float, reach: float) -> float:
	var side := Vector2(cos(yaw), -sin(yaw))
	var best: float = INF
	for sgn: float in [-1.0, 1.0]:
		var d: float = 0.0
		while d <= reach:
			var p: Vector2 = at + side * sgn * d
			var depth: float = _depth(p.x, p.y)
			if depth > Water.SWIM_DEPTH:
				break
			if depth < Water.WADE_DEPTH:
				best = minf(best, d)
				break
			d += 0.25
	return best


func test_every_berth_floats_a_hull_a_wader_can_reach() -> void:
	var berths: Array[Dictionary] = MooringsScript.load_berths()
	var ids: Array[String] = []
	for b: Dictionary in berths:
		ids.append(b["id"])
	assert_eq(ids, ["wide_water", "river_mouth"] as Array[String], "data/boat.json moors a skiff on the Vale's river and one at the river mouth")
	var tuning: Dictionary = Boat.load_tuning()
	assert_false(tuning.has("moorings"), "the berth list is not hull tuning")
	var min_depth: float = float(tuning["min_depth"])
	var hull := Vector3(float(tuning["hull"][0]), float(tuning["hull"][1]), float(tuning["hull"][2]))
	for b: Dictionary in berths:
		var at: Vector2 = b["at"]
		var under: Vector2 = _hull_depths(at, float(b["yaw"]), hull, float(tuning["probe_ahead"]))
		var keel: float = under.x
		assert_true(keel >= min_depth, "%s: at least min_depth %.1f m under the hull's centre and at the bow probe, so it can pull away (%.2f)" % [b["id"], min_depth, keel])
		var corner: float = under.y
		assert_true(corner > float(tuning["draft"]) + 0.2, "%s: no corner of the hull is on the bed (shallowest %.2f m against a %.1f m draft)" % [b["id"], corner, float(tuning["draft"])])
		var here: float = _depth(at.x, at.y)
		assert_true(here <= Water.SWIM_DEPTH, "%s: the berth is wading water, not a swim (%.2f m)" % [b["id"], here])
		var shore: float = _wade_to_shore(at, float(b["yaw"]), 12.0)
		assert_true(shore <= 12.0, "%s: walkable ground lies abeam within 12 m with no swim on the way (%.1f m)" % [b["id"], shore])
	# Negative controls on the three measures, at real places: mid-channel off the mouth berth floats a
	# hull but is a swim with no shore in reach; the bank above it has no water for a hull.
	var mid := Vector2(-571.0, -199.9)
	assert_true(_hull_depths(mid, deg_to_rad(70.5), hull, 2.0).x >= min_depth and _depth(mid.x, mid.y) > Water.SWIM_DEPTH and _wade_to_shore(mid, deg_to_rad(70.5), 12.0) == INF,
		"negative control: the river's centre line is deep enough for the hull, too deep to stand in and 12 m from no shore")
	var bank := Vector2(-580.0, -235.0)
	var on_bank: Vector2 = _hull_depths(bank, deg_to_rad(70.5), hull, 2.0)
	assert_true(on_bank.x < min_depth and on_bank.y < float(tuning["draft"]), "negative control: a berth drawn on the bank fails both hull depths")
	# Rows that cannot be a berth are dropped, and an id is used once.
	var path: String = "user://s1c_moorings_fixture.json"
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string('{"moorings": [{"id": "a", "at": [1, 2], "yaw": 90}, {"id": "a", "at": [5, 6]}, {"at": [3, 4]}, {"id": "b", "at": [1]}, "x", {"id": "c", "at": [7, 8]}]}')
	f.close()
	var rows: Array[Dictionary] = MooringsScript.load_berths(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(rows.size(), 2, "a duplicate id, a row with no id, a one-number `at` and a non-object are dropped")
	assert_true(rows.size() == 2 and rows[0]["at"] == Vector2(1.0, 2.0) and is_equal_approx(float(rows[0]["yaw"]), PI * 0.5) and rows[1]["id"] == "c", "the first row of an id wins; yaw is degrees in the file")
	assert_eq(MooringsScript.load_berths("res://data/does_not_exist.json").size(), 0, "a missing file moors nothing")


func test_the_mouth_berth_streams_in_at_the_river_mouth() -> void:
	var m: MooringsScript = _m
	var mouth := Vector3(RIVER_MOUTH.x, 0.0, RIVER_MOUTH.y)
	assert_true(_berth("river_mouth").distance_to(mouth) <= m.build_radius, "the mouth berth is within the build radius of the river's sea end (%.0f m)" % _berth("river_mouth").distance_to(mouth))
	assert_true(_berth("wide_water").distance_to(mouth) > m.free_radius, "negative control: the Vale's river berth is out of range there (%.0f m), so without the mouth berth no skiff stands at the mouth" % _berth("wide_water").distance_to(mouth))
	assert_true(m.settle(mouth), "standing at the mouth changes what is built")
	var skiff: Boat = m.boat_of("river_mouth")
	assert_not_null(skiff, "the mouth skiff is built")
	assert_null(m.boat_of("wide_water"), "the river skiff is not")
	assert_eq(m.get_child_count(), 1, "one boat, a direct child of the moorings")
	var at: Vector3 = _berth("river_mouth")
	assert_true(is_equal_approx(skiff.position.x, at.x) and is_equal_approx(skiff.position.z, at.z), "on its berth")
	var draft: float = float(Boat.load_tuning()["draft"])
	assert_true(absf(skiff.position.y - (_water.surface_level_at(at.x, at.z) - draft)) < 0.001, "keel one draft under the water there (%.3f)" % skiff.position.y)
	var seaward: Vector2 = (RIVER_MOUTH - Vector2(-574.8, -201.2)).normalized()
	assert_true(Vector2(skiff.heading().x, skiff.heading().z).dot(seaward) > 0.99, "bow to the sea, along the river's last reach")
	m.settle(_berth("wide_water"))
	var river: Boat = m.boat_of("wide_water")
	assert_not_null(river, "at the hanging bridge the river skiff is built")
	assert_true(Vector2(river.heading().x, river.heading().z).distance_to(Vector2(-0.969, -0.245)) < 0.005, "heading downstream as S0-R moored it (%s)" % str(river.heading()))
	assert_null(m.boat_of("river_mouth"), "and the mouth skiff, 694 m off and at home, is freed")
