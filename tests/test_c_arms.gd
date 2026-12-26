extends "res://tests/test_case.gd"
## C-ARMS: every weapon, shield and hand light is a textured model of its own (tools/build_arms.py) and only looks have
## changed: the hilt passes through the fist, blades run the way the hand wants them, plain shapes stand in when
## assets/ (git-ignored) has not been built, enemies carry the same models, and the whole armoury fits its budget.

const Arms := preload("res://scripts/systems/arms_look.gd")
const Models := preload("res://scripts/systems/item_models.gd")
const Shield := preload("res://scripts/systems/offhand_shield.gd")
const Torch := preload("res://scripts/systems/offhand_torch.gd")
const PLAYER := "res://scenes/player/player.tscn"
const MANIFEST := "res://tools/assets-manifest.json"
const GEAR := "res://data/items_gear.json"
const FEW := 700
const MANY := 5000
const MOST_BYTES := 40 * 1024 * 1024
## Built names the player never wields as items: what enemies, villagers and the left hand carry.
const CARRIED: Array[String] = ["staff", "bow", "arrow", "shield", "round_shield", "lantern", "hand_torch"]
const PLAIN: Array[String] = ["sword", "hammer", "spear"]

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _keep(node: Node) -> Node:
	_nodes.append(node)
	return node


func assert_near(a: float, b: float, msg: String) -> void:
	assert_true(absf(a - b) < 0.001, "%s (%.4f, not %.4f)" % [msg, a, b])


func _catalogue() -> Dictionary:
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GEAR))
	return book.get("items", book)


## Everything that has a model of its own: ids of items, and what others carry.
func _names() -> Array[String]:
	var out: Array[String] = PLAIN + CARRIED + (["throwing_knife"] as Array[String])
	var items: Dictionary = _catalogue()
	for id: String in items:
		if items[id] is Dictionary and str(items[id].get("slot", "")) in ["weapon", "shield"] and not Models.has_model(items[id].get("look", {})):
			out.append(id)
	return out


func _built() -> Array[String]:
	return _names().filter(func(name: String) -> bool: return Arms.has(StringName(name)))


func _corners(name: String) -> PackedVector3Array:
	var part: MeshInstance3D = _keep(Arms.part(StringName(name))) as MeshInstance3D
	return part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func test_every_arm_is_built_or_none_and_each_is_credited() -> void:
	var built: Array[String] = _built()
	if built.is_empty():
		return
	assert_eq(built.size(), _names().size(), "all of the armoury is built, not part of it: %s" % str(_names().filter(func(n: String) -> bool: return not built.has(n))))
	var rows: Array = (JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)) as Dictionary)["files"]
	for name: String in built:
		var mine: Array = rows.filter(func(row: Dictionary) -> bool: return row["dest"] == Arms.path_of(StringName(name)).trim_prefix("res://"))
		assert_eq(mine.size(), 1, "%s has one row in the asset manifest" % name)
		if mine.size() == 1:
			assert_true(str(mine[0]["licence"]).begins_with("CC0") and str(mine[0]["author"]).contains("ambientCG"), "%s is CC0 and names its scans" % name)


func test_each_is_one_textured_mesh_within_its_budget() -> void:
	for name: String in _built():
		var part: MeshInstance3D = _keep(Arms.part(StringName(name))) as MeshInstance3D
		assert_eq(part.mesh.get_surface_count(), 1, "%s is one draw" % name)
		var arrays: Array = part.mesh.surface_get_arrays(0)
		var triangles: int = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		assert_true(triangles >= FEW and triangles <= MANY, "%s has %d triangles" % [name, triangles])
		assert_not_null(arrays[Mesh.ARRAY_TEX_UV], "%s is painted" % name)
		assert_not_null(arrays[Mesh.ARRAY_TANGENT], "%s has tangents for its normal map" % name)
		var skin: ShaderMaterial = part.material_override as ShaderMaterial
		for map: StringName in [&"albedo_map", &"normal_map", &"orm_map"]:
			assert_not_null(skin.get_shader_parameter(map), "%s has its %s" % [name, map])


func test_the_sheets_are_compressed_and_fit_the_budget() -> void:
	if _built().is_empty():
		return
	var bytes: int = 0
	var sheets: int = 0
	for file: String in DirAccess.get_files_at(Arms.DIR):
		if not file.ends_with(".import"):
			continue
		var note := ConfigFile.new()
		assert_eq(note.load(Arms.DIR + file), OK, "%s can be read" % file)
		if note.get_value("remap", "importer") == "scene":
			assert_true(note.get_value("params", "meshes/generate_lods"), "%s gets simpler far levels" % file)
			continue
		sheets += 1
		assert_eq(int(note.get_value("params", "compress/mode")), 2, "%s is compressed for the card (build_arms.py --pack)" % file)
		assert_true(note.get_value("params", "mipmaps/generate"), "%s has mipmaps" % file)
		for path: String in note.get_value("deps", "dest_files", []):
			bytes += FileAccess.get_file_as_bytes(path).size()
	# The armoury (tools/arms/armoury.py) lies in a folder of its own with a budget of its own: test_w23_knights.
	var here: Array[String] = _built().filter(func(name: String) -> bool: return FileAccess.file_exists(Arms.DIR + name + ".glb.import"))
	assert_true(not here.is_empty() and sheets >= here.size() * 3, "colour, normal and surface sheet for each (%d)" % sheets)
	assert_true(bytes > 0 and bytes <= MOST_BYTES, "%.1f MB on the card, 40 at most" % (bytes / 1048576.0))


