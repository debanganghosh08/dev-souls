extends SceneTree
## Writes data/spawns/vale_beasts.json: where the herds, the birds and the beasts that fight stand (W23). The lists
## below say what belongs where; the script finds each post the roomiest dry, gentle, unbuilt ground near the wish and
## measures how far that ground reaches in sixteen directions (`open`), which is all a herd knows of the world when it
## runs. It refuses what does not fit and says so.
##   godot --headless --path . --script tools/place_beasts.gd

const OUT := "res://data/spawns/vale_beasts.json"
const KINDS := "res://data/beasts.json"
const CAST := "res://data/spawns/vale.json"
const GROVES := "res://data/forest/vale_groves.json"
## Nothing that fights stands this near where a new journey begins.
const START_CLEAR := 150.0
const GATE_CLEAR := 26.0
const FOLK_CLEAR := 30.0
const VILLAGES: Array = [[-120, 250, 84], [221, 166, 60], [-208, -202, 56], [-73, -343, 36], [-73, -285, 42]]
const SECTORS := 16
const REACH := 44.0
const STEP := 2.0
const ISLANDS: Dictionary = {"farrow": Vector2(-720, -720), "keel": Vector2(-330, 840), "spine": Vector2(845, 40), "cinder": Vector2(832, -560),
		"sallow": Vector2(480, 830), "hoar": Vector2(-840, 230)}

# id, kind, x, z, how many, spread (m), how far from the wish the post may be put (m)
const HERDS: Array = [
	# where a journey begins: the chapel meadow
	["start_sheep", "sheep", 26, 104, 5, 7, 22], ["start_hens", "hen", 73, 124, 3, 3, 24], ["start_dog", "dog", 66, 126, 1, 3, 10],
	["chapel_ravens", "raven", 92, 112, 3, 4, 14],
	# Hollowmere and its crofts
	["hollowmere_hens_fold", "hen", -98, 230, 5, 4, 10], ["hollowmere_hens_barn", "hen", -150, 290, 4, 4, 12], ["hollowmere_hens_mill", "hen", -140, 274, 3, 3, 10],
	["hollowmere_dogs", "dog", -122, 256, 2, 3, 18], ["hollowmere_dog_west", "dog", -160, 262, 1, 4, 10],
	["hollowmere_cows", "cow", -178, 318, 2, 6, 24], ["hollowmere_sheep", "sheep", -96, 338, 6, 8, 26], ["hollowmere_ravens", "raven", -58, 276, 3, 4, 12],
	["barn_hens", "hen", -108, 164, 4, 4, 12], ["barn_cow", "cow", -92, 176, 1, 4, 20],
	# the farms of the west and the north-west
	["farmhouse_hens", "hen", -211, -112, 5, 4, 12], ["farmhouse_dog", "dog", -220, -124, 1, 4, 10], ["farmhouse_cows", "cow", -236, -96, 2, 6, 20],
	["farm_sheep", "sheep", -246, -134, 6, 8, 24], ["west_barn_hens", "hen", -290, -54, 4, 4, 12], ["west_barn_sheep", "sheep", -300, -88, 5, 7, 22],
	["south_barn_hens", "hen", -150, -194, 4, 4, 12], ["hayfield_sheep", "sheep", -276, -178, 5, 7, 22],
	["thornhollow_hens", "hen", -219, -194, 3, 3, 10], ["thornhollow_dog", "dog", -204, -198, 1, 4, 10],
	["shepherd_sheep", "sheep", -104, -222, 7, 9, 24], ["shepherd_dog", "dog", -112, -230, 1, 4, 10],
	# high rocky ground
	["overlook_goats", "goat", -240, 8, 4, 5, 46], ["crag_goats", "goat", 118, 125, 3, 6, 26], ["east_crag_goats", "goat", 290, 89, 3, 6, 26],
	["south_crag_goats", "goat", 95, 353, 3, 6, 30], ["castle_back_goats", "goat", 238, -224, 3, 6, 30], ["keel_goats", "goat", -330, 840, 3, 6, 40],
	["hoar_goats", "goat", -800, 250, 3, 6, 40],
	# wood edges and quiet meadows
	["holt_deer", "deer", 204, 52, 4, 8, 28], ["mire_deer", "deer", -50, -206, 4, 8, 28], ["hedge_deer", "deer", -196, 30, 3, 8, 28],
	["south_meadow_deer", "deer", 12, 244, 5, 9, 30], ["farrow_deer", "deer", -640, -640, 3, 8, 40],
	["south_hart", "stag", 30, 290, 1, 4, 30], ["holt_hart", "stag", 226, 84, 1, 4, 30], ["north_hart", "stag", -20, -180, 1, 4, 30],
	["east_fox", "fox", 248, 118, 1, 3, 26], ["north_fox", "fox", -62, -150, 1, 3, 26], ["west_fox", "fox", -306, 176, 1, 3, 26], ["south_fox", "fox", 132, 206, 1, 3, 26],
	["sallow_fox", "fox", 480, 830, 1, 3, 40],
	# ruins, graves, gallows and the castle: ravens
	["siege_ravens", "raven", 216, -104, 4, 5, 14], ["siege_grave_ravens", "raven", 190, -96, 3, 4, 12],
	["broken_village_ravens", "raven", -196, 150, 4, 6, 16], ["graveyard_ravens", "raven", 114, 86, 3, 4, 12], ["south_graves_ravens", "raven", 156, 218, 2, 4, 12],
	["stones_ravens", "raven", 36, -136, 3, 4, 12], ["north_watch_ravens", "raven", -152, -98, 2, 4, 12], ["hoar_ravens", "raven", -826, 246, 4, 5, 30],
	["sallow_ravens", "raven", 506, 800, 4, 5, 30], ["keel_ravens", "raven", -346, 820, 3, 4, 30], ["farrow_ravens", "raven", -690, -676, 3, 5, 30],
	["cinder_ravens", "raven", 820, -570, 3, 5, 40],
]

