extends "res://tests/test_case.gd"
## The Farrow's causeway (S2-F1): data/sites/vale_farrow.json `farrow_causeway` and its layout. The runner has
## no tree and no physics, so this is geometry on the real Heightfield and Water: where the road stands, that
## its broken span is open sea, that each ladder starts under the surface and ends where a body can stand, and
## that the road can be walked from ladder to ladder and ashore to the gate. What only physics shows (the
## swim, the mount, the climb, the drop) was run in a headless probe: docs/reports/S2-F1.md.

const Farrow := preload("res://tests/s2f_farrow.gd")
const ID := "farrow_causeway"
const RIDGE := 520.0
const RIDGE_STEP := 8.0
## Every height inside the ridge on an 8 m grid; the number tests/test_s2k_route.gd pinned before S2-K1.
const RIDGE_DIGEST := 1862146261
## A swimmer's feet hang this far under the surface (data/swim.json float_depth).
const FLOAT_DEPTH := 1.4

var _f: Farrow
var _site: Dictionary = {}
var _xf: Transform3D
var _boxes: Array[Dictionary] = []
var _ladders: Dictionary = {}
var _stacks: Array[Vector2] = []
var _deck_top: float = 0.0
var _vale_deck: Dictionary = {}
var _farrow_deck: Dictionary = {}
var _nodes: Array[Node] = []


func setup() -> void:
	_f = Farrow.new()
	_site = _f.site(ID)
	_xf = _f.xf(_site)
	_boxes = _f.boxes(_f.layout_of(_site))
	for path: Dictionary in _f.ladders(_site):
		_ladders[str(path["id"]).trim_prefix("farrow_ladder_")] = path
	for raw: Variant in _f.area.get("crests", []):
		if str((raw as Dictionary).get("name", "")).begins_with("causeway_stack_"):
			var pts: Array = raw["points"]
			_stacks.append((Vector2(float(pts[0][0]), float(pts[0][1])) + Vector2(float(pts[1][0]), float(pts[1][1]))) * 0.5)
	for b: Dictionary in _boxes:
		if str(b["kind"]) == "floor_slab":
			_deck_top = float(b["y1"])
			if _vale_deck.is_empty() or float(b["cz"]) > float(_vale_deck["cz"]):
				_farrow_deck = _vale_deck if _farrow_deck.is_empty() else _farrow_deck
				_vale_deck = b
			else:
				_farrow_deck = b
	StructureBuilder.clear_shared()


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_f.done()
	StructureBuilder.clear_shared()


## Layout space to world.
func _w(x: float, y: float, z: float) -> Vector3:
	return _xf * Vector3(x, y, z)


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func test_every_farrow_site_stands_on_the_farrow_and_none_is_a_bridge() -> void:
	assert_true(_f.sites.size() >= 15, "the Farrow's sites load (%d)" % _f.sites.size())
	for site: Dictionary in _f.sites:
		var at: Vector2 = SiteRegistry.at_of(site)
		assert_eq(str(site.get("island", "")), Farrow.ISLAND, "%s names the Farrow" % site["id"])
		assert_true(at.distance_to(_f.centre) <= _f.reach, "%s stands on the Farrow (%.0f m from its centre)" % [site["id"], at.distance_to(_f.centre)])
		assert_true(_f.hf.height_at(at.x, at.y) > _f.hf.water_level() + 0.5, "%s has a dry origin (%.2f)" % [site["id"], _f.hf.height_at(at.x, at.y)])
		assert_false(str(site["layout"]).contains("bridge"), "%s is not a river crossing" % site["id"])
	for id: String in [ID, "farrowdeep_drowned"]:
		assert_true(SiteRegistry.world_obbs(_f.site(id)).is_empty(), "%s has no ground footprint, so nothing of it is measured over the water" % id)
	# Negative control for the rule itself: a pier standing as its own site would not be on the Farrow.
	for s: Vector2 in _stacks:
		assert_true(s.distance_to(_f.centre) > _f.reach, "the stack at %s is outside the Farrow's reach, which is why the road is one site" % str(s))


