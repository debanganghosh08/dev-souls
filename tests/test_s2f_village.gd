extends "res://tests/test_case.gd"
## Farrowdeep (S2-F1): the gate in the rim's one opening, the dry half of the village on the bowl floor, the
## drowned half in the lagoon, the Nine Wells, the open well's clear ground, and the Farrow's berth. Geometry
## on the real Heightfield and Water; the walk through all of it with the real player is in
## docs/reports/S2-F1.md.

const Farrow := preload("res://tests/s2f_farrow.gd")
const MooringsScript := preload("res://scripts/systems/moorings.gd")
const BERTH := "farrow_landing"
const HOUSES: Array[String] = ["cot_ruin", "long_ruin", "smoke_ruin"]
const ROOFS: Array[String] = ["pitched_roof", "collapsed_roof", "lean_roof"]
const LIT: Array[String] = ["brazier", "torch_post", "wall_torch", "hearth_remains", "lamp_stone", "pyre", "beacon", "campfire"]
## The rim ring's centre (data/areas/vale.json, farrow_rim) and how far in from it the bowl's floor reaches.
const BOWL := Vector2(-742.0, -742.0)
const BOWL_FLOOR := 110.0
## The lagoon's middle (farrow_lagoon's crest line) and how far its bed reaches from it.
const LAGOON := Vector2(-780.0, -780.0)
const LAGOON_BED := 60.0
## The open well: S2-F2 sinks a stair and the catacomb here.
const OPEN_WELL := Vector2(-700.0, -700.0)
const CLEAR_SQUARE := 12.0
const CLEAR_RADIUS := 8.0
## What a body cannot get over: the jump is 1.1 m (PlayerController.jump_height).
const WALL_MIN := 2.5

var _f: Farrow
var _nodes: Array[Node] = []


func setup() -> void:
	_f = Farrow.new()
	StructureBuilder.clear_shared()


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_f.done()
	StructureBuilder.clear_shared()


func _pieces(site: Dictionary) -> Array:
	return _f.layout_of(site).get("pieces", [])


func test_the_gate_closes_the_rims_one_opening_but_for_its_arch() -> void:
	var gate: Dictionary = _f.site("farrow_gate")
	var xf: Transform3D = _f.xf(gate)
	assert_true(SiteRegistry.at_of(gate).distance_to(Vector2(-650.0, -650.0)) <= 15.0, "the gate stands in the rim's opening on the south-east")
	var arch: Dictionary = {}
	for raw: Variant in _pieces(gate):
		if str(raw["kind"]) == "arch":
			arch = raw["params"]
	assert_true(float(arch.get("ow", 0.0)) >= 2.5 and float(arch.get("oh", 0.0)) >= 2.5, "its arch lets a body through (%.1f wide, %.1f high)" % [float(arch.get("ow", 0.0)), float(arch.get("oh", 0.0))])
	var boxes: Array[Dictionary] = _f.boxes(_f.layout_of(gate))
	var open: Array[float] = []
	var walled: int = 0
	var x: float = -24.0
	while x <= 24.0:
		var w: Vector3 = xf * Vector3(x, 0.0, 0.0)
		if absf(x) >= float(arch.get("ow", 0.0)) * 0.5:
			var stopped: bool = _f.hf.slope_at(w.x, w.z) > Farrow.MAX_WALK_DEG
			for b: Dictionary in boxes:
				if Farrow.box_gap(b, x, 0.0) <= 0.0 and xf.origin.y + float(b["low"]) >= _f.h(w) + WALL_MIN:
					stopped = true
					walled += 1
					break
			if not stopped:
				open.append(x)
		x += 0.25
	assert_true(open.is_empty(), "from rock to rock the only way through is the arch (open at x %s)" % str(open.slice(0, 8)))
	assert_true(walled >= 60, "and it is masonry that closes it, not only the rock (%d samples walled)" % walled)
	for side: float in [-24.0, 24.0]:
		var end: Vector3 = xf * Vector3(side, 0.0, 0.0)
		assert_true(_f.h(end) > xf.origin.y + 8.0, "the rim stands over the wall's end at x %.0f (%.1f m up)" % [side, _f.h(end) - xf.origin.y])