func test_the_hilt_goes_through_the_fist() -> void:
	for name: String in _built():
		if name in ["shield", "round_shield", "barrel_lid", "sluice_door", "lantern", "arrow", "bow", "throwing_knife"]:
			continue
		var thick: float = 0.0
		var ring: int = 0
		var low: float = 0.0
		var high: float = 0.0
		for v: Vector3 in _corners(name):
			low = minf(low, v.y)
			high = maxf(high, v.y)
			if absf(v.y) < 0.045 and Vector2(v.x, v.z).length() < 0.04: # an S guard bends past the fingers, farther out
				ring += 1
				thick = maxf(thick, Vector2(v.x, v.z).length())
		assert_true(low < -0.05 and high > 0.12, "%s goes on past both sides of the hand (%.2f .. %.2f)" % [name, low, high])
		assert_true(ring == 0 or (thick > 0.009 and thick < 0.026), "%s is %.0f mm thick where the hand closes" % [name, thick * 2000.0])


func test_what_was_long_is_long_still() -> void:
	var items: Dictionary = _catalogue()
	for name: String in _built():
		if not items.has(name):
			continue
		var plain: Node3D = _keep(Node3D.new()) as Node3D
		Models._shape(plain, items[name]["look"], items[name])
		var was: Vector3 = Models.bounds(plain).size
		var now: Vector3 = Models.bounds(_keep(Models.build(StringName(name), items[name])) as Node3D).size
		var share: float = maxf(now.x, now.y) / maxf(was.x, was.y)
		assert_true(share > 0.8 and share < 1.25, "%s is %.2f of the length it was" % [name, share])


func test_the_hand_gets_them_point_down_and_shields_upright() -> void:
	for name: String in _built():
		var held: Node3D = _keep(Models.build(StringName(name), {})) as Node3D
		var box: AABB = Models.bounds(held)
		if name in Arms.UPRIGHT:
			assert_true((held.get_child(0) as Node3D).transform.is_equal_approx(Transform3D.IDENTITY), "%s stands as it was made" % name)
		elif name != "bow" and name != "arrow" and name != "throwing_knife":
			assert_true(-box.position.y > box.end.y, "%s runs down -Y from the hand" % name)
			assert_near((held.get_child(0) as Node3D).transform.basis.determinant(), 1.0, "%s is turned, not mirrored" % name)


## Measured on the clips: when the slash comes down, the hand's -X side is the one that goes first (0.8 to 0.9).
func test_the_edge_goes_first_and_not_the_back() -> void:
	for name: String in _built():
		if name in ["bearded_axe", "fellers_great_axe", "unlaid_axe"]:
			var box: AABB = Models.bounds(_keep(Models.build(StringName(name), {})) as Node3D)
			assert_true(-box.position.x > 2.0 * box.end.x, "%s has its bit toward -X in the hand (%.2f .. %.2f)" % [name, box.position.x, box.end.x])
	for id: String in ["axe", "great_axe"]:
		assert_eq(float((EnemyTable.gear()[id] as Dictionary).get("turn", [0, 0, 0])[1]), 180.0, "enemies turn their %s the same way" % id)


func test_the_plain_shapes_still_stand_in() -> void:
	assert_false(Arms.has(&"no_such_thing"), "what was never built is not claimed")
	assert_null(Arms.part(&"no_such_thing"), "and is not handed out")
	var prop: Node3D = _keep(PlayerWeapons.build_hammer(null, null, null)) as Node3D
	assert_null(Arms.dress(prop, &"no_such_thing"), "nothing to dress it with")
	assert_eq((prop.get_child(0) as VisualInstance3D).layers, 1, "so the plain hammer is still drawn")
	var stand_in: Node3D = (load("res://scripts/systems/arms_prop.gd") as GDScript).new() as Node3D
	stand_in.set(&"arm", &"no_such_thing")
	stand_in.set(&"plain", {"shape": "axe", "haft": 0.7})
	_keep(stand_in)
	stand_in._ready() # the runner works before the tree has begun, so nobody else calls it
	var box: AABB = Models.bounds(stand_in)
	assert_true(box.end.y > 0.4, "an enemy without the built axe holds a plain one, point up")
	assert_true(box.end.x > -2.0 * box.position.x, "with its bit on the side the built one has it")


