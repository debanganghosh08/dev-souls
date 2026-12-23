extends "res://tests/test_case.gd"
## W22-C: the sea, the seabed and the three islands, and -- first and most -- that the Ashen Vale inside its
## ridge is byte-identical to the world that had no sea. Pure maths from data/areas/vale.json, no scene.
##
## Every test names the broken input it catches, and where that input can be built from the real data
## (a coast pulled inside the ridge, an island at sea level, a shore of zero, a closed rim, a shoulder
## removed) the test builds it and shows the assertion failing on it.

const VALE := "res://data/areas/vale.json"
## The Vale's ridge, outer radius: the contract says nothing new may change a height inside it.
const RIDGE := 520.0
## The old `_half`: the clamp that made the ground flat past 512 m. Inside this square the old world and
## the new sample the same noise; the four caps of the ridge disc beyond it (|x| or |z| in 512..520, at the
## ridge top, no site within 130 m) were the clamp's flat extrapolation and are the one place a height
## inside 520 m is allowed to differ -- see test_half_follows_size.
const OLD_HALF := 512.0
const GRID_STEP := 6.0
const SLOPE_STEP := 24.0
## A seam is a step the dome maths cannot make: the steepest authored island (the Keel, 62 deg) climbs
## 1.9 m per metre; 3.0 is a 72 deg wall.
const MAX_STEP_PER_METRE := 3.0
## A terrace is three metres of slope that drop less than a centimetre while still above the seabed.
const TERRACE_RUN := 3
const TERRACE_DROP := 0.01
const DIRECTIONS := 36
const NEW_CRESTS: Array[String] = ["farrow_rim", "farrow_lagoon", "keel_shoulder", "spine_stack_1", "spine_stack_2",
	"spine_stack_3", "causeway_shelf", "causeway_stack_1", "causeway_stack_2", "causeway_stack_3",
	# S1-C's rest rocks, applied in Sprint 2: skerries that cap the Keel and Spine swims near 52 m.
	"keel_rest_1", "keel_rest_2", "spine_rest_1",
	# W-GATES: the Cinder's crater wall, the Sallow's bank, hill, path, knolls and pools, the Hoar's crown.
	"cinder_rim", "sallow_rim", "sallow_hill", "sallow_causey", "sallow_knoll_1", "sallow_knoll_2", "sallow_knoll_3", "sallow_knoll_4", "sallow_knoll_5", "sallow_knoll_6",
	"sallow_pool_1", "sallow_pool_2", "sallow_pool_3", "sallow_pool_4", "sallow_pool_5", "hoar_crown"]
const OLD_CRESTS: Array[String] = ["hidden_ring", "hill_1", "hill_2", "wide_water_shoulder"]
## S1-W: the river mouth lowers the ridge with four negative crests. They reach into the Vale on purpose, so they
## are Vale-side crests, pinned by name after the four the Vale paid for before W22 (owner approved, 27 Nov).
const GAP_CRESTS: Array[String] = ["river_gap_1", "river_gap_2", "river_gap_3", "river_gap_4"]

var _data: Dictionary = {}
var _hf: Heightfield
var _legacy: Heightfield


func setup() -> void:
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(VALE))
	_data = json.data
	_hf = Heightfield.from_dict(_data)
	_legacy = Heightfield.from_dict(_legacy_data())


## The Vale as it was before W22: 1024 m across, no sea, no islands, and only the crests that have a point
## inside the ridge. The rule is geometric and independent of the Heightfield's own box partition, so the
## two cannot agree by construction.
func _legacy_data() -> Dictionary:
	var d: Dictionary = _data.duplicate(true)
	d["size"] = 1024.0
	d.erase("sea_level")
	d.erase("seabed")
	d.erase("islands")
	var kept: Array = []
	for raw: Variant in d.get("crests", []):
		var crest: Dictionary = raw
		var inside: bool = false
		for p: Variant in crest.get("points", []):
			if Vector2(float(p[0]), float(p[1])).length() <= RIDGE:
				inside = true
		if inside:
			kept.append(crest)
	d["crests"] = kept
	return d


func _without_crests(names: Array[String]) -> Dictionary:
	var d: Dictionary = _data.duplicate(true)
	var kept: Array = []
	for raw: Variant in d.get("crests", []):
		if not names.has(str((raw as Dictionary).get("name", ""))):
			kept.append(raw)
	d["crests"] = kept
	return d


