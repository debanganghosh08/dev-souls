extends "res://tests/test_case.gd"
## C-BODY, the crowd: everybody in data/npcs.json, data/villagers.json and the human kinds of data/enemies.json wears
## clothes that exist, in sheets that exist, stays within the budget of a village street, and nobody goes bare.
## assets/ is git-ignored: without the built glbs (tools/build_folk.py) only the data is checked.

const MODELS := "res://assets/models/"
const BODIES := "res://tools/humans/folk.json"
const MANIFEST := "res://tools/assets-manifest.json"
const HUMAN_KINDS: Array[String] = ["castle_guard", "ruined_soldier", "hunter", "archer", "drowned", "boss_keel"]
const TOPS: Array[String] = ["Coat", "Tunic", "Gown", "Habit", "Rags", "Mail", "Jersey", "Smock"]
const SLEEVELESS: Array[String] = ["Coat", "Tunic", "Gown"]
const LONG: Array[String] = ["Gown", "Habit", "Skirt"]
const MOST_TRIANGLES := 14500
const PLATE: Array[String] = ["Harness", "Halfplate"]
const MOST_DRAWS := 14

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _looks() -> Dictionary:
	var out: Dictionary = {}
	for path: String in ["res://data/npcs.json", "res://data/villagers.json"]:
		var people: Dictionary = _read(path)["people"]
		for who: String in people:
			out[who] = people[who]["look"]
	for kind: String in HUMAN_KINDS:
		out[kind] = EnemyTable.kind(kind)["look"]
	return out


func test_nobody_goes_bare() -> void:
	var looks: Dictionary = _looks()
	for who: String in looks:
		assert_true(FolkLook.is_folk(str(looks[who]["model"])), "%s is one of the built people" % who)
		var worn: Dictionary = looks[who].get("parts", {})
		var tops: Array = TOPS.filter(func(n: String) -> bool: return worn.has(n))
		assert_true(tops.size() > 0, "%s has something on" % who)
		if SLEEVELESS.any(func(n: String) -> bool: return worn.has(n)):
			assert_true(worn.has("Shirt") or worn.has("Mail"), "%s has sleeves under the sleeveless coat" % who)
		assert_true(worn.has("Boots"), "%s is shod" % who)
		assert_true(worn.has("Trousers") or LONG.any(func(n: String) -> bool: return worn.has(n)), "%s has the legs covered" % who)


func test_every_body_and_sheet_is_credited_and_free() -> void:
	var rows: Dictionary = {}
	for row: Dictionary in _read(MANIFEST)["files"]:
		rows["res://" + str(row["dest"])] = row
	for body: String in _read(BODIES)["bodies"]:
		assert_true(rows.has(MODELS + "characters/%s.glb" % body), "%s is in the asset manifest" % body)
	for sheet: String in FolkLook.sheets():
		for map: String in ["albedo", "normal", "orm"]:
			var path: String = str(FolkLook.sheets()[sheet].get(map, ""))
			if path.begins_with("res://assets/textures/people/"):
				assert_true(rows.has(path) and str(rows[path]["licence"]).begins_with("CC0"), "%s is in the asset manifest and CC0" % path)


func test_everybody_stands_up_in_clothes_that_exist() -> void:
	var looks: Dictionary = _looks()
	for who: String in looks:
		var look: Dictionary = looks[who]
		var path: String = MODELS + str(look["model"])
		if not ResourceLoader.exists(path):
			continue
		var raw: Node = (load(path) as PackedScene).instantiate()
		_nodes.append(raw)
		assert_true(FolkLook.sheets().has("Skin_" + str(look["skin"])), "%s has a skin" % who)
		for piece: String in look["parts"]:
			assert_not_null(raw.find_child(piece, true, false), "%s's %s is in the chest" % [who, piece])
			var said: Variant = look["parts"][piece]
			if said is Dictionary and said.has("sheet"):
				assert_true(FolkLook.sheets().has(said["sheet"]), "%s's %s is of a known cloth" % [who, piece])
		var made: Node3D = CastLook.build(look, "test_" + who, EnemyTable.gear())
		_nodes.append(made)
		var parts: Array[GeometryInstance3D] = []
		CastLook.parts_of(made, parts)
		assert_true(parts.size() <= MOST_DRAWS, "%s is at most %d draws (%d)" % [who, MOST_DRAWS, parts.size()])
		# what they hold is not the tailor's: only the pieces out of the wardrobe are counted, plate a little dearer
		var triangles: int = 0
		for part: GeometryInstance3D in parts:
			if raw.find_child(part.name, true, false) == null:
				continue
			var mesh: ArrayMesh = (part as MeshInstance3D).mesh as ArrayMesh
			for s: int in mesh.get_surface_count():
				triangles += mesh.surface_get_array_index_len(s) / 3
		var most: int = MOST_TRIANGLES + (3000 if PLATE.any(func(n: String) -> bool: return look["parts"].has(n)) else 0)
		assert_true(triangles > 4000 and triangles <= most, "%s is at most %d triangles (%d)" % [who, most, triangles])


