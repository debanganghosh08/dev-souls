extends "res://tests/test_case.gd"
## The Keel's way up (S2-K1): data/sites/vale_keel.json, four ladder flights from the shoulder to the crown.
## The runner has no tree and no physics, so everything here is geometry on the real Heightfield, the site
## transforms Settlements would build, the ladder paths PlayerClimb would follow and the deck slabs of the
## layouts. What only physics can show (the mount, the climb, the step-off, the descent, on the real terrain
## collision) was run in a headless probe and is in docs/reports/S2-K1.md with the negative controls.

const Climb := preload("res://scripts/systems/player_climb.gd")
const Kit := preload("res://scripts/systems/structures/kit_ladder.gd")
const VALE := "res://data/areas/vale.json"
const FILE := "vale_keel.json"
const ISLAND := "keel"
const SHOULDER := "keel_shoulder"
## The player's capsule (scenes/player/player.tscn).
const BODY_RADIUS := 0.35
const BODY_HEIGHT := 1.75
## CharacterBody3D's default floor_max_angle, which the player keeps.
const MAX_WALK_DEG := 45.0
const CROWN_MIN := 42.0
const FLIGHTS := 4
const RIDGE := 520.0
const RIDGE_STEP := 8.0
## Every height inside the ridge on an 8 m grid, in millimetres, folded into one number (see _ridge_digest).
## S2-K1 changed no terrain data; a later task that means to move the Vale's ground re-pins this.
const RIDGE_DIGEST := 1862146261

var _area: Dictionary = {}
var _hf: Heightfield
var _sites: Array[Dictionary] = []
var _flights: Array[Dictionary] = []
var _decks: Array[Dictionary] = []
var _centre: Vector2
var _radius: float = 0.0
var _shore: float = 0.0


func setup() -> void:
	_area = JSON.parse_string(FileAccess.get_file_as_string(VALE)) as Dictionary
	_hf = Heightfield.from_dict(_area)
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("_file", "")) == FILE:
			_sites.append(site)
	for row: Variant in _area.get("islands", []):
		if str((row as Dictionary).get("name", "")) == ISLAND:
			_centre = Vector2(float(row["centre"][0]), float(row["centre"][1]))
			_radius = float(row["radius"])
			_shore = float(row["shore"])
	_survey()


# Every flight (world foot, top, landing, the way the climber faces away from it) lowest first, and every
# raised deck slab as a rectangle in its site's own space.
func _survey() -> void:
	for site: Dictionary in _sites:
		var xf: Transform3D = SiteRegistry.site_transform(site, Settlements.ground_height(site, _hf, 1.0))
		for raw: Variant in site.get("props", []):
			if not str((raw as Dictionary).get("scene", "")).ends_with("ladder.tscn"):
				continue
			var node: Node3D = Settlements.spawn_prop(raw) as Node3D
			var spec: Dictionary = node.call(&"spec")
			var path: Dictionary = Climb.path_from(xf * node.transform, float(spec["h"]), float(spec["lean"]), float(spec["landing"]))
			var n: Vector3 = path["normal"]
			path["out"] = Vector3(n.x, 0.0, n.z).normalized()
			path["across"] = (xf * node.transform).basis.x.normalized()
			path["spec"] = spec
			path["id"] = str(node.get(&"id"))
			path["site"] = str(site["id"])
			_flights.append(path)
			node.free()
		for raw: Variant in StructureBuilder.load_layout(str(site.get("layout", ""))).get("pieces", []):
			var piece: Dictionary = raw
			var at: Array = piece.get("at", [0.0, 0.0, 0.0])
			if str(piece.get("kind", "")) != "floor_slab" or float(at[1]) <= Footprint.GROUND_Y_MAX:
				continue
			var p: Dictionary = piece["params"]
			_decks.append({"site": str(site["id"]), "inv": xf.affine_inverse(), "cx": float(at[0]), "cz": float(at[2]),
					"hx": float(p["w"]) * 0.5, "hz": float(p["d"]) * 0.5, "top": float(at[1]) + float(p["t"])})
	_flights.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["foot"] as Vector3).y < (b["foot"] as Vector3).y)