func _island_named(name: String) -> Dictionary:
	for island: Dictionary in _hf.islands():
		if island["name"] == name:
			return island
	return {}


func _in_sea_crest_box(p: Vector2) -> bool:
	for crest: Dictionary in _hf.sea_crests():
		if (crest["box"] as Rect2).has_point(p):
			return true
	return false


func _in_island_reach(p: Vector2) -> bool:
	for island: Dictionary in _hf.islands():
		if p.distance_to(island["centre"]) < float(island["reach"]):
			return true
	return false


## How many points of the grid inside the ridge (and the old clamp square) `a` and `b` disagree on, with
## the worst of them. Exact comparison: byte-identical means ==, not approx.
func _mismatches(a: Heightfield, b: Heightfield) -> Dictionary:
	var count: int = 0
	var total: int = 0
	var worst: float = 0.0
	var where := Vector2.ZERO
	var x: float = -OLD_HALF
	while x <= OLD_HALF:
		var z: float = -OLD_HALF
		while z <= OLD_HALF:
			if Vector2(x, z).length() <= RIDGE:
				total += 1
				var ha: float = a.height_at(x, z)
				var hb: float = b.height_at(x, z)
				if ha != hb:
					count += 1
					if absf(ha - hb) > worst:
						worst = absf(ha - hb)
						where = Vector2(x, z)
			z += GRID_STEP
		x += GRID_STEP
	return {"count": count, "total": total, "worst": worst, "where": where}


func test_the_vale_inside_its_ridge_is_byte_identical() -> void:
	var m: Dictionary = _mismatches(_hf, _legacy)
	assert_true(int(m["total"]) > 20000, "the grid covers the Vale (%d points)" % int(m["total"]))
	assert_eq(int(m["count"]), 0, "every height inside the ridge is exactly what it was (worst diff %.4f at %s)" % [m["worst"], m["where"]])
	# The ridge itself, on its outer radius, where the sea layer is nearest.
	var ring_diff: int = 0
	for k: int in DIRECTIONS * 4:
		var p: Vector2 = Vector2.from_angle(float(k) * TAU / float(DIRECTIONS * 4)) * RIDGE
		if absf(p.x) <= OLD_HALF and absf(p.y) <= OLD_HALF and _hf.height_at(p.x, p.y) != _legacy.height_at(p.x, p.y):
			ring_diff += 1
	assert_eq(ring_diff, 0, "the ridge's outer radius itself is unchanged")
	# Slopes too: normal_at reaches half a metre past the point, so this covers 520.5 m.
	var slope_diff: int = 0
	var x: float = -OLD_HALF + 1.0
	while x < OLD_HALF - 1.0:
		var z: float = -OLD_HALF + 1.0
		while z < OLD_HALF - 1.0:
			if Vector2(x, z).length() <= RIDGE and _hf.slope_at(x, z) != _legacy.slope_at(x, z):
				slope_diff += 1
			z += SLOPE_STEP
		x += SLOPE_STEP
	assert_eq(slope_diff, 0, "every slope inside the ridge is unchanged")
	# Negative control: a coast that starts inside the ridge. coast_from 500 with a 30 m wobble reaches
	# in to 470 m, and the same grid sees it.
	var broken: Dictionary = _data.duplicate(true)
	(broken["seabed"] as Dictionary)["coast_from"] = 500.0
	var bad: Dictionary = _mismatches(Heightfield.from_dict(broken), _legacy)
	assert_true(int(bad["count"]) > 0, "negative control: a coast pulled inside the ridge changes heights the grid catches (%d)" % int(bad["count"]))


