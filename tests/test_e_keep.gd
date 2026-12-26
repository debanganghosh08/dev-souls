extends "res://tests/test_case.gd"
## The inside of Castle Morrow's keep: that a body can walk from the court through the postern to every floor and out on
## the roof, that the stair is shut while its lord lives and nothing else is, that his room is the room he fights in,
## and that no rain falls in it. Read from the layouts' own colliders; no scene is loaded.

const Reach := preload("res://tests/support_reach.gd")
const Vault := preload("res://scripts/systems/structures/vault.gd")
const Hollow := preload("res://scripts/systems/structures/kit_keep.gd")
const CASTLE := "res://data/structures/castle_morrow.json"
const ROOMS := "res://data/structures/castle_morrow_keep.json"
const SCENE := "res://scenes/structures/castle_morrow.tscn"
const SPAWNS := "res://data/spawns/vale.json"
## Where the castle stands, and the keep's middle inside it.
const SITE := Vector3(200.0, 16.0, -160.0)
const KEEP := Vector3(-11.0, 0.0, -37.0)
## The stair door: its middle, in the keep's own metres.
const STAIR_DOOR := Vector3(-5.1, 1.5, -4.8)

static var _walks: Dictionary = {}


## The walk through the castle's north end. `barred` puts a shut leaf in the stair door.
func _walk(barred: bool) -> RefCounted:
	if _walks.has(barred):
		return _walks[barred]
	var reach: RefCounted = Reach.new()
	reach._hf = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	reach.floor_y = SITE.y
	reach._to_world = Transform3D(Basis.IDENTITY, SITE)
	for row: Array in [[CASTLE, Vector3.ZERO], [ROOMS, KEEP]]:
		var builder := StructureBuilder.new()
		builder.layout_path = row[0]
		builder.build()
		reach._collect(builder, Transform3D(Basis.IDENTITY, row[1]))
		builder.free()
	if barred:
		var leaf := Vector3(1.8, 3.0, 0.4)
		var at := Transform3D(Basis.IDENTITY, KEEP + STAIR_DOOR)
		reach._solids.append({"inverse": at.affine_inverse(), "half": leaf * 0.5, "box": at * AABB(-leaf * 0.5, leaf)})
	reach._rect = Rect2(-28.0, -47.0, 27.0, 34.0)
	reach._fill()
	_walks[barred] = reach
	return reach


func _floor(reach: RefCounted, x: float, y: float, z: float) -> bool:
	return reach.floor_near(KEEP + Vector3(x, y, z), 0.3) != INF


func test_a_body_walks_from_the_court_to_the_roof() -> void:
	var walk: RefCounted = _walk(false)
	var stops: Dictionary = {
		"the porch": Vector3(0.0, 0.05, 9.0), "the middle of the hall": Vector3(0.0, 0.05, 0.0), "the dais": Vector3(1.8, 0.3, -3.3),
		"behind the cross wall": Vector3(-5.1, 0.05, -5.9), "the head of the first stair": Vector3(5.8, 6.5, -5.9), "the gallery": Vector3(5.9, 6.5, -4.0),
		"the solar": Vector3(0.0, 12.0, 0.0), "the desk": Vector3(-1.2, 12.0, -2.4), "the turn above it": Vector3(-5.95, 18.0, -5.95), "the loft": Vector3(0.0, 24.0, 0.0),
		"the last turn": Vector3(5.95, 30.0, 5.2), "the roof": Vector3(-3.0, 33.97, 0.0),
	}
	for place: String in stops:
		var at: Vector3 = stops[place]
		assert_true(_floor(walk, at.x, at.y, at.z), "%s can be walked to" % place)
	assert_false(_floor(walk, 0.0, 6.5, 0.0), "negative control: there is no floor half way up the hall")
	assert_false(_floor(walk, 7.4, 12.0, 0.0), "negative control: nor inside the keep's wall")


