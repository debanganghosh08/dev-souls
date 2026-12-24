extends "res://tests/test_case.gd"
## The snowed-in and the burnt island grow no green: the dressing rule `away` and the sets that must carry it.

const Rules := preload("res://scripts/systems/dressing_rules.gd")
const GREEN: Array[String] = ["nettles_", "weeds_walls", "ferns_water_", "scrub_"]


func test_away_keeps_a_piece_out_of_its_circle_only() -> void:
	var rules: RefCounted = Rules.new()
	var row: Dictionary = {"away": [[-840, 230, 160]]}
	assert_true((rules.evaluate(-840.0, 300.0, row) as Array).is_empty(), "nothing inside the circle")
	assert_false((rules.evaluate(-840.0, 391.0, row) as Array).is_empty(), "just outside it still grows")
	assert_false((rules.evaluate(-840.0, 300.0, {}) as Array).is_empty(), "nor is anything kept out without the rule")


func test_every_green_set_that_reaches_the_island_stays_off_the_snow_and_the_ash() -> void:
	var bare: Array = []
	var area: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json"))
	for row: Dictionary in area["material"]["biomes"]:
		if row["name"] in ["hoar", "cinder"]:
			bare.append([row["centre"][0], row["centre"][1], row["radius"]])
	assert_eq(bare.size(), 2, "both islands are in the area's biomes")
	bare.sort()
	var seen: int = 0
	var dressing: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dressing/vale.json"))
	for set: Dictionary in dressing["sets"]:
		for green: String in GREEN:
			if str(set.get("name", "")).begins_with(green):
				seen += 1
				assert_eq((set["rules"] as Dictionary).get("away", []), bare, "%s keeps off both" % set["name"])
	assert_eq(seen, 8, "all of them were found")
