extends "res://tests/test_case.gd"
## The story can be finished: every thing the Hearth asks for, and every thing on the way to it, lies
## somewhere in the world exactly once, in a place that can be walked into, and somebody speaks of it.
## Until 24 Dec five of them were in the item list and nowhere else, so neither ending could be reached.

const Field := preload("res://scripts/systems/pickup_field.gd")
const WAY_IN: Array[String] = ["sluice_wheel", "castle_key"]

var _defs: Dictionary = {}
var _cfg: Dictionary = {}


func setup() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	for key: Variant in data:
		if data[key] is Dictionary:
			_defs[StringName(str(key))] = data[key]
	_cfg = Hearth.load_from()


## Every place in the shipped world that hands the thing over: pickup rows, props of a site, the castle scene.
func _sources(item: String) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in Field.load_entries("vale"):
		if str(entry.get("item", "")) == item or (entry.get("chest", {}) as Dictionary).has(item):
			out.append(str(entry["id"]))
	for site: Dictionary in SiteRegistry.load_area("vale"):
		for prop: Dictionary in site.get("props", []):
			var values: Dictionary = prop.get("set", {})
			if str(values.get("item", "")) == item or (values.get("contents", {}) as Dictionary).has(item):
				out.append(str(site["id"]))
	var castle: String = FileAccess.get_file_as_string("res://scenes/structures/castle_morrow.tscn")
	if castle.contains("item = &\"%s\"" % item) and not castle.contains("required_item = &\"%s\"" % item):
		out.append("castle")
	if castle.contains("\"%s\": 1" % item):
		out.append("castle")
	return out


func _needed() -> Array[String]:
	var out: Array[String] = WAY_IN.duplicate()
	for kind: String in [str(_cfg["kindling_kind"]), str(_cfg["name_kind"])]:
		for id: StringName in Hearth.required_ids(_defs, kind):
			out.append(String(id))
	return out


func test_everything_the_endings_ask_for_lies_somewhere_once() -> void:
	var needed: Array[String] = _needed()
	assert_eq(needed.size(), 8, "three Kindlings, three pieces of the Name, the wheel and the castle key (%s)" % str(needed))
	for item: String in needed:
		var where: Array[String] = _sources(item)
		assert_eq(where.size(), 1, "%s has one place in the world (%s)" % [item, str(where)])
	assert_eq(_sources("no_such_thing").size(), 0, "and the search does not find what is not there")


func test_holding_what_lies_about_opens_both_endings() -> void:
	var held: Dictionary = {}
	for item: String in _needed():
		if not _sources(item).is_empty():
			held[StringName(item)] = 1
	var flags: Array = [StringName(str(_cfg["requires_flag"]))]
	var full: Hearth.Ending = Hearth.ending_for(_defs, held, flags, _cfg)
	assert_true(Hearth.is_ending(full), "with all of it the Hearth answers")
	for id: StringName in Hearth.required_ids(_defs, str(_cfg["name_kind"])):
		held.erase(id)
	var nameless: Hearth.Ending = Hearth.ending_for(_defs, held, flags, _cfg)
	assert_true(Hearth.is_ending(nameless) and nameless != full, "without the Name it answers otherwise")
	assert_true(FileAccess.get_file_as_string("res://scenes/structures/castle_morrow.tscn").contains("sets_flag = &\"%s\"" % _cfg["requires_flag"]), "and the castle's sluice sets the flag that opens the way down")


func test_the_green_kindling_lies_on_the_deep_halls_dais() -> void:
	var catacomb: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/structures/sallow/catacomb.json"))
	var room: Array = catacomb["rooms"]["deep_hall"]
	var found: int = 0
	for entry: Dictionary in Field.load_entries("vale"):
		if str(entry["id"]) != "quest_kindling_green":
			continue
		found += 1
		assert_eq(str(entry["site"]), "sallow_catacomb", "it is in the catacomb")
		var at: Array = entry["at"]
		assert_true(at[0] > room[0] + 0.6 and at[0] < room[1] - 0.6 and at[2] > room[2] + 0.6 and at[2] < room[3] - 0.6, "%s is inside the deep hall" % entry["id"])
		for piece: Dictionary in catacomb["pieces"]:
			if piece["name"] == "deep_dais":
				assert_true(absf(float(at[1]) - float(piece["at"][1]) - float(piece["params"]["h"])) < 0.02, "on top of the dais")
				assert_true(absf(at[0] - piece["at"][0]) < piece["params"]["w"] * 0.5 and absf(at[2] - piece["at"][2]) < piece["params"]["d"] * 0.5, "not beside it")
			elif piece["name"] == "deep_tomb":
				assert_true(absf(at[0] - piece["at"][0]) > piece["params"]["w"] * 0.5 + 0.4, "and in front of the tomb, not in it")
	assert_eq(found, 1, "there is one green kindling")


func test_nothing_in_the_catacomb_lies_inside_a_wall() -> void:
	var catacomb: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/structures/sallow/catacomb.json"))
	for entry: Dictionary in Field.load_entries("vale"):
		if str(entry.get("site", "")) != "sallow_catacomb":
			continue
		var at: Array = entry["at"]
		var roomed: bool = false
		for room: Array in (catacomb["rooms"] as Dictionary).values():
			roomed = roomed or (at[0] > room[0] + 0.4 and at[0] < room[1] - 0.4 and at[2] > room[2] + 0.4 and at[2] < room[3] - 0.4)
		assert_true(roomed, "%s lies in one of the rooms" % entry["id"])


func test_a_room_under_the_marsh_is_dry_and_the_marsh_is_not() -> void:
	var path: String = "res://data/areas/vale.json"
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var water := Water.new()
	water.set_ground(hf)
	water.rebuild(Water.waters_of(path))
	for room: Vector2 in [Vector2(478.5, 794.0), Vector2(458.8, 814.0), Vector2(458.5, 836.0), Vector2(483.0, 836.0), Vector2(518.0, 814.0)]:
		assert_eq(water.depth_at(room.x, -9.55, room.y), -INF, "nobody swims in the catacomb at %s" % str(room))
	assert_true(water.surface_level_at(458.8, 814.0) > -INF, "though the mire does lie over it")
	assert_true(water.depth_at(458.8, hf.height_at(458.8, 814.0), 814.0) > 0.0, "and wets whoever stands on the marsh itself")
	assert_true(water.depth_at(0.0, hf.height_at(0.0, 700.0), 700.0) > 1.4, "the sea bed is still under the sea")
	water.free()


func test_whoever_steps_out_of_a_gate_is_not_met_with_a_sword() -> void:
	var spawns: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/spawns/vale.json"))
	var gates: Array[Vector2] = []
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if site.get("gate") is Dictionary:
			gates.append(Vector2(float(site["at"][0]), float(site["at"][1])))
	assert_eq(gates.size(), 8, "seven gates and the Between")
	assert_true((spawns["enemies"] as Array).size() > 150, "the world is not empty")
	for enemy: Dictionary in spawns["enemies"]:
		for gate: Vector2 in gates:
			assert_true(gate.distance_to(Vector2(enemy["x"], enemy["z"])) >= 22.0, "%s keeps its distance from the gate at %s" % [enemy["id"], str(gate)])