func test_the_road_runs_level_from_the_vale_cliff_foot_to_the_farrow_shore() -> void:
	assert_eq(_stacks.size(), 3, "three stacks carry it")
	assert_true(not _vale_deck.is_empty() and not _farrow_deck.is_empty() and _vale_deck != _farrow_deck, "two decks, one each side of the broken span")
	assert_true(is_equal_approx(float(_vale_deck["y1"]), float(_farrow_deck["y1"])), "at one level")
	var top: float = _w(0.0, _deck_top, 0.0).y
	assert_true(top >= _f.hf.sea_level() + 10.0 and top <= _f.hf.sea_level() + 18.0, "10 to 18 m over the sea (%.2f)" % (top - _f.hf.sea_level()))
	var vale_end: Vector3 = _w(0.0, _deck_top, float(_vale_deck["cz"]) + float(_vale_deck["hz"]))
	assert_true(_flat(vale_end).length() > 600.0 and _flat(vale_end).length() < _f.hf.coast_reach(), "the Vale end is at the cliff foot (r %.0f)" % _flat(vale_end).length())
	assert_true(_f.h(vale_end) >= top, "and runs into the cliff, no gap behind it (ground %.2f, deck %.2f)" % [_f.h(vale_end), top])
	var shore_end: Vector3 = _w(0.0, _deck_top, float(_farrow_deck["cz"]) - float(_farrow_deck["hz"]))
	assert_true(_f.h(shore_end) >= top - 0.05 and _f.h(shore_end) <= top + 1.5, "the Farrow end runs into the foreshore (ground %.2f, deck %.2f)" % [_f.h(shore_end), top])
	assert_true(absf(_f.h(_xf.origin) - top) <= 0.3, "and the shore meets the deck top where it lands: a step, not a climb (ground %.2f)" % _f.h(_xf.origin))
	for s: Vector2 in _stacks:
		var l: Vector3 = _xf.affine_inverse() * Vector3(s.x, top, s.y)
		assert_true(absf(l.x) < 0.5 and Farrow.on_top(_boxes, 0.0, _deck_top, l.z), "the deck passes over the stack at %s" % str(s))
		assert_true(_f.hf.height_at(s.x, s.y) < top - 0.3, "and clears its rock (%.2f under the deck top)" % (top - _f.hf.height_at(s.x, s.y)))
	# Carried, not hung: every pier and stage reaches under the ground it stands in and up to the deck.
	var carried: int = 0
	for b: Dictionary in _boxes:
		if str(b["kind"]) != "block":
			continue
		carried += 1
		var at: Vector3 = _w(float(b["cx"]), 0.0, float(b["cz"]))
		assert_true(_w(0.0, float(b["y0"]), 0.0).y <= _f.h(at) - 0.3, "%s at z %.1f stands in the bed (%.2f against %.2f)" % [b["name"], b["cz"], _w(0.0, float(b["y0"]), 0.0).y, _f.h(at)])
		assert_true(float(b["y1"]) >= _deck_top - 0.51 and float(b["y1"]) <= _deck_top + 0.01, "%s reaches the deck" % b["name"])
	assert_true(carried >= 12, "piers, pier heads and stages were checked (%d)" % carried)


func test_the_broken_span_stays_open_water() -> void:
	var a: float = float(_vale_deck["cz"]) - float(_vale_deck["hz"])
	var b: float = float(_farrow_deck["cz"]) + float(_farrow_deck["hz"])
	assert_true(a - b >= 10.0 and a - b <= 20.0, "the two decks stop %.1f m apart" % (a - b))
	var mid: Vector3 = _w(0.0, 0.0, (a + b) * 0.5)
	assert_true(_flat(mid).distance_to(_stacks[1]) < 30.0 and _flat(mid).distance_to(_stacks[2]) < 30.0, "between stack 2 and stack 3")
	# Nothing of the layout stands in the gap, at any height: not a pier, not a parapet, not a stair.
	for box: Dictionary in _boxes:
		assert_true(float(box["cz"]) - float(box["hz"]) >= a - 0.01 or float(box["cz"]) + float(box["hz"]) <= b + 0.01, "%s keeps out of the broken span (z %.2f +/- %.2f)" % [box["name"], box["cz"], box["hz"]])
	for raw: Variant in _f.layout_of(_site).get("pieces", []):
		if (raw as Dictionary).has("reach"):
			for t: Transform3D in StructureBuilder.placements_of(raw):
				assert_true(t.origin.z > a + 20.0 and absf(t.basis.z.z - 1.0) < 0.01, "the flight %s starts beyond the span and descends away from it" % raw["name"])
	# And under it the sea is deep enough to swim, wall to wall, a metre in from each face.
	var shallowest: float = INF
	var highest: float = -INF
	var z: float = b + 1.0
	while z <= a - 1.0:
		for x: float in [-2.5, -1.25, 0.0, 1.25, 2.5]:
			var p: Vector3 = _w(x, 0.0, z)
			shallowest = minf(shallowest, _f.depth(p.x, p.z))
			highest = maxf(highest, _f.h(p))
		z += 0.5
	assert_true(shallowest > Water.SWIM_DEPTH + 0.1, "the span is a swim everywhere (shallowest %.2f m)" % shallowest)
	assert_true(highest < _f.hf.sea_level(), "its bed is drowned, as tests/test_w22_islands.gd requires of the corridor (highest %.2f)" % highest)


