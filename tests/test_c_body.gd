extends "res://tests/test_case.gd"
## C-BODY: the player is a textured person on the old skeleton. What the rest of the game reaches for by name is
## still there, the clothes are painted, found armour and cloaks are worn, and the hand closes round a hilt.
## assets/ is git-ignored: without the built glb (tools/build_humans.py) only the recipe is checked.

const PLAYER := "res://scenes/player/player.tscn"
const FIGURE := "res://assets/models/characters/wanderer.glb"
const OLD := "res://assets/models/characters/wick.glb"
const RECIPES := "res://tools/humans/recipes.json"
const MANIFEST := "res://tools/assets-manifest.json"
const PREFIX := "CharacterArmature|"
const CLIPS: Array[String] = ["Idle", "Walk", "Run", "Roll", "Death", "HitRecieve", "Sword_Slash", "Punch_Right", "Kick_Right"]

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _figure(path: String = FIGURE) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var made: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	_nodes.append(made)
	return made


func _skeleton(model: Node) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _parts(model: Node, hidden: bool = false) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.skin != null and part.name.begins_with(HumanLook.FIT) == hidden:
			out.append(part)
	return out


func test_every_figure_built_here_is_credited_and_free() -> void:
	var people: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(RECIPES)) as Dictionary)["people"]
	assert_true(people.has("wanderer"), "the player's recipe is there")
	var rows: Array = (JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)) as Dictionary)["files"]
	for who: String in people:
		var mine: Array = rows.filter(func(row: Dictionary) -> bool: return row["dest"] == "assets/models/characters/%s.glb" % who)
		assert_eq(mine.size(), 1, "%s has one row in the asset manifest" % who)
		if mine.size() == 1:
			assert_true(str(mine[0]["licence"]).begins_with("CC0"), "%s is CC0" % who)
			assert_true(str(mine[0]["author"]).contains("Donitz") or who != "wanderer", "whoever sewed the robe is named")


func test_the_player_is_the_new_figure_and_within_its_budget() -> void:
	assert_true(FileAccess.get_file_as_string(PLAYER).contains("characters/wanderer.glb"), "the player scene uses the built figure")
	var model: Node3D = _figure()
	if model == null:
		return
	assert_true(HumanLook.is_human(model), "it is known for one of the textured people")
	var triangles: int = 0
	for part: MeshInstance3D in _parts(model):
		for s: int in part.mesh.get_surface_count():
			var arrays: Array = part.mesh.surface_get_arrays(s)
			triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			assert_not_null(arrays[Mesh.ARRAY_CUSTOM0], "%s knows its resting place" % part.name)
	assert_true(triangles >= 25000 and triangles <= 35000, "25 to 35 thousand triangles (%d)" % triangles)
	var toy: Node3D = _figure(OLD)
	if toy != null:
		assert_false(HumanLook.is_human(toy), "the old flat figure is not mistaken for one")


func test_the_skeleton_is_the_one_the_game_knows() -> void:
	var model: Node3D = _figure()
	var toy: Node3D = _figure(OLD)
	if model == null or toy == null:
		return
	var new: Skeleton3D = _skeleton(model)
	var old: Skeleton3D = _skeleton(toy)
	assert_eq(new.get_bone_count(), old.get_bone_count(), "as many bones")
	for i: int in old.get_bone_count():
		var name: String = old.get_bone_name(i)
		var at: int = new.find_bone(name)
		assert_true(at >= 0, "%s is there" % name)
		if at < 0:
			continue
		assert_eq(new.get_bone_name(new.get_bone_parent(at)) if new.get_bone_parent(at) >= 0 else "",
				old.get_bone_name(old.get_bone_parent(i)) if old.get_bone_parent(i) >= 0 else "", "%s hangs where it did" % name)
		if not name.contains("Leg"): # the legs are solved again for their own length
			assert_true(new.get_bone_rest(at).basis.get_rotation_quaternion().angle_to(old.get_bone_rest(i).basis.get_rotation_quaternion()) < 0.01,
					"%s rests turned as it did" % name)
	assert_not_null(new.get_node_or_null(^"Middle1_R/Sword"), "the sword is in the right hand")


func test_every_clip_the_player_uses_came_along_and_keeps_its_length() -> void:
	var model: Node3D = _figure()
	var toy: Node3D = _figure(OLD)
	if model == null or toy == null:
		return
	var new: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	var old: AnimationPlayer = toy.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in CLIPS:
		assert_true(new.has_animation(PREFIX + clip), "%s is there" % clip)
		if new.has_animation(PREFIX + clip):
			assert_true(absf(new.get_animation(PREFIX + clip).length - old.get_animation(PREFIX + clip).length) < 0.04, "%s lasts as long" % clip)