func test_a_colour_in_the_data_is_the_colour_of_the_cloth() -> void:
	var sheet: Dictionary = FolkLook.sheets().get("Robe", {})
	if sheet.is_empty() or not ResourceLoader.exists(str(sheet["albedo"])):
		return
	var tint: Color = (FolkLook.paint("Robe", {}, {"tint": "#5a5040"}).get_shader_parameter(&"tint") as Color).srgb_to_linear()
	var want: Color = Color("#5a5040").srgb_to_linear()
	assert_true(absf(tint.r * float(sheet["mean"][0]) - want.r) < 0.004, "red")
	assert_true(absf(tint.b * float(sheet["mean"][2]) - want.b) < 0.004, "blue")


func test_every_villager_line_has_a_face() -> void:
	var book: Dictionary = _read(VillagerLook.BOOK)
	for stranger: String in book["anyone"]:
		assert_true(book["people"].has(stranger), "%s is somebody" % stranger)
	for file: String in DirAccess.get_files_at("res://data/sites"):
		var raw: String = FileAccess.get_file_as_string("res://data/sites/" + file)
		if not raw.contains("creatures/villager.tscn"):
			continue
		var found := RegEx.create_from_string("lore_key\"\\s*:\\s*\"([^\"]+)\"")
		for hit: RegExMatch in found.search_all(raw):
			if hit.get_string(1).begins_with("villager_") or hit.get_string(1).begins_with("thorn_"):
				assert_true(book["people"].has(hit.get_string(1)), "%s of %s has a look" % [hit.get_string(1), file])
	assert_false(VillagerLook.entry_for(book, "nobody_we_know", Vector3(3, 0, 8)).is_empty(), "a stranger looks like somebody")


func test_the_human_kinds_know_their_moves() -> void:
	for kind: String in HUMAN_KINDS:
		var path: String = str(EnemyTable.kind(kind)["look"]["model"])
		if not ResourceLoader.exists(MODELS + path):
			continue
		var made: Node3D = CastLook.build(EnemyTable.kind(kind)["look"], "test_" + kind, EnemyTable.gear())
		_nodes.append(made)
		var anim: CastAnim = CastAnim.of(made, path)
		assert_not_null(anim, "%s moves" % kind)
		for move: EnemyMove in EnemyTable.moves(kind):
			assert_true(anim.has_clip(move.clip), "%s knows %s" % [kind, move.clip])


## Part 3: the bare bones. One figure of each dress is built, so nothing named in the data may be missing.
const BONE_KINDS := {"skeleton": 12000, "boss_unlaid": 20000}
const RIGID: Array[String] = ["Skull", "Cage", "Limbs"]


func _dressed(kind: String) -> Array[Node3D]:
	var look: Dictionary = EnemyTable.kind(kind)["look"]
	var out: Array[Node3D] = []
	if not ResourceLoader.exists(MODELS + str(look["model"])):
		return out
	for way: int in maxi((look.get("ways", []) as Array).size(), 1):
		out.append(CastLook.build(look, "bones_" + kind, EnemyTable.gear()))
		_nodes.append(out[-1])
	return out


