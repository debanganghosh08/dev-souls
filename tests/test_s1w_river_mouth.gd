extends "res://tests/test_case.gd"
## S1-W: the river mouth. Four negative crests lower the ridge where the river leaves, the river runs on to
## the sea, and a wading shelf lines both banks. This file guards the two things test_w22_islands cannot:
##
## 1. The rest of the Vale did not move. test_w22_islands compares the world with the sea against the world
##    without it, and the gap crests are in both, so it is blind to them. Here the comparison is with and
##    without the river mouth itself, and every height that changed must lie in the gap or along the new river.
## 2. The gap crests stay Vale-side. Each has a point only 9-14 cm inside the 520 m ridge radius, which is what
##    keeps it in test_w22_islands' legacy world; a crest nudged outward would fail that file's byte-identical
##    test with a message about sea features, not about this. This file says what actually happened.

const VALE := "res://data/areas/vale.json"
const RIDGE := 520.0
const GAP_CRESTS: Array[String] = ["river_gap_1", "river_gap_2", "river_gap_3", "river_gap_4"]
## The river's last point before S1-W; everything after it in `river` is the mouth.
const OLD_RIVER_END := Vector2(-350.0, -168.0)
## The shelf's half width plus bank (20 + 17), with 10 m of margin for the cut's own falloff.
const CORRIDOR := 47.0
const GRID_STEP := 4.0

var _data: Dictionary = {}


func setup() -> void:
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(VALE))
	_data = json.data


## The data as it was before S1-W: no gap crests, no shallows, the river stopping at its old end.
func _without_mouth(data: Dictionary) -> Dictionary:
	var d: Dictionary = data.duplicate(true)
	var crests: Array = []
	for c: Variant in d["crests"]:
		if not GAP_CRESTS.has(str(c["name"])):
			crests.append(c)
	d["crests"] = crests
	var cuts: Array = []
	for c: Variant in d["cuts"]:
		if str(c["name"]) == "river_shallows":
			continue
		if str(c["name"]) == "river":
			c["points"] = _to_old_end(c["points"])
		cuts.append(c)
	d["cuts"] = cuts
	for w: Variant in d["waters"]:
		if str(w.get("name", "")) == "river":
			w["points"] = _to_old_end(w["points"])
	return d


func _to_old_end(points: Array) -> Array:
	var out: Array = []
	for p: Variant in points:
		out.append(p)
		if Vector2(float(p[0]), float(p[1])).is_equal_approx(OLD_RIVER_END):
			break
	return out


func _mouth_line(data: Dictionary) -> PackedVector2Array:
	var line := PackedVector2Array()
	var started: bool = false
	for c: Variant in data["cuts"]:
		if str(c["name"]) != "river":
			continue
		for p: Variant in c["points"]:
			var v := Vector2(float(p[0]), float(p[1]))
			if v.is_equal_approx(OLD_RIVER_END):
				started = true
			if started:
				line.append(v)
	return line


func _near_line(p: Vector2, line: PackedVector2Array, r: float) -> bool:
	for i: int in range(line.size() - 1):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])) < r:
			return true
	return false


func _gap_boxes(hf: Heightfield) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for c: Dictionary in hf.crests():
		if GAP_CRESTS.has(str(c["name"])):
			out.append(c["box"])
	return out


## Heights inside the ridge that differ between `a` and `b`, outside the gap's boxes and the mouth corridor.
func _moved_elsewhere(a: Heightfield, b: Heightfield, boxes: Array[Rect2], line: PackedVector2Array) -> int:
	var moved: int = 0
	var x: float = -RIDGE
	while x <= RIDGE:
		var z: float = -RIDGE
		while z <= RIDGE:
			var p := Vector2(x, z)
			if p.length() <= RIDGE and a.height_at(x, z) != b.height_at(x, z):
				var explained: bool = _near_line(p, line, CORRIDOR)
				for box: Rect2 in boxes:
					if box.has_point(p):
						explained = true
				if not explained:
					moved += 1
			z += GRID_STEP
		x += GRID_STEP
	return moved


func test_the_mouth_changes_the_vale_only_in_the_gap_and_along_the_new_river() -> void:
	var with_mouth: Heightfield = Heightfield.from_dict(_data)
	var before: Heightfield = Heightfield.from_dict(_without_mouth(_data))
	var line: PackedVector2Array = _mouth_line(_data)
	assert_true(line.size() >= 2, "the river runs on past its old end at %s" % str(OLD_RIVER_END))
	var boxes: Array[Rect2] = _gap_boxes(with_mouth)
	assert_eq(boxes.size(), GAP_CRESTS.size(), "all four gap crests are in the Vale's crest list")
	assert_eq(_moved_elsewhere(with_mouth, before, boxes, line), 0,
		"no height inside the ridge moved outside the gap and the mouth corridor")
	# Negative control: the same mouth plus one stray crest at the Vale's centre is caught.
	var stray: Dictionary = _data.duplicate(true)
	stray["crests"].append({"name": "stray", "height": -3.0, "half_width": 0.5, "blend": 20.0,
		"points": [[0.0, -120.0], [10.0, -120.0]]})
	assert_true(_moved_elsewhere(Heightfield.from_dict(stray), before, boxes, line) > 0,
		"negative control: a crest dropped in the middle of the Vale is caught")


func test_every_gap_crest_reaches_inside_the_ridge() -> void:
	var found: int = 0
	for c: Variant in _data["crests"]:
		if not GAP_CRESTS.has(str(c["name"])):
			continue
		found += 1
		var nearest: float = INF
		for p: Variant in c["points"]:
			nearest = minf(nearest, Vector2(float(p[0]), float(p[1])).length())
		assert_true(nearest <= RIDGE,
			"%s has a point inside the %d m ridge (nearest %.2f m); outside it, test_w22_islands' legacy world drops it and its byte-identical test fails for a reason it does not name" % [c["name"], int(RIDGE), nearest])
	assert_eq(found, GAP_CRESTS.size(), "all four gap crests are in the data")
	# Negative control: push one crest's points out by 1 m and the rule notices.
	var c0: Dictionary = {}
	for c: Variant in _data["crests"]:
		if str(c["name"]) == GAP_CRESTS[0]:
			c0 = c
	var nearest_out: float = INF
	for p: Variant in c0["points"]:
		var v := Vector2(float(p[0]), float(p[1]))
		nearest_out = minf(nearest_out, (v + v.normalized() * 1.0).length())
	assert_true(nearest_out > RIDGE,
		"negative control: the same crest pushed 1 m outward has no point inside the ridge")
