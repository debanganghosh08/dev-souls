extends "res://tests/test_case.gd"
## The furnished houses (tools/furnish_houses.py): every thing in them is drawn, light enough, stands inside its
## walls, and leaves room to come in, walk about and climb to the loft.

const Reach := preload("res://tests/support_reach.gd")
const FOLDER := "res://data/structures/"
const FLOOR := 0.12
## Layout -> [half width, half depth inside the walls, spots a body must still reach, height of an upper floor or 0].
const HOUSES: Dictionary = {
	"houses/cottage_intact": [2.5, 3.0, 14, 2.1],
	"houses/cottage_intact_blocks": [2.5, 3.0, 14, 2.1],
	"houses/shack_intact": [1.5, 2.0, 5, 0.0],
	"houses/shack_intact_plaster": [1.5, 2.0, 5, 0.0],
	"houses/barn_intact": [4.0, 6.0, 60, 2.7],
	"village/townhouse": [2.8, 3.8, 24, 2.92],
	"village/mill": [2.8, 2.8, 14, 0.0],
	"village/chapel": [4.2, 7.2, 40, 0.0],
	"towers/watchtower": [2.9, 2.9, 12, 3.4],
	"keel/keel_lamp_tower": [2.9, 2.9, 12, 3.4],
	"keel/keel_hold": [2.3, 3.3, 14, 0.0],
	"keel/keel_chapel": [2.5, 3.7, 14, 0.0],
}


func _triangles(mesh: ArrayMesh) -> int:
	var n: int = 0
	for s: int in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func test_everything_in_a_house_is_drawn_and_stays_inside() -> void:
	for house: String in HOUSES:
		var spec: Array = HOUSES[house]
		var total: int = 0
		var seen: int = 0
		for e: Dictionary in StructureBuilder.load_layout(FOLDER + house + ".json").get("pieces", []):
			var name: String = str(e["name"])
			if not name.begins_with("home_"):
				continue
			seen += 1
			var piece: Dictionary = StructureBuilder.make_piece(str(e["kind"]), e.get("params", {}), name)
			assert_false(piece.is_empty(), "%s: the kit knows '%s'" % [name, e["kind"]])
			if piece.is_empty():
				continue
			var drawn: ArrayMesh = piece.get("drawn", null) as ArrayMesh
			if drawn == null:
				drawn = StructureBuilder.Dress.mesh_of(piece)
			assert_true(drawn != null and drawn.get_surface_count() > 0, "%s/%s draws something" % [house, name])
			for s: int in drawn.get_surface_count():
				assert_not_null(drawn.surface_get_material(s), "%s/%s surface %d has a material" % [house, name, s])
			var places: Array = StructureBuilder.placements_of(e)
			total += _triangles(drawn) * places.size()
			for t: Transform3D in places:
				var box: AABB = t * drawn.get_aabb()
				assert_true(maxf(absf(box.position.x), absf(box.end.x)) <= float(spec[0]) + 0.12
						and maxf(absf(box.position.z), absf(box.end.z)) <= float(spec[1]) + 0.12, "%s/%s stays inside (%s)" % [house, name, box])
				assert_true(box.position.y > FLOOR - (0.32 if e["kind"] == "haystack" else 0.06), "%s/%s is not sunk in the floor (%.2f)" % [house, name, box.position.y])
		assert_true(seen >= 6, "%s is furnished (%d)" % [house, seen])
		assert_true(total < 90000, "%s: %d triangles of furniture" % [house, total])
		print("HOMES %s pieces=%d tris=%d" % [house, seen, total])


func test_there_is_still_room_to_walk_and_to_climb() -> void:
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	var done: Dictionary = {}
	for site: Dictionary in SiteRegistry.load_area("vale"):
		var house: String = str(site.get("layout", "")).trim_prefix(FOLDER).trim_suffix(".json")
		if not HOUSES.has(house) or done.has(house):
			continue
		done[house] = true
		var spec: Array = HOUSES[house]
		var reach: RefCounted = Reach.new()
		reach.survey(site, hf)
		var inside: int = 0
		var above: int = 0
		for key: Vector3i in reach.reached:
			var at: Vector3 = reach.reached[key]["at"]
			if absf(at.x) > float(spec[0]) or absf(at.z) > float(spec[1]):
				continue
			if absf(at.y - FLOOR) < 0.12:
				inside += 1
			elif float(spec[3]) > 0.0 and absf(at.y - float(spec[3])) < 0.12:
				above += 1
		print("HOMES %s inside=%d above=%d" % [house, inside, above])
		assert_true(inside >= int(spec[2]), "%s can be walked about in (%d spots)" % [house, inside])
		if float(spec[3]) > 0.0:
			assert_true(above >= 3, "%s: its upper floor can be climbed to (%d spots)" % [house, above])
	assert_eq(done.size(), HOUSES.size(), "every kind of house stands somewhere")


