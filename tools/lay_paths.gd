extends SceneTree
## Lays the footpaths of an area (scripts/systems/footpaths.gd): for every place somebody lives, works, prays or camps,
## the way a person would walk from its door to the road, round buildings, water, steep ground and trees, and along a path
## that is already there rather than beside it. Run it after moving sites; it rewrites data/areas/<area>_paths.json.
##
##   GODOTC --headless --path . --script tools/lay_paths.gd -- --area vale

const CELL := 2.0
const HALF := 1000.0
const STEEP := 33.0
const LONGEST := 420.0
## Places nobody goes to on foot, or that stand by the road already.
const NOT: Array[String] = ["rock_", "rim_", "fill_", "riverside_", "_lamp_", "lamp_", "road_brazier", "_cart", "crossing_", "wyrdhollow", "boulders",
		"crag", "road_cut", "flood_pool", "_wall_", "keel_way", "castle_morrow", "broken_village", "hearth_chamber", "cairn", "haystacks",
		"girdle", "farrowdeep", "catacomb", "causeway", "hoar_stair", "cinder", "between", "_lane_", "orchard_fence", "hayfield", "watchfire"]
## Trodden all round, not only at a door: name -> radius.
const YARDS: Dictionary = {"square": 8.0, "hollowmere_well": 5.5, "market": 5.0, "smithy": 4.5, "workshop": 4.0, "sitting": 4.0, "camp": 4.5, "pyre": 5.0,
		"_well": 3.5, "animal_pen": 4.0, "barn": 4.0, "village_gate": 4.0, "crossroads": 5.0, "mill": 4.0, "gate_": 4.0, "fort_gate": 4.0}

var _grid := AStarGrid2D.new()
var _hf: Heightfield
var _side: int = 0
var _net: Array[Dictionary] = [] # every laid path: {cells, into, uses, faint}
var _owner: Dictionary = {} # cell -> index into _net, or -1 for the road


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var area: String = args[args.find("--area") + 1] if args.has("--area") else "vale"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/%s.json" % area))
	_hf = Heightfield.from_dict(data)
	_side = int(HALF * 2.0 / CELL)
	_survey(area)
	for p: Vector2i in _road(data):
		_owner[p] = -1
		_grid.set_point_weight_scale(p, 0.35)
	var sites: Array[Dictionary] = SiteRegistry.load_area(area)
	var wanted: Array[Dictionary] = []
	for site: Dictionary in sites:
		var id: String = str(site["id"])
		if not NOT.any(func(n: String) -> bool: return id.contains(n)) or id.begins_with("gate_") or _has_door(site):
			wanted.append({"id": id, "door": _door(site), "island": str(site.get("island", ""))})
	# The nearest to the road first, so that a farther house finds a path to join.
	wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["island"] != b["island"]:
			return a["island"] < b["island"]
		return _rank(a) < _rank(b))
	var lost := PackedStringArray()
	for place: Dictionary in wanted:
		if not _lay(place):
			lost.append(place["id"])
	_write(area, float(data.get("size", 2048.0)), wanted)
	print("places=%d paths=%d on their own=%s" % [wanted.size(), _net.size(), lost])
	quit(0)


func _rank(place: Dictionary) -> float:
	return -1.0 if str(place["id"]).begins_with("gate_") else _near(place["door"])


func _has_door(site: Dictionary) -> bool:
	return StructureBuilder.load_layout(str(site.get("layout", ""))).get("pieces", []).any(func(p: Dictionary) -> bool: return str(p["name"]).contains("doorstep"))


## The foot of the site's doorstep, or its middle when it has no door.
func _door(site: Dictionary) -> Vector2:
	var at := Vector2.ZERO
	for piece: Dictionary in StructureBuilder.load_layout(str(site.get("layout", ""))).get("pieces", []):
		if str(piece["name"]).contains("doorstep") and piece.has("at"):
			at = Vector2(float(piece["at"][0]), float(piece["at"][2]) + 0.6)
	var world: Vector3 = SiteRegistry.site_transform(site, 0.0) * Vector3(at.x, 0.0, at.y)
	return Vector2(world.x, world.z)


