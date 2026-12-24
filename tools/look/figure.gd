extends SceneTree
## A small stage for looking at one figure (C-BODY): real sky and hour, a patch of ground, no level. Run through
## tools/look/run.ps1 like tools/look/figure.ps1 does. env LOOK_VIEWS = JSON list of
##   {"name", "clip":"Run", "t":0.4, "eye":[x,y,z], "target":[x,y,z], "hour":10.0, "fov":40, "turn":0 (deg),
##    "torch":bool, "guard":bool, "weapon":"sword", "wear":[item ids], "cast":{look dictionary}}
## Clip names without a bar are looked for in the model, then in the "ual" library. The player faces -Z.

const PLAYER := "res://scenes/player/player.tscn"
const PREFIX := "CharacterArmature|"

var _player: Node3D
var _anim: AnimationPlayer
var _tree: AnimationTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.get_node(^"SaveGame").call(&"use_slot_path", "user://figure_slot.json")
	var sky: Node = (load("res://scenes/environment/sky.tscn") as PackedScene).instantiate()
	root.add_child(sky)
	sky.set(&"paused", true)
	root.add_child(_ground())
	_player = (load(PLAYER) as PackedScene).instantiate() as Node3D
	root.add_child(_player)
	await _frames(2) # a node's _ready turns its processing back on
	_player.set_physics_process(false)
	_player.set_process_unhandled_input(false)
	_player.get_node(^"Animator").set_physics_process(false)
	_anim = _player.find_children("*", "AnimationPlayer", true, false)[0]
	var trees: Array[Node] = _player.find_children("*", "AnimationTree", true, false)
	_tree = trees[0] if not trees.is_empty() else null
	if _tree != null:
		_tree.active = false
	if ResourceLoader.exists("res://assets/anim/ual_h.res"):
		_anim.add_animation_library(&"ual", load("res://assets/anim/ual_h.res"))
	elif ResourceLoader.exists("res://assets/anim/ual_a.res"):
		_anim.add_animation_library(&"ual", load("res://assets/anim/ual_a.res"))
	var cam := Camera3D.new()
	root.add_child(cam)
	_player.global_position = Vector3.ZERO
	await _frames(20)
	var rid: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for v: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("LOOK_VIEWS"))):
		await _view(v, cam, sky, out_dir)
		print("LOOK %s gpu=%.1f ms prims=%d vram=%.0f MB" % [v["name"], RenderingServer.viewport_get_measured_render_time_gpu(rid),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	if OS.get_environment("LOOK_DUMP") == "1":
		_dump()
	print("shot done")
	quit(0)


func _view(v: Dictionary, cam: Camera3D, sky: Node, out_dir: String) -> void:
	var hour: float = float(v.get("hour", 10.0))
	root.get_node(^"Game").set(&"time_of_day", hour)
	sky.call(&"_apply", hour)
	_dress(v)
	var clip: String = str(v.get("clip", "Idle"))
	for name: String in [PREFIX + clip, "ual/" + clip, clip]:
		if _anim.has_animation(name):
			_anim.play(name, 0.0)
			_anim.seek(float(v.get("t", 0.0)), true)
			_anim.pause()
			break
	_player.rotation.y = deg_to_rad(float(v.get("turn", 0.0)))
	cam.fov = float(v.get("fov", 40.0))
	cam.global_position = _vec(v["eye"])
	cam.look_at(_vec(v["target"]), Vector3.UP)
	cam.make_current()
	await _frames(26)
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out_dir, v["name"]], 0.92)


func _dress(v: Dictionary) -> void:
	var bag: Node = root.get_node(^"Inventory")
	var gear: Node = _player.get_node(^"Gear")
	for slot: StringName in gear.SLOTS:
		if gear.worn(slot) != &"" and slot != &"weapon":
			gear.take_off(gear.worn(slot))
	var cloak := StringName(str(v.get("cloak", "")))
	if bag.has(cloak) or cloak == &"":
		_player.get_node(^"Wardrobe").wear(cloak)
	else:
		bag.add(cloak)
	for id: Variant in v.get("wear", []):
		if not bag.has(StringName(str(id))):
			bag.add(StringName(str(id)))
		gear.equip(StringName(str(id)))
	var weapon := StringName(str(v.get("weapon", "")))
	if weapon != &"" and not bag.has(weapon):
		bag.add(weapon)
	_player.get_node(^"Melee").equip(weapon if weapon != &"" else &"unarmed")
	_player.get_node(^"Weapons").refresh()
	_player.get_node(^"OffhandTorch").set_raised(bool(v.get("torch", false)))
	# the stage is not a game being played, and only a player at play guards
	gear.set_physics_process(false)
	gear.set(&"_guarding", bool(v.get("guard", false)))


func _dump() -> void:
	var triangles: int = 0
	print("LOOK player ", _player.global_transform, " visible ", _player.is_visible_in_tree())
	for part: MeshInstance3D in _player.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			triangles += part.mesh.get_faces().size() / 3
			print("LOOK part ", part.name, " ", part.get_aabb(), " skin ", part.skin, " skel ", part.skeleton, " at ", part.global_transform)
	print("LOOK triangles in sight ", triangles)
	var skeleton: Skeleton3D = _player.find_children("*", "Skeleton3D", true, false)[0]
	for bone: String in ["Root", "Body", "Hips", "Chest", "Head", "Foot.L", "Wrist.R", "Wrist_R"]:
		var i: int = skeleton.find_bone(bone)
		if i >= 0:
			print("LOOK bone ", bone, " ", skeleton.global_transform * skeleton.get_bone_global_pose(i))


func _ground() -> Node3D:
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var m := StandardMaterial3D.new()
	var dir: String = "res://assets/textures/wood/brown_mud_leaves_01/brown_mud_leaves_01_%s_2k.jpg"
	if ResourceLoader.exists(dir % "diff"):
		m.albedo_texture = load(dir % "diff")
		m.normal_enabled = true
		m.normal_texture = load(dir % "nor_gl")
		m.uv1_scale = Vector3(24, 24, 24)
	else:
		m.albedo_color = Color(0.2, 0.18, 0.14)
	plane.material = m
	floor_mesh.mesh = plane
	return floor_mesh


static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame
