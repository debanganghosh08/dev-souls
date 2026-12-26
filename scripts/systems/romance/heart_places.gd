extends RefCounted
## W27-A. The places of the heart (data/heart_places.json): named spots over the whole map with a facing, the hours
## they are at their best, the weather if it matters, and lines that belong to that spot alone; and the wider circles
## where people are about, in which a kiss is a public one. The first time a beloved stands there with the player it
## becomes "a place of ours", a flag `ours/<spot>/<id>`. Pure: no nodes but the Flags handed in.

const DATA := "res://data/heart_places.json"
const HOURS: Dictionary = {"dawn": [4.5, 8.0], "noon": [10.0, 15.5], "dusk": [16.5, 20.0], "lantern": [19.5, 1.0], "day": [6.0, 20.0], "any": [0.0, 24.0]}
const WET := 0.35

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = EnemyTable.read(DATA)
	return _data


static func spots() -> Dictionary:
	return data().get("spots", {})


static func spot(key: String) -> Dictionary:
	return spots().get(key, {})


static func at_of(key: String) -> Vector2:
	var at: Array = spot(key).get("at", [0.0, 0.0])
	return Vector2(float(at[0]), float(at[1]))


## Whether the spot is at its hour (and in its weather) now.
static func is_time(key: String, hour: float, rain: float) -> bool:
	var row: Dictionary = spot(key)
	var weather: String = str(row.get("weather", ""))
	if (weather == "dry" and rain > WET) or (weather == "rain" and rain <= WET):
		return false
	for name: String in row.get("hours", ["any"]):
		var span: Array = HOURS.get(name, HOURS["any"])
		var from: float = float(span[0])
		var to: float = float(span[1])
		if (hour >= from and hour < to) if from < to else (hour >= from or hour < to):
			return true
	return false


## The nearest spot within `reach` metres of `at` (a spot's own radius when `reach` is 0); "" when there is none.
static func near(at: Vector2, reach: float = 0.0) -> String:
	var best: String = ""
	var least: float = INF
	for key: String in spots():
		var away: float = at.distance_to(at_of(key))
		if away <= (reach if reach > 0.0 else float(spot(key).get("r", 9.0))) and away < least:
			least = away
			best = key
	return best


## Where a walk from `at` ends: the nearest spot at its hour that has not been theirs yet, else the nearest of all.
static func for_walk(flags: Node, id: String, at: Vector2, hour: float, rain: float, reach: float) -> String:
	var best: String = ""
	var least: float = INF
	for key: String in spots():
		var away: float = at.distance_to(at_of(key))
		if away > reach or not bool(spot(key).get("walk", true)) or not is_time(key, hour, rain):
			continue
		away += reach if is_ours(flags, key, id) else 0.0
		if away < least:
			least = away
			best = key
	return best


## Whether people are about here: one of the wide circles, or a spot itself.
static func is_public(at: Vector2) -> bool:
	for ring: Array in data().get("public", []):
		if at.distance_to(Vector2(float(ring[1]), float(ring[2]))) <= float(ring[3]):
			return true
	return near(at) != ""


static func is_ours(flags: Node, key: String, id: String) -> bool:
	return flags != null and flags.has(StringName("ours/%s/%s" % [key, id]))


## Marks the spot as theirs; true the first time.
static func make_ours(flags: Node, key: String, id: String) -> bool:
	if flags == null or key == "" or is_ours(flags, key, id):
		return false
	flags.set_flag(StringName("ours/%s/%s" % [key, id]))
	return true


## A line that belongs to the spot, in turn.
static func line(key: String, turn: int) -> String:
	var lines: Array = spot(key).get("lines", [])
	return str(lines[posmod(turn, lines.size())]) if not lines.is_empty() else ""