func test_the_bones_are_dressed_in_turn_and_within_their_budget() -> void:
	for kind: String in BONE_KINDS:
		var look: Dictionary = EnemyTable.kind(kind)["look"]
		assert_true(FolkLook.is_folk(str(look["model"])), "%s is one of the built people" % kind)
		var made: Array[Node3D] = _dressed(kind)
		if made.is_empty():
			continue
		var raw: Node = (load(MODELS + str(look["model"])) as PackedScene).instantiate()
		_nodes.append(raw)
		var seen: Dictionary = {}
		for k: int in made.size():
			var way: Dictionary = look.duplicate()
			way.merge((look.get("ways", [{}]) as Array)[k], true)
			for piece: String in way["parts"]:
				assert_not_null(raw.find_child(piece, true, false), "%s's %s is in the chest" % [kind, piece])
				assert_not_null(made[k].find_child(piece, true, false), "%s %d wears its %s" % [kind, k, piece])
			for piece: String in ["Skull", "Spine", "Limbs", "Sinew"]:
				assert_not_null(made[k].find_child(piece, true, false), "%s %d has its %s" % [kind, k, piece])
			var triangles: int = 0
			for node: Node in made[k].find_children("*", "MeshInstance3D", true, false):
				if raw.find_child(node.name, true, false) != null:
					var mesh: ArrayMesh = (node as MeshInstance3D).mesh as ArrayMesh
					for s: int in mesh.get_surface_count():
						triangles += mesh.surface_get_array_index_len(s) / 3
			assert_true(triangles > 6000 and triangles <= BONE_KINDS[kind], "%s %d is at most %d triangles (%d)" % [kind, k, BONE_KINDS[kind], triangles])
			seen[JSON.stringify(way["parts"])] = true
		assert_eq(seen.size(), made.size(), "%s: every way is a different dress" % kind)


func test_every_bone_is_stiff_and_hangs_on_one_joint() -> void:
	for kind: String in BONE_KINDS:
		for figure: Node3D in _dressed(kind).slice(0, 1):
			for piece: String in RIGID:
				var mesh: ArrayMesh = (figure.find_child(piece, true, false) as MeshInstance3D).mesh as ArrayMesh
				var weights: PackedFloat32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
				var per: int = weights.size() / (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				var bent: int = 0
				for v: int in weights.size() / per:
					var most: float = 0.0
					for k: int in per:
						most = maxf(most, weights[v * per + k])
					bent += 1 if most < 0.99 else 0
				assert_eq(bent, 0, "%s: nothing of the %s bends" % [kind, piece])


func test_the_bones_know_their_moves_and_close_their_fist() -> void:
	for kind: String in BONE_KINDS:
		var path: String = str(EnemyTable.kind(kind)["look"]["model"])
		for figure: Node3D in _dressed(kind).slice(0, 1):
			var anim: CastAnim = CastAnim.of(figure, path)
			assert_not_null(anim, "%s moves" % kind)
			for move: EnemyMove in EnemyTable.moves(kind):
				assert_true(anim.has_clip(move.clip), "%s knows %s" % [kind, move.clip])
			for role: String in EnemyTable.kind(kind)["clips"]:
				var clip: String = str(EnemyTable.kind(kind)["clips"][role])
				assert_true(clip == "" or anim.has_clip(clip), "%s knows %s" % [kind, clip])
			var fists: Array[Node] = figure.find_children("*", "HandHold", true, false)
			assert_eq(fists.size(), 1, "%s has a hand to close" % kind)
			assert_true(fists.size() == 1 and (fists[0] as HandHold).holding, "%s holds what it swings" % kind)


func test_nobody_wears_another_ones_face() -> void:
	var shape := preload("res://scripts/systems/face_shape.gd")
	var seen: Dictionary = {}
	var looks: Dictionary = _looks()
	for who: String in looks:
		var face: Dictionary = shape.of(str(looks[who]["model"]), who)
		assert_false(face.is_empty(), "%s has a face of the eight measured heads" % who)
		seen[str(face)] = who
		assert_eq(face, shape.of(str(looks[who]["model"]), who), "%s is known again tomorrow" % who)
		assert_true(shape.tone(who) >= 0.85 and shape.tone(who) <= 1.13, "%s is neither chalk nor soot" % who)
	assert_eq(seen.size(), looks.size(), "as many faces as people")
	assert_ne(shape.of("characters/folk_man.glb", "castle_guard", 0), shape.of("characters/folk_man.glb", "castle_guard", 1), "two guards are two men")
	assert_true(shape.of("animals/wolf.glb", "wolf").is_empty(), "a wolf keeps its own")