func test_dressing_paints_every_part_and_hides_the_spare_armour() -> void:
	var model: Node3D = _figure()
	if model == null:
		return
	HumanLook.dress(model, {"grime": 0.5}, "test")
	for part: MeshInstance3D in _parts(model):
		for s: int in part.mesh.get_surface_count():
			var name: String = part.mesh.surface_get_material(s).resource_name
			if HumanLook.PLAIN.has(name):
				continue
			var paint: ShaderMaterial = part.get_surface_override_material(s) as ShaderMaterial
			assert_not_null(paint, "%s is painted" % part.name)
			if paint != null:
				assert_not_null(paint.get_shader_parameter(&"albedo_map"), "%s has a picture on it" % part.name)
	var spare: Array[MeshInstance3D] = _parts(model, true)
	assert_true(spare.size() >= 6, "armour and a cloak travel with it (%d)" % spare.size())
	for part: MeshInstance3D in spare:
		assert_false(part.visible, "%s waits unseen" % part.name)


func test_every_found_armour_can_be_worn_and_a_made_up_piece_cannot() -> void:
	var model: Node3D = _figure()
	if model == null:
		return
	var kit: GDScript = load("res://scripts/systems/armour_kit.gd")
	var skeleton: Skeleton3D = _skeleton(model)
	HumanLook.dress(model, {}, "test")
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items_gear.json"))
	var worn: int = 0
	for id: String in items:
		if not items[id] is Dictionary or str(items[id].get("kind", "")) != "armour":
			continue
		var made: Array[MeshInstance3D] = kit.make(skeleton, str(items[id]["piece"]), items[id], null)
		assert_eq(made.size(), 1, "%s fits" % id)
		for node: MeshInstance3D in made:
			_nodes.append(node)
			assert_true(node.visible and node.skin != null, "%s shows and bends with the body" % id)
			assert_true(node.material_override is ShaderMaterial, "%s is painted" % id)
		worn += made.size()
	assert_true(worn >= 8, "all of them were tried (%d)" % worn)
	assert_eq(kit.make(skeleton, "tail", {}, null).size(), 0, "there is no armour for a tail")


func test_every_cloak_hangs_from_the_shoulders_and_comes_off() -> void:
	var model: Node3D = _figure()
	if model == null:
		return
	var skeleton: Skeleton3D = _skeleton(model)
	var wardrobe := Wardrobe.new()
	_nodes.append(wardrobe)
	model.add_child(wardrobe)
	wardrobe.skeleton_path = wardrobe.get_path_to(skeleton)
	var before: int = skeleton.get_child_count()
	for id: String in wardrobe.load_from():
		wardrobe._definitions = wardrobe.load_from()
		assert_true(wardrobe.wear(StringName(id)), "%s goes on" % id)
		var cloth: MeshInstance3D = wardrobe.worn_node() as MeshInstance3D
		assert_true(cloth != null and cloth.visible and cloth.skin != null, "%s moves with the body" % id)
		assert_eq(skeleton.get_child_count(), before + 1, "one at a time")
	assert_false(wardrobe.wear(&"no_such_thing"), "a thing that is no garment is not worn")
	assert_eq(skeleton.get_child_count(), before, "and nothing is left hanging")


func test_the_hand_closes_round_a_hilt_and_opens_again() -> void:
	var model: Node3D = _figure()
	if model == null:
		return
	var skeleton: Skeleton3D = _skeleton(model)
	var hold: HandHold = HandHold.on(skeleton.get_node(^"Middle1_R"))
	assert_not_null(hold, "this figure has fingers to close")
	if hold == null:
		return
	var finger: int = skeleton.find_bone("Middle3_R")
	finger = finger if finger >= 0 else skeleton.find_bone("Middle3.R")
	var open: Quaternion = skeleton.get_bone_rest(finger).basis.get_rotation_quaternion()
	var bent: Array[float] = []
	for holding: bool in [true, false]:
		hold.holding = holding
		for _i: int in 30:
			skeleton.set_bone_pose_rotation(finger, open)
			hold._process_modification_with_delta(0.05)
		bent.append(skeleton.get_bone_pose_rotation(finger).angle_to(hold._right[finger]))
	assert_true(bent[0] < 0.01, "holding, it is the fist of the sword clip (%.3f off)" % bent[0])
	assert_true(bent[1] > bent[0] + 0.02 or open.angle_to(hold._right[finger]) < 0.03, "empty, it hangs half open (%.3f)" % bent[1])
	var toy: Node3D = _figure(OLD)
	if toy != null:
		assert_null(HandHold.on(_skeleton(toy).get_node_or_null(^"Middle1_R")), "the old mitten is left alone")