func _h(p: Vector3) -> float:
	return _hf.height_at(p.x, p.z)


## The deck whose top `p` stands on, at least `margin` inside every edge; -1 for none.
func _deck_under(p: Vector3, margin: float) -> int:
	for i: int in _decks.size():
		var d: Dictionary = _decks[i]
		var l: Vector3 = (d["inv"] as Transform3D) * p
		if absf(l.x - float(d["cx"])) <= float(d["hx"]) - margin and absf(l.z - float(d["cz"])) <= float(d["hz"]) - margin \
				and absf(l.y - float(d["top"])) <= 0.05:
			return i
	return -1


## Least flat distance from a capsule's axis standing at `p` to the collider of `flight`, over the part of
## the ladder (sunk foot to the top of the rails) that is level with the capsule. INF when none of it is.
func _ladder_gap(flight: Dictionary, p: Vector3) -> float:
	var spec: Dictionary = flight["spec"]
	var foot: Vector3 = flight["foot"]
	var dir: Vector3 = flight["direction"]
	var face: Vector3 = (flight["normal"] as Vector3) * (Kit.WOOD_FACE + Kit.RAIL * 0.5)
	var half: Vector3 = (flight["across"] as Vector3) * (float(spec["w"]) + Kit.RAIL) * 0.5
	var best: float = INF
	var t: float = -float(spec["sink"])
	while t <= float(flight["length"]) + float(spec["over"]):
		for q: Vector3 in [foot + dir * t, foot + dir * t + face]:
			if q.y >= p.y and q.y <= p.y + BODY_HEIGHT:
				var near: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z),
						Vector2(q.x - half.x, q.z - half.z), Vector2(q.x + half.x, q.z + half.z))
				best = minf(best, near.distance_to(Vector2(p.x, p.z)))
		t += 0.05
	return best


## Why the player's capsule cannot stand at `p`, or "" when it can: a deck under the whole of it, the rock
## nowhere through that deck under it, and no ladder's collider inside it.
func _blocked(p: Vector3) -> String:
	if _deck_under(p, BODY_RADIUS) < 0:
		return "no deck under the whole capsule at %s" % str(p.snapped(Vector3.ONE * 0.01))
	for k: int in 9:
		var rim: Vector3 = p if k == 8 else p + Vector3(cos(float(k) * TAU / 8.0), 0.0, sin(float(k) * TAU / 8.0)) * BODY_RADIUS
		if _h(rim) > p.y + 0.05:
			return "the rock stands %.2f m through the deck at %s" % [_h(rim) - p.y, str(p.snapped(Vector3.ONE * 0.01))]
	for flight: Dictionary in _flights:
		var gap: float = _ladder_gap(flight, p)
		if gap < BODY_RADIUS:
			return "%s's rails are %.2f m from the capsule's axis at %s" % [flight["id"], gap, str(p.snapped(Vector3.ONE * 0.01))]
	return ""


## Where a climber stands to take (and is let go at) a flight's foot: PlayerClimb's standoff out from it.
func _stand(flight: Dictionary) -> Vector3:
	return (flight["foot"] as Vector3) + (flight["out"] as Vector3) * float(Climb.DEFAULTS["standoff"])


## First fault walking a straight line over open ground from `a` to `b`, or "": dry and no steeper than a walk.
func _ground_fault(a: Vector2, b: Vector2) -> String:
	var steps: int = maxi(1, ceili(a.distance_to(b) / 0.5))
	for i: int in steps + 1:
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		if _hf.height_at(p.x, p.y) <= _hf.water_level() + 0.5:
			return "wet at %s (%.2f)" % [str(p), _hf.height_at(p.x, p.y)]
		if _hf.slope_at(p.x, p.y) > MAX_WALK_DEG:
			return "too steep at %s (%.1f deg)" % [str(p), _hf.slope_at(p.x, p.y)]
	return ""


