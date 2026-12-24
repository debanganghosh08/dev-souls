extends "res://tests/test_case.gd"
## The wind-bent trees round the fort on the Keel's crown: some, and none in anyone's way.


func test_trees_ring_the_fort_and_leave_the_ways_open() -> void:
	var sites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sites/vale_keel_crown.json"))
	var stand: Node3D = null
	for site: Dictionary in sites["sites"]:
		if site["id"] == "keel_fort_lamp_tower":
			for prop: Dictionary in site.get("props", []):
				stand = Settlements.spawn_prop(prop) as Node3D
	assert_not_null(stand, "the crown carries a stand")
	stand.call(&"build")
	var trees: PackedVector3Array = stand.call(&"positions")
	assert_true(trees.size() >= 8 and trees.size() <= 40, "a few, not a wood (%d)" % trees.size())
	assert_eq(int(stand.call(&"stats")["colliders"]), trees.size(), "every trunk is solid")
	var head := Vector2(-396.16, 790.38)
	var gate := Vector2(-354.0, 822.0)
	for t: Vector3 in trees:
		var p := Vector2(t.x, t.z)
		assert_true(p.distance_to(Vector2(-328.0, 841.0)) >= 42.0, "outside the fort, where its keeper fights")
		assert_true(p.distance_to(Vector2(-352.0, 884.0)) >= 11.0, "clear of the waygate")
		assert_true(p.distance_to(Geometry2D.get_closest_point_to_segment(p, head, gate)) >= 7.0, "clear of the walk to the fort")
	stand.free()