func test_half_follows_size() -> void:
	assert_eq(_hf.size(), 2048.0, "the Vale's heightfield is 2048 m across")
	assert_true(_hf.height_at(1024.0, 0.0) == _hf.height_at(4096.0, 0.0), "sampling clamps at the new edge, 1024 m, not before")
	# (0, -800) is open sea: no island box and no sea crest box reaches it.
	assert_true(_hf.height_at(0.0, -800.0) < _hf.sea_level(), "800 m out is seabed now (%.1f), not the clamped ridge top" % _hf.height_at(0.0, -800.0))
	assert_true(_legacy.height_at(0.0, -800.0) > 50.0, "the old world was the ridge top out there (%.1f): the flat extrapolation" % _legacy.height_at(0.0, -800.0))
	# The old clamp's caps: inside 520 m but past 512, the old height was the edge's and the new is real.
	assert_true(_hf.height_at(518.0, 0.0) != _legacy.height_at(518.0, 0.0), "past the old 512 m clamp the ground is sampled, not extrapolated")
	assert_true(_hf.height_at(518.0, 0.0) > 50.0, "and it is still the ridge top there (%.1f)" % _hf.height_at(518.0, 0.0))
	# Negative control: the same data with size left at 1024 still clamps at 512 and never reaches the sea.
	var small: Dictionary = _data.duplicate(true)
	small["size"] = 1024.0
	var stuck: Heightfield = Heightfield.from_dict(small)
	assert_true(stuck.height_at(0.0, -800.0) == stuck.height_at(0.0, -512.0), "negative control: a `_half` that did not follow `size` clamps 800 m to 512")


func test_islands_rise_from_the_sea_and_fall_back_into_it() -> void:
	assert_eq(_hf.islands().size(), 7, "the Farrow, the Keel, the Spine, the Cinder, the Sallow, the Hoar and the Between")
	assert_true(_hf.has_sea() and _hf.sea_level() == -12.0, "the sea stands at -12 m")
	assert_true(_hf.sea_level() < _hf.water_level(), "the sea lies below the pond, so is_underwater keeps its old answers in the Vale")
	for name: String in ["farrow", "keel", "spine"]:
		var island: Dictionary = _island_named(name)
		assert_false(island.is_empty(), "%s is an island" % name)
		if island.is_empty():
			continue
		var c: Vector2 = island["centre"]
		var waterline: float = float(island["radius"]) + float(island["shore"])
		assert_true(float(island["height"]) > _hf.sea_level(), "%s is authored above the sea" % name)
		assert_true(_hf.height_at(c.x, c.y) > _hf.sea_level() + 1.0, "%s stands dry at its centre (%.1f)" % [name, _hf.height_at(c.x, c.y)])
		var wet_at_waterline: int = 0
		var floored: int = 0
		var checked: int = 0
		for k: int in DIRECTIONS:
			var dir: Vector2 = Vector2.from_angle(float(k) * TAU / float(DIRECTIONS))
			var w: Vector2 = c + dir * waterline
			var r: Vector2 = c + dir * float(island["reach"])
			if _in_sea_crest_box(w) or _in_sea_crest_box(r):
				continue  # a stack or the shelf stands here by design; the dome alone is what is measured
			checked += 1
			if _hf.height_at(w.x, w.y) <= _hf.sea_level():
				wet_at_waterline += 1
			if _hf.height_at(r.x, r.y) <= _hf.sea_level() - 2.0:
				floored += 1
		assert_true(checked >= DIRECTIONS / 2, "%s has open shore to measure (%d directions)" % [name, checked])
		assert_eq(wet_at_waterline, checked, "%s is at or below the sea everywhere at radius + shore" % name)
		assert_eq(floored, checked, "%s has reached the seabed at its full reach" % name)
	# Negative control: the Farrow authored 8 m under the sea has a wet centre.
	var drowned: Dictionary = _data.duplicate(true)
	((drowned["islands"] as Array)[0] as Dictionary)["height"] = -20.0
	var sunk: Heightfield = Heightfield.from_dict(drowned)
	var fc: Vector2 = _island_named("farrow")["centre"]
	assert_true(sunk.height_at(fc.x, fc.y) < sunk.sea_level(), "negative control: an island authored below sea level is caught at its centre")


## The pure dome: noise off, no crests, so what is measured is the falloff maths and nothing else.
func _bare_islands(islands: Array) -> Heightfield:
	var d: Dictionary = _data.duplicate(true)
	(d["noise"] as Dictionary)["octaves"] = 0
	d["crests"] = []
	d["islands"] = islands
	return Heightfield.from_dict(d)


