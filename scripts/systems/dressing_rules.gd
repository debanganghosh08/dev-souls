extends RefCounted
## Where a rule-driven dressing set may stand (G-SCATTER). LevelDressing owns one of these per build and
## asks it three things: which lattice points of a set's `zones` pass the set's `rules` (candidates), whether
## a point is fenced off (blocked), and what transform a piece gets there (transform_for).
##
## It reads the world from data, not from the level, so the same answers come out in the game and in a
## headless test: the file's `area` (res://data/areas/*.json) gives the Heightfield, the islands, the road
## and both water levels; `sites` names the SiteRegistry area whose footprints nothing may stand on.
##
## zones   {"min", "max"} rect · {"ring": [r0, r1], "centre": [x, z]} · {"circle": [x, z, r]} ·
##         {"island": "<name>" or "*", "from": 0, "to": 1} (fractions of radius + shore; an island the area
##         does not have yet is skipped, one it gains later is dressed by "*") ·
##         {"circles": "res://file.json", "list": "groves", "grow": 0} ({centre, radius} rows) · {"world": true} ·
##         {"sites": true, "grow": 6} (a box round every built footprint: the ground beside walls).
##         Any zone may carry its own "chance" multiplier.
## bury k: lower a slope-facing piece by k x the ground's fall across its front half (hides a scan's skirt).
## keep_clear rows are {at, radius} or {file, radius}: every {"at"} row of every list in that JSON file.
## rules   slope [lo, hi] degrees over slope_eps metres · height [lo, hi] · above_water [lo, hi] (metres
##         over the sea outside the ridge, the pond level or a river surface inside; default: dry ground) ·
##         noise {scale, min, max, seed} (clusters: only where a 0..1 noise falls in [min, max]) ·
##         toward {"at": [x, z], "dot": [lo, hi]} (which way the slope faces: 1 is straight at the point) ·
##         near_site R (only within R metres of built ground; the fences still keep it off the footprint).
##         away [[x, z, r], ...] (never inside these circles: no green weeds on the snowed-in island).

const SITE_COARSE := 16.0
const SITE_REACH := 14.0
const DEFAULT_DRY := 0.2
## Metres of rock that may stand above the ground behind it.
const PROUD := 0.3

var hf: Heightfield = null
var height_sampler: Callable = Callable()
# Built footprints (SiteRegistry OBBs and terrain holes), indexed by SITE_COARSE cell. Tested exactly, one
# OBB at a time: rasterising them into a KeepOutMask a second time would cost the level a third of a second.
var _obbs: Array[Dictionary] = []
var _coarse: Dictionary = {}
var _rects: Array = []
var _corridors: Array[Dictionary] = []
var _clear: Array[Dictionary] = []
var _noises: Dictionary = {}
var _area: Dictionary = {}
var _lists: Dictionary = {}
var _sea_from: float = INF
var _river_reach: float = 0.0


func setup(data: Dictionary, level_height: Callable) -> void:
	_rects = data.get("keep_out", [])
	var area_path: String = str(data.get("area", ""))
	if area_path != "" and FileAccess.file_exists(area_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(area_path))
		if parsed is Dictionary:
			_area = parsed
			hf = Heightfield.from_dict(_area)
			_river_reach = hf.reach_of_cuts() + 6.0
			if hf.has_sea():
				_sea_from = hf.ridge_inner_radius() + 40.0
			var road: Dictionary = (_area.get("material", {}) as Dictionary).get("road", {})
			_add_corridor(road.get("waypoints", []), float(road.get("half_width", 0.0)) + float(data.get("road_margin", 1.0)))
	# The file's own heightfield when it names an area (the level's is the same function over the same
	# data, and this one is private to the plan, so worker threads may read it); else whatever the level gave.
	height_sampler = hf.height_at if hf != null else level_height
	for raw: Variant in data.get("corridors", []):
		if raw is Dictionary:
			_add_corridor((raw as Dictionary).get("points", []), float((raw as Dictionary).get("half_width", 4.0)))
	for raw: Variant in data.get("keep_clear", []):
		if raw is Dictionary:
			var reach: float = float((raw as Dictionary).get("radius", 8.0))
			if (raw as Dictionary).has("file"):
				# Every {"at": [x, z]} row of every list in the file: berths added later are fenced with no edit here.
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(str((raw as Dictionary)["file"])))
				if parsed is Dictionary:
					for key: Variant in (parsed as Dictionary):
						if (parsed as Dictionary)[key] is Array:
							for row: Variant in ((parsed as Dictionary)[key] as Array):
								if row is Dictionary and (row as Dictionary).has("at"):
									var spot: Array = (row as Dictionary)["at"]
									_clear.append({"at": Vector2(float(spot[0]), float(spot[1])), "radius": reach})
				continue
			var at: Array = (raw as Dictionary).get("at", [0, 0])
			_clear.append({"at": Vector2(float(at[0]), float(at[1])), "radius": reach})
	var sites: String = str(data.get("sites", ""))
	if sites != "":
		for site: Dictionary in SiteRegistry.load_area(sites):
			_obbs.append_array(SiteRegistry.world_obbs(site))
		for hole: Rect2 in SiteRegistry.snapped_holes(sites):
			_obbs.append(Footprint.rect_obb(hole))
		for index: int in _obbs.size():
			var box: Rect2 = Footprint.bounds(_obbs[index], SITE_REACH)
			for i: int in range(floori(box.position.x / SITE_COARSE), floori(box.end.x / SITE_COARSE) + 1):
				for j: int in range(floori(box.position.y / SITE_COARSE), floori(box.end.y / SITE_COARSE) + 1):
					var cell := Vector2i(i, j)
					if not _coarse.has(cell):
						_coarse[cell] = []
					(_coarse[cell] as Array).append(index)