func test_farrowdeep_has_a_dry_half_on_the_bowl_floor_and_nothing_lit() -> void:
	var houses: int = 0
	var lanes: int = 0
	for site: Dictionary in _f.sites:
		var name: String = _f.layout_name(site)
		var at: Vector2 = SiteRegistry.at_of(site)
		var door: bool = false
		for raw: Variant in _pieces(site):
			var kind: String = str(raw["kind"])
			assert_false(LIT.has(kind), "%s: nothing on the Farrow is lit (%s)" % [site["id"], raw["name"]])
			var opening: Dictionary = (raw["params"] as Dictionary).get("opening", {})
			door = door or (float(opening.get("width", 0.0)) >= 1.0 and float(opening.get("height", 0.0)) >= 2.0 and float(opening.get("sill", 0.0)) == 0.0)
		if name == "lane":
			lanes += 1
		if HOUSES.has(name):
			houses += 1
			var ground: float = _f.hf.height_at(at.x, at.y)
			assert_true(ground >= 9.0 and ground <= 13.0, "%s stands on the bowl's floor (%.2f)" % [site["id"], ground])
			assert_true(at.distance_to(BOWL) <= BOWL_FLOOR, "%s is inside the rim (%.0f m from the ring's centre)" % [site["id"], at.distance_to(BOWL)])
			assert_true(door, "%s has a door a body walks through" % site["id"])
	assert_true(houses >= 6 and houses <= 12, "a handful of ruined houses (%d)" % houses)
	assert_true(lanes >= 2, "and lanes between them (%d)" % lanes)


func test_the_drowned_half_stands_roofless_in_the_lagoon_below_a_stair() -> void:
	var site: Dictionary = _f.site("farrowdeep_drowned")
	var xf: Transform3D = _f.xf(site)
	var sea: float = _f.hf.sea_level()
	var walls: int = 0
	var rooms: int = 0
	var wet_rooms: int = 0
	for b: Dictionary in _f.boxes(_f.layout_of(site)):
		if not str(b["name"]).begins_with("ruin_"):
			continue
		walls += 1
		var w: Vector3 = xf * Vector3(float(b["cx"]), 0.0, float(b["cz"]))
		var bed: float = _f.h(w)
		assert_true(bed <= sea + 1.5 and Vector2(w.x, w.z).distance_to(LAGOON) <= LAGOON_BED, "%s stands on the lagoon's bed (%.2f)" % [b["name"], bed])
		assert_true(xf.origin.y + float(b["y0"]) <= bed - 0.3, "%s is sunk in the bed (%.2f under it)" % [b["name"], bed - xf.origin.y - float(b["y0"])])
		assert_true(xf.origin.y + float(b["y1"]) >= maxf(bed, sea) + 1.5, "%s stands out of the water and the mud (%.2f)" % [b["name"], xf.origin.y + float(b["y1"]) - maxf(bed, sea)])
		assert_true(_f.depth(w.x, w.z) <= Water.SWIM_DEPTH, "%s can be waded to (%.2f m of water)" % [b["name"], _f.depth(w.x, w.z)])
		if str(b["name"]) == "ruin_front":
			rooms += 1
			wet_rooms += 1 if _f.depth(w.x, w.z) >= 0.3 else 0
	assert_true(walls >= 24 and rooms >= 6, "wall stubs of several rooms (%d walls, %d rooms)" % [walls, rooms])
	assert_true(wet_rooms * 2 > rooms, "most of them in the water, the rest on the flats (%d of %d wet)" % [wet_rooms, rooms])
	var top: Vector3 = Vector3.INF
	for raw: Variant in _pieces(site):
		assert_false(ROOFS.has(str(raw["kind"])), "the drowned half is roofless (%s)" % raw["name"])
		if (raw as Dictionary).has("reach"):
			top = xf * StructureBuilder.placements_of(raw)[0].origin
	# The stair: the bank is a 45 degree wall of earth all round the lagoon, so this is the way down and back.
	var builder: StructureBuilder = Settlements.builder_for(site, _f.hf, xf.origin.y)
	_nodes.append(builder)
	var flight: Node3D = null
	for child: Node in builder.get_children():
		if child.has_meta(&"flight"):
			flight = child
	assert_not_null(flight, "the drowned stair was built")
	if flight == null:
		return
	var foot: Vector3 = xf * flight.transform.origin
	assert_true(top.y - _f.h(top) >= 0.0 and top.y - _f.h(top) <= StructureKit.MAX_RISER, "its head is a step off the bank (%.2f)" % (top.y - _f.h(top)))
	assert_eq(_f.ground_fault(SiteRegistry.at_of(site), Vector2(top.x, top.z), 9.0), "", "the lip can be walked down to its head")
	assert_true(foot.y <= sea + 1.5 and _f.h(foot) <= foot.y + 0.001 and _f.h(foot) >= foot.y - 0.6, "its foot is on the lagoon's bed (foot %.2f, bed %.2f)" % [foot.y, _f.h(foot)])
	var beside: Vector3 = xf.basis.x.normalized() * 8.0
	assert_ne(_f.ground_fault(Vector2(top.x + beside.x, top.z + beside.z), Vector2(foot.x + beside.x, foot.z + beside.z), -INF), "", "negative control: the bank beside the stair is too steep to walk")