func _survey(area: String) -> void:
	_grid.region = Rect2i(0, 0, _side, _side)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var heights := PackedFloat32Array()
	heights.resize(_side * _side)
	for j: int in _side:
		for i: int in _side:
			var w: Vector2 = _world(Vector2i(i, j))
			heights[j * _side + i] = _hf.height_at(w.x, w.y)
	var built: KeepOutMask = SiteRegistry.keep_out(area, 0.2)
	var decks := KeepOutMask.new()
	for site: Dictionary in SiteRegistry.load_area(area):
		if str(site["id"]).begins_with("crossing_"):
			for obb: Dictionary in SiteRegistry.world_obbs(site):
				decks.add_obb(obb, 1.0)
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.035
	var wet: Rect2 = _hf.cuts_box()
	for j: int in _side:
		for i: int in _side:
			var id := Vector2i(i, j)
			var w: Vector2 = _world(id)
			if decks.blocks(w.x, w.y):
				continue
			var h: float = heights[j * _side + i]
			var dx: float = heights[j * _side + mini(i + 1, _side - 1)] - heights[j * _side + maxi(i - 1, 0)]
			var dz: float = heights[mini(j + 1, _side - 1) * _side + i] - heights[maxi(j - 1, 0) * _side + i]
			var slope: float = rad_to_deg(atan(Vector2(dx, dz).length() / (2.0 * CELL)))
			var inland: bool = w.length() < _hf.ridge_inner_radius()
			var shore: float = (_hf.water_level() if inland else _hf.sea_level()) + 0.5
			if slope > STEEP or h < shore or built.blocks_near(w.x, w.y, 0.9) or (wet.has_point(w) and _hf.in_river(w.x, w.y, 1.5)):
				_grid.set_point_solid(id, true)
				continue
			_grid.set_point_weight_scale(id, 1.0 + pow(slope / 13.0, 2.0) + 0.9 * absf(noise.get_noise_2dv(w)) * 2.0)
	# Trees are walked round, not walked through.
	var level: Node = (load("res://scenes/levels/%s.tscn" % area) as PackedScene).instantiate()
	var forest: Forest = level.get_node(^"%Forest") as Forest
	forest.stream_build_radius = 1.0
	forest.height_sampler = _hf.height_at
	forest.rebuild()
	for at: Vector3 in forest.get("_plan").get("positions", PackedVector3Array()):
		var id: Vector2i = _cell(Vector2(at.x, at.z))
		if _grid.is_in_boundsv(id) and not _grid.is_point_solid(id):
			_grid.set_point_weight_scale(id, _grid.get_point_weight_scale(id) + 3.0)
	level.free()


func _world(id: Vector2i) -> Vector2:
	return (Vector2(id) + Vector2.ONE * 0.5) * CELL - Vector2.ONE * HALF


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(((p + Vector2.ONE * HALF) / CELL).floor())