## Walks in from the last landing: along its deck until the rock comes up through it, then over the ground to
## the Keel's own radius. "" when every step is deck or walkable ground at CROWN_MIN or more with no gap.
func _crown_fault() -> String:
	var last: Dictionary = _flights[-1]
	var p: Vector3 = last["landing"]
	var inward: Vector3 = -(last["out"] as Vector3)
	var on_ground: bool = false
	for i: int in 400:
		if Vector2(p.x, p.z).distance_to(_centre) <= _radius:
			return "" if on_ground else "the deck never met the ground"
		p += inward * 0.25
		if not on_ground and _h(p) >= p.y - 0.05:
			on_ground = true
		if on_ground:
			p.y = _h(p)
			if p.y < CROWN_MIN or _hf.slope_at(p.x, p.z) > MAX_WALK_DEG:
				return "ground at %s is %.2f m high and %.1f deg steep" % [str(p.snapped(Vector3.ONE * 0.01)), p.y, _hf.slope_at(p.x, p.z)]
		elif _deck_under(p, 0.0) < 0:
			return "a gap: the deck ends at %s with the ground %.2f m below it" % [str(p.snapped(Vector3.ONE * 0.01)), p.y - _h(p)]
	return "never reached the crown"


## Every height inside the ridge on the grid, to the millimetre, folded in order into one 31-bit number.
static func _ridge_digest(hf: Heightfield) -> int:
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


func test_the_keel_sites_load_and_stand_on_the_keel() -> void:
	assert_eq(_sites.size(), FLIGHTS + 1, "%s holds the foot, the landings and the head" % FILE)
	assert_true(_radius > 0.0, "the vale defines the island '%s'" % ISLAND)
	var ids: Dictionary = {}
	for site: Dictionary in _sites:
		var id: String = str(site.get("id", ""))
		ids[id] = true
		assert_eq(str(site.get("island", "")), ISLAND, "%s names the island it stands on" % id)
		var off: float = SiteRegistry.at_of(site).distance_to(_centre)
		assert_true(off <= _radius + _shore, "%s is on the Keel (%.1f m from its centre, limit %.0f)" % [id, off, _radius + _shore])
		assert_true(FileAccess.file_exists(str(site.get("layout", ""))), "%s: layout %s exists" % [id, site.get("layout", "")])
		assert_false(SiteRegistry.world_obbs(site).is_empty(), "%s has a piece on the ground for the placement rules to measure" % id)
		var floor_y: float = Settlements.ground_height(site, _hf, 1.0)
		assert_true(floor_y > _hf.water_level() + 0.5, "%s's floor is dry (%.2f)" % [id, floor_y])
	assert_eq(ids.size(), _sites.size(), "every Keel site has its own id")
	assert_eq(_flights.size(), FLIGHTS, "the way up is %d flights" % FLIGHTS)
	assert_eq(_decks.size(), FLIGHTS, "and a deck at the top of each")


func test_every_landing_holds_the_players_capsule() -> void:
	assert_eq(_flights.size(), FLIGHTS, "there are flights to land from")
	for flight: Dictionary in _flights:
		var why: String = _blocked(flight["landing"])
		assert_eq(why, "", "%s: a 0.35 m capsule stands on its landing" % flight["id"])
		var top: Vector3 = (flight["foot"] as Vector3) + (flight["direction"] as Vector3) * float(flight["length"])
		assert_true(_deck_under(top, 0.0) >= 0, "%s: its top rests on the deck's edge, not in the air beyond it" % flight["id"])


