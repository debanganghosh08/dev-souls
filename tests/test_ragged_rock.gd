extends "res://tests/test_case.gd"
## Ragged crests and clearings: the rock breaks up, and nothing that was built, spawned or laid on the ground
## has the ground moved under it.

const AREA := "res://data/areas/vale.json"

var _data: Dictionary
var _hf: Heightfield
var _plain: Heightfield


func setup() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(AREA))
	_hf = Heightfield.from_dict(_data)
	var smooth: Dictionary = _data.duplicate(true)
	for crest: Dictionary in smooth["crests"]:
		crest.erase("ragged")
	_plain = Heightfield.from_dict(smooth)


func _moved(x: float, z: float) -> float:
	return absf(_hf.height_at(x, z) - _plain.height_at(x, z))


func test_the_faces_are_no_longer_smooth() -> void:
	for spot: Array in [["hoar_crown", -846.0, 214.0, 30.0, 45.0], ["farrow_rim", -720.0, -720.0, 150.0, 185.0], ["cinder_rim", 856.0, -584.0, 26.0, 66.0]]:
		var most: float = 0.0
		var lowest: float = 0.0
		for i: int in 72:
			var way := Vector2.from_angle(TAU * float(i) / 72.0)
			for j: int in 12:
				var r: float = lerpf(spot[3], spot[4], float(j) / 11.0)
				most = maxf(most, _moved(float(spot[1]) + way.x * r, float(spot[2]) + way.y * r))
				lowest = minf(lowest, _hf.height_at(float(spot[1]) + way.x * r, float(spot[2]) + way.y * r) - _plain.height_at(float(spot[1]) + way.x * r, float(spot[2]) + way.y * r))
		assert_true(lowest > -0.001, "%s is never lower than its plain ramp (%.2f m)" % [spot[0], lowest])
		assert_true(most > 6.0, "%s stands out from its plain ramp somewhere (%.1f m)" % [spot[0], most])


func test_nothing_built_has_its_ground_moved() -> void:
	for site: Dictionary in SiteRegistry.load_area("vale"):
		var worst: float = 0.0
		for obb: Dictionary in SiteRegistry.world_obbs(site):
			var box: Rect2 = Footprint.bounds(obb, 0.0)
			for i: int in 5:
				for j: int in 5:
					var p: Vector2 = box.position + box.size * Vector2(i, j) / 4.0
					if Footprint.has_point(obb, p.x, p.y, 0.05):
						worst = maxf(worst, _moved(p.x, p.y))
		if worst > 0.15:
			assert_true(false, "%s: the ground under it moved %.2f m" % [site["id"], worst])
	assert_true(true, "every site checked")


func test_nothing_standing_has_its_ground_moved() -> void:
	var cast: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/spawns/vale.json"))
	var seen: int = 0
	for list: Variant in cast.values():
		if not list is Array:
			continue
		for row: Variant in list:
			if not (row is Dictionary and (row as Dictionary).has("x")):
				continue
			seen += 1
			var by: float = _moved(float(row["x"]), float(row["z"]))
			if by > 0.3:
				assert_true(false, "%s: the ground under it moved %.2f m" % [row.get("id", "?"), by])
	assert_true(seen > 40, "%d of the cast checked" % seen)


func test_the_first_gate_stands_in_a_clearing() -> void:
	var level: GDScript = load("res://scenes/levels/vale.gd")
	assert_true(level._in_clearing(_hf, Vector2(65.9, 106.6)), "no tree at the gate")
	assert_true(level._in_clearing(_hf, Vector2(59.0, 93.0)), "nor on the ride to it")
	assert_false(level._in_clearing(_hf, Vector2(90.0, 120.0)), "the wood beyond still grows")


func test_rocks_know_the_burnt_and_the_snowed_in_island() -> void:
	var code: String = FileAccess.get_file_as_string("res://scripts/systems/dressing_rock.gdshader")
	for row: Dictionary in _data["material"]["biomes"]:
		var land: String = {"cinder": "ash_land", "hoar": "snow_land"}.get(row["name"], "")
		if land != "":
			var want: String = "%s = vec3(%.1f, %.1f, %.1f)" % [land, row["centre"][0], row["centre"][1], row["radius"]]
			assert_true(code.contains(want), "the rock shader's %s is the biome's circle (%s)" % [land, want])
			var walls: String = FileAccess.get_file_as_string("res://scripts/systems/structures/masonry.gdshader")
			assert_true(walls.contains(want), "walls wear snow or soot on the same island (%s)" % want)
			if land == "snow_land":
				var needles: String = FileAccess.get_file_as_string("res://scripts/systems/twig_card.gdshader")
				assert_true(needles.contains(want), "and the pines wear snow there")


func test_a_fallen_standing_stone_lies_in_the_ground() -> void:
	var fallen: int = 0
	for seed: int in range(1, 40):
		for row: Dictionary in StructureKitRock.make("standing_stones", {"radius": 16.5, "count": 9, "h": 3.8, "seed": seed})["shapes"]:
			var size: Vector3 = (row["shape"] as BoxShape3D).size
			var box: AABB = (row["transform"] as Transform3D) * AABB(-size * 0.5, size)
			assert_true(box.position.y < -2.0, "a stone reaches down past the slope it stands on (%.2f)" % box.position.y)
			if box.end.y < 1.2:
				fallen += 1
	assert_true(fallen > 10, "some stones have fallen, and are no taller than they look (%d)" % fallen)
