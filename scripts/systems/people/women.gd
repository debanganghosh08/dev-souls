extends RefCounted
## W23-B. The women of the Vale: data/women/<place>.json, written by tools/build_people.py. Each is a person as
## CastNpc knows one (name, look, idle) with a `day`: [[hour, [[x, z, clip, seconds(, look at x, z)], ...]], ...],
## the stops she keeps from that hour on, the last of them her own door. `asleep` [from, to] is when nobody is about.
## `water` (W34, optional): {from, to, shore, stops, way}, her stretch by the water on a clear day, in place of the row
## of those hours; `way` is the spot some thirty metres inland by which she comes and goes when the player looks on.
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const DIR := "res://data/women/"
const FILES: Array[String] = ["hollowmere", "morrow", "wyrdhollow", "thornhollow", "riverend", "roads", "farrow", "keel", "cinder", "sallow", "hoar", "yonder", "zhearts"]
const COMMON := "res://data/women/common.json"
const DAY := 24.0
## Rain above which it is no day for the water.
const CLEAR := 0.02
## Metres from the first of her water stops within which she is at the water.
const AT_SHORE := 14.0

static var _all: Dictionary = {}
static var _common: Dictionary = {}


static func all() -> Dictionary:
	if _all.is_empty():
		for file: String in FILES:
			if FileAccess.file_exists(DIR + file + ".json"):
				_all.merge((EnemyTable.read(DIR + file + ".json").get("women", {}) as Dictionary))
	return _all


## What every one of them may say when she has nothing of her own for the moment, and what her trade gives and takes.
static func common() -> Dictionary:
	if _common.is_empty():
		_common = EnemyTable.read(COMMON)
	return _common


static func of(id: String) -> Dictionary:
	return all().get(id, {})


static func is_woman(person: Dictionary) -> bool:
	return person.has("day")


## Which of her `day` rows holds at `hour`: the one that began last.
static func slot_at(woman: Dictionary, hour: float) -> int:
	var day: Array = woman.get("day", [])
	var best: int = 0
	var least: float = DAY
	for i: int in day.size():
		var since: float = fposmod(hour - float(day[i][0]), DAY)
		if since < least:
			least = since
			best = i
	return best


static func stops_at(woman: Dictionary, hour: float) -> Array:
	var day: Array = woman.get("day", [])
	return [] if day.is_empty() else day[slot_at(woman, hour)][1]


## Where the post is at `hour`: her first stop of that part of the day.
static func place_at(woman: Dictionary, hour: float) -> Vector2:
	var stops: Array = stops_at(woman, hour)
	if stops.is_empty():
		var at: Array = woman.get("at", [0.0, 0.0])
		return Vector2(float(at[0]), float(at[1]))
	return Vector2(float(stops[0][0]), float(stops[0][1]))


static func asleep(woman: Dictionary, hour: float) -> bool:
	var span: Array = woman.get("asleep", [])
	if span.size() != 2:
		return false
	return in_span(hour, float(span[0]), float(span[1]))


## Whether her day has her at the water at `hour`, with this much `rain`.
static func by_water(woman: Dictionary, hour: float, rain: float) -> bool:
	if not woman.has("water") or rain > CLEAR or asleep(woman, hour):
		return false
	return in_span(hour, float(woman["water"]["from"]), float(woman["water"]["to"]))


## The first of her stops at the water.
static func shore_of(woman: Dictionary) -> Vector2:
	var stop: Array = woman["water"]["stops"][0]
	return Vector2(float(stop[0]), float(stop[1]))


static func way_of(woman: Dictionary) -> Vector2:
	return Vector2(float(woman["water"]["way"][0]), float(woman["water"]["way"][1]))


## Whether somebody standing at `at` is at the shore where she has her water stops.
static func at_shore(woman: Dictionary, at: Vector2) -> bool:
	return woman.has("water") and at.distance_to(shore_of(woman)) <= AT_SHORE


static func in_span(hour: float, from: float, to: float) -> bool:
	return hour >= from and hour < to if from < to else hour >= from or hour < to


static func is_night(hour: float) -> bool:
	return hour >= 19.5 or hour < 5.5