## True when built ground lies within `radius` (at most SITE_REACH) of (x, z).
func near_site(x: float, z: float, radius: float) -> bool:
	var cell := Vector2i(floori(x / SITE_COARSE), floori(z / SITE_COARSE))
	if not _coarse.has(cell):
		return false
	var margin: float = minf(radius, SITE_REACH)
	for index: int in _coarse[cell] as Array:
		if Footprint.has_point(_obbs[index], x, z, margin):
			return true
	return false


func _add_corridor(points: Array, half: float) -> void:
	for i: int in range(1, points.size()):
		var a: Array = points[i - 1]
		var b: Array = points[i]
		_corridors.append({"a": Vector2(float(a[0]), float(a[1])), "b": Vector2(float(b[0]), float(b[1])), "half": half})


## Fills the lazy caches a set will read (its noise, its zone lists), so planning it is read-only.
func prime(set: Dictionary) -> void:
	var rules: Dictionary = set.get("rules", {})
	if rules.has("noise"):
		_noise(rules["noise"])
	shapes(set.get("zones", []))


## True when a piece of `radius` at (x, z) would stand on a keep_out rect, a kept-clear spot, a route
## corridor or built ground.
func blocked(x: float, z: float, radius: float) -> bool:
	var p := Vector2(x, z)
	for rect: Variant in _rects:
		if rect is Dictionary:
			var lo: Array = (rect as Dictionary).get("min", [0, 0])
			var hi: Array = (rect as Dictionary).get("max", [0, 0])
			if x >= float(lo[0]) and x <= float(hi[0]) and z >= float(lo[1]) and z <= float(hi[1]):
				return true
	for spot: Dictionary in _clear:
		var reach: float = float(spot["radius"]) + radius
		if p.distance_squared_to(spot["at"]) < reach * reach:
			return true
	for c: Dictionary in _corridors:
		var reach: float = float(c["half"]) + radius
		var a: Vector2 = c["a"]
		var b: Vector2 = c["b"]
		if absf(p.x - (a.x + b.x) * 0.5) > absf(a.x - b.x) * 0.5 + reach or absf(p.y - (a.y + b.y) * 0.5) > absf(a.y - b.y) * 0.5 + reach:
			continue
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < reach * reach:
			return true
	return near_site(x, z, radius + 0.9)


func ground(x: float, z: float) -> float:
	return float(height_sampler.call(x, z)) if height_sampler.is_valid() else 0.0


func normal(x: float, z: float, eps: float) -> Vector3:
	if not height_sampler.is_valid():
		return Vector3.UP
	var dx: float = ground(x + eps, z) - ground(x - eps, z)
	var dz: float = ground(x, z + eps) - ground(x, z - eps)
	return Vector3(-dx, 2.0 * eps, -dz).normalized()


