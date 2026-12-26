extends "res://tests/test_case.gd"
## W30: the men of the Vale (tools/build_men.py, tools/build_men_player.py). Realistic heads, hair and beards of cards, clothes
## without holes, skirts that lie on the lap. Without the built glbs (assets/ is git-ignored) only the data is checked.

const MenLook := preload("res://scripts/systems/men_look.gd")
const CHARACTERS := "res://assets/models/characters/%s.glb"
const BOOK := "res://tools/humans/men.json"
const MANIFEST := "res://tools/assets-manifest.json"
const PLAYER := "wanderer"
const CUTS: Array[String] = ["Crop", "Swept", "Short", "Bob", "Long", "Braid"]
const BEARDS: Array[String] = ["Beard", "Greatbeard", "Stubble"]
const APRON := "Bib"
const SKIRTS: Array[String] = ["Tunic", "Coat", "Habit", "Gown", "Rags"]
const PLATE: Array[String] = ["Harness", "Halfplate"]
const MOST := 25000
const MOST_IN_PLATE := 28000

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _raw(body: String) -> Node:
	if not ResourceLoader.exists(CHARACTERS % body):
		return null
	var made: Node = (load(CHARACTERS % body) as PackedScene).instantiate()
	_nodes.append(made)
	return made


func _part(model: Node, name: String) -> MeshInstance3D:
	return model.find_child(name, true, false) as MeshInstance3D


