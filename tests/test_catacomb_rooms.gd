extends "res://tests/test_case.gd"
## What furnishes the catacomb's small rooms (data/structures/sallow/catacomb_rooms.json): it all builds, and none
## of it stands in the way of the walk or on top of somebody's post.

const ROOMS := "res://data/structures/sallow/catacomb_rooms.json"
const SHELL := "res://data/structures/sallow/catacomb.json"
const SPAWNS := "res://data/spawns/vale.json"
const ORIGIN := Vector2(506.0, 814.0)
const BODY := 0.45

var _boxes: Array[Dictionary] = []


func _load() -> void:
	if not _boxes.is_empty():
		return
	for e: Dictionary in StructureBuilder.load_layout(ROOMS).get("pieces", []):
		var piece: Dictionary = StructureBuilder.make_piece(str(e["kind"]), e.get("params", {}), str(e["name"]))
		assert_false(piece.is_empty(), "%s: the kit knows '%s'" % [e["name"], e["kind"]])
		var mesh: Mesh = piece.get("drawn", piece.get("mesh")) as Mesh
		assert_true(mesh != null and mesh.get_surface_count() > 0, "%s draws something" % e["name"])
		for t: Transform3D in StructureBuilder.placements_of(e):
			for raw: Variant in piece.get("shapes", []):
				var shape: Shape3D = (raw as Dictionary)["shape"]
				var at: Transform3D = t * ((raw as Dictionary)["transform"] as Transform3D)
				var size: Vector3 = Vector3.ZERO
				if shape is BoxShape3D:
					size = (shape as BoxShape3D).size
				elif shape is CylinderShape3D:
					var drum: CylinderShape3D = shape
					size = Vector3(drum.radius * 2.0, drum.height, drum.radius * 2.0)
				assert_true(size != Vector3.ZERO, "%s: a box or a drum is all these rooms need" % e["name"])
				if size != Vector3.ZERO:
					_boxes.append({"name": e["name"], "box": at * AABB(-size * 0.5, size)})


## The first thing with a body that a standing person at `p` (layout x, z) would touch.
func _struck(p: Vector2) -> String:
	var who := AABB(Vector3(p.x - BODY, -12.2, p.y - BODY), Vector3(BODY * 2.0, 1.7, BODY * 2.0))
	for row: Dictionary in _boxes:
		if (row["box"] as AABB).intersects(who):
			return str(row["name"])
	return ""


func test_everything_builds_and_the_way_through_is_open() -> void:
	_load()
	assert_true(_boxes.size() > 10, "piers and niches have bodies (%d)" % _boxes.size())
	var walk: Array = StructureBuilder.load_layout(SHELL)["walk"]
	var faults: Array[String] = []
	for i: int in walk.size() - 1:
		var a := Vector2(float(walk[i][0]), float(walk[i][1]))
		var b := Vector2(float(walk[i + 1][0]), float(walk[i + 1][1]))
		for k: int in ceili(a.distance_to(b) / 0.25) + 1:
			var hit: String = _struck(a.move_toward(b, float(k) * 0.25))
			if hit != "" and faults.size() < 4:
				faults.append("%s at %s" % [hit, a.move_toward(b, float(k) * 0.25)])
	assert_eq(faults, [] as Array[String], "nothing new stands on the way through")
	assert_ne(_struck(Vector2(-50.1, -5.25)), "", "negative control: a wall of niches does stop a body")


func test_nobody_wakes_up_inside_the_furniture() -> void:
	_load()
	var posts: int = 0
	for row: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string(SPAWNS)) as Dictionary)["enemies"]:
		if not str(row["id"]).begins_with("bones_"):
			continue
		posts += 1
		var post := Vector2(float(row["x"]), float(row["z"])) - ORIGIN
		for k: int in 8:
			assert_eq(_struck(post + Vector2.from_angle(TAU * float(k) / 8.0) * 0.5), "", "%s has room round its post" % row["id"])
	assert_true(posts >= 7, "the bones have their posts (%d)" % posts)


func test_a_heap_of_bones_is_cheap_enough_to_have_many_of() -> void:
	var mesh: ArrayMesh = preload("res://scripts/systems/structures/kit_remains.gd").heap_mesh(8, 0.4, "budget")
	var tris: int = mesh.surface_get_array_index_len(0) / 3
	assert_true(tris > 1500 and tris < 7000, "eight skulls and their bones are %d triangles" % tris)
