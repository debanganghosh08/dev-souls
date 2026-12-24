extends "res://tests/test_case.gd"
## E-CASTLE: Castle Morrow was raised (a great keep, drums, a chapel front, an outer ward) and the Unlaid's hall
## was furnished, both by APPENDING pieces to layouts that already worked. These tests hold the additions to the
## promise that made that safe: nothing new floats, nothing new stands in a door, a route, the crypt mouth or
## the fighting floor. They read the two layouts and the kit's own collision shapes; no scene is loaded.

const CASTLE := "res://data/structures/castle_morrow.json"
const HALL := "res://data/structures/sallow/catacomb.json"
const SITES := "res://data/sites/vale_sallow.json"
const SPAWNS := "res://data/spawns/vale.json"
const FOG := "res://data/spawns/vale_fogwalls.json"
const BODY := 0.4
const FIRST_CASTLE := "great_keep"
const FIRST_HALL := "hall_capitals"
## Kinds that are hung on something rather than stood on the ground, and how far their origin may be from it.
const HUNG: Dictionary = {"banner": 1.0, "hoarding": 1.0, "lancet": 1.0, "cobweb": 1.0, "chain_lamp": 0.3, "candles": 1.2,
		"skulls": 1.2, "coffin": 1.2, "capital": 0.3, "beacon": 0.6, "battlement": 0.3, "drum": 0.6, "broken_wall": 0.6}
## The hall's fighting floor in layout metres: the nave between the pillar rows. [x0, x1, z0, z1].
const NAVE: Array[float] = [2.3, 22.5, -6.6, 6.6]

var _castle: Dictionary = {}
var _hall: Dictionary = {}
var _pieces: Dictionary = {}


func setup() -> void:
	_castle = StructureBuilder.load_layout(CASTLE)
	_hall = StructureBuilder.load_layout(HALL)


