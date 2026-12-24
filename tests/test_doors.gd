extends "res://tests/test_case.gd"
## The doors tools/furnish_houses.py hangs in the doorways: each fills the hole it hangs in, stands open, and leaves
## the way in as wide as it was.

const FOLDER := "res://data/structures/"
const LAYOUTS: Array[String] = ["houses/cottage_intact", "houses/cottage_intact_blocks", "houses/shack_intact", "houses/shack_intact_plaster",
		"houses/barn_intact", "houses/watch_intact", "houses/cottage_ruined", "houses/shack_ruined", "houses/barn_ruined", "village/mill",
		"village/townhouse", "village/workshop_leanto", "towers/watchtower", "towers/lighthouse", "keel/keel_chapel", "hoar/monastery"]


func test_every_door_is_drawn_and_leaves_the_way_in_clear() -> void:
	var doors: int = 0
	for layout: String in LAYOUTS:
		var here: int = 0
		for e: Dictionary in StructureBuilder.load_layout(FOLDER + layout + ".json").get("pieces", []):
			if str(e["kind"]) != "door":
				continue
			here += 1
			var p: Dictionary = e["params"]
			var piece: Dictionary = StructureBuilder.make_piece("door", p, str(e["name"]))
			var drawn := piece["drawn"] as ArrayMesh
			assert_eq(drawn.get_surface_count(), 2, "%s: oak and iron" % layout)
			var w: float = float(p["w"])
			var h: float = float(p["h"])
			assert_true(drawn.get_aabb().size.y >= h - 0.1 and drawn.get_aabb().end.y < h + 0.25, "%s: the door is as high as its hole (%.2f of %.2f)" % [layout, drawn.get_aabb().size.y, h])
			var way := AABB(Vector3(-w * 0.5 + 0.08, 0.1, -1.0), Vector3(w - 0.16, h - 0.4, 3.0))
			var faces: PackedVector3Array = (piece["mesh"] as Mesh).get_faces()
			assert_true(faces.size() > 0, "%s: the leaf is solid" % layout)
			var inside: int = 0
			for v: Vector3 in faces:
				if way.has_point(v):
					inside += 1
			assert_eq(inside, 0, "%s: nothing of the leaf stands in the way in" % layout)
		assert_true(here >= 1, "%s has a door" % layout)
		doors += here
	assert_true(doors >= 20, "doors all over (%d)" % doors)
