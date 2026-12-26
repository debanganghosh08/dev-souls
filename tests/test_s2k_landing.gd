extends "res://tests/test_case.gd"
## The Keel's berth (S2-K2): `keel_landing` in data/boat.json `island_moorings`, measured on the real
## Heightfield and Water with the same hull rules tests/test_s1c_berths.gd holds the Vale's two berths to,
## and the load rule: a player who loads on the crown finds a skiff on it. Also that building on the Keel
## moved no height inside the ridge. Boarding it with the real player is in docs/reports/S2-K2.md.

const MooringsScript := preload("res://scripts/systems/moorings.gd")
const VALE := "res://data/areas/vale.json"
const BERTH := "keel_landing"
const MAX_WALK_DEG := 45.0
const RIDGE := 520.0
const RIDGE_STEP := 8.0
## Every height inside the ridge on an 8 m grid; the number tests/test_s2k_route.gd pinned before S2-K1.
const RIDGE_DIGEST := 1862146261

var _hf: Heightfield
var _water: Water
var _centre := Vector2(-330.0, 840.0)
var _foot: Vector2


func setup() -> void:
	_hf = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(VALE)) as Dictionary)
	_water = Water.new()
	_water.build_area(VALE)
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site["id"]) == "keel_way_foot":
			_foot = SiteRegistry.at_of(site)


func teardown() -> void:
	_water.free()


func _depth(x: float, z: float) -> float:
	var s: float = _water.surface_level_at(x, z)
	return -INF if s == -INF else s - _hf.height_at(x, z)


## tests/test_s1c_berths.gd's two measures, copied: (keel and bow probe, shallowest hull corner), and the
## metres abeam to ground a body walks on without a swim on the way.
func _hull_depths(at: Vector2, yaw: float, hull: Vector3, probe_ahead: float) -> Vector2:
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-dir.y, dir.x)
	var bow: Vector2 = at + dir * (hull.z * 0.5 + probe_ahead)
	var corner: float = INF
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			var p: Vector2 = at + side * hull.x * sx + dir * hull.z * sz
			corner = minf(corner, _depth(p.x, p.y))
	return Vector2(minf(_depth(at.x, at.y), _depth(bow.x, bow.y)), corner)


func _wade_to_shore(at: Vector2, yaw: float, reach: float) -> float:
	var side := Vector2(cos(yaw), -sin(yaw))
	var best: float = INF
	for sgn: float in [-1.0, 1.0]:
		var d: float = 0.0
		while d <= reach:
			var p: Vector2 = at + side * sgn * d
			var depth: float = _depth(p.x, p.y)
			if depth > Water.SWIM_DEPTH:
				break
			if depth < Water.WADE_DEPTH:
				best = minf(best, d)
				break
			d += 0.25
	return best


func test_keel_landing_floats_a_hull_a_wader_can_reach() -> void:
	var m: MooringsScript = MooringsScript.new()
	m.auto_bind = false
	m.surface_at = _water.surface_level_at
	m.prepare()
	assert_true(m.berths().size() == 2 and m.home_of(BERTH) == Transform3D.IDENTITY, "negative control: a Moorings made in code holds the Vale's two berths (the S1-C tests pin them)")
	m.island_key = "island_moorings"
	m.prepare()
	var row: Dictionary = {}
	for b: Dictionary in m.berths():
		if b["id"] == BERTH:
			row = b
	assert_true(m.berths().size() >= 3 and not row.is_empty(), "with island_key it also holds keel_landing (later islands may add more)")
	assert_true(FileAccess.get_file_as_string("res://scenes/levels/vale.tscn").contains("script = ExtResource(\"21_moorings\")\nisland_key = \"island_moorings\"\n"), "and the level's Moorings node names that list")
	var at: Vector2 = row.get("at", Vector2.ZERO)
	var yaw: float = float(row.get("yaw", 0.0))
	var tuning: Dictionary = Boat.load_tuning()
	var hull := Vector3(float(tuning["hull"][0]), float(tuning["hull"][1]), float(tuning["hull"][2]))
	var under: Vector2 = _hull_depths(at, yaw, hull, float(tuning["probe_ahead"]))
	assert_true(under.x >= float(tuning["min_depth"]) + 0.1, "min_depth under the keel and the bow probe, with 0.1 m to spare (%.2f)" % under.x)
	assert_true(under.y > float(tuning["draft"]) + 0.2 + 0.1, "no corner of the hull on the bed (shallowest %.2f m)" % under.y)
	assert_true(_depth(at.x, at.y) <= Water.SWIM_DEPTH - 0.1, "wading water at the berth, not a swim (%.2f m)" % _depth(at.x, at.y))
	assert_true(_wade_to_shore(at, yaw, 12.0) <= 3.0, "walkable ground abeam (%.2f m)" % _wade_to_shore(at, yaw, 12.0))
	var down := -Vector2(_hf.height_at(at.x + 0.5, at.y) - _hf.height_at(at.x - 0.5, at.y), _hf.height_at(at.x, at.y + 0.5) - _hf.height_at(at.x, at.y - 0.5)).normalized()
	assert_true(Vector2(-sin(yaw), -cos(yaw)).dot(down) > 0.0, "the bow points off the bank, not into it")
	assert_true(at.distance_to(_foot) <= 70.0, "near the foot of the way up (%.1f m)" % at.distance_to(_foot))
	# Up the bank: from the hull, straight up the slope, a body can walk onto the shoulder's flat.
	var p: Vector2 = at
	var steep: float = 0.0
	for k: int in 60:
		p -= down * 0.5
		steep = maxf(steep, _hf.slope_at(p.x, p.y))
		if _hf.height_at(p.x, p.y) >= -4.0:
			break
	assert_true(_hf.height_at(p.x, p.y) >= -4.0 and steep <= MAX_WALK_DEG, "the bank above it can be walked (steepest %.1f deg, top %.2f m)" % [steep, _hf.height_at(p.x, p.y)])
	# A load on the crown: every boat goes home and the stream rebuilds what is in range of the player.
	var crown := Vector3(_centre.x, 43.5, _centre.y)
	assert_true(m.settle(crown), "standing on the crown changes what is built")
	var skiff: Boat = m.boat_of(BERTH)
	assert_true(skiff != null and m.get_child_count() == 1, "one skiff, at keel_landing")
	assert_true(skiff != null and Vector2(skiff.position.x, skiff.position.z).distance_to(at) < 0.001 and absf(skiff.position.y - (_hf.sea_level() - float(tuning["draft"]))) < 0.001, "on its berth, one draft under the sea")
	m.free()


func test_no_height_inside_the_ridge_moved() -> void:
	var acc: int = 17
	var x: float = -RIDGE
	while x <= RIDGE:
		var z: float = -RIDGE
		while z <= RIDGE:
			if Vector2(x, z).length() <= RIDGE:
				acc = (acc * 31 + roundi(_hf.height_at(x, z) * 1000.0) + 1000000) & 0x7FFFFFFF
			z += RIDGE_STEP
		x += RIDGE_STEP
	assert_eq(acc, RIDGE_DIGEST, "every height inside the %d m ridge is what it was before the Keel was built on" % int(RIDGE))
