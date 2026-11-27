extends "res://tests/test_case.gd"
## What is worth the trip on the Keel (S2-K2): the fort on the crown, the Tally Perch and its wood on the
## shoulder (data/sites/vale_keel_crown.json). The berth is tests/test_s2k_landing.gd. Geometry on the real
## Heightfield; what only physics shows (the walk from the head deck into every room, the
## climb, boarding after a load) was run in a headless probe: docs/reports/S2-K2.md, with the controls.

const Climb := preload("res://scripts/systems/player_climb.gd")
const MooringsScript := preload("res://scripts/systems/moorings.gd")
const VALE := "res://data/areas/vale.json"
const FILE := "vale_keel_crown.json"
const FORT: Array[String] = ["keel_fort_chapel", "keel_fort_gate", "keel_fort_hold", "keel_fort_lamp_tower",
		"keel_fort_wall_back", "keel_fort_wall_left", "keel_fort_wall_right"]
const PERCH := "keel_tally_perch"
const BERTH := "keel_landing"
const BODY_RADIUS := 0.35
const BODY_HEIGHT := 1.75
const MAX_WALK_DEG := 45.0
## The crown is level (43.0 to 44.1 m) out to 70 m; the fort keeps inside this.
const FORT_REACH := 60.0

var _area: Dictionary = {}
var _hf: Heightfield
var _sites: Dictionary = {}
var _xf: Dictionary = {}
var _centre := Vector2(-330.0, 840.0)
var _head: Vector2
var _foot: Vector2
var _crest: Vector2


func setup() -> void:
	_area = JSON.parse_string(FileAccess.get_file_as_string(VALE)) as Dictionary
	_hf = Heightfield.from_dict(_area)
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("_file", "")) == FILE:
			_sites[str(site["id"])] = site
			_xf[str(site["id"])] = SiteRegistry.site_transform(site, Settlements.ground_height(site, _hf, 1.0))
		elif str(site["id"]) == "keel_way_head":
			_head = SiteRegistry.at_of(site)
		elif str(site["id"]) == "keel_way_foot":
			_foot = SiteRegistry.at_of(site)
	for row: Variant in _area.get("crests", []):
		if str((row as Dictionary).get("name", "")) == "keel_shoulder":
			_crest = Vector2(float(row["points"][0][0]), float(row["points"][0][1]))


func _piece(id: String, piece_name: String) -> Dictionary:
	for raw: Variant in StructureBuilder.load_layout(str((_sites[id] as Dictionary)["layout"])).get("pieces", []):
		if str((raw as Dictionary).get("name", "")) == piece_name:
			return raw
	return {}