func _wells() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site: Dictionary in _f.sites:
		var xf: Transform3D = _f.xf(site)
		for raw: Variant in _pieces(site):
			if str(raw["kind"]) == "well":
				for t: Transform3D in StructureBuilder.placements_of(raw):
					var w: Vector3 = xf * t.origin
					out.append({"site": str(site["id"]), "at": Vector2(w.x, w.z), "y": w.y, "ground": _f.h(w)})
	return out


func test_the_nine_wells_stand_in_both_halves() -> void:
	var wells: Array[Dictionary] = _wells()
	assert_eq(wells.size(), 9, "nine well heads")
	var dry: int = 0
	var drowned: int = 0
	var wet: int = 0
	var nearest: float = INF
	for i: int in wells.size():
		var w: Dictionary = wells[i]
		var at: Vector2 = w["at"]
		assert_true(at.distance_to(BOWL) <= BOWL_FLOOR, "the well at %s is inside the rim" % str(at))
		assert_true(absf(float(w["y"]) - float(w["ground"])) <= 0.45, "the well at %s stands on its ground (%.2f off)" % [str(at), float(w["y"]) - float(w["ground"])])
		dry += 1 if float(w["ground"]) >= 9.0 else 0
		drowned += 1 if float(w["ground"]) <= _f.hf.sea_level() + 1.5 else 0
		wet += 1 if _f.depth(at.x, at.y) >= 0.2 else 0
		for j: int in range(i + 1, wells.size()):
			nearest = minf(nearest, at.distance_to(wells[j]["at"]))
	assert_true(dry >= 4 and drowned >= 4 and dry + drowned == 9, "in both halves: %d on the bowl's floor, %d in the lagoon" % [dry, drowned])
	assert_true(wet >= 2, "and the lagoon's are not all on the flats (%d in water)" % wet)
	assert_true(nearest >= 10.0, "spread through the village (closest pair %.1f m)" % nearest)


## Reach of a layout piece from its origin, generously: half its diagonal, its length, its radius, a stair's run.
func _reach_of(entry: Dictionary) -> float:
	var p: Dictionary = entry.get("params", {})
	var flat := Vector2(float(p.get("w", 0.0)), maxf(float(p.get("d", 0.0)), float(p.get("t", 0.0)))).length() * 0.5
	return maxf(maxf(flat, float(p.get("length", 0.0)) * 0.5), maxf(float(p.get("radius", 0.0)) * 1.2, float(p.get("rise", 0.0)) * 1.5))