func _road(data: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var points: Array = (data["material"]["road"] as Dictionary)["waypoints"]
	for i: int in points.size() - 1:
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		for k: int in int(a.distance_to(b) / CELL) + 1:
			var id: Vector2i = _cell(a.move_toward(b, float(k) * CELL))
			if not out.has(id) and not _grid.is_point_solid(id):
				out.append(id)
	return out


func _near(p: Vector2) -> float:
	var best: float = INF
	for id: Vector2i in _owner:
		best = minf(best, _world(id).distance_squared_to(p))
	return sqrt(best)


func _lay(place: Dictionary) -> bool:
	var door: Vector2 = place["door"]
	var from: Vector2i = _open(_cell(door))
	if from.x < 0:
		return false
	# The dozen nearest points already trodden, by the crow; the cheapest real walk to any of them wins.
	var near: Array[Vector2i] = []
	for id: Vector2i in _owner:
		if _world(id).distance_to(door) < LONGEST:
			near.append(id)
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	var best: Array[Vector2i] = []
	var cost: float = INF
	for k: int in mini(near.size(), 60):
		if k > 6 and k % 9 != 0:
			continue
		var way: Array[Vector2i] = _grid.get_id_path(from, near[k])
		var c: float = 0.0
		for id: Vector2i in way:
			c += _grid.get_point_weight_scale(id)
		if not way.is_empty() and c < cost:
			cost = c
			best = way
	var alone: bool = best.is_empty() or float(best.size()) * CELL > LONGEST * 1.4
	var cells: Array[Vector2i] = []
	var into: int = -1
	if alone:
		cells.append(from)
	else:
		for id: Vector2i in best:
			cells.append(id)
			if _owner.has(id):
				into = _owner[id]
				break
	var index: int = _net.size()
	_net.append({"cells": cells, "into": into, "uses": 1, "door": door})
	for id: Vector2i in cells:
		if not _owner.has(id):
			_owner[id] = index
		_grid.set_point_weight_scale(id, minf(_grid.get_point_weight_scale(id), 0.4))
	var up: int = into
	while up >= 0:
		_net[up]["uses"] += 1
		up = _net[up]["into"]
	return not alone


## The nearest cell to `id` a person can stand in.
func _open(id: Vector2i) -> Vector2i:
	for r: int in 9:
		var best := Vector2i(-1, -1)
		for dx: int in range(-r, r + 1):
			for dz: int in range(-r, r + 1):
				var c: Vector2i = id + Vector2i(dx, dz)
				if maxi(absi(dx), absi(dz)) == r and _grid.is_in_boundsv(c) and not _grid.is_point_solid(c) and (best.x < 0 or c.distance_squared_to(id) < best.distance_squared_to(id)):
					best = c
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


func _write(area: String, size: float, wanted: Array[Dictionary]) -> void:
	var rows := PackedStringArray()
	var metres: float = 0.0
	for path: Dictionary in _net:
		var cells: Array = path["cells"]
		if cells.size() < 2:
			continue
		var line := PackedVector2Array([path["door"]])
		for k: int in cells.size():
			if k > 0 and (k % 3 == 0 or k == cells.size() - 1):
				line.append(_world(cells[k]))
		for pass_no: int in 2: # Chaikin: feet cut corners
			var soft := PackedVector2Array([line[0]])
			for k: int in line.size() - 1:
				soft.append(line[k].lerp(line[k + 1], 0.25))
				soft.append(line[k].lerp(line[k + 1], 0.75))
			soft.append(line[line.size() - 1])
			line = soft
		var numbers := PackedStringArray()
		var last := Vector2.INF
		for k: int in line.size():
			if last.distance_to(line[k]) < 1.2 and k < line.size() - 1:
				continue
			metres += 0.0 if k == 0 else last.distance_to(line[k])
			last = line[k]
			numbers.append("%.1f,%.1f" % [last.x, last.y])
		var uses: float = float(path["uses"])
		rows.append('\t\t{"half": %.2f, "wear": %.2f, "points": [%s]}' % [minf(0.42 + 0.17 * sqrt(uses), 1.3), minf(0.74 + 0.05 * uses, 1.0), ",".join(numbers)])
	for way: Dictionary in _hf.graded().ways(): # a ledge cut into a wall is a path by itself
		var ledge: PackedVector3Array = way["line"]
		if ledge.size() > 2:
			var trod := PackedStringArray()
			for q: Vector3 in ledge:
				trod.append("%.1f,%.1f" % [q.x, q.z])
			rows.append('\t\t{"half": 0.75, "wear": 0.95, "points": [%s]}' % ",".join(trod))
	var yards := PackedStringArray()
	for place: Dictionary in wanted:
		var radius: float = 1.9
		for key: String in YARDS:
			if str(place["id"]).contains(key):
				radius = maxf(radius, YARDS[key])
		yards.append("[%.1f,%.1f,%.1f,%.2f]" % [place["door"].x, place["door"].y, radius, 0.9])
	var text: String = '{\n\t"_comment": "Written by tools/lay_paths.gd: do not edit by hand, run it again after moving a site.",\n\t"size": %.1f,\n\t"paths": [\n%s\n\t],\n\t"yards": [%s]\n}\n' % [size, ",\n".join(rows), ",".join(yards)]
	var file: FileAccess = FileAccess.open("res://data/areas/%s_paths.json" % area, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	print("metres=%d bytes=%d" % [int(metres), text.length()])