## Walks one radial of one island in metre steps: [monotonic, terrace windows, steepest step].
func _radial(hf: Heightfield, island: Dictionary, dir: Vector2) -> Array:
	var c: Vector2 = island["centre"]
	var radius: float = island["radius"]
	var reach: float = island["reach"]
	var floor_h: float = hf.seabed_depth()
	var hs: PackedFloat64Array = PackedFloat64Array()
	var d: float = 0.0
	while d <= reach + 20.0:
		var p: Vector2 = c + dir * d
		hs.append(hf.height_at(p.x, p.y))
		d += 1.0
	var monotonic: bool = true
	var terraces: int = 0
	var steepest: float = 0.0
	for i: int in hs.size() - 1:
		if hs[i + 1] > hs[i] + 0.000001:
			monotonic = false
		steepest = maxf(steepest, absf(hs[i + 1] - hs[i]))
	for i: int in range(int(radius), hs.size() - TERRACE_RUN):
		if hs[i] > floor_h + 0.1 and hs[i] - hs[i + TERRACE_RUN] < TERRACE_DROP:
			terraces += 1
	return [monotonic, terraces, steepest]


func test_island_falloff_is_monotonic_with_no_terrace_and_no_seam() -> void:
	var bare: Heightfield = _bare_islands(_data["islands"])
	for island: Dictionary in bare.islands():
		var c: Vector2 = island["centre"]
		assert_true(is_equal_approx(bare.height_at(c.x, c.y), float(island["height"])), "%s's top is exactly its authored height with the noise off (%.3f)" % [island["name"], bare.height_at(c.x, c.y)])
		for k: int in 12:
			var r: Array = _radial(bare, island, Vector2.from_angle(float(k) * TAU / 12.0))
			assert_true(r[0], "%s falls monotonically from its top to the seabed (direction %d)" % [island["name"], k])
			assert_eq(int(r[1]), 0, "%s has no terrace on the way down (direction %d)" % [island["name"], k])
			assert_true(float(r[2]) <= MAX_STEP_PER_METRE, "%s has no seam: steepest step %.2f m per metre (direction %d)" % [island["name"], r[2], k])
	# Negative control, terrace: an island authored AT sea level has nothing above the water, so from its
	# radius to where the shelf begins its fall the ground sits flat at sea level -- the beach ring the
	# overlapping shelf exists to prevent.
	var flat: Heightfield = _bare_islands([{"name": "flat", "centre": [0, 700], "radius": 60, "shore": 40, "height": -12.0, "noise": 0}])
	var fr: Array = _radial(flat, flat.islands()[0], Vector2.RIGHT)
	assert_true(int(fr[1]) > 0, "negative control: an island at sea level makes a terrace the walk catches (%d windows)" % int(fr[1]))
	# Negative control, seam: a shore of zero is a hard step from the top to the sea.
	var cliff: Heightfield = _bare_islands([{"name": "cliff", "centre": [0, 700], "radius": 60, "shore": 0, "height": 20.0, "noise": 0}])
	var cr: Array = _radial(cliff, cliff.islands()[0], Vector2.RIGHT)
	assert_true(float(cr[2]) > MAX_STEP_PER_METRE, "negative control: a zero shore is a seam the step bound catches (%.1f m)" % float(cr[2]))


## A feature's box is clear of the Vale when its nearest point to the origin lies past the ridge.
func _box_clear_of_vale(box: Rect2) -> bool:
	var nearest := Vector2(clampf(0.0, box.position.x, box.end.x), clampf(0.0, box.position.y, box.end.y))
	return nearest.length() > RIDGE