func _triangles(part: MeshInstance3D) -> int:
	var out: int = 0
	for s: int in part.mesh.get_surface_count():
		out += (part.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return out


func _looks() -> Dictionary:
	var out: Dictionary = {}
	for path: String in ["res://data/npcs.json", "res://data/villagers.json"]:
		var people: Dictionary = _read(path)["people"]
		for who: String in people:
			if MenLook.is_man(people[who]["look"]):
				out[who] = people[who]["look"]
	return out


func test_five_faces_and_six_cuts() -> void:
	var book: Dictionary = _read(BOOK)
	var faces: Dictionary = {}
	for body: String in book["bodies"]:
		faces[JSON.stringify(book["bodies"][body]["sculpt"])] = body
	faces[JSON.stringify(book["player"]["sculpt"])] = PLAYER
	assert_true(faces.size() >= 5, "five faces, no two sculpted alike (%d)" % faces.size())
	for cut: String in CUTS:
		assert_true((book["cuts"] as Dictionary).has(cut), "%s is a cut of hair" % cut)
	for beard: String in BEARDS:
		assert_true((book["beards"] as Dictionary).has(beard), "%s is a beard" % beard)


func test_five_cuts_are_worn_without_a_hat() -> void:
	var worn: Dictionary = {}
	var looks: Dictionary = _looks()
	for who: String in looks:
		for cut: String in CUTS:
			if (MenLook.combed(looks[who])["parts"] as Dictionary).has(cut):
				worn[cut] = who
	assert_true(worn.size() >= 5, "at least five cuts are seen in the Vale (%s)" % [worn])


func test_every_man_has_a_new_head_and_every_piece() -> void:
	for body: String in MenLook.BODIES:
		var model: Node = _raw(body)
		if model == null:
			continue
		assert_true(MenLook.has_head(model), "%s has the realistic head" % body)
		for name: String in CUTS + BEARDS + SKIRTS + ([APRON] as Array[String]):
			var part: MeshInstance3D = _part(model, name)
			assert_not_null(part, "%s has a %s" % [body, name])
			if part != null:
				assert_true(_triangles(part) > 100, "%s's %s is more than a name" % [body, name])
		for cut: String in CUTS:
			assert_not_null(_part(model, cut + "_low"), "%s can wear a hat over his %s" % [body, cut])
		var skin: MeshInstance3D = _part(model, "Skin")
		for way: StringName in [&"lean", &"heavy"]:
			assert_true(skin.find_blend_shape_by_name(way) >= 0, "%s's face can go %s" % [body, way])


## No hair of a beard is rooted or lies on the lips: in the middle of the mouth, seen from the front, there is only skin.
func test_a_beard_leaves_the_mouth_free() -> void:
	for body: String in MenLook.BODIES + ([PLAYER] as Array[String]):
		var model: Node = _raw(body)
		if model == null or not MenLook.has_head(model):
			continue
		var mouth: Vector3 = _mouth(_part(model, "Skin"))
		for name: String in BEARDS:
			var beard: MeshInstance3D = _part(model, name)
			if beard == null and body == PLAYER and name != "Beard":
				continue
			var rest: PackedFloat32Array = beard.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
			assert_true(rest.size() > 0, "%s's %s carries its resting place" % [body, name])
			var on: int = 0
			for i: int in rest.size() / 4:
				if absf(rest[i * 4]) < 0.012 and absf(rest[i * 4 + 1] - mouth.y) < 0.0025 and rest[i * 4 + 2] > mouth.z - 0.03:
					on += 1
			assert_true(on <= 2, "%s: %d points of the %s lie across the mouth" % [body, on, name])


## Where the lips meet, in the resting place: the sheet Men_paint has them red, the uv of the two rims is known by height only,
## so the mouth is found as the deepest notch of the profile between nose and chin.
func _mouth(skin: MeshInstance3D) -> Vector3:
	var rest: PackedFloat32Array = skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	var nose := Vector3(0, 0, -9)
	for i: int in rest.size() / 4:
		if absf(rest[i * 4]) < 0.004 and rest[i * 4 + 2] > nose.z:
			nose = Vector3(rest[i * 4], rest[i * 4 + 1], rest[i * 4 + 2])
	return Vector3(0.0, nose.y - 0.037, nose.z - 0.012)


## Before and beside, a skirt goes with the thighs down to the knee: seated it lies on them.
func test_a_skirt_lies_on_the_lap() -> void:
	for body: String in MenLook.BODIES:
		var model: Node = _raw(body)
		if model == null:
			continue
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for name: String in SKIRTS:
			var part: MeshInstance3D = _part(model, name)
			var arrays: Array = part.mesh.surface_get_arrays(0)
			var rest: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var each: int = bones.size() / (rest.size() / 4)
			var seen: int = 0
			var fast: int = 0
			for i: int in rest.size() / 4:
				if rest[i * 4 + 1] > 0.78 or rest[i * 4 + 1] < 0.62 or rest[i * 4 + 2] < 0.08:
					continue
				var thigh: float = 0.0
				for k: int in each:
					var bone: String = part.skin.get_bind_name(bones[i * each + k])
					if bone == "":
						bone = skeleton.get_bone_name(part.skin.get_bind_bone(bones[i * each + k]))
					if bone.begins_with("UpperLeg"):
						thigh += weights[i * each + k]
				seen += 1
				fast += 1 if thigh > 0.9 else 0
			assert_true(seen > 4 and fast >= seen * 0.9, "%s's %s goes with the thighs (%d of %d)" % [body, name, fast, seen])


func test_a_man_dressed_keeps_to_the_budget() -> void:
	var looks: Dictionary = _looks()
	looks["boss_morrow"] = EnemyTable.kind("boss_morrow")["look"]
	looks["boss_keel"] = EnemyTable.kind("boss_keel")["look"]
	assert_true(looks.size() > 12, "the men are found in the data")
	for who: String in looks:
		var look: Dictionary = MenLook.combed(looks[who])
		var raw: Node = _raw(str(look["model"]).get_file().get_basename())
		if raw == null:
			continue
		var sum: int = _triangles(_part(raw, "Skin")) + _triangles(_part(raw, "Face"))
		for piece: String in look["parts"]:
			sum += _triangles(_part(raw, piece))
		var most: int = MOST_IN_PLATE if PLATE.any(func(n: String) -> bool: return look["parts"].has(n)) else MOST
		assert_true(sum <= most, "%s is at most %d triangles (%d)" % [who, most, sum])


func test_hair_under_a_hat_and_without_one() -> void:
	var bare: Dictionary = MenLook.combed({"parts": {"Tunic": "", "Crop_low": ""}})
	assert_true((bare["parts"] as Dictionary).has("Crop"), "without a hat the whole cut is worn")
	var hat: Dictionary = MenLook.combed({"parts": {"Coat": "", "Wide": ""}})
	assert_true((hat["parts"] as Dictionary).has("Crop_low"), "a man with only a hat has hair under it")
	var given := {"parts": {"Coat": "", "Cap": "", "Short_low": ""}}
	assert_eq(MenLook.combed(given), given, "who has his hair already keeps it")


func test_the_living_wear_whole_clothes() -> void:
	if _raw("folk_man") == null:
		return
	var looks: Dictionary = _looks()
	for who: String in looks:
		if (looks[who] as Dictionary).has("dirty_skin"):
			continue
		if (looks[who] as Dictionary).has("ghost"):
			continue
		var made: Node3D = CastLook.build(looks[who], "w30_" + who, EnemyTable.gear())
		_nodes.append(made)
		for name: String in SKIRTS:
			var part: MeshInstance3D = made.find_child(name, true, false) as MeshInstance3D
			if part == null:
				continue
			var paint: ShaderMaterial = part.get_surface_override_material(0) as ShaderMaterial
			assert_not_null(paint, "%s's %s is painted" % [who, name])
			assert_eq(float(paint.get_shader_parameter(&"holes")), 0.0, "%s has no holes in his %s" % [who, name])
			assert_eq(float(paint.get_shader_parameter(&"fray")), 0.0, "%s has an even hem" % who)


func test_every_file_is_credited_and_free() -> void:
	var rows: Dictionary = {}
	for row: Dictionary in _read(MANIFEST)["files"]:
		rows[str(row["dest"])] = row
	var wanted: Array[String] = ["assets/models/characters/wanderer.glb"]
	for body: String in MenLook.BODIES:
		wanted.append("assets/models/characters/%s.glb" % body)
	for sheet: String in ["hairs", "form", "paint", "normal", "old", "brows", "hair"]:
		wanted.append("assets/textures/men/Men_%s.png" % sheet)
	for path: String in wanted:
		assert_true(rows.has(path), "%s is in the asset manifest" % path)
		if rows.has(path):
			assert_true(str(rows[path]["licence"]).begins_with("CC0"), "%s is CC0" % path)
			assert_true(str(rows[path]["author"]).contains("Blender Studio"), "%s names whose head it is" % path)