func test_the_stair_is_shut_while_he_lives_and_nothing_else_is() -> void:
	var walk: RefCounted = _walk(true)
	assert_true(_floor(walk, 0.0, 0.05, 0.0), "the hall is open")
	assert_false(_floor(walk, -5.1, 0.05, -5.9), "the stair is not")
	assert_false(_floor(walk, 0.0, 12.0, 0.0), "nor anything over it")
	var text: String = FileAccess.get_file_as_string(SCENE)
	var from: int = text.find("[node name=\"KeepStairDoor\"")
	assert_true(from > 0, "the castle has the stair door")
	var node: String = text.substr(from, text.find("[node", from + 5) - from)
	assert_true(node.contains("locked_flag = &\"%s\"" % CastDirector.boss_flag(EnemyTable.kind("boss_morrow"))), "and it waits for the lord's own flag")
	var at: Vector3 = KEEP + STAIR_DOOR
	assert_true(node.contains("%s, 0.05, %s)" % [str(snappedf(at.x, 0.1)), str(snappedf(at.z, 0.1))]), "standing in the doorway the layout leaves for it")


func test_his_room_is_the_hall() -> void:
	var row: Dictionary = {}
	for raw: Dictionary in EnemyTable.read(SPAWNS)["enemies"]:
		if raw["id"] == "boss_morrow":
			row = raw
	var room := Rect2(float(row["room"][0]), float(row["room"][1]), float(row["room"][2]), float(row["room"][3]))
	var middle: Vector3 = SITE + KEEP
	assert_true(absf(room.get_center().x - middle.x) < 0.05 and absf(room.size.x - 2.0 * Hollow.ROOM) < 0.05, "as wide as the hall")
	assert_true(absf(room.end.y - middle.z - Hollow.ROOM) < 0.05, "up to the wall with the door")
	var home := Vector3(float(row["x"]), float(row["y"]), float(row["z"]))
	var wakes: Callable = func(x: float, y: float, z: float, awake: bool) -> bool: return Enemy.in_room(room, middle + Vector3(x, y, z), home.y, awake)
	assert_true(wakes.call(0.0, 0.05, 5.5, false), "a step inside the door wakes him")
	assert_false(wakes.call(0.0, 0.05, 7.5, false), "looking in from the porch does not")
	assert_false(wakes.call(0.0, 0.05, -9.0, false), "nor leaning on the outside of the wall behind his seat")
	assert_false(wakes.call(0.0, 12.0, 0.0, false), "nor walking over his ceiling")
	assert_true(wakes.call(6.4, 0.05, 6.4, true), "the furthest corner is still his hall")
	assert_false(wakes.call(0.0, 0.05, 9.0, true), "and past the porch he lets go")
	assert_true(_floor(_walk(true), home.x - middle.x, 0.05, home.z - middle.z), "he stands on the floor")
	# The room as the director reads it, not only as the file has it.
	for post: CastDirector.Post in CastDirector.read_posts(EnemyTable.read(SPAWNS), {}):
		if post.id == "boss_morrow":
			assert_eq(post.room, room, "and the director hands it to him")


func test_what_lies_in_the_keep_has_a_floor_or_a_table_under_it() -> void:
	var walk: RefCounted = _walk(false)
	var seen: int = 0
	for raw: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string("res://data/pickups/vale.json")) as Dictionary)["pickups"]:
		if not str(raw["id"]).begins_with("keep_"):
			continue
		seen += 1
		var at: Vector3 = Vector3(float(raw["at"][0]), float(raw["y"]), float(raw["at"][1])) - SITE
		var under: float = INF
		for solid: Vector2 in walk._intervals(Vector2(at.x, at.z)):
			if at.y - solid.y > -0.08 and at.y - solid.y < 0.12:
				under = solid.y
		assert_true(under != INF, "%s rests on something" % raw["id"])
		var near: bool = false
		for ox: int in range(-4, 5):
			for oz: int in range(-4, 5):
				near = near or walk.floor_near(at + Vector3(ox * 0.3, 0.0, oz * 0.3), 1.1) != INF
		assert_true(near, "%s is within reach of where somebody can stand" % raw["id"])
	assert_eq(seen, 12, "all twelve were looked at, the royal suit among them")