func test_every_sea_feature_is_boxed_and_clear_of_the_vale() -> void:
	for island: Dictionary in _hf.islands():
		assert_true(island.has("box") and island["box"] is Rect2, "%s carries a bounding box" % island["name"])
		var box: Rect2 = island["box"]
		var c: Vector2 = island["centre"]
		var reach: float = island["reach"]
		for dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.ONE.normalized()]:
			assert_true(box.has_point(c + dir * reach), "%s's box holds its whole reach" % island["name"])
		assert_true(_hf.islands_box().encloses(box), "%s is inside the islands' union box" % island["name"])
		assert_true(_box_clear_of_vale(box), "%s's box never touches the ridge disc" % island["name"])
	var names: Array[String] = []
	for crest: Dictionary in _hf.sea_crests():
		names.append(crest["name"])
		assert_true(crest.has("box") and _box_clear_of_vale(crest["box"]), "sea crest %s is boxed clear of the Vale" % crest["name"])
	assert_eq(names.size(), NEW_CRESTS.size(), "every new crest left the Vale's list for the sea's (%s)" % str(names))
	for n: String in NEW_CRESTS:
		assert_true(names.has(n), "%s is a sea crest" % n)
	var vale_side: Array[String] = []
	for crest: Dictionary in _hf.crests().slice(0, OLD_CRESTS.size() + GAP_CRESTS.size()):
		vale_side.append(crest["name"])
	assert_eq(vale_side, OLD_CRESTS + GAP_CRESTS, "the Vale pays for its four pre-W22 crest boxes and the river mouth's four, no more")
	assert_eq(_hf.crests().size(), OLD_CRESTS.size() + GAP_CRESTS.size() + NEW_CRESTS.size(), "crests() still reports every crest in the data")
	# Far from every island the islands are not consulted: take them out and nothing moves there, while
	# at an island's centre everything does.
	var none: Dictionary = _data.duplicate(true)
	none["islands"] = []
	var bare_sea: Heightfield = Heightfield.from_dict(none)
	for p: Vector2 in [Vector2(0.0, 700.0), Vector2(-700.0, 0.0), Vector2(0.0, -800.0), Vector2(600.0, -600.0)]:
		var outside: bool = true
		for island: Dictionary in _hf.islands():
			outside = outside and not (island["box"] as Rect2).has_point(p)
		assert_true(outside, "%s is outside every island's box" % p)
		assert_true(_hf.height_at(p.x, p.y) == bare_sea.height_at(p.x, p.y), "with no island in reach the height at %s is the bare sea's" % p)
	var fc: Vector2 = _island_named("farrow")["centre"]
	assert_true(_hf.height_at(fc.x, fc.y) != bare_sea.height_at(fc.x, fc.y), "where an island stands, the height is the island's")
	# Negative control: an island whose skirt reaches 469 m from the origin has a box the check refuses.
	var close: Heightfield = _bare_islands([{"name": "close", "centre": [0, 600], "radius": 100, "shore": 20, "height": 5, "noise": 0}])
	assert_false(_box_clear_of_vale(close.islands()[0]["box"]), "negative control: an island whose box touches the ridge disc is caught")


func _seabed_points(hf: Heightfield, step: float) -> Dictionary:
	var count: int = 0
	var breaches: int = 0
	var lowest: float = INF
	var highest: float = -INF
	var half: float = hf.size() * 0.5
	var x: float = -half + step * 0.5
	while x < half:
		var z: float = -half + step * 0.5
		while z < half:
			var p := Vector2(x, z)
			if p.length() >= hf.coast_reach() and not _in_island_reach(p) and not _in_sea_crest_box(p):
				count += 1
				var h: float = hf.height_at(x, z)
				lowest = minf(lowest, h)
				highest = maxf(highest, h)
				if h >= hf.sea_level() - 1.0:
					breaches += 1
			z += step
		x += step
	return {"count": count, "breaches": breaches, "lowest": lowest, "highest": highest}


func test_the_seabed_is_below_the_sea_everywhere_outside_land_and_is_not_flat() -> void:
	var s: Dictionary = _seabed_points(_hf, 16.0)
	assert_true(int(s["count"]) > 2000, "there is open sea floor to measure (%d points)" % int(s["count"]))
	assert_eq(int(s["breaches"]), 0, "no open sea floor comes within a metre of the surface (highest %.2f)" % float(s["highest"]))
	assert_true(float(s["highest"]) - float(s["lowest"]) >= 3.0, "the sea floor has relief, not a plane (%.1f to %.1f)" % [s["lowest"], s["highest"]])
	assert_true(float(s["lowest"]) > _hf.seabed_depth() - 10.0, "and it is a floor, not a trench (%.1f)" % float(s["lowest"]))
	# The coast reaches the floor: a ring just past coast_reach is wet wherever no island or stack stands.
	var dry_coast: int = 0
	for k: int in DIRECTIONS:
		var p: Vector2 = Vector2.from_angle(float(k) * TAU / float(DIRECTIONS)) * (_hf.coast_reach() + 4.0)
		if not _in_island_reach(p) and not _in_sea_crest_box(p) and _hf.height_at(p.x, p.y) >= _hf.sea_level():
			dry_coast += 1
	assert_eq(dry_coast, 0, "the cliff has reached the sea all the way round at coast_reach")
	# Negative controls: a relief of 2 (+/- 24 m) breaches the surface; a relief of 0 is a dead flat plane.
	var rough: Dictionary = _data.duplicate(true)
	(rough["seabed"] as Dictionary)["relief"] = 2.0
	assert_true(int(_seabed_points(Heightfield.from_dict(rough), 32.0)["breaches"]) > 0, "negative control: a seabed whose relief reaches the surface is caught")
	var flat: Dictionary = _data.duplicate(true)
	(flat["seabed"] as Dictionary)["relief"] = 0.0
	var f: Dictionary = _seabed_points(Heightfield.from_dict(flat), 32.0)
	assert_true(float(f["highest"]) - float(f["lowest"]) < 3.0, "negative control: a dead flat seabed is caught (%.3f of relief)" % (float(f["highest"]) - float(f["lowest"])))