func test_the_open_well_has_a_lid_no_hole_and_clear_ground_about_it() -> void:
	var opens: Array[Dictionary] = []
	for site: Dictionary in _f.sites:
		if _f.layout_name(site) == "open_well":
			opens.append(site)
	assert_eq(opens.size(), 1, "one open well")
	var well: Dictionary = _f.site("farrow_open_well")
	var at: Vector2 = SiteRegistry.at_of(well)
	assert_eq(at, OPEN_WELL, "at the centre S2-F2 is told")
	assert_true(fposmod(at.x, 2.0) == 0.0 and fposmod(at.y, 2.0) == 0.0, "on the 2 m grid a terrain hole snaps to")
	var ring: Dictionary = {}
	var lid: Dictionary = {}
	for b: Dictionary in _f.boxes(_f.layout_of(well)):
		if str(b["kind"]) == "well":
			ring = b
		if str(b["name"]) == "lid":
			lid = b
	assert_true(not ring.is_empty() and not lid.is_empty(), "a well head and a lid")
	if ring.is_empty() or lid.is_empty():
		return
	assert_true(float(lid["hx"]) >= float(ring["hx"]) * 0.78 and Farrow.box_gap(lid, float(ring["cx"]), float(ring["cz"])) <= 0.0, "the lid covers the ring's mouth (%.2f over a %.2f mouth)" % [lid["hx"], float(ring["hx"]) * 0.78])
	assert_true(float(lid["y0"]) >= float(ring["y1"]) - 0.05 and float(lid["y0"]) <= float(ring["y1"]) + 0.2, "and lies on the ring's top")
	var square := Rect2(at - Vector2.ONE * CLEAR_SQUARE * 0.5, Vector2.ONE * CLEAR_SQUARE)
	for hole: Rect2 in SiteRegistry.snapped_holes("vale"):
		assert_false(hole.intersects(square.grow(20.0)), "no terrain hole yet: that is S2-F2's (%s)" % str(hole))
	var lo: float = INF
	var hi: float = -INF
	var steep: float = 0.0
	for i: int in 13:
		for j: int in 13:
			var p: Vector2 = square.position + Vector2(float(i), float(j))
			lo = minf(lo, _f.hf.height_at(p.x, p.y))
			hi = maxf(hi, _f.hf.height_at(p.x, p.y))
			steep = maxf(steep, _f.hf.slope_at(p.x, p.y))
	assert_true(lo >= 9.0 and hi - lo <= 0.6 and steep <= 6.0, "the %.0f m square about it is level bowl floor (%.2f to %.2f, %.1f deg)" % [CLEAR_SQUARE, lo, hi, steep])
	var checked: int = 0
	for site: Dictionary in _f.sites:
		var mine: bool = str(site["id"]) == "farrow_open_well"
		var c: Vector3 = _f.xf(site).affine_inverse() * Vector3(at.x, 0.0, at.y)
		var near: float = INF
		var far: float = 0.0
		var which: String = ""
		var things: Array = _pieces(site) + (site.get("props", []) as Array)
		for raw: Variant in things:
			var entry: Dictionary = raw
			for t: Transform3D in StructureBuilder.placements_of(entry):
				checked += 1
				var d: float = Vector2(t.origin.x - c.x, t.origin.z - c.z).length()
				far = maxf(far, d + _reach_of(entry))
				if d - _reach_of(entry) < near:
					near = d - _reach_of(entry)
					which = str(entry.get("name", entry.get("scene", "?")))
				if entry.has("reach"):
					assert_true(d >= 25.0, "%s: the flight %s starts well away from the open well (%.1f m)" % [site["id"], entry["name"], d])
		if mine:
			assert_true(far <= 3.0, "the well head itself keeps inside 3 m of its centre (%.2f)" % far)
		else:
			assert_true(near >= CLEAR_RADIUS, "%s builds nothing within %.0f m of the open well (%s reaches to %.2f m)" % [site["id"], CLEAR_RADIUS, which, near])
	assert_true(checked >= 150, "every piece and prop on the Farrow was measured (%d)" % checked)