func _entries(layout: Dictionary, first: String, added: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: bool = false
	for raw: Variant in layout.get("pieces", []):
		var e: Dictionary = raw
		seen = seen or str(e.get("name", "")) == first
		if seen == added:
			out.append(e)
	return out


func _piece(e: Dictionary) -> Dictionary:
	var key: String = str(e.get("name", ""))
	if not _pieces.has(key):
		_pieces[key] = StructureBuilder.make_piece(str(e["kind"]), e.get("params", {}), key)
	return _pieces[key]


## True when a body of radius `r` whose centre is at `p` touches one of the entry's colliders.
func _touches(e: Dictionary, p: Vector3, r: float) -> bool:
	for t: Transform3D in StructureBuilder.placements_of(e):
		for raw: Variant in _piece(e).get("shapes", []):
			var s: Dictionary = raw
			var l: Vector3 = (t * (s["transform"] as Transform3D)).affine_inverse() * p
			var shape: Shape3D = s["shape"]
			if shape is BoxShape3D:
				var h: Vector3 = (shape as BoxShape3D).size * 0.5
				if absf(l.x) < h.x + r and absf(l.y) < h.y + r and absf(l.z) < h.z + r:
					return true
			elif shape is CylinderShape3D:
				var c: CylinderShape3D = shape
				if Vector2(l.x, l.z).length() < c.radius + r and absf(l.y) < c.height * 0.5 + r:
					return true
			elif Vector2(l.x, l.z).length() < 1.5 + r and absf(l.y) < 1.5:
				return true
	return false


func _first_hit(entries: Array[Dictionary], p: Vector3, r: float) -> String:
	for e: Dictionary in entries:
		if _touches(e, p, r):
			return "%s at %s" % [e["name"], str(p.snapped(Vector3.ONE * 0.1))]
	return ""


## Walks a polyline at three body heights and names the first added piece in the way.
func _blocked(entries: Array[Dictionary], line: Array, floor_y: float) -> String:
	for i: int in line.size() - 1:
		var a := Vector2(float(line[i][0]), float(line[i][1]))
		var b := Vector2(float(line[i + 1][0]), float(line[i + 1][1]))
		for k: int in ceili(a.distance_to(b) / 0.4) + 1:
			var q: Vector2 = a.lerp(b, minf(1.0, float(k) * 0.4 / maxf(a.distance_to(b), 0.01)))
			for y: float in [0.75, 1.2, 1.7]:
				var hit: String = _first_hit(entries, Vector3(q.x, floor_y + y, q.y), BODY)
				if hit != "":
					return hit
	return ""


## Half extents (x, z) and height of what an entry offers to stand on or hang from, or ZERO if it offers nothing.
func _mass(e: Dictionary) -> Vector3:
	var q: Dictionary = e.get("params", {})
	match str(e["kind"]):
		"wall", "broken_wall", "arch", "loculi", "rose_front":
			return Vector3(float(q.get("w", 0.0)) * 0.5, float(q.get("h", q.get("eave", 0.0))), float(q.get("t", 0.5)) * 0.5)
		"keep":
			# Its buttresses and pilasters stand 1.2 m proud of the stated width.
			return Vector3(float(q.get("w", 0.0)) * 0.5 + 1.2, float(q.get("h", 0.0)), float(q.get("w", 0.0)) * 0.5 + 1.2)
		"block", "tomb":
			return Vector3(float(q.get("w", 0.0)) * 0.5, float(q.get("h", 0.0)), float(q.get("d", q.get("w", 0.0))) * 0.5)
		"pillar", "drum":
			return Vector3(float(q.get("radius", 0.0)), float(q.get("h", 0.0)), float(q.get("radius", 0.0)))
		"floor_slab":
			return Vector3(float(q.get("w", 0.0)) * 0.5, float(q.get("t", 0.3)), float(q.get("d", 0.0)) * 0.5)
	return Vector3.ZERO


## True when something in the layout is within `reach` of p sideways and spans its height: p rests on it or hangs off it.
func _carried(layout: Dictionary, p: Vector3, reach: float, but: Dictionary) -> bool:
	for raw: Variant in layout.get("pieces", []):
		var e: Dictionary = raw
		var m: Vector3 = _mass(e)
		if m == Vector3.ZERO or e == but:
			continue
		for t: Transform3D in StructureBuilder.placements_of(e):
			var l: Vector3 = t.affine_inverse() * p
			if absf(l.x) <= m.x + reach and absf(l.z) <= m.z + reach and l.y >= -0.3 and l.y <= m.y + 0.35:
				return true
	return false


func _floating(layout: Dictionary, first: String, floor_y: float, ceiling_y: float) -> Array[String]:
	var faults: Array[String] = []
	for e: Dictionary in _entries(layout, first, true):
		var kind: String = str(e["kind"])
		var q: Dictionary = e.get("params", {})
		for t: Transform3D in StructureBuilder.placements_of(e):
			var ends: Array[Vector3] = [t.origin]
			if kind == "rib":
				ends = [t * Vector3(-float(q.get("span", 6.0)) * 0.5, 0.0, 0.0), t * Vector3(float(q.get("span", 6.0)) * 0.5, 0.0, 0.0)]
			for p: Vector3 in ends:
				var grounded: bool = absf(p.y - floor_y) <= 0.3 and not kind in ["banner", "hoarding", "lancet", "cobweb", "chain_lamp", "capital", "rib"]
				var hung: bool = absf(p.y - ceiling_y) <= 0.25 and kind in ["chain_lamp", "cobweb"]
				if not grounded and not hung and not _carried(layout, p, float(HUNG.get(kind, 0.95)), e):
					faults.append("%s (%s) at %s" % [e["name"], kind, str(p.snapped(Vector3.ONE * 0.01))])
	return faults


func test_every_new_kind_builds_a_drawn_mesh() -> void:
	var seen: Dictionary = {}
	for layout: Dictionary in [_castle, _hall]:
		for e: Dictionary in _entries(layout, FIRST_CASTLE if layout == _castle else FIRST_HALL, true):
			var piece: Dictionary = _piece(e)
			seen[str(e["kind"])] = true
			assert_false(piece.is_empty(), "%s: the kit knows the kind '%s'" % [e["name"], e["kind"]])
			var mesh: Mesh = piece.get("drawn", piece.get("mesh")) as Mesh
			assert_true(mesh != null and mesh.get_surface_count() > 0, "%s draws something" % e["name"])
			if layout == _castle:
				assert_true((piece.get("shapes", []) as Array).size() > 0, "%s: every castle piece has a body" % e["name"])
	for kind: String in ["keep", "drum", "battlement", "rose_front", "flyer", "hoarding", "banner", "trebuchet", "dead_tree", "rib", "tomb", "coffin",
			"skulls", "candles", "chain_lamp", "flags", "loculi", "cobweb", "capital"]:
		assert_true(seen.has(kind), "the layouts use the '%s' kind" % kind)


func test_what_was_there_is_still_there_in_the_same_order() -> void:
	var old: Array[Dictionary] = _entries(_castle, FIRST_CASTLE, false)
	assert_eq(old.size(), 100, "the hundred pieces of the old castle come first, untouched")
	var at: Dictionary = {}
	for e: Dictionary in old:
		at[str(e["name"])] = e.get("at", [])
	assert_eq(at.get("gate_arch"), [0.0, 0.0, 26.0], "the gate arch has not moved")
	assert_eq(at.get("crypt_house_s"), [10.5, 0.0, -14.0], "nor the crypt house door")
	assert_eq(at.get("chapel_west"), [10.5, 0.0, -8.0], "nor the chapel door")
	assert_eq(_entries(_hall, FIRST_HALL, false).size(), 93, "and the catacomb's ninety-three pieces come first")


func test_nothing_new_floats() -> void:
	assert_eq(_floating(_castle, FIRST_CASTLE, 0.0, INF), [] as Array[String], "every new castle piece stands on the plateau or is carried by masonry")
	var floor_y: float = float(_hall.get("floor_y", -12.4))
	assert_eq(_floating(_hall, FIRST_HALL, floor_y, floor_y + 7.0), [] as Array[String], "every new hall piece stands on the floor, hangs from the ceiling or is carried")
	var lost: Dictionary = {"name": "control", "kind": "banner", "at": [40.0, 9.0, 0.0], "params": {}}
	assert_false(_carried(_castle, Vector3(40.0, 9.0, 0.0), 1.0, lost), "negative control: a banner in mid-air is not carried")
	for e: Dictionary in _entries(_castle, FIRST_CASTLE, true):
		for t: Transform3D in StructureBuilder.placements_of(e):
			assert_true(Vector2(t.origin.x, t.origin.z).length() <= 74.0, "%s stands on the flat of the plateau" % e["name"])


func test_doors_and_routes_stay_open() -> void:
	var added: Array[Dictionary] = _entries(_castle, FIRST_CASTLE, true)
	var routes: Dictionary = {
		"the causeway to the gate": [[-44.0, 35.5], [-38.0, 34.4], [0.0, 34.4], [0.0, 28.0], [0.0, 20.0]],
		"the court": [[0.0, 20.0], [0.0, 2.0], [-14.0, -4.0], [0.0, 2.0], [9.0, -8.0], [12.0, -8.0]],
		"the chapel's west door": [[6.0, -8.0], [9.6, -8.0], [12.5, -8.0]],
		"the crypt door": [[3.0, 0.0], [10.5, -11.0], [10.5, -14.2]],
		"the graveyard": [[2.0, -12.0], [2.0, -19.0], [6.0, -19.5]],
		"the wallwalk stair": [[-6.0, 22.0], [-7.5, 24.6]],
		"the west breach": [[-33.0, 3.5], [-22.0, 4.0], [-10.0, 6.0]],
		"the south-east breach": [[34.0, 34.0], [24.9, 35.4], [22.0, 23.0], [16.0, 10.0]],
		"round the chapel's east side": [[22.0, 2.0], [22.0, -20.0]],
		"the sluice": [[10.0, 17.0], [15.3, 18.5]],
		"the siege camp to the gate": [[24.0, 46.0], [14.0, 38.0], [2.0, 33.0]],
	}
	for name: String in routes:
		assert_eq(_blocked(added, routes[name], 0.0), "", "%s is not blocked by anything new" % name)
	assert_ne(_blocked(added, [[-15.0, -20.0], [-15.0, -40.0]], 0.0), "", "negative control: the great keep does stop a body beside its door")
	assert_eq(_blocked(added, [[-11.0, -23.5], [-11.0, -40.0]], 0.0), "", "and its door lets one in, through the curtain and the porch")
	for torch: Vector3 in [Vector3(-2.6, 2.8, 28.9), Vector3(2.6, 2.8, 28.9), Vector3(-2.6, 2.8, 23.1), Vector3(2.6, 2.8, 23.1)]:
		assert_eq(_first_hit(added, torch, 0.35), "", "the gate torches burn in the open")
	for x: float in [-0.6, 0.0, 0.6]:
		for y: float in [0.3, 1.5, 2.8]:
			assert_eq(_first_hit(added, Vector3(x, y, 26.0), 0.25), "", "the gate passage (1.8 x 3) is empty")
	for post: Vector2 in [Vector2(-16, 10), Vector2(3, 2), Vector2(16, 10), Vector2(8, -5), Vector2(-7, -5), Vector2(16, -10), Vector2(-16.5, -12),
			Vector2(6, -16), Vector2(24.9, 35.4), Vector2(26.4, 44.1)]:
		assert_eq(_first_hit(added, Vector3(post.x, 1.0, post.y), 1.2), "", "no guard's post is built on")


func test_the_crypt_mouth_is_clear() -> void:
	var added: Array[Dictionary] = _entries(_castle, FIRST_CASTLE, true)
	var faults: Array[String] = []
	# The snapped terrain hole (x 8..14, z -22..-14) and the crypt under the north wall, with half a metre to spare.
	# The crypt is roofed by the plateau, so there only what is underground counts.
	var rects: Array[Rect2] = [Rect2(7.5, -22.5, 7.0, 9.0), Rect2(4.5, -31.5, 12.0, 9.5)]
	for i: int in rects.size():
		var rect: Rect2 = rects[i]
		var x: float = rect.position.x
		while x <= rect.end.x:
			var z: float = rect.position.y
			while z <= rect.end.y:
				for y: float in ([-4.0, -2.0, 0.2, 1.4, 2.6] if i == 0 else [-4.0, -2.0, -0.6]):
					var hit: String = _first_hit(added, Vector3(x, y, z), 0.1)
					if hit != "" and faults.size() < 4:
						faults.append(hit)
				z += 0.5
			x += 0.5
	assert_eq(faults, [] as Array[String], "nothing new stands in, over or under the crypt mouth")


func test_the_halls_fighting_floor_door_and_fog_are_clear() -> void:
	var added: Array[Dictionary] = _entries(_hall, FIRST_HALL, true)
	var floor_y: float = float(_hall.get("floor_y", -12.4))
	var faults: Array[String] = []
	var x: float = NAVE[0]
	while x <= NAVE[1]:
		var z: float = NAVE[2]
		while z <= NAVE[3]:
			for y: float in [0.5, 1.2, 2.0, 3.0]:
				var hit: String = _first_hit(added, Vector3(x, floor_y + y, z), BODY)
				if hit != "" and faults.size() < 4:
					faults.append(hit)
			z += 0.45
		x += 0.45
	assert_eq(faults, [] as Array[String], "nothing new collides in the nave, floor to 3 m")
	assert_ne(_first_hit(added, Vector3(14.1, floor_y + 0.5, -11.0), BODY), "", "negative control: a wall tomb does stop a body")
	var walk: Array = _hall.get("walk", [])
	assert_eq(_blocked(added, walk.slice(walk.size() - 5), floor_y), "", "the way in, from the passage through the door to the middle of the hall")
	# Nothing drawn hangs in the doorway either (2.4 x 3.2 at x 7.5), nor in the passage where the fog stands.
	var door := AABB(Vector3(6.4, floor_y, 11.3), Vector3(2.2, 2.45, 9.0))
	for e: Dictionary in added:
		var mesh: Mesh = _piece(e).get("drawn", _piece(e).get("mesh")) as Mesh
		for t: Transform3D in StructureBuilder.placements_of(e):
			assert_false((t * mesh.get_aabb()).intersects(door), "%s keeps out of the doorway and the passage" % e["name"])
	var site: Dictionary = {}
	for raw: Variant in (JSON.parse_string(FileAccess.get_file_as_string(SITES)) as Dictionary).get("sites", []):
		if str((raw as Dictionary).get("id", "")) == "sallow_catacomb":
			site = raw
	var origin := Vector2(float(site["at"][0]), float(site["at"][1]))
	for raw: Variant in (JSON.parse_string(FileAccess.get_file_as_string(FOG)) as Dictionary).get("closures", []):
		if str((raw as Dictionary).get("boss", "")) != "boss_unlaid":
			continue
		for wall: Dictionary in (raw as Dictionary).get("walls", []):
			var at := Vector2(float(wall["x"]), float(wall["z"])) - origin
			assert_true(at.distance_to(Vector2(7.5, 14.5)) < 0.1, "the fog wall still stands in the passage south of the door")
			assert_eq(_first_hit(added, Vector3(at.x, floor_y + 1.0, at.y), 1.4), "", "and nothing new is near it")
	for raw: Variant in (JSON.parse_string(FileAccess.get_file_as_string(SPAWNS)) as Dictionary).get("enemies", []):
		var row: Dictionary = raw
		if str(row.get("id", "")) == "boss_unlaid":
			var post := Vector2(float(row["x"]), float(row["z"])) - origin
			assert_true(post.x > NAVE[0] + 4.0 and post.x < NAVE[1] - 4.0 and absf(post.y) < 2.0, "the Unlaid stands in the nave")
			assert_true(float(row["arena"]) >= NAVE[3], "whose whole width is inside its arena (%.1f m)" % float(row["arena"]))


func test_nine_are_laid_and_the_tenth_is_empty() -> void:
	var laid: int = 0
	var empty: int = 0
	for e: Dictionary in _entries(_hall, FIRST_HALL, true):
		if str(e["kind"]) == "tomb":
			if int((e["params"] as Dictionary).get("lid", 0)) == 3:
				empty += 1
			else:
				laid += 1
			assert_true(absf(float(e["at"][2])) > NAVE[3] + 3.0, "%s lies against a side wall" % e["name"])
	assert_eq(laid, 9, "nine were laid down in order")
	assert_eq(empty, 1, "nobody dug for the tenth: one chest stands open and empty")