## The contract's rule and the coast's: an island's waterline clears the ridge, its skirt clears the cliff,
## and all of it lies inside the heightfield.
func _island_placed_well(hf: Heightfield, island: Dictionary) -> bool:
	var c: Vector2 = island["centre"]
	var waterline: float = float(island["radius"]) + float(island["shore"])
	var reach: float = island["reach"]
	var half: float = hf.size() * 0.5
	return c.length() - waterline >= RIDGE and c.length() - reach >= hf.coast_reach() \
			and absf(c.x) + reach <= half and absf(c.y) + reach <= half


func test_islands_do_not_overlap_each_other_or_the_vale() -> void:
	var islands: Array[Dictionary] = _hf.islands()
	for i: int in islands.size():
		assert_true(_island_placed_well(_hf, islands[i]), "%s clears the ridge at its waterline, the cliff at its skirt, and fits the heightfield" % islands[i]["name"])
		for j: int in range(i + 1, islands.size()):
			var gap: float = (islands[i]["centre"] as Vector2).distance_to(islands[j]["centre"]) - float(islands[i]["reach"]) - float(islands[j]["reach"])
			assert_true(gap >= 20.0, "%s and %s have open sea between them (%.0f m)" % [islands[i]["name"], islands[j]["name"], gap])
	# Negative control: an island at the plan's own first guess would pass the ridge rule by 15 m but its
	# skirt would climb the coast cliff; one 200 m out from the ridge fails the ridge rule outright.
	var near: Heightfield = _bare_islands([{"name": "near", "centre": [0, 700], "radius": 150, "shore": 50, "height": 5, "noise": 0}])
	assert_false(_island_placed_well(near, near.islands()[0]), "negative control: an island whose waterline reaches inside the ridge is caught")
	var edge: Heightfield = _bare_islands([{"name": "edge", "centre": [0, 950], "radius": 60, "shore": 40, "height": 5, "noise": 0}])
	assert_false(_island_placed_well(edge, edge.islands()[0]), "negative control: an island whose skirt crosses the heightfield's edge is caught")


func test_causeway_corridor_is_a_drowned_shelf_with_stacks_from_cliff_foot_to_farrow() -> void:
	var a := Vector2(-454.7, -454.7)
	var b := Vector2(-584.8, -584.8)
	var farrow: Dictionary = _island_named("farrow")
	assert_true(a.length() >= _hf.coast_from() - 30.0 and a.length() <= _hf.coast_reach(), "the shelf begins at the Vale's north-west cliff foot (r %.0f)" % a.length())
	var to_farrow: float = b.distance_to(farrow["centre"])
	assert_true(to_farrow > float(farrow["radius"]) and to_farrow < float(farrow["radius"]) + float(farrow["shore"]), "and ends on the Farrow's shore (%.0f m from its centre)" % to_farrow)
	var without: Heightfield = Heightfield.from_dict(_without_crests(["causeway_shelf", "causeway_stack_1", "causeway_stack_2", "causeway_stack_3"]))
	var raised: int = 0
	var drowned: int = 0
	var samples: int = 0
	var stacks: Array[Vector2] = [Vector2(-480.8, -480.8), Vector2(-512.7, -512.7), Vector2(-544.5, -544.5)]
	# A stack's crest reaches 19 m (half_width 7 + blend 12); 20 m clear of one is bare shelf.
	var d: float = 690.0
	while d <= 760.0:
		var p: Vector2 = Vector2(-1.0, -1.0).normalized() * d
		var on_stack: bool = false
		for s: Vector2 in stacks:
			on_stack = on_stack or p.distance_to(s) < 20.0
		if not on_stack:
			samples += 1
			if _hf.height_at(p.x, p.y) - without.height_at(p.x, p.y) >= 5.0:
				raised += 1
			if _hf.height_at(p.x, p.y) < _hf.sea_level():
				drowned += 1
		d += 2.5
	assert_true(samples >= 4, "the shelf has open water to sample between the stacks (%d)" % samples)
	assert_eq(raised, samples, "the shelf lifts the sea floor by at least 5 m all along the corridor")
	assert_eq(drowned, samples, "and all of it stays under the surface: a shelf, not a bar (%d of %d)" % [drowned, samples])
	for s: Vector2 in stacks:
		var h: float = _hf.height_at(s.x, s.y)
		assert_true(h > _hf.sea_level() + 3.0 and h < _hf.sea_level() + 20.0, "a causeway stack stands clear of the water at %s (%.1f)" % [s, h])
		assert_true(without.height_at(s.x, s.y) < _hf.sea_level(), "negative control: take the stacks out and the pier at %s is under the sea" % s)
	var mid: Vector2 = Vector2(-1.0, -1.0).normalized() * 702.5
	var lift: float = _hf.height_at(mid.x, mid.y) - without.height_at(mid.x, mid.y)
	assert_true(lift >= 5.0 and lift <= 7.5, "negative control: without the shelf the corridor is plain sea floor; with it the floor is 5 to 7 m higher (%.2f)" % lift)