func test_farrow_landing_floats_a_hull_a_wader_can_reach_and_a_load_in_the_bowl_builds_it() -> void:
	var m: MooringsScript = MooringsScript.new()
	m.auto_bind = false
	m.surface_at = _f.water.surface_level_at
	m.island_key = "island_moorings"
	m.prepare()
	assert_true(m.berths().size() >= 3 and m.home_of(BERTH) == Transform3D.IDENTITY, "negative control: without more_keys a Moorings holds no Farrow berth (tests/test_s2k_landing.gd pins those three)")
	m.more_keys = PackedStringArray(["farrow_moorings"])
	m.prepare()
	var row: Dictionary = {}
	for b: Dictionary in m.berths():
		if b["id"] == BERTH:
			row = b
	assert_true(m.berths().size() >= 4 and not row.is_empty(), "with more_keys it also holds farrow_landing")
	assert_true(FileAccess.get_file_as_string("res://scenes/levels/vale.tscn").contains("island_key = \"island_moorings\"\nmore_keys = PackedStringArray(\"farrow_moorings\""), "and the level's Moorings node names that list first (later islands append theirs)")
	var at: Vector2 = row.get("at", Vector2.ZERO)
	var yaw: float = float(row.get("yaw", 0.0))
	var tuning: Dictionary = Boat.load_tuning()
	var hull := Vector3(float(tuning["hull"][0]), float(tuning["hull"][1]), float(tuning["hull"][2]))
	var under: Vector2 = _f.hull_depths(at, yaw, hull, float(tuning["probe_ahead"]))
	assert_true(under.x >= float(tuning["min_depth"]) + 0.1, "min_depth under the keel and the bow probe, with 0.1 m to spare (%.2f)" % under.x)
	assert_true(under.y > float(tuning["draft"]) + 0.2 + 0.1, "no corner of the hull on the bed (shallowest %.2f m)" % under.y)
	assert_true(_f.depth(at.x, at.y) <= Water.SWIM_DEPTH - 0.1, "wading water at the berth, not a swim (%.2f m)" % _f.depth(at.x, at.y))
	assert_true(_f.wade_to_shore(at, yaw, 12.0) <= 3.0, "walkable ground abeam (%.2f m)" % _f.wade_to_shore(at, yaw, 12.0))
	var down := -Vector2(_f.hf.height_at(at.x + 0.5, at.y) - _f.hf.height_at(at.x - 0.5, at.y), _f.hf.height_at(at.x, at.y + 0.5) - _f.hf.height_at(at.x, at.y - 0.5)).normalized()
	assert_true(Vector2(-sin(yaw), -cos(yaw)).dot(down) > 0.0, "the bow points off the bank, not into it")
	var landing: Vector2 = SiteRegistry.at_of(_f.site("farrow_causeway"))
	assert_true(at.distance_to(landing) <= 45.0, "by the causeway's Farrow end (%.1f m from where the road lands)" % at.distance_to(landing))
	var along := Vector2(-1.0, -1.0).normalized()
	for path: Dictionary in _f.ladders(_f.site("farrow_causeway")):
		if str(path["id"]).ends_with("pier_3"):
			assert_true(at.dot(along) > Vector2(path["foot"].x, path["foot"].z).dot(along) + 10.0, "on the foreshore's side of the broken span: no swim between it and the Farrow")
	# Ashore: up the bank from the hull, then over the foreshore to where the road lands.
	var p: Vector2 = at
	for k: int in 80:
		p -= down * 0.5
		if _f.hf.height_at(p.x, p.y) >= _f.hf.sea_level() + 1.5:
			break
	assert_eq(_f.ground_fault(at - down * 2.0, p, _f.hf.sea_level() - Water.WADE_DEPTH), "", "the bank above it can be walked")
	assert_eq(_f.ground_fault(p, landing, _f.hf.sea_level() + 1.0), "", "and from there the foreshore to the road, dry all the way")
	# A load in the bowl: every boat goes home and the stream builds what is in range of the player.
	assert_true(m.settle(Vector3(OPEN_WELL.x, 11.0, OPEN_WELL.y)), "standing at the open well changes what is built")
	var skiff: Boat = m.boat_of(BERTH)
	assert_true(skiff != null and m.get_child_count() == 1, "one skiff, at farrow_landing")
	assert_true(skiff != null and Vector2(skiff.position.x, skiff.position.z).distance_to(at) < 0.001 and absf(skiff.position.y - (_f.hf.sea_level() - float(tuning["draft"]))) < 0.001, "on its berth, one draft under the sea")
	m.free()