func test_every_pier_ladder_rises_from_under_the_sea_to_a_landing_that_holds_a_body() -> void:
	assert_eq(_ladders.keys().size(), 4, "four ladders")
	var top: float = _w(0.0, _deck_top, 0.0).y
	var sea: float = _f.hf.sea_level()
	for key: String in ["vale", "pier_1", "pier_2", "pier_3"]:
		assert_true(_ladders.has(key), "there is a ladder for %s" % key)
		if not _ladders.has(key):
			continue
		var path: Dictionary = _ladders[key]
		var foot: Vector3 = path["foot"]
		var out: Vector3 = path["out"]
		assert_true(foot.y <= sea - 1.2 and foot.y >= sea - 1.8, "%s: the foot is about 1.5 m under the surface (%.2f)" % [key, sea - foot.y])
		assert_true(float(path["spec"]["lean"]) == 0.0 and absf(foot.y + float(path["spec"]["h"]) - top) <= 0.02, "%s: it stands plumb and tops out at the deck (%.2f against %.2f)" % [key, foot.y + float(path["spec"]["h"]), top])
		var hang: Vector3 = foot + out * float(Farrow.Climb.DEFAULTS["standoff"])
		assert_true(_f.depth(hang.x, hang.z) >= FLOAT_DEPTH + 0.1, "%s: a swimmer hangs clear of the bed where they take hold (%.2f m of water)" % [key, _f.depth(hang.x, hang.z)])
		var behind: Vector3 = _xf.affine_inverse() * (foot - out * 0.3)
		var backed: bool = false
		for b: Dictionary in _boxes:
			backed = backed or (str(b["kind"]) == "block" and Farrow.box_gap(b, behind.x, behind.z) <= 0.0 and float(b["y0"]) <= behind.y and float(b["y1"]) >= _deck_top - 0.51)
		assert_true(backed, "%s: masonry stands behind it from the foot to the deck" % key)
		var landing: Vector3 = _xf.affine_inverse() * (path["landing"] as Vector3)
		assert_eq(_f.blocked(_boxes, landing), "", "%s: the landing holds a %.2f m capsule" % [key, Farrow.BODY_RADIUS])
		# Negative control: the place the climber hangs is not somewhere to stand.
		assert_ne(_f.blocked(_boxes, _xf.affine_inverse() * Vector3(hang.x, top, hang.z)), "", "%s: negative control, there is no deck where the climber hangs" % key)
	var across: float = (_ladders["pier_2"]["foot"] as Vector3).distance_to(_ladders["pier_3"]["foot"])
	assert_true(across >= 10.0 and across <= 20.0, "the ladders of piers 2 and 3 face each other across the broken span (%.1f m)" % across)
	assert_true((_ladders["pier_2"]["out"] as Vector3).dot(_ladders["pier_3"]["out"]) < -0.99, "back to back: each is climbed from the gap")
	for i: int in 3:
		var foot: Vector3 = _ladders["pier_%d" % (i + 1)]["foot"]
		assert_true(_flat(foot).distance_to(_stacks[i]) <= 20.0, "pier %d's ladder is at its own stack (%.1f m)" % [i + 1, _flat(foot).distance_to(_stacks[i])])
	assert_true(_flat(_ladders["vale"]["foot"]).length() < 660.0, "the Vale ladder is at the Vale end (r %.0f)" % _flat(_ladders["vale"]["foot"]).length())


## First fault along the deck from layout-space `a` to `b` at deck height, or "".
func _deck_fault(a: Vector3, b: Vector3) -> String:
	var steps: int = maxi(1, ceili(a.distance_to(b) / 0.25))
	for i: int in steps + 1:
		var why: String = _f.blocked(_boxes, a.lerp(b, float(i) / float(steps)))
		if why != "":
			return why
	return ""