func test_farrow_is_a_walled_bowl_with_one_gate_and_a_drowned_half() -> void:
	var ring_centre := Vector2(-742.0, -742.0)
	var rim_r: float = 130.0
	var sea: float = _hf.sea_level()
	for deg: float in [135.0, 180.0, 225.0, 270.0, 315.0]:
		var p: Vector2 = ring_centre + Vector2.from_angle(deg_to_rad(deg)) * rim_r
		assert_true(_hf.height_at(p.x, p.y) > 30.0, "the rim stands over 30 m at %.0f deg (%.1f)" % [deg, _hf.height_at(p.x, p.y)])
		var face: Vector2 = ring_centre + Vector2.from_angle(deg_to_rad(deg)) * (rim_r - 25.0)
		assert_true(_hf.slope_at(face.x, face.y) > 40.0, "the rim's inner face is a wall at %.0f deg (%.0f deg of slope)" % [deg, _hf.slope_at(face.x, face.y)])
	var gate: Vector2 = ring_centre + Vector2.from_angle(deg_to_rad(45.0)) * rim_r
	assert_true(_hf.height_at(gate.x, gate.y) < 20.0, "the gate on the south-east is open ground, not rim (%.1f)" % _hf.height_at(gate.x, gate.y))
	assert_true(_hf.height_at(gate.x, gate.y) > sea + 5.0, "and it is dry")
	assert_true(_hf.slope_at(gate.x, gate.y) < 30.0, "and walkable (%.0f deg)" % _hf.slope_at(gate.x, gate.y))
	var village := Vector2(-700.0, -700.0)
	assert_true(_hf.height_at(village.x, village.y) > sea + 10.0 and _hf.height_at(village.x, village.y) < 20.0, "the south-east half of the bowl is dry village ground (%.1f)" % _hf.height_at(village.x, village.y))
	var lagoon := Vector2(-780.0, -780.0)
	assert_true(_hf.height_at(lagoon.x, lagoon.y) < sea + 5.0 and _hf.height_at(lagoon.x, lagoon.y) > sea - 8.0, "the north-west half is the lagoon: wading or swimming, not a pit (%.1f)" % _hf.height_at(lagoon.x, lagoon.y))
	var foreshore := Vector2(-620.0, -620.0)
	assert_true(_hf.height_at(foreshore.x, foreshore.y) > sea + 5.0 and _hf.slope_at(foreshore.x, foreshore.y) < 30.0, "the foreshore where the causeway lands is dry and walkable (%.1f m, %.0f deg)" % [_hf.height_at(foreshore.x, foreshore.y), _hf.slope_at(foreshore.x, foreshore.y)])
	# Negative control: close the ring and the gate is walled.
	var closed: Dictionary = _data.duplicate(true)
	for raw: Variant in closed["crests"]:
		var crest: Dictionary = raw
		if crest.get("name", "") == "farrow_rim":
			(crest["points"] as Array).append((crest["points"] as Array)[0])
	var walled: Heightfield = Heightfield.from_dict(closed)
	assert_true(walled.height_at(gate.x, gate.y) > 30.0, "negative control: a closed rim walls the gate and the gate check catches it (%.1f)" % walled.height_at(gate.x, gate.y))
	# Negative control: without the lagoon the whole bowl is dry.
	var dry: Heightfield = Heightfield.from_dict(_without_crests(["farrow_lagoon"]))
	assert_true(dry.height_at(lagoon.x, lagoon.y) > sea + 5.0, "negative control: take the lagoon out and nothing in the bowl is drowned")