## The water surface a point is judged against: the sea outside the ridge, the pond level inside, or a
## river's surface where one runs near. -INF when the file names no area.
func water_at(x: float, z: float) -> float:
	if hf == null:
		return -INF
	if x * x + z * z > _sea_from * _sea_from:
		return hf.sea_level()
	var level: float = hf.water_level()
	var river: Vector2 = hf.surface_at(x, z)
	if river.y < _river_reach:
		level = maxf(level, river.x)
	return level


## [height, normal] when (x, z) passes `rules`, else an empty array. Cheap tests first.
func evaluate(x: float, z: float, rules: Dictionary) -> Array:
	for spot: Array in rules.get("away", []):
		if Vector2(x - float(spot[0]), z - float(spot[1])).length() < float(spot[2]):
			return []
	if rules.has("noise"):
		var n: Dictionary = rules["noise"]
		var v: float = _noise(n).get_noise_2d(x, z) * 0.5 + 0.5
		if v < float(n.get("min", 0.0)) or v > float(n.get("max", 1.0)):
			return []
	if rules.has("near_site"):
		if not near_site(x, z, float(rules["near_site"])):
			return []
	var h: float = ground(x, z)
	if rules.has("height"):
		var band: Array = rules["height"]
		if h < float(band[0]) or h > float(band[1]):
			return []
	# A river's surface counts as the water wherever one runs near, so "dry" also means out of the river.
	var water: float = water_at(x, z)
	if water > -INF:
		var over: float = h - water
		var wet: Array = rules.get("above_water", [DEFAULT_DRY, INF])
		if over < float(wet[0]) or over > float(wet[1]):
			return []
	# Forward differences off the height already in hand: two more samples, not four (height_at is ~9 us).
	var eps: float = float(rules.get("slope_eps", 0.5))
	var up: Vector3 = Vector3(h - ground(x + eps, z), eps, h - ground(x, z + eps)).normalized() if height_sampler.is_valid() else Vector3.UP
	if rules.has("slope"):
		var deg: float = rad_to_deg(acos(clampf(up.y, -1.0, 1.0)))
		var span: Array = rules["slope"]
		if deg < float(span[0]) or deg > float(span[1]):
			return []
	if rules.has("toward"):
		var t: Dictionary = rules["toward"]
		var at: Array = t.get("at", [0, 0])
		var out := Vector2(up.x, up.z)
		var to := Vector2(float(at[0]) - x, float(at[1]) - z)
		var dot: float = out.normalized().dot(to.normalized()) if out.length_squared() > 0.0001 and to.length_squared() > 0.0001 else 0.0
		var want: Array = t.get("dot", [0.0, 1.0])
		if dot < float(want[0]) or dot > float(want[1]):
			return []
	return [h, up]


func _noise(n: Dictionary) -> FastNoiseLite:
	var key: String = "%s/%s" % [n.get("seed", 0), n.get("scale", 40.0)]
	if not _noises.has(key):
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.seed = int(n.get("seed", 0))
		noise.frequency = 1.0 / maxf(float(n.get("scale", 40.0)), 0.1)
		_noises[key] = noise
	return _noises[key]


