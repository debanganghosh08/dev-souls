extends SceneTree
## W23-B. Puts every stop of every woman of data/women/*.json on ground a person can stand on: dry, level, outside
## walls, out of every enemy's sight and an arm's length from whoever else stands there at that hour. Run after
## tools/build_people.py:  godot --headless --path . --script tools/place_people.gd

const Women := preload("res://scripts/systems/people/women.gd")
const REACH := 46.0
const APART := 1.5

var _hf: Heightfield
var _walls: KeepOutMask
var _holes: Array[Rect2] = []
var _foes: Array = []
var _taken: Dictionary = {}
var _moved: float = 0.0
var _lost: int = 0


func _init() -> void:
	_hf = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	_walls = SiteRegistry.keep_out("vale", 0.45)
	_holes = _hf.holes()
	var spawns: Dictionary = EnemyTable.read(CastDirector.spawns_path("vale"))
	for foe: Dictionary in spawns.get("enemies", []):
		_foes.append([Vector2(float(foe["x"]), float(foe["z"])), float(EnemyTable.kind(str(foe["kind"])).get("sight", 12.0)) + 4.0])
	for row: Dictionary in spawns.get("people", []):
		for slot: int in 6:
			_take(slot, Vector2(float(row["x"]), float(row["z"])))
	var count: int = 0
	for file: String in Women.FILES:
		var path: String = Women.DIR + file + ".json"
		var data: Dictionary = EnemyTable.read(path)
		for id: String in data.get("women", {}):
			var woman: Dictionary = data["women"][id]
			count += 1
			var home: Vector2 = _settle(Vector2(float(woman["at"][0]), float(woman["at"][1])), 5, id)
			woman["at"] = [snappedf(home.x, 0.1), snappedf(home.y, 0.1)]
			var day: Array = woman["day"]
			for slot: int in day.size():
				for stop: Array in day[slot][1]:
					var last: bool = slot == day.size() - 1
					var at: Vector2 = home if last else _settle(Vector2(float(stop[0]), float(stop[1])), slot, id)
					stop[0] = snappedf(at.x, 0.1)
					stop[1] = snappedf(at.y, 0.1)
		var out: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		out.store_string(JSON.stringify(data, "\t", false))
		out.close()
	print("PLACED women=%d mean move=%.1f m, without a place=%d" % [count, _moved / maxf(float(count), 1.0), _lost])
	quit()


func _settle(want: Vector2, slot: int, who: String) -> Vector2:
	var r: float = 0.0
	while r <= REACH:
		var steps: int = maxi(int(r * 4.0), 1)
		for i: int in steps:
			var a: float = TAU * float(i) / float(steps) + r
			var at: Vector2 = want + Vector2(cos(a), sin(a)) * r
			if _good(at, slot):
				_take(slot, at)
				_moved += r
				return at
		r += 0.7
	_lost += 1
	print("PLACED nowhere for %s near (%.0f, %.0f)" % [who, want.x, want.y])
	return want


func _good(at: Vector2, slot: int) -> bool:
	if _hf.is_underwater(at.x, at.y) or _hf.in_river(at.x, at.y, 1.0) or _hf.slope_at(at.x, at.y) > 22.0:
		return false
	if _walls.blocks_near(at.x, at.y, 0.5) or Heightfield.point_in_holes(_holes, at.x, at.y):
		return false
	for foe: Array in _foes:
		if at.distance_to(foe[0]) < float(foe[1]):
			return false
	for other: Vector2 in _taken.get(slot, []):
		if at.distance_to(other) < APART:
			return false
	return true


func _take(slot: int, at: Vector2) -> void:
	if not _taken.has(slot):
		_taken[slot] = []
	(_taken[slot] as Array).append(at)
