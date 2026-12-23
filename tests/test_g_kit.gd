extends TestCase
## The structure kit's skins (G-KIT): what is drawn must stay on the massing it covers. The massing carries the
## collision and every older test; here the drawn mesh is held against it.

const Dress := preload("res://scripts/systems/structures/kit_dress.gd")
const Context := preload("res://scripts/systems/structures/kit_context.gd")
const OPEN := {"l": true, "r": true, "top": true, "ground": true, "tight": false}
const NEAR := 0.16      # the most anything but fallen stones may stand out: the old plinths already reach 0.14
const SPILL := 0.31


func _verts(mesh: ArrayMesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s: int in mesh.get_surface_count():
		out.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	return out


func _dressed(make: Callable, ctx: Dictionary = OPEN) -> Dictionary:
	Dress.context = ctx
	var piece: Dictionary = make.call()
	Dress.context = {}
	return piece


func test_same_input_gives_the_same_skin() -> void:
	var make := func() -> Dictionary: return StructureKit.broken_wall(6.0, 3.0, 0.9, "castle_wall", 7, 0.4, "x")
	var a: PackedVector3Array = _verts(Dress.mesh_of(_dressed(make)))
	var b: PackedVector3Array = _verts(Dress.mesh_of(_dressed(make)))
	assert_true(a.size() > 500, "a ruined wall is made of stones: %d verts" % a.size())
	assert_true(a == b, "two builds of one wall are identical")


func test_the_massing_is_untouched_by_its_surroundings() -> void:
	var make := func() -> Dictionary: return StructureKit.wall(4.0, 3.0, 0.5, "castle_wall", {"width": 1.2, "height": 2.2})
	var a: Dictionary = _dressed(make)
	var b: Dictionary = make.call()
	Dress.mesh_of(a)
	assert_true(_verts(a["mesh"]) == _verts(b["mesh"]), "the massing does not change with the context")
	assert_eq((a["shapes"] as Array).size(), (b["shapes"] as Array).size(), "nor do its colliders")


func test_nothing_stands_in_a_doorway() -> void:
	for mat: String in ["castle_wall", "stone", "blocks", "plaster", "planks"]:
		var piece: Dictionary = _dressed(func() -> Dictionary: return StructureKit.wall(4.0, 3.0, 0.4, mat, {"width": 1.2, "height": 2.2}, {"h": 0.4, "out": 0.1}))
		var worst: float = 0.0
		for v: Vector3 in _verts(Dress.mesh_of(piece)):
			if v.y > 0.03 and v.y < 2.17:
				worst = maxf(worst, 0.6 - absf(v.x))
		assert_true(worst < 0.03, "%s: a stone reaches %.3f m into the doorway" % [mat, worst])


func test_an_arch_keeps_its_passage() -> void:
	var piece: Dictionary = _dressed(func() -> Dictionary: return StructureKit.arch(6.0, 5.0, 1.2, "castle_wall", 2.4, 3.4))
	var worst: float = 0.0
	for v: Vector3 in _verts(Dress.mesh_of(piece)):
		if v.y > 0.03 and v.y < 2.2:
			worst = maxf(worst, 1.2 - absf(v.x))
	assert_true(worst < 0.03, "a stone reaches %.3f m into the arch" % worst)


func test_skins_stay_close_to_the_old_faces() -> void:
	var made: Dictionary = {
		"wall": func() -> Dictionary: return StructureKit.wall(5.0, 3.4, 0.6, "castle_wall", {}, {"h": 0.4, "out": 0.12}),
		"block": func() -> Dictionary: return StructureKit.block(Vector3(5.0, 8.0, 5.0), "castle_wall"),
		"timber": func() -> Dictionary: return StructureKit.wall(5.0, 3.0, 0.2, "planks"),
		"plaster": func() -> Dictionary: return StructureKit.wall(5.0, 3.0, 0.2, "plaster"),
		"arch": func() -> Dictionary: return StructureKit.arch(6.0, 5.0, 1.2, "castle_wall", 2.4, 3.4),
	}
	for name: String in made:
		var piece: Dictionary = _dressed(made[name])
		var old: AABB = (piece["mesh"] as ArrayMesh).get_aabb()
		var new: AABB = (Dress.mesh_of(piece) as ArrayMesh).get_aabb()
		var out: float = maxf(old.position.x - new.position.x, maxf(new.end.x - old.end.x, maxf(old.position.z - new.position.z, new.end.z - old.end.z)))
		assert_true(out <= NEAR, "%s stands out %.3f m" % [name, out])
		assert_true(new.end.y <= old.end.y + 0.02, "%s: the walkable top stays where it was (%.3f over)" % [name, new.end.y - old.end.y])


func test_fallen_stones_leave_a_path_beside_stairs_and_doors() -> void:
	for tight: bool in [false, true]:
		var ctx: Dictionary = OPEN.duplicate()
		ctx["tight"] = tight
		var piece: Dictionary = _dressed(func() -> Dictionary: return StructureKit.broken_wall(8.0, 3.0, 0.8, "castle_wall", 3), ctx)
		var box: AABB = Dress.mesh_of(piece).get_aabb()
		var out: float = maxf(box.end.z - 0.4, -box.position.z - 0.4)
		assert_true(out <= (0.17 if tight else SPILL), "tight=%s: rubble reaches %.3f m" % [tight, out])


func test_skins_face_outwards() -> void:
	# Godot's front face is clockwise. The kit once wound the other way: every wall was drawn from its far side with
	# its light inverted, which is what made shaded stone black.
	for piece: Dictionary in [StructureKit.block(Vector3(3.0, 4.0, 3.0), "castle_wall"), StructureKit.block(Vector3(3.0, 0.2, 3.0), "planks"), StructureKit.pillar(2.0, 6.0, "castle_wall", 12)]:
		for mesh: ArrayMesh in [piece["mesh"], Dress.mesh_of(piece)]:
			var a: Array = mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var wrong: int = 0
			for i: int in range(0, ix.size(), 3):
				var face: Vector3 = (v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]])
				if face.length() > 0.00001 and face.normalized().dot((n[ix[i]] + n[ix[i + 1]] + n[ix[i + 2]]).normalized()) < -0.2:
					wrong += 1
			assert_eq(wrong, 0, "%s: triangles wound inwards" % str(piece["kind"]))


