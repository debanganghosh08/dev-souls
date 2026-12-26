extends SceneTree
## Moves each post of data/horses.json (W23) to the nearest dry, gentle, unbuilt ground with room for a horse and its
## rail, and writes the file back. A post that already stands well is left where it is. The first horse must stay
## within sixty metres of where a journey begins.
##   godot --headless --path . --script tools/place_horses.gd

const DATA := "res://data/horses.json"
const STEEP := 13.0
const ROOM := 4.5

var _hf: Heightfield
var _out: KeepOutMask
var _holes: Array[Rect2]


func _init() -> void:
	_hf = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	_out = SiteRegistry.keep_out("vale", 0.8)
	_holes = _hf.holes()
	var start: Vector3 = _hf.spawn_point()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var failed: int = 0
	for post: Dictionary in data["posts"]:
		var wish := Vector2(float(post["at"][0]), float(post["at"][1]))
		var found: Vector2 = _near(wish, 40.0)
		if found == Vector2.INF:
			failed += 1
			print("PLACE %s: no ground near %s" % [post["id"], str(wish)])
			continue
		post["at"] = [snappedf(found.x, 0.1), snappedf(found.y, 0.1)]
		print("PLACE %s %s -> %s, ground %.1f m, slope %.0f deg, %.0f m from the start" % [post["id"], str(wish), str(post["at"]),
				_hf.height_at(found.x, found.y), _hf.slope_at(found.x, found.y), found.distance_to(Vector2(start.x, start.z))])
		if str(post["id"]) == "first" and found.distance_to(Vector2(start.x, start.z)) > 60.0:
			failed += 1
			print("PLACE first: further than 60 m from the start")
	if failed == 0:
		var file := FileAccess.open(DATA, FileAccess.WRITE)
		file.store_string(JSON.stringify(data, "\t", false) + "\n")
	print("PLACE done, %d failed" % failed)
	quit(1 if failed > 0 else 0)


func _near(wish: Vector2, search: float) -> Vector2:
	for i: int in 260:
		var at: Vector2 = wish + Vector2.from_angle(float(i) * 2.399) * search * sqrt(float(i) / 260.0)
		var good: bool = _free(at)
		for k: int in 8:
			good = good and _free(at + Vector2.from_angle(float(k) * TAU / 8.0) * ROOM)
		if good:
			return at
	return Vector2.INF


func _free(at: Vector2) -> bool:
	if _hf.is_underwater(at.x, at.y) or _hf.in_river(at.x, at.y, 2.5) or _hf.height_at(at.x, at.y) < _hf.sea_level() + 0.8:
		return false
	if _hf.slope_at(at.x, at.y) > STEEP:
		return false
	return not (_out.blocks_near(at.x, at.y, 1.5) or Heightfield.point_in_holes(_holes, at.x, at.y))