func test_the_road_can_be_walked_from_ladder_to_ladder_and_ashore_to_the_gate() -> void:
	var inv: Transform3D = _xf.affine_inverse()
	var p2: Vector3 = inv * (_ladders["pier_2"]["landing"] as Vector3)
	var p3: Vector3 = inv * (_ladders["pier_3"]["landing"] as Vector3)
	for key: String in ["vale", "pier_1"]:
		var l: Vector3 = inv * (_ladders[key]["landing"] as Vector3)
		assert_eq(_deck_fault(l, Vector3(0.0, _deck_top, l.z)), "", "from %s's landing onto the road" % key)
		assert_eq(_deck_fault(Vector3(0.0, _deck_top, l.z), p2), "", "and along it to the broken end")
	assert_eq(_deck_fault(p3, Vector3(0.0, _deck_top, 0.5)), "", "from pier 3's landing along the road to the shore")
	assert_ne(_deck_fault(p2, p3), "", "negative control: the broken span itself cannot be walked")
	# The parapets hold the sides: within the deck's edge there is deck underfoot, but no room for a body.
	for side: float in [-2.0, 2.0]:
		assert_true(_f.blocked(_boxes, Vector3(side, _deck_top, 90.0)).contains("parapet"), "a parapet stands along the deck's edge at x %.0f" % side)
	# Ashore: the foreshore, then the gate's arch, then the bowl, on ground a body walks.
	var gate: Dictionary = _f.site("farrow_gate")
	var bowl: Vector2 = _flat(_f.xf(gate) * Vector3(0.0, 0.0, -30.0))
	assert_eq(_f.ground_fault(_flat(_xf.origin), SiteRegistry.at_of(gate), _f.hf.sea_level() + 10.0), "", "from the landing over the foreshore to the gate")
	assert_eq(_f.ground_fault(SiteRegistry.at_of(gate), bowl, 9.0), "", "and through it onto the bowl's floor")
	assert_true(bowl.distance_to(_f.centre) < 80.0, "the walk ends inside the bowl")
	# The Vale end on foot: the stair beside the deck reaches the strip of ground at the cliff foot.
	var builder: StructureBuilder = Settlements.builder_for(_site, _f.hf, _xf.origin.y)
	_nodes.append(builder)
	var flight: Node3D = null
	for child: Node in builder.get_children():
		if child.has_meta(&"flight"):
			flight = child
	assert_not_null(flight, "the Vale stair was built")
	if flight == null:
		return
	var meta: Dictionary = flight.get_meta(&"flight")
	var foot: Vector3 = _xf * flight.transform.origin
	assert_true(int(meta["steps"]) >= 20, "a real flight (%d steps)" % int(meta["steps"]))
	assert_true(absf(flight.transform.origin.y + float(meta["rise"]) - _deck_top) <= 0.01, "from the deck's level")
	assert_true(_f.h(foot) <= foot.y + 0.001 and _f.h(foot) >= foot.y - 0.6, "down to the ground (ground %.2f, foot %.2f)" % [_f.h(foot), foot.y])
	assert_true(foot.y > _f.hf.sea_level() + 2.0 and _f.hf.slope_at(foot.x, foot.z) <= Farrow.MAX_WALK_DEG, "on dry ground a body can stand on (%.2f m over the sea, %.0f deg)" % [foot.y - _f.hf.sea_level(), _f.hf.slope_at(foot.x, foot.z)])


func _ridge_digest(hf: Heightfield) -> int:
	var acc: int = 17
	var x: float = -RIDGE
	while x <= RIDGE:
		var z: float = -RIDGE
		while z <= RIDGE:
			if Vector2(x, z).length() <= RIDGE:
				acc = (acc * 31 + roundi(hf.height_at(x, z) * 1000.0) + 1000000) & 0x7FFFFFFF
			z += RIDGE_STEP
		x += RIDGE_STEP
	return acc


func test_no_height_inside_the_ridge_moved() -> void:
	assert_eq(_ridge_digest(_f.hf), RIDGE_DIGEST, "every height inside the %d m ridge is what it was before the Farrow was built on" % int(RIDGE))
	var nudged: Dictionary = _f.area.duplicate(true)
	nudged["plateaus"][0]["height"] = float(nudged["plateaus"][0]["height"]) + 0.1
	assert_ne(_ridge_digest(Heightfield.from_dict(nudged)), RIDGE_DIGEST, "negative control: a plateau moved 10 cm inside the ridge is caught")
	var raised: Dictionary = _f.area.duplicate(true)
	for row: Variant in raised["islands"]:
		if str(row["name"]) == Farrow.ISLAND:
			row["height"] = float(row["height"]) + 5.0
	assert_eq(_ridge_digest(Heightfield.from_dict(raised)), RIDGE_DIGEST, "negative control: the Farrow raised 5 m moves nothing inside the ridge")