func test_the_player_holds_the_built_ones_on_the_old_nodes() -> void:
	if _built().is_empty():
		return
	var player: Node3D = _keep((load(PLAYER) as PackedScene).instantiate()) as Node3D
	var weapons: PlayerWeapons = player.get_node(^"Weapons") as PlayerWeapons
	var sword: VisualInstance3D = weapons.get_node(weapons.sword_path) as VisualInstance3D
	weapons._inject(null, null, weapons.get_node(weapons.hand_path) as Node3D, sword)
	for id: StringName in [&"sword", &"hammer", &"spear", &"torch"]:
		weapons.show_weapon(id)
		assert_eq(weapons.shown(), id, "%s is shown" % id)
		var prop: Node3D = weapons._prop_for(id)
		var arm: MeshInstance3D = prop.get_node(NodePath(Arms.PART_NAME)) as MeshInstance3D
		assert_true(prop.visible and arm.visible and arm.layers != 0, "%s is the built one" % id)
		var size: Vector3 = (prop.transform.basis * arm.transform.basis).get_scale()
		assert_true(size.is_equal_approx(Vector3.ONE * size.x), "%s is not squashed" % id)
	assert_eq(sword.layers, 0, "the toy blade is there and draws nothing")
	assert_true((weapons.torch().get_node(^"Ember") as Node3D).position.y < -0.4, "the light sits in the built head")


func test_the_coals_burn_up_and_die_down() -> void:
	if not Arms.has(&"torch"):
		return
	var torch: Node3D = _keep((Torch as GDScript).new()) as Node3D
	torch._inject(null, null, null)
	var arm: MeshInstance3D = torch.prop().get_node(NodePath(Arms.PART_NAME)) as MeshInstance3D
	assert_eq(arm.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the stick does not black out the ground under its own light")
	torch.set_raised(true)
	for i: int in 40:
		torch.step(0.05)
	var lit: float = float((arm.material_override as ShaderMaterial).get_shader_parameter(&"glow"))
	assert_true(torch.is_lit() and lit > 1.0, "raised and lit, the coals glow (%.2f)" % lit)
	var shared: MeshInstance3D = _keep(Arms.part(&"torch")) as MeshInstance3D
	assert_true(shared.material_override != arm.material_override, "and no other torch glows with them")


func test_a_shield_lies_on_the_forearm() -> void:
	var elbow := Vector3(-0.29, 1.27, -0.21)
	var fist := Vector3(-0.05, 1.30, -0.27)
	for is_round: bool in [true, false]:
		var at: Transform3D = Shield.seat(elbow, fist, Shield.FACE_GUARD, Vector3.UP, 0.06, is_round)
		assert_near(at.basis.determinant(), 1.0, "a proper turn")
		assert_true(at.basis.z.dot(Vector3.FORWARD) > 0.9, "a raised shield faces the enemy")
		for joint: Vector3 in [elbow, fist]:
			var seen: Vector3 = at.affine_inverse() * joint
			assert_near(seen.z, -0.06, "elbow and fist are as far behind the board as its straps are")
			assert_true(Vector2(seen.x, seen.y).length() < 0.3, "and behind the board, not beside it")
	var turned: Transform3D = Shield.seat(elbow, fist, Shield.FACE_GUARD, Vector3.UP, 0.06, true)
	var toward: Vector3 = turned.affine_inverse().basis * (elbow - fist).normalized()
	assert_near(atan2(toward.y, toward.x), Shield.STRAP_TURN, "the arm runs the way the straps were nailed")


func test_everybody_else_carries_the_same_arms() -> void:
	var gear: Dictionary = EnemyTable.gear()
	for id: String in gear:
		var path: String = CastLook.MODELS + str(gear[id]["model"])
		assert_true(ResourceLoader.exists(path), "%s is a scene that is there" % id)
		var seat: Node3D = _keep((load(path) as PackedScene).instantiate()) as Node3D
		assert_eq(seat.find_children("*", "MeshInstance3D", true, false).size(), 0, "%s has nothing yet for CastLook to repaint" % id)
		seat._ready()
		assert_true(Models.bounds(seat).size.length() > 0.2, "%s comes with _ready" % id)
	if _built().is_empty():
		return
	var look: Dictionary = EnemyTable.kind("castle_guard").get("look", {})
	var guard: Node3D = CastLook.build(look, "castle_guard", gear)
	if guard == null:
		return
	_keep(guard)
	for slot: String in ["Held_right", "Held_left"]:
		var held: Node = guard.find_child(slot, true, false)
		held._ready()
		var arm: MeshInstance3D = held.get_node(NodePath(Arms.PART_NAME)) as MeshInstance3D
		assert_eq((arm.material_override as ShaderMaterial).shader, Arms.SURFACE, "%s is painted, not flat colour" % slot)
	var parts: Array[GeometryInstance3D] = []
	CastLook.parts_of(guard, parts)
	assert_true(parts.any(func(p: GeometryInstance3D) -> bool: return p.name == Arms.PART_NAME), "what fades the figure finds its sword too")
	assert_true(parts.size() <= 14, "a guard is %d draws" % parts.size())