func _corners(obb: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			out.append(Vector2(obb["centre"]) + Vector2(obb["ux"]) * float(obb["hx"]) * sx + Vector2(obb["uz"]) * float(obb["hz"]) * sz)
	return out


func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


func test_the_fort_stands_on_the_crown_clear_of_the_way_up() -> void:
	var ids: Array[String] = []
	for id: String in _sites:
		if id != PERCH:
			ids.append(id)
	ids.sort()
	assert_eq(ids, FORT, "the fort is a gate, three stretches of curtain, a lamp tower, a chapel and a hold")
	for id: String in ids:
		var far: float = 0.0
		var lo: float = INF
		var hi: float = -INF
		var route: float = INF
		for obb: Dictionary in SiteRegistry.world_obbs(_sites[id]):
			for p: Vector2 in _corners(obb):
				far = maxf(far, p.distance_to(_centre))
				lo = minf(lo, _hf.height_at(p.x, p.y))
				hi = maxf(hi, _hf.height_at(p.x, p.y))
				route = minf(route, p.distance_to(_head))
		assert_true(far <= FORT_REACH, "%s keeps inside the crown's level ground (%.1f m from the centre)" % [id, far])
		assert_true(lo >= 42.9 and hi <= 44.2, "%s stands on the crown (ground %.2f to %.2f)" % [id, lo, hi])
		assert_true(route >= 25.0, "%s is clear of the head of the way up (%.1f m)" % [id, route])
	# The walk in: the straight line from the head deck to the island's centre passes under the gate's arch
	# with the body's width to spare, and meets no other piece of the fort.
	var gate: Transform3D = _xf["keel_fort_gate"]
	var a: Vector3 = gate.affine_inverse() * Vector3(_head.x, gate.origin.y, _head.y)
	var b: Vector3 = gate.affine_inverse() * Vector3(_centre.x, gate.origin.y, _centre.y)
	var cross_x: float = lerpf(a.x, b.x, a.z / (a.z - b.z))
	var arch: Dictionary = _piece("keel_fort_gate", "gate_arch")
	var ow: float = float(arch["params"]["ow"])
	assert_true(a.z > 0.0 and b.z < 0.0 and absf(cross_x - float(arch["at"][0])) <= ow * 0.5 - BODY_RADIUS,
			"the walk from the head deck crosses the curtain under the arch (%.2f m off its middle, opening %.1f m)" % [cross_x, ow])
	assert_true(float(arch["params"]["oh"]) - ow * 0.5 + sqrt(ow * ow * 0.25 - BODY_RADIUS * BODY_RADIUS) >= BODY_HEIGHT + 0.3, "and the arch clears a standing body")
	var gate_in := Vector2((gate * Vector3(cross_x, 0.0, -1.5)).x, (gate * Vector3(cross_x, 0.0, -1.5)).z)
	var hit: String = ""
	for id: String in ids:
		if id == "keel_fort_gate":
			continue
		for obb: Dictionary in SiteRegistry.world_obbs(_sites[id]):
			for k: int in 81:
				var p: Vector2 = gate_in.lerp(_centre, float(k) / 80.0)
				if Footprint.has_point(obb, p.x, p.y, BODY_RADIUS):
					hit = id
	assert_eq(hit, "", "nothing stands on the walk from the gate to the middle of the ward")


func test_the_chapel_the_hold_and_the_lamp_tower_can_be_entered() -> void:
	# [site, the piece that is its doorway, the opening's width, the headroom at the body's edge]
	var hold: Dictionary = _piece("keel_fort_hold", "doorway")["params"]
	var hold_ow: float = float(hold["ow"])
	var doors: Array = [
		["keel_fort_chapel", "wall_door", float(_piece("keel_fort_chapel", "wall_door")["params"]["opening"]["width"]), float(_piece("keel_fort_chapel", "wall_door")["params"]["opening"]["height"])],
		["keel_fort_hold", "doorway", hold_ow, float(hold["oh"]) - hold_ow * 0.5 + sqrt(hold_ow * hold_ow * 0.25 - BODY_RADIUS * BODY_RADIUS)],
		["keel_fort_lamp_tower", "s0_wall_3", float(_piece("keel_fort_lamp_tower", "s0_wall_3")["params"]["opening"]["width"]), float(_piece("keel_fort_lamp_tower", "s0_wall_3")["params"]["opening"]["height"])],
	]
	for d: Array in doors:
		var door: Dictionary = _piece(d[0], d[1])
		assert_true(float(d[2]) >= BODY_RADIUS * 2.0 + 0.4, "%s: the doorway is wide enough (%.2f m)" % [d[0], float(d[2])])
		assert_true(float(d[3]) >= BODY_HEIGHT + 0.3, "%s: and high enough across the body (%.2f m)" % [d[0], float(d[3])])
		assert_false((door["params"] as Dictionary).get("opening", {}).has("sill"), "%s: it is a door, not a window" % d[0])
		var xf: Transform3D = _xf[d[0]]
		var outside: Vector3 = xf * Vector3(float(door["at"][0]), 0.0, float(door["at"][2]) + 1.5)
		var step: float = xf.origin.y - _hf.height_at(outside.x, outside.z)
		assert_true(step >= -0.05 and step <= 0.4, "%s: the floor is a step from the ground outside its door (%.2f m)" % [d[0], step])
	assert_true(float(_piece("keel_fort_hold", "roof")["at"][1]) <= 3.0 and (_piece("keel_fort_hold", "ribs")["repeat"] as Array).size() >= 2,
			"the hold is low and its roof is carried on arched ribs")
	# The lamp floor: two flights whose feet a body can stand at, rising to the slab the cold lamp is on.
	var rise: float = 0.0
	var kinds: Array[String] = []
	for raw: Variant in StructureBuilder.load_layout(str(_sites["keel_fort_lamp_tower"]["layout"]))["pieces"]:
		kinds.append(str(raw["kind"]))
		if str(raw["kind"]) == "stairs":
			rise += float(raw["params"]["rise"])
			var room: float = 3.2 - 0.3 - absf(float(raw["at"][2]))
			assert_true(room >= BODY_RADIUS * 2.0 + 0.2, "%s: a body fits between its foot and the wall behind it (%.2f m)" % [raw["name"], room])
	var lamp: Dictionary = _piece("keel_fort_lamp_tower", "lamp_floor")
	assert_true(is_equal_approx(rise, float(lamp["at"][1]) + float(lamp["params"]["t"])), "the flights rise to the lamp floor (%.2f m)" % rise)
	assert_false(kinds.has("beacon") or kinds.has("brazier") or kinds.has("campfire"), "the Keel's lamp is cold: no fire piece in the tower")


func test_the_perch_ladder_lands_on_the_deck_and_holds_a_capsule() -> void:
	var site: Dictionary = _sites[PERCH]
	var xf: Transform3D = _xf[PERCH]
	var path: Dictionary = {}
	var spec: Dictionary = {}
	for raw: Variant in site["props"]:
		if str(raw["scene"]).ends_with("ladder.tscn"):
			var node: Node3D = Settlements.spawn_prop(raw) as Node3D
			spec = node.call(&"spec")
			path = Climb.path_from(xf * node.transform, float(spec["h"]), float(spec["lean"]), float(spec["landing"]))
			node.free()
	assert_false(path.is_empty(), "the perch has its ladder")
	if path.is_empty():
		return
	var deck: Dictionary = _piece(PERCH, "deck")
	var top_y: float = float(deck["at"][1]) + float(deck["params"]["t"])
	var half: float = float(deck["params"]["w"]) * 0.5
	var land: Vector3 = xf.affine_inverse() * (path["landing"] as Vector3)
	var head: Vector3 = xf.affine_inverse() * ((path["foot"] as Vector3) + (path["direction"] as Vector3) * float(path["length"]))
	assert_true(absf(land.y - top_y) <= 0.02 and absf(land.x) <= half - BODY_RADIUS and absf(land.z) <= half - BODY_RADIUS,
			"the landing is on the deck with the whole capsule over it (site-local %s, deck top %.2f, half %.2f)" % [str(land.snapped(Vector3.ONE * 0.01)), top_y, half])
	assert_true(absf(head.y - top_y) <= 0.02 and absf(head.x) <= half and absf(head.z) <= half, "the ladder's top rests on the deck's edge (%s)" % str(head.snapped(Vector3.ONE * 0.01)))
	var clear: float = INF
	for r: Variant in _piece(PERCH, "rails")["repeat"]:
		clear = minf(clear, absf(land.x - float(r[0])) if absf(float(r[3])) == 90.0 else absf(land.z - float(r[2])))
	assert_true(clear >= BODY_RADIUS + 0.1, "no rail stands in the capsule (%.2f m to the nearest)" % clear)
	assert_true(Vector2(land.x - head.x, land.z - head.z).length() >= BODY_RADIUS + 0.3, "nor the ladder's own rails (%.2f m)" % Vector2(land.x - head.x, land.z - head.z).length())
	assert_true(float(_piece(PERCH, "roof_frame")["params"]["h"]) >= BODY_HEIGHT + 0.2, "and the roof is above its head")
	var foot: Vector3 = path["foot"]
	assert_true(absf(foot.y - _hf.height_at(foot.x, foot.z)) <= 0.15, "the ladder's foot is on the ground (%.2f m off it)" % (foot.y - _hf.height_at(foot.x, foot.z)))
	var n: Vector3 = path["normal"]
	var stand: Vector3 = foot + Vector3(n.x, 0.0, n.z).normalized() * float(Climb.DEFAULTS["standoff"])
	assert_true(_hf.slope_at(stand.x, stand.z) <= MAX_WALK_DEG and _hf.height_at(stand.x, stand.z) > _hf.sea_level() + 1.0,
			"a body stands at its foot on dry ground (%.1f deg)" % _hf.slope_at(stand.x, stand.z))
	assert_true(_hf.height_at((path["landing"] as Vector3).x, (path["landing"] as Vector3).z) < (path["landing"] as Vector3).y - 2.0, "the deck is up in the air, not on the slope")


func test_the_tally_wood_stands_on_the_shoulder_clear_of_the_foot_and_the_berth() -> void:
	var stand: Node3D = null
	for raw: Variant in _sites[PERCH]["props"]:
		if str(raw["scene"]).ends_with("tree_stand.tscn"):
			stand = Settlements.spawn_prop(raw) as Node3D
	assert_not_null(stand, "the perch site carries the wood")
	if stand == null:
		return
	stand.call(&"build")
	var trees: PackedVector3Array = stand.call(&"positions")
	var berth: Vector2 = Vector2.INF
	for b: Dictionary in MooringsScript.load_berths(MooringsScript.PATH, "island_moorings"):
		if b["id"] == BERTH:
			berth = b["at"]
	var perch: Vector2 = SiteRegistry.at_of(_sites[PERCH])
	assert_true(trees.size() >= 30 and trees.size() <= 90, "a small stand, not a forest and not a copse (%d trees)" % trees.size())
	assert_eq(int(stand.call(&"stats")["colliders"]), trees.size(), "every trunk is solid")
	var worst: Dictionary = {"wet": INF, "steep": 0.0, "foot": INF, "lane": INF, "berth": INF, "walk": INF, "perch": INF, "off": 0.0, "stack": INF, "float": 0.0}
	for t: Vector3 in trees:
		var p := Vector2(t.x, t.z)
		worst["wet"] = minf(worst["wet"], _hf.height_at(t.x, t.z) - _hf.sea_level())
		worst["steep"] = maxf(worst["steep"], _hf.slope_at(t.x, t.z))
		worst["foot"] = minf(worst["foot"], p.distance_to(_foot))
		worst["lane"] = minf(worst["lane"], _seg(p, _foot, _crest))
		worst["berth"] = minf(worst["berth"], p.distance_to(berth))
		worst["walk"] = minf(worst["walk"], _seg(p, berth, _foot))
		worst["perch"] = minf(worst["perch"], p.distance_to(perch))
		worst["off"] = maxf(worst["off"], p.distance_to(_crest))
		worst["stack"] = minf(worst["stack"], p.distance_to(_centre))
		worst["float"] = maxf(worst["float"], absf(t.y - _hf.height_at(t.x, t.z)))
	assert_true(worst["wet"] >= 5.0, "every tree is on dry ground, well above the sea (lowest %.2f m over it)" % worst["wet"])
	assert_true(worst["steep"] <= 38.0, "on ground a tree can stand on (steepest %.1f deg)" % worst["steep"])
	assert_true(worst["float"] <= 0.001, "rooted at the ground's own height")
	assert_true(worst["off"] <= 60.0 and worst["stack"] >= 105.0, "on the shoulder: within 60 m of the crest's near end (%.1f) and off the stack (%.1f m from the crown's centre)" % [worst["off"], worst["stack"]])
	assert_true(worst["foot"] >= 8.0, "clear of the foot of the way up (%.1f m)" % worst["foot"])
	assert_true(worst["lane"] >= 6.0, "clear of the walk from the shoulder to that foot (%.1f m)" % worst["lane"])
	assert_true(worst["berth"] >= 30.0 and worst["walk"] >= 6.0, "clear of the berth (%.1f m) and the walk from it to the foot (%.1f m)" % [worst["berth"], worst["walk"]])
	assert_true(worst["perch"] >= 4.5 and worst["perch"] <= 8.0, "the perch stands among them: the nearest trunk is %.1f m off, clear of the deck and the ladder" % worst["perch"])
	assert_false(bool(stand.call(&"allows", _foot.x, _foot.y)) or bool(stand.call(&"allows", berth.x, berth.y)) or bool(stand.call(&"allows", perch.x, perch.y)),
			"negative control: the filter refuses the foot, the berth's water and the perch")
	stand.free()
