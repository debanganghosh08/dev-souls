extends "res://tests/test_case.gd"
## Worn ground (footpaths.gd, tools/lay_paths.gd): the paths lead from doors, keep out of walls and water, and are light
## enough to draw at load.

const Footpaths := preload("res://scripts/systems/footpaths.gd")

var _hf: Heightfield


func _field() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	return _hf


func test_a_path_is_bare_in_the_middle_and_gone_beside_it() -> void:
	var paths: Footpaths = Footpaths.new()
	paths.draw({"size": 128.0, "paths": [{"half": 0.8, "wear": 1.0, "points": [-20.0, 0.0, 20.0, 0.0]}], "yards": [[0.0, 30.0, 6.0, 0.9]]})
	assert_true(paths.at(0.0, 0.1) > 0.95, "the middle is beaten bare (%.2f)" % paths.at(0.0, 0.1))
	assert_eq(paths.at(0.0, 4.0), 0.0, "and four metres off nobody walks")
	assert_true(paths.at(0.0, 30.0) > 0.85 and paths.at(0.0, 37.0) == 0.0, "a yard is a round of it")
	assert_eq(paths.at(900.0, 900.0), 0.0, "beyond the map there is no path")
	assert_true(is_equal_approx(paths.length, 40.0), "its length is known")


func test_every_house_has_a_path_to_its_door() -> void:
	var paths: Footpaths = Footpaths.of("vale")
	assert_not_null(paths, "the Vale has paths")
	assert_true(paths.length > 4000.0, "kilometres of them (%d m)" % int(paths.length))
	var homes: int = 0
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("island", "")) != "":
			continue
		for piece: Dictionary in StructureBuilder.load_layout(str(site.get("layout", ""))).get("pieces", []):
			if piece["name"] != "doorstep":
				continue
			homes += 1
			var foot: Vector3 = SiteRegistry.site_transform(site, 0.0) * Vector3(float(piece["at"][0]), 0.0, float(piece["at"][2]) + 0.6)
			assert_true(paths.at(foot.x, foot.z) > 0.5, "%s: the ground at its door is worn (%.2f)" % [site["id"], paths.at(foot.x, foot.z)])
	assert_true(homes >= 40, "doors were found (%d)" % homes)


func test_paths_stay_out_of_the_water_and_off_the_cliffs() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale_paths.json"))
	var decks := KeepOutMask.new()
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site["id"]).begins_with("crossing_"):
			for obb: Dictionary in SiteRegistry.world_obbs(site):
				decks.add_obb(obb, 3.0)
	var seen: int = 0
	var steep: int = 0
	for row: Dictionary in data["paths"]:
		var points: Array = row["points"]
		for i: int in range(2, points.size() - 1, 2):
			var x: float = float(points[i])
			var z: float = float(points[i + 1])
			if decks.blocks(x, z):
				continue
			seen += 1
			assert_false(_field().in_river(x, z), "no path in the river at (%.0f, %.0f)" % [x, z])
			if Vector2(x, z).length() < _field().ridge_inner_radius():
				assert_true(_field().height_at(x, z) > _field().water_level(), "nor in the pond at (%.0f, %.0f)" % [x, z])
			steep += 1 if _field().slope_at(x, z) > 38.0 else 0
	assert_true(seen > 1000 and steep < seen / 100, "%d of %d points are too steep to walk" % [steep, seen])