## Every zone as {box: Rect2, c: Vector2, r0, r1 (r1 < 0 for a rect), chance}.
func shapes(zones: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Variant in zones:
		if not raw is Dictionary:
			continue
		var zone: Dictionary = raw
		var chance: float = float(zone.get("chance", 1.0))
		if zone.has("min"):
			var lo: Array = zone["min"]
			var hi: Array = zone["max"]
			out.append({"box": Rect2(float(lo[0]), float(lo[1]), float(hi[0]) - float(lo[0]), float(hi[1]) - float(lo[1])), "r1": -1.0, "chance": chance})
		elif zone.has("world"):
			var half: float = float(_area.get("size", 1024.0)) * 0.5
			out.append({"box": Rect2(-half, -half, half * 2.0, half * 2.0), "r1": -1.0, "chance": chance})
		elif zone.has("ring"):
			var ring: Array = zone["ring"]
			var c: Array = zone.get("centre", [0, 0])
			out.append(_round(Vector2(float(c[0]), float(c[1])), float(ring[0]), float(ring[1]), chance))
		elif zone.has("circle"):
			var circle: Array = zone["circle"]
			out.append(_round(Vector2(float(circle[0]), float(circle[1])), 0.0, float(circle[2]), chance))
		elif zone.has("island"):
			for island: Variant in _area.get("islands", []):
				if island is Dictionary and (str(zone["island"]) == "*" or str((island as Dictionary).get("name", "")) == str(zone["island"])):
					var at: Array = (island as Dictionary).get("centre", [0, 0])
					var reach: float = float((island as Dictionary).get("radius", 0.0)) + float((island as Dictionary).get("shore", 0.0))
					out.append(_round(Vector2(float(at[0]), float(at[1])), reach * float(zone.get("from", 0.0)), reach * float(zone.get("to", 1.0)), chance))
		elif zone.has("sites"):
			for obb: Dictionary in _obbs:
				out.append({"box": Footprint.bounds(obb, float(zone.get("grow", 6.0))), "r1": -1.0, "chance": chance})
		elif zone.has("circles"):
			for row: Variant in _list(str(zone["circles"]), str(zone.get("list", ""))):
				if row is Dictionary and (row as Dictionary).has("centre"):
					var at: Array = (row as Dictionary)["centre"]
					out.append(_round(Vector2(float(at[0]), float(at[1])), 0.0, float((row as Dictionary).get("radius", 0.0)) + float(zone.get("grow", 0.0)), chance))
	return out


func _round(c: Vector2, r0: float, r1: float, chance: float) -> Dictionary:
	return {"box": Rect2(c.x - r1, c.y - r1, r1 * 2.0, r1 * 2.0), "c": c, "r0": r0, "r1": r1, "chance": chance}


func _list(path: String, list: String) -> Array:
	var key: String = path + "::" + list
	if not _lists.has(key):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_lists[key] = (parsed as Dictionary).get(list, []) if parsed is Dictionary else []
	return _lists[key]


## Lattice candidates of a set: one jittered point per `spacing` cell of each zone, kept by `chance`, the
## rules and the fences, and at least `min_gap` from the ones before it. With `cluster` {count [lo, hi],
## radius} every kept point brings count - 1 more from the disc round it, each under the same rules: a
## coarse lattice of clumps costs a fraction of a fine lattice thinned by noise (height_at is ~9 us).
## Each candidate is [x, z, height, normal]. A cell shared by two zones is rolled once.
func candidates(set: Dictionary, radius: float, rng: RandomNumberGenerator) -> Array[Array]:
	var out: Array[Array] = []
	var step: float = maxf(float(set.get("spacing", 10.0)), 0.25)
	var chance: float = float(set.get("chance", 1.0))
	var rules: Dictionary = set.get("rules", {})
	var gap2: float = float(set.get("min_gap", 0.0)) * float(set.get("min_gap", 0.0))
	var cluster: Dictionary = set.get("cluster", {})
	var count: Array = cluster.get("count", [1, 1])
	var reach: float = float(cluster.get("radius", 0.0))
	var seen: Dictionary = {}
	for shape: Dictionary in shapes(set.get("zones", [])):
		var box: Rect2 = shape["box"]
		var r1: float = shape["r1"]
		var keep: float = chance * float(shape["chance"])
		for ix: int in range(floori(box.position.x / step), ceili(box.end.x / step)):
			for iz: int in range(floori(box.position.y / step), ceili(box.end.y / step)):
				var x: float = (float(ix) + rng.randf()) * step
				var z: float = (float(iz) + rng.randf()) * step
				if rng.randf() > keep:
					continue
				if r1 >= 0.0:
					var d2: float = (shape["c"] as Vector2).distance_squared_to(Vector2(x, z))
					if d2 > r1 * r1 or d2 < float(shape["r0"]) * float(shape["r0"]):
						continue
				elif not box.has_point(Vector2(x, z)):
					continue
				var cell := Vector2i(ix, iz)
				if seen.has(cell):
					continue
				seen[cell] = true
				if not _take(out, x, z, rules, radius, gap2):
					continue
				for _i: int in rng.randi_range(int(count[0]), int(count[1])) - 1:
					var angle: float = rng.randf() * TAU
					var d: float = sqrt(rng.randf()) * reach
					_take(out, x + cos(angle) * d, z + sin(angle) * d, rules, radius, gap2)
	return out


func _take(out: Array[Array], x: float, z: float, rules: Dictionary, radius: float, gap2: float) -> bool:
	var found: Array = evaluate(x, z, rules)
	if found.is_empty() or blocked(x, z, radius):
		return false
	if gap2 > 0.0:
		for other: Array in out:
			var dx: float = float(other[0]) - x
			var dz: float = float(other[1]) - z
			if dx * dx + dz * dz < gap2:
				return false
	out.append([x, z, found[0], found[1]])
	return true


## Satellites: `count` points at `radius` metres off each parent, under the same rules and fences.
func around(set: Dictionary, parents: Array[Transform3D], parent_radius: float, radius: float, rng: RandomNumberGenerator) -> Array[Array]:
	var out: Array[Array] = []
	var spec: Dictionary = set["around"]
	var count: Array = spec.get("count", [1, 3])
	var reach: Array = spec.get("radius", [1.0, 3.0])
	var rules: Dictionary = set.get("rules", {})
	for parent: Transform3D in parents:
		var body: float = parent_radius * parent.basis.get_scale().x
		for _i: int in rng.randi_range(int(count[0]), int(count[1])):
			var angle: float = rng.randf() * TAU
			var d: float = body + rng.randf_range(float(reach[0]), float(reach[1]))
			var x: float = parent.origin.x + cos(angle) * d
			var z: float = parent.origin.z + sin(angle) * d
			var found: Array = evaluate(x, z, rules)
			if found.is_empty() or blocked(x, z, radius):
				continue
			out.append([x, z, found[0], found[1]])
	return out


## The piece's transform at a candidate. Keys read from the set: scale [lo, hi] · tall [lo, hi] (extra
## vertical stretch) · face "slope" (+Z turned down the slope, yaw_jitter degrees either way; else any yaw)
## · push (fraction of the piece's depth moved back into the hill, so the FACE stands at the candidate) ·
## sink (metres lowered per unit scale) · align (0 upright .. 1 lying on the slope) · y.
static func transform_for(set: Dictionary, c: Array, depth: float, rng: RandomNumberGenerator) -> Transform3D:
	var scale_range: Array = set.get("scale", [1.0, 1.0])
	var s: float = rng.randf_range(float(scale_range[0]), float(scale_range[1]))
	var tall_range: Array = set.get("tall", [1.0, 1.0])
	var tall: float = rng.randf_range(float(tall_range[0]), float(tall_range[1]))
	var up: Vector3 = c[3]
	var out := Vector2(up.x, up.z)
	var yaw: float = rng.randf() * TAU
	var at := Vector3(float(c[0]), float(c[2]) + float(set.get("y", 0.0)) - float(set.get("sink", 0.0)) * s, float(c[1]))
	if str(set.get("face", "")) == "slope" and out.length_squared() > 0.0004:
		out = out.normalized()
		yaw = atan2(out.x, out.y) + deg_to_rad(float(set.get("yaw_jitter", 0.0))) * (rng.randf() * 2.0 - 1.0)
		var back: float = float(set.get("push", 0.0)) * depth * s
		# "bury" lowers the piece by the ground's fall across its front half, so its downhill skirt meets the slope.
		at.y -= float(set.get("bury", 0.0)) * 0.5 * depth * s * minf(Vector2(up.x, up.z).length() / maxf(up.y, 0.2), 1.6)
		at.x -= out.x * back
		at.z -= out.y * back
	var basis: Basis = GroundPlacement.aligned_basis(up, yaw, float(set.get("align", 0.0)), 1.0)
	return Transform3D(basis * Basis.from_scale(Vector3(s, s * tall, s)), at)


## How far (metres) a slope-facing scan has to go down so that the hill behind it covers its open back: these scans
## are shells, and one that stands higher than the ground behind it shows its hollow, unlit inside to whoever is
## uphill. 0 when the hill already covers it, INF when it would vanish: then the piece does not belong there.
func hollow_back(t: Transform3D, box: AABB) -> float:
	var back: float = box.position.z
	var crown: float = (t * Vector3(box.get_center().x, box.end.y, back + box.size.z * 0.4)).y
	var uphill: Vector3 = -t.basis.z
	uphill = Vector3(uphill.x, 0.0, uphill.z).normalized()
	var cover: float = INF
	for side: float in [-0.45, 0.0, 0.45]:
		var foot: Vector3 = t * Vector3(box.get_center().x + box.size.x * side, box.position.y, back + box.size.z * 0.25)
		var best: float = -INF
		for step: float in [0.0, 1.5]:
			best = maxf(best, ground(foot.x + uphill.x * step, foot.z + uphill.z * step))
		cover = minf(cover, best)
	var proud: float = crown - cover - PROUD
	if proud <= 0.0:
		return 0.0
	return proud if proud < box.size.y * t.basis.get_scale().y * 0.55 else INF