func test_the_guards_of_the_keep_stand_on_its_floors() -> void:
	var walk: RefCounted = _walk(false)
	var seen: int = 0
	for raw: Dictionary in EnemyTable.read(SPAWNS)["enemies"]:
		if str(raw["id"]).begins_with("keep_") and raw["id"] != "keep_guard":
			seen += 1
			assert_true(walk.floor_near(Vector3(float(raw["x"]), float(raw["y"]), float(raw["z"])) - SITE, 0.3) != INF, "%s has a floor a person can walk to" % raw["id"])
	assert_eq(seen, 5, "all five were asked")


func test_no_rain_falls_indoors() -> void:
	var vault: Node3D = Vault.new()
	vault.set(&"size", Vector3(13.4, 34.0, 13.4))
	vault.transform = Transform3D(Basis.IDENTITY, SITE + KEEP + Vector3(0.0, 16.4, 0.0))
	assert_true(vault.call(&"covers", SITE + KEEP + Vector3(6.0, 0.1, -6.0)), "the hall is under it")
	assert_true(vault.call(&"covers", SITE + KEEP + Vector3(0.0, 24.1, 3.0)), "so is the loft")
	assert_false(vault.call(&"covers", SITE + KEEP + Vector3(0.0, 34.0, 0.0)), "the roof is not")
	assert_false(vault.call(&"covers", SITE + KEEP + Vector3(0.0, 0.1, 13.0)), "nor the lane before the postern")
	vault.free()
	assert_false(Vault.holds(SITE + KEEP), "a room that is not standing keeps nothing dry")


func test_a_keep_with_no_door_is_still_solid() -> void:
	var solid: Dictionary = StructureBuilder.make_piece("keep", {"w": 15, "h": 43, "seed": 7, "mat": "castle_wall"}, "k")
	var hollow: Dictionary = StructureBuilder.make_piece("keep", {"w": 15, "h": 43, "seed": 7, "mat": "castle_wall", "door": 2.1}, "k")
	var stops: Callable = func(piece: Dictionary, p: Vector3) -> bool:
		for s: Dictionary in piece["shapes"]:
			if s["shape"] is BoxShape3D:
				var l: Vector3 = ((s["transform"] as Transform3D).affine_inverse() * p).abs()
				var h: Vector3 = (s["shape"] as BoxShape3D).size * 0.5
				if l.x < h.x and l.y < h.y and l.z < h.z:
					return true
		return false
	for p: Vector3 in [Vector3(0, 1.5, 0), Vector3(0, 20, 0), Vector3(0, 1.5, 8.0)]:
		assert_true(stops.call(solid, p), "no door: %s is stone" % str(p))
		assert_false(stops.call(hollow, p), "a door: %s is air" % str(p))
	assert_true(stops.call(hollow, Vector3(4.0, 1.5, 7.5)) and stops.call(hollow, Vector3(0.0, 1.5, -7.5)) and stops.call(hollow, Vector3(0.0, 33.8, 0.0)), "its walls and its roof are there")


## A box that hides what a hole beside it shows would make things vanish: no occluder may cross a place a person can
## stand in or look through.
func test_nothing_with_a_hole_in_it_hides_what_is_behind() -> void:
	var layout: Dictionary = StructureBuilder.load_layout(ROOMS)
	var hides: int = 0
	for e: Dictionary in layout["pieces"]:
		if bool(e.get("hides", false)):
			hides += 1
			assert_true(str(e["kind"]) in ["wall", "floor_slab"] and not (e["params"] as Dictionary).has("opening") and not e.has("tilt"), "%s is whole" % e["name"])
	assert_true(hides >= 20, "the rooms are closed on every side (%d)" % hides)
	var made: ArrayOccluder3D = (load("res://scripts/systems/structures/occluders.gd") as GDScript).call(&"of", layout)
	assert_eq(made.get_vertices().size(), hides * 8, "a box for each")
	assert_eq(made.get_indices().size(), hides * 36, "of twelve triangles")
	var box := AABB(made.get_vertices()[0], Vector3.ZERO)
	for v: Vector3 in made.get_vertices():
		box = box.expand(v)
	assert_true(absf(box.size.x - 13.8) < 0.3 and absf(box.size.z - 13.8) < 0.3 and absf(box.end.y - 33.6) < 0.2, "as large as the keep's inside (%s)" % str(box.size))
	assert_true(bool(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false)), "and the renderer asks")