## Loot, talkers and lore stones were laid out in empty rooms: none of them may end up inside a table.
func test_nothing_lies_inside_the_furniture() -> void:
	var things: Array[Dictionary] = []
	var sites: Dictionary = {}
	for site: Dictionary in SiteRegistry.load_area("vale"):
		sites[site["id"]] = site
		for prop: Dictionary in site.get("props", []):
			things.append({"site": site["id"], "at": prop["at"], "id": str((prop.get("set", {}) as Dictionary).get("id", prop["scene"]))})
	for entry: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string("res://data/pickups/vale.json")) as Dictionary)["pickups"]:
		if entry.has("site") and (entry["at"] as Array).size() == 3:
			things.append(entry)
	var bodies: Dictionary = {}
	var checked: int = 0
	for thing: Dictionary in things:
		var house: String = str((sites.get(str(thing["site"]), {}) as Dictionary).get("layout", "")).trim_prefix(FOLDER).trim_suffix(".json")
		if not HOUSES.has(house):
			continue
		if not bodies.has(house):
			bodies[house] = _bodies(house)
		checked += 1
		var at := Vector3(float(thing["at"][0]), float(thing["at"][1]), float(thing["at"][2]))
		var small := AABB(at + Vector3(-0.12, 0.05, -0.12), Vector3(0.24, 0.12, 0.24))
		for name: String in bodies[house]:
			for box: AABB in bodies[house][name]:
				assert_false(box.intersects(small), "%s: %s lies inside %s" % [thing["site"], thing["id"], name])
	assert_true(checked >= 25, "there is something to look at in the houses (%d)" % checked)


## A gable closes the triangle at the end of a ridge: a roof turned a quarter leaves the room open to the sky at
## its eaves, which seven buildings did until somebody stood inside one and looked up.
func test_every_roof_runs_from_gable_to_gable() -> void:
	var met: int = 0
	for path: String in _layouts(FOLDER.trim_suffix("/")):
		var pieces: Array = StructureBuilder.load_layout(path).get("pieces", [])
		for roof: Dictionary in pieces:
			if roof["kind"] != "pitched_roof" and roof["kind"] != "collapsed_roof":
				continue
			for r: Transform3D in StructureBuilder.placements_of(roof):
				for gable: Dictionary in pieces:
					if gable["kind"] != "gable":
						continue
					for g: Transform3D in StructureBuilder.placements_of(gable):
						var to: Vector3 = g.origin - r.origin
						if absf(to.y) > 0.4 or to.length() > float(roof["params"]["w"]) * 0.5 + 1.2:
							continue
						met += 1
						assert_true(absf(r.basis.x.dot(g.basis.x)) < 0.1, "%s: '%s' runs along its gable '%s' instead of up to it" % [path, roof["name"], gable["name"]])
	assert_true(met >= 20, "roofs with gables were found (%d)" % met)


## Grass and scatter only make way for a floor they can tell from the ground (footprint.gd).
func test_no_floor_lies_so_low_that_grass_grows_through_it() -> void:
	for path: String in _layouts(FOLDER.trim_suffix("/")):
		if "castle" in path: # their yards and halls are cleared by keep_out rects and terrain holes
			continue
		for floor: Dictionary in StructureBuilder.load_layout(path).get("pieces", []):
			if floor["kind"] != "floor_slab" or not str(floor["name"]).contains("floor"):
				continue
			for t: Transform3D in StructureBuilder.placements_of(floor):
				var top: float = t.origin.y + float(floor["params"].get("t", 0.2))
				assert_false(absf(top) < 0.2 and t.origin.y < Footprint.GROUND_Y_MIN, "%s: '%s' lies flush with the ground" % [path, floor["name"]])


func _layouts(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for sub: String in DirAccess.get_directories_at(folder):
		out.append_array(_layouts(folder + "/" + sub))
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".json") and file != "materials.json":
			out.append(folder + "/" + file)
	return out


func _bodies(house: String) -> Dictionary:
	var out: Dictionary = {}
	for e: Dictionary in StructureBuilder.load_layout(FOLDER + house + ".json").get("pieces", []):
		if not (str(e["name"]).begins_with("home_") or e["name"] == "hearth_fire"):
			continue
		var boxes: Array[AABB] = []
		for t: Transform3D in StructureBuilder.placements_of(e):
			for raw: Dictionary in StructureBuilder.make_piece(str(e["kind"]), e.get("params", {}), str(e["name"])).get("shapes", []):
				var box: AABB = (raw["shape"] as Shape3D).get_debug_mesh().get_aabb()
				boxes.append(t * (raw["transform"] as Transform3D) * box)
		out[e["name"]] = boxes
	return out