# id, kind (data/enemies.json), x, z, how far it may be moved, patrol (m)
const FOES: Array = [
	["bear_west", "bear", -336, -14, 40, 12], ["bear_south_east", "bear", 306, 228, 40, 12], ["bear_castle_back", "bear", 286, -232, 40, 12],
	["mirewood_boar", "boar", 78, -212, 30, 14], ["mirewood_boar_2", "boar", 96, -226, 30, 14], ["holt_boar", "boar", 336, 52, 30, 14], ["holt_boar_2", "boar", 350, 30, 30, 14],
	["hedge_boar", "boar", -292, 44, 30, 14], ["hedge_boar_2", "boar", -280, -10, 30, 14],
]

var _hf: Heightfield
var _out: KeepOutMask
var _holes: Array[Rect2]
var _spawn: Vector2
var _groves: Array = []
var _folk: Array[Vector2] = []
var _taken: Array[Vector2] = []
var _centres: Dictionary = {}


func _init() -> void:
	var area: Dictionary = EnemyTable.read("res://data/areas/vale.json")
	_hf = Heightfield.from_dict(area)
	for island: Dictionary in area.get("islands", []):
		_centres[island["name"]] = Vector2(island["centre"][0], island["centre"][1])
	_out = SiteRegistry.keep_out("vale", 0.8)
	_holes = _hf.holes()
	var at: Vector3 = _hf.spawn_point()
	_spawn = Vector2(at.x, at.z)
	_groves = EnemyTable.read(GROVES).get("groves", [])
	var cast: Dictionary = EnemyTable.read(CAST)
	for entry: Dictionary in (cast.get("enemies", []) as Array) + (cast.get("people", []) as Array):
		_folk.append(Vector2(float(entry["x"]), float(entry["z"])))
	var kinds: Dictionary = EnemyTable.read(KINDS).get("kinds", {})
	var herds: Array = []
	var foes: Array = []
	var failed: int = 0
	for row: Array in HERDS:
		if not kinds.has(row[1]):
			failed += 1
			print("PLACE %s: no kind '%s' in %s" % [row[0], row[1], KINDS])
			continue
		var steep: float = 38.0 if row[1] == "goat" else 26.0
		var wish: Vector2 = Vector2(row[2], row[3]) + _shift(Vector2(row[2], row[3]))
		var found: Dictionary = _best(wish, float(row[6]), float(row[5]), steep, false)
		if found.is_empty():
			failed += 1
			print("PLACE no room for ", row[0])
			continue
		var spot: Vector2 = found["at"]
		_taken.append(spot)
		herds.append({"id": row[0], "kind": row[1], "x": snappedf(spot.x, 0.1), "z": snappedf(spot.y, 0.1), "n": row[4], "spread": row[5], "open": found["open"]})
	for row: Array in FOES:
		if not EnemyTable.has_kind(row[1]):
			failed += 1
			print("PLACE %s: no kind '%s' in enemies.json" % [row[0], row[1]])
			continue
		var wish: Vector2 = Vector2(row[2], row[3]) + _shift(Vector2(row[2], row[3]))
		var found: Dictionary = _best(wish, float(row[4]), 3.0, 22.0, true)
		if found.is_empty():
			failed += 1
			print("PLACE no room for ", row[0])
			continue
		var spot: Vector2 = found["at"]
		_taken.append(spot)
		foes.append({"id": row[0], "kind": row[1], "x": snappedf(spot.x, 0.1), "z": snappedf(spot.y, 0.1), "yaw": snappedf(fposmod(spot.angle() * 57.3, 360.0), 1.0), "patrol": row[5]})
	var lines := PackedStringArray()
	lines.append('{\n\t"_comment": "W23: the beasts of the Vale and its islands, read by scripts/systems/beasts.gd. Written by tools/place_beasts.gd (change the lists there and run it again); tests/test_w23_beasts.gd checks every row. herds: kind from data/beasts.json, n bodies within `spread` metres of x, z; open: how far dry, gentle, unbuilt, treeless ground reaches from the post in sixteen directions (the first toward +x, turning toward +z), which is where the herd may graze and run. foes: kind from data/enemies.json, made like the cast\'s enemies, at least 150 m from where a journey begins.",\n\t"herds": [')
	for i: int in herds.size():
		lines.append("\t\t%s%s" % [JSON.stringify(herds[i], "", false), "," if i < herds.size() - 1 else ""])
	lines.append('\t],\n\t"foes": [')
	for i: int in foes.size():
		lines.append("\t\t%s%s" % [JSON.stringify(foes[i], "", false), "," if i < foes.size() - 1 else ""])
	lines.append("\t]\n}")
	var file: FileAccess = FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	var bodies: int = 0
	for herd: Dictionary in herds:
		bodies += int(herd["n"])
	print("PLACE herds=%d bodies=%d foes=%d failed=%d spawn=%s" % [herds.size(), bodies, foes.size(), failed, _spawn])
	quit()


