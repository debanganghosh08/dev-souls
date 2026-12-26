extends SceneTree
## A small stage for the modern wardrobe (W25-M): crowd.gd, but the people are dressed by ModernWear.build. Run through
## the capped runner with --script tools/look/modern.gd -- --out <dir>; env LOOK_VIEWS = JSON list of
##   {"name", "who": [{"model", "skin", "hair", "hair_piece", "modern": outfit, "dye", "accent", "turn", "clip", "t"}, ...],
##    "clip": "Stand", "t": 0.3, "gap": 0.8, "turn": 0, "eye": [x,y,z], "target": [x,y,z], "hour": 10.0, "fov": 30}
## The people stand along x and face +z. Prints triangles and draws of each.

const Wear := preload("res://scripts/systems/modern_wear.gd")


func _initialize() -> void:
	if OS.get_environment("LOOK_LOD") != "":
		root.mesh_lod_threshold = float(OS.get_environment("LOOK_LOD"))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var studio: bool = OS.get_environment("LOOK_STUDIO") != ""
	var sky: Node = null
	if studio:
		_studio()
	else:
		sky = (load("res://scenes/environment/sky.tscn") as PackedScene).instantiate()
		root.add_child(sky)
		sky.set(&"paused", true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var mud := StandardMaterial3D.new()
	mud.albedo_color = Color(0.74, 0.74, 0.75) if studio else Color(0.20, 0.19, 0.16)
	mud.roughness = 1.0
	plane.material = mud
	ground.mesh = plane
	root.add_child(ground)
	var cam := Camera3D.new()
	root.add_child(cam)
	for _i: int in 20:
		await process_frame
	for v: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("LOOK_VIEWS"))):
		await _view(v, cam, sky, out_dir)
	print("shot done")
	quit(0)


func _view(v: Dictionary, cam: Camera3D, sky: Node, out_dir: String) -> void:
	var hour: float = float(v.get("hour", 10.0))
	root.get_node(^"Game").set(&"time_of_day", hour)
	if sky != null:
		sky.call(&"_apply", hour)
	var who: Array = v["who"]
	var row := Node3D.new()
	root.add_child(row)
	var said: String = ""
	for prop: String in v.get("props", []): # what they sit on: a scene that stands at the middle, or "bench" of the kit's own measures
		var thing: Node3D = _bench() if prop == "bench" else (load(prop) as PackedScene).instantiate()
		if prop == "bench": # its long side across her, its front edge behind her knees
			thing.rotation.y = deg_to_rad(float((who[0] as Dictionary).get("turn", 0.0)))
		row.add_child(thing)
	for i: int in who.size():
		var look: Dictionary = who[i]
		var model: Node3D = Wear.build(look, "modern_%d" % i, {})
		if model == null:
			continue
		row.add_child(model)
		for hidden: String in look.get("hide", []):
			(model.find_child(hidden, true, false) as Node3D).visible = false
		model.scale = Vector3.ONE * float(look.get("scale", 1.0))
		model.position.x = (float(i) - (who.size() - 1) * 0.5) * float(v.get("gap", 0.8))
		model.rotation.y = deg_to_rad(float(look.get("turn", v.get("turn", 0.0))))
		var anim: CastAnim = CastAnim.of(model, str(look["model"]))
		var clip: String = str(look.get("clip", v.get("clip", "Stand")))
		if anim != null and not look.has("rest") and anim.play(clip, 1.0, 0.0):
			anim.advance(anim.length_of(clip) * float(look.get("t", v.get("t", 0.3))))
		if OS.get_environment("LOOK_POSES") != "":
			_poses(model, "%s/pose_%s_%d.json" % [OS.get_environment("LOOK_POSES"), v["name"], i])
		var triangles: int = 0
		var draws: int = 0
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			triangles += (node as MeshInstance3D).mesh.get_faces().size() / 3
			draws += (node as MeshInstance3D).mesh.get_surface_count()
		said += " %s=%d/%d" % [str(look.get("modern", look.get("dress", "?"))), triangles, draws]
	var c: Array = v.get("eye", [0.0, 1.0, 5.2])
	var t: Array = v.get("target", [0.0, 0.9, 0.0])
	cam.fov = float(v.get("fov", 30.0))
	cam.global_position = Vector3(float(c[0]), float(c[1]), float(c[2]))
	cam.look_at(Vector3(float(t[0]), float(t[1]), float(t[2])), Vector3.UP)
	cam.make_current()
	for _i: int in 24:
		await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out_dir, v["name"]], 0.93)
	print("LOOK %s triangles/draws%s" % [v["name"], said])
	row.queue_free()


## The bench of a home (kit_home_sit.gd: bench), its cushion's top 0.485 over the floor.
func _bench() -> Node3D:
	var all := Node3D.new()
	for part: Array in [[Vector3(0, 0.43, 0), Vector3(1.4, 0.055, 0.34), Color(0.30, 0.19, 0.11)], [Vector3(-0.54, 0.2, 0), Vector3(0.06, 0.41, 0.28), Color(0.27, 0.17, 0.10)],
			[Vector3(0.54, 0.2, 0), Vector3(0.06, 0.41, 0.28), Color(0.27, 0.17, 0.10)]]:
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1]
		var paint := StandardMaterial3D.new()
		paint.albedo_color = part[2]
		box.material = paint
		piece.mesh = box
		piece.position = part[0]
		all.add_child(piece)
	return all


## A photographer's room: even grey all round, one soft key light and a fill, no sky and no weather.
func _studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.80, 0.80, 0.81)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.78, 0.80)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	for spot: Array in [[Vector3(-32.0, 12.0, 0.0), 0.80, true], [Vector3(-14.0, -50.0, 0.0), 0.30, false], [Vector3(-30.0, 172.0, 0.0), 0.40, false]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = spot[0]
		lamp.light_energy = spot[1]
		lamp.shadow_enabled = spot[2]
		lamp.light_color = Color(1.0, 0.98, 0.96)
		root.add_child(lamp)


## What every bone does to the rest shape in this pose, in the model's own metres, 12 numbers a bone: for
## tools/humans/modern.py, which looks at the posed profile of a chest piece.
func _poses(model: Node3D, path: String) -> void:
	var out: Dictionary = {}
	for node: Node in model.find_children("*", "Skeleton3D", true, false):
		var sk := node as Skeleton3D
		var to: Transform3D = model.global_transform.affine_inverse() * sk.global_transform  # the skeleton may be small and turned
		for b: int in sk.get_bone_count():
			var m: Transform3D = to * sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse() * to.affine_inverse()
			out[sk.get_bone_name(b)] = [m.basis.x.x, m.basis.y.x, m.basis.z.x, m.origin.x, m.basis.x.y, m.basis.y.y, m.basis.z.y, m.origin.y, m.basis.x.z, m.basis.y.z, m.basis.z.z, m.origin.z]
		break
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