func test_each_landing_joins_the_next_flights_foot_across_one_deck() -> void:
	assert_true(_flights.size() >= 2, "there is more than one flight")
	for k: int in range(_flights.size() - 1):
		var a: Vector3 = _flights[k]["landing"]
		var next: Dictionary = _flights[k + 1]
		var b: Vector3 = _stand(next)
		var deck: int = _deck_under(a, BODY_RADIUS)
		assert_true(deck >= 0 and deck == _deck_under(b, BODY_RADIUS),
				"%s lands on the deck %s is taken from (one slab, so no gap between them)" % [_flights[k]["id"], next["id"]])
		assert_true(_deck_under(next["foot"], 0.0) == deck, "%s stands on that deck, not above or below it" % next["id"])
		var fault: String = ""
		var steps: int = ceili(a.distance_to(b) / 0.1)
		for i: int in steps + 1:
			var why: String = _blocked(a.lerp(b, float(i) / float(steps)))
			if why != "" and fault == "":
				fault = why
		assert_eq(fault, "", "the capsule walks the deck from %s's landing to %s's foot" % [_flights[k]["id"], next["id"]])
		assert_true(Vector2(a.x - b.x, a.z - b.z).length() >= 1.5,
				"the top of %s and the foot of %s are at least 1.5 m apart on the deck" % [_flights[k]["id"], next["id"]])


func test_the_first_foot_is_reached_from_the_shoulders_dry_ground() -> void:
	var near: Vector2 = Vector2.INF
	for crest: Variant in _area.get("crests", []):
		if str((crest as Dictionary).get("name", "")) == SHOULDER:
			for raw: Variant in crest["points"]:
				var pt := Vector2(float(raw[0]), float(raw[1]))
				if near == Vector2.INF or pt.distance_to(_centre) < near.distance_to(_centre):
					near = pt
	assert_true(near != Vector2.INF, "the vale defines the crest '%s'" % SHOULDER)
	assert_true(_hf.height_at(near.x, near.y) > _hf.water_level() + 0.5, "the shoulder's near end is dry ground")
	assert_true(_flights.size() > 0, "there is a first flight")
	var first: Dictionary = _flights[0]
	var foot: Vector3 = first["foot"]
	assert_true(absf(foot.y - _h(foot)) <= 0.15, "%s's foot is on the ground (%.2f against %.2f)" % [first["id"], foot.y, _h(foot)])
	var stand: Vector3 = foot + (first["out"] as Vector3) * 0.85
	assert_eq(_ground_fault(near, Vector2(stand.x, stand.z)), "", "dry ground no steeper than a walk runs from the shoulder to the first foot")
	# What the ladders are for: the same walk carried on up the line of the flights is refused.
	var top: Vector3 = _flights[-1]["landing"]
	assert_ne(_ground_fault(Vector2(stand.x, stand.z), Vector2(top.x, top.z)), "", "the flank above the first foot cannot be walked")


func test_the_last_landing_is_on_the_crown() -> void:
	assert_true(_flights.size() > 0, "there is a last flight")
	var landing: Vector3 = _flights[-1]["landing"]
	assert_true(landing.y >= CROWN_MIN, "the last landing is at %.2f m (wants %.0f or more)" % [landing.y, CROWN_MIN])
	assert_eq(_crown_fault(), "", "deck, then ground at %.0f m or more, with no gap, from the last landing to the Keel's crown" % CROWN_MIN)
	for k: int in range(_flights.size() - 1):
		assert_true((_flights[k]["landing"] as Vector3).y < landing.y, "%s is below the last landing" % _flights[k]["id"])


func test_no_height_inside_the_ridge_moved() -> void:
	assert_eq(_ridge_digest(_hf), RIDGE_DIGEST, "every height inside the %d m ridge is what it was before S2-K1" % int(RIDGE))
	# Negative controls: a plateau nudged 10 cm inside the Vale changes the digest; the Keel itself, raised
	# 5 m, does not, so the digest looks inside the ridge and nowhere else.
	var nudged: Dictionary = _area.duplicate(true)
	nudged["plateaus"][0]["height"] = float(nudged["plateaus"][0]["height"]) + 0.1
	assert_ne(_ridge_digest(Heightfield.from_dict(nudged)), RIDGE_DIGEST, "a plateau moved 10 cm inside the ridge is caught")
	var raised: Dictionary = _area.duplicate(true)
	for row: Variant in raised["islands"]:
		if str(row["name"]) == ISLAND:
			row["height"] = float(row["height"]) + 5.0
	assert_eq(_ridge_digest(Heightfield.from_dict(raised)), RIDGE_DIGEST, "the Keel raised 5 m moves nothing inside the ridge")