func test_keel_is_a_stack_with_a_sheltered_shoulder() -> void:
	var keel: Dictionary = _island_named("keel")
	var c: Vector2 = keel["centre"]
	var sea: float = _hf.sea_level()
	assert_true(_hf.height_at(c.x, c.y) > 38.0, "the crown stands over 38 m (%.1f)" % _hf.height_at(c.x, c.y))
	var steepest: float = 0.0
	for k: int in 8:
		var dir: Vector2 = Vector2.from_angle(float(k) * TAU / 8.0)
		var d: float = keel["radius"]
		while d <= float(keel["radius"]) + float(keel["shore"]):
			var p: Vector2 = c + dir * d
			steepest = maxf(steepest, _hf.slope_at(p.x, p.y))
			d += 3.0
	assert_true(steepest > 50.0, "the stack's flank beats 50 deg somewhere: it cannot be climbed from the water (%.0f)" % steepest)
	var shoulder := Vector2(-490.0, 720.0)  # the shoulder crest's midpoint, 200 m from the crown
	var h: float = _hf.height_at(shoulder.x, shoulder.y)
	assert_true(h > sea + 2.0 and h < sea + 20.0, "the shoulder is dry, low ground (%.1f)" % h)
	var edge := Vector2(-457.0, 676.0)  # 55 m off the line on the Vale's side, in the crest's blend
	assert_true(_hf.slope_at(edge.x, edge.y) < 45.0, "the shoulder's side can be walked out of the sea (%.0f deg)" % _hf.slope_at(edge.x, edge.y))
	assert_true(shoulder.length() < c.length(), "the shoulder lies on the Vale's side of the stack: the sheltered side faces the boat")
	assert_true(absf(_hf.height_at(c.x, c.y) - float(keel["height"])) < 4.0, "the shoulder does not lift the crown (%.1f vs %.0f authored)" % [_hf.height_at(c.x, c.y), keel["height"]])
	var bare: Heightfield = Heightfield.from_dict(_without_crests(["keel_shoulder"]))
	assert_true(bare.height_at(shoulder.x, shoulder.y) < sea, "negative control: without the shoulder crest the landing is under the sea (%.1f)" % bare.height_at(shoulder.x, shoulder.y))


func test_spine_is_a_reef_of_stacks() -> void:
	var spine: Dictionary = _island_named("spine")
	var c: Vector2 = spine["centre"]
	var sea: float = _hf.sea_level()
	assert_true(_hf.height_at(c.x, c.y) > sea, "the reef is dry at its centre (%.1f)" % _hf.height_at(c.x, c.y))
	var reef := Vector2(815.0, 60.0)
	var reef_h: float = _hf.height_at(reef.x, reef.y)
	assert_true(reef_h > sea - 1.5 and reef_h < sea + 16.0, "away from the stacks the reef is low: awash to a few metres up (%.1f)" % reef_h)
	# Each point is the midpoint of a stack's crest line, so the crest adds exactly its authored height there
	# (12, 14 or 18). The reef beneath runs -9..+3 with the noise, so a bound on the bare reef alone cannot be
	# the control (the first suite run read -1.4 bare at the first stack, a perfectly ordinary reef value);
	# the control is the lift itself, which is zero the moment the stacks leave the data.
	var bare: Heightfield = Heightfield.from_dict(_without_crests(["spine_stack_1", "spine_stack_2", "spine_stack_3"]))
	for s: Vector2 in [Vector2(829.0, -4.0), Vector2(845.0, 36.0), Vector2(861.0, 75.0)]:
		var h: float = _hf.height_at(s.x, s.y)
		assert_true(h > sea + 10.0, "a stack stands over 10 m out of the sea at %s (%.1f)" % [s, h])
		assert_true(h - reef_h >= 3.0, "and over the reef beside it (%.1f over %.1f)" % [h, reef_h])
		var lift: float = h - bare.height_at(s.x, s.y)
		assert_true(lift >= 11.9 and lift <= 18.1, "negative control: the stack at %s is its crest and nothing else, %.1f m over the bare reef (0 if the stacks are gone)" % [s, lift])