# An island that has been moved since the lists were written takes its beasts with it.
func _shift(at: Vector2) -> Vector2:
	for name: String in ISLANDS:
		var was: Vector2 = ISLANDS[name]
		if at.distance_to(was) < 260.0 and _centres.has(name):
			return (_centres[name] as Vector2) - was
	return Vector2.ZERO


# The spot near `wish` with the most room round it; {} when none has enough.
func _best(wish: Vector2, search: float, spread: float, steep: float, hostile: bool) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -INF
	var start: float = float(_taken.size()) * 2.399
	for i: int in 70:
		var at: Vector2 = wish + Vector2.from_angle(start + float(i) * 2.399) * search * sqrt(float(i) / 70.0)
		if not _free(at, steep, hostile):
			continue
		var apart: bool = true
		for other: Vector2 in _taken:
			apart = apart and other.distance_to(at) > 9.0
		if not apart:
			continue
		if hostile: # it walks on its own feet and finds its own way: the nearest good spot will do
			var room: bool = true
			for k: int in 8:
				room = room and _free(at + Vector2.from_angle(float(k) * TAU / 8.0) * 4.0, steep + 6.0, true)
			if room:
				return {"at": at}
			continue
		if _quick(at, steep) < 3:
			continue
		var open: Array = _open(at, steep)
		var least: float = INF
		var mean: float = 0.0
		for reach: float in open:
			least = minf(least, reach)
			mean += minf(reach, 30.0) / float(SECTORS)
		if least < 2.0 or mean < maxf(spread * 1.1, 4.0):
			continue
		var score: float = mean + minf(least, 8.0) - at.distance_to(wish) * 0.5
		if score > best_score:
			best_score = score
			best = {"at": at, "open": open}
	return best


func _quick(at: Vector2, steep: float) -> int:
	var clear: int = 0
	for k: int in 8:
		var way: Vector2 = Vector2.from_angle(float(k) * TAU / 8.0)
		clear += 1 if _free(at + way * 3.0, steep, false) and _free(at + way * 6.0, steep, false) else 0
	return clear


# Sixteen reaches, each the least of the ray itself and the two beside it.
func _open(at: Vector2, steep: float) -> Array:
	var rays: PackedFloat32Array = PackedFloat32Array()
	for k: int in SECTORS * 2:
		var way: Vector2 = Vector2.from_angle(float(k) * TAU / float(SECTORS * 2))
		var reach: float = 0.0
		while reach + STEP <= REACH and _free(at + way * (reach + STEP), steep, false):
			reach += STEP
		rays.append(reach)
	var out: Array = []
	for k: int in SECTORS:
		out.append(int(minf(rays[k * 2], minf(rays[(k * 2 + 1) % rays.size()], rays[(k * 2 - 1 + rays.size()) % rays.size()]))))
	return out


func _free(at: Vector2, steep: float, hostile: bool) -> bool:
	if _hf.is_underwater(at.x, at.y) or _hf.in_river(at.x, at.y, 2.5) or _hf.height_at(at.x, at.y) < _hf.sea_level() + 0.6:
		return false
	if _hf.slope_at(at.x, at.y) > steep:
		return false
	if _out.blocks_near(at.x, at.y, 1.2) or Heightfield.point_in_holes(_holes, at.x, at.y):
		return false
	if hostile:
		if at.distance_to(_spawn) < START_CLEAR:
			return false
		for gate: Dictionary in Waygates.destinations():
			var stands: Array = (gate["site"] as Dictionary)["at"]
			if at.distance_to(Vector2(float(stands[0]), float(stands[1]))) < GATE_CLEAR:
				return false
		for village: Array in VILLAGES:
			if at.distance_to(Vector2(village[0], village[1])) < float(village[2]):
				return false
		for one: Vector2 in _folk:
			if at.distance_to(one) < FOLK_CLEAR:
				return false
		return true
	# a herd is moved flat over the ground and would walk through trunks: it keeps out of the woods
	for grove: Dictionary in _groves:
		var centre: Array = grove["centre"]
		if at.distance_to(Vector2(float(centre[0]), float(centre[1]))) < float(grove["radius"]) * 0.96:
			return false
	return true