func test_a_joint_between_modules_is_not_a_corner() -> void:
	var entries: Array = [
		{"kind": "wall", "at": [0, 0, 0], "params": {"w": 4.0, "h": 3.0, "t": 0.6}},
		{"kind": "wall", "at": [4, 0, 0], "params": {"w": 4.0, "h": 3.0, "t": 0.6}},
		{"kind": "wall", "at": [6, 0, 2], "yaw": 90, "params": {"w": 4.0, "h": 3.0, "t": 0.6}},
		{"kind": "wall", "at": [0, 3, 0], "params": {"w": 4.0, "h": 3.0, "t": 0.6}},
	]
	var c: Array[Dictionary] = Context.of(entries)
	assert_true(c[0]["l"] and not c[0]["r"], "the run's outer end is free, the joint is not")
	assert_true(c[1].has("corner_r"), "two walls meeting at a right angle share one pile of corner stones")
	assert_true(not c[0]["top"] and c[1]["top"], "a storey above hides the top below it")
	assert_true(c[0]["ground"] and not c[3]["ground"], "only the lowest storey stands on the ground")


func test_only_a_buried_room_is_marked_deep() -> void:
	var stair: Dictionary = {"kind": "stairs", "at": [0, -5, 0], "params": {"w": 2.0, "rise": 5.0}}
	var footing: Dictionary = {"kind": "block", "at": [0, -4.5, 0], "params": {"w": 4.0, "h": 4.5, "d": 4.0}}
	var cellar: Dictionary = {"kind": "floor_slab", "at": [0, -5.3, 0], "params": {"w": 6.0, "d": 6.0, "t": 0.3}}
	var c: Array[Dictionary] = Context.of([stair, footing])
	assert_true(c[0]["deep"] and not c[1]["deep"], "a stair shaft is buried, a house's footing is not")
	c = Context.of([footing, cellar, {"kind": "wall", "at": [0, 0, 0], "params": {"w": 4.0, "h": 3.0}}])
	assert_true(c[0]["deep"] and c[1]["deep"] and not c[2]["deep"], "a floor down there makes a room of it, not of the house above")


func test_a_shared_site_comes_back_with_the_same_skins() -> void:
	StructureBuilder.clear_shared()
	var seen: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var tones: Array[PackedColorArray] = [PackedColorArray(), PackedColorArray()]
	for k: int in 2:
		var b := StructureBuilder.new()
		b.layout_path = "res://data/structures/rocks/river_bridge.json"
		b.share_pieces = true
		b.ground_at = func(_x: float, _z: float) -> float: return -2.0
		b.build()
		for n: Node in b.find_children("*", "MeshInstance3D", true, false):
			var mesh: ArrayMesh = (n as MeshInstance3D).mesh as ArrayMesh
			seen[k].append_array(_verts(mesh))
			tones[k].append_array(mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR])
		b.free()
	StructureBuilder.clear_shared()
	assert_true(seen[0].size() > 1000 and seen[0] == seen[1] and tones[0] == tones[1], "freed and rebuilt, the bridge looks the same (%d and %d verts)" % [seen[0].size(), seen[1].size()])
