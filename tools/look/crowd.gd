extends SceneTree
## A small stage for looking at the people of data/npcs.json, data/enemies.json and data/villagers.json side by side
## (C-BODY): real sky and hour, no level. `figure.ps1 -Stage crowd` runs it. env LOOK_VIEWS = JSON list of
##   {"name", "who": ["maren", "archer", ...], "clip": "Stand", "t": 0.4 (share of the clip), "gap": 1.1, "turn": 0,
##    "eye": [x,y,z], "target": [x,y,z], "hour": 10.0, "fov": 40, "fire": true, "size": [w, h]}
## One of `who` may be a look itself: {"model": ..., "dress": "kirtle", "clip": "Walk", "turn": 30}. `fire` sets a hearth's
## light before them; `size` cuts the middle out of the picture.
## `clip` is resolved as CastAnim does. The people stand along x and face the camera's side, +z.

const MODELS := "res://assets/models/"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sky: Node = (load("res://scenes/environment/sky.tscn") as PackedScene).instantiate()
	root.add_child(sky)
	sky.set(&"paused", true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var mud := StandardMaterial3D.new()
	mud.albedo_color = Color(0.17, 0.15, 0.11)
	mud.roughness = 1.0
	plane.material = mud
	ground.mesh = plane
	root.add_child(ground)
	var cam := Camera3D.new()
	root.add_child(cam)
	await _frames(20)
	for v: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("LOOK_VIEWS"))):
		await _view(v, cam, sky, out_dir)
	print("shot done")
	quit(0)


static func look_of(who: String) -> Dictionary:
	for path: String in ["res://data/npcs.json", "res://data/villagers.json"]:
		var people: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary)["people"]
		if people.has(who):
			return people[who]["look"]
	return EnemyTable.kind(who).get("look", {})


func _view(v: Dictionary, cam: Camera3D, sky: Node, out_dir: String) -> void:
	var hour: float = float(v.get("hour", 10.0))
	root.get_node(^"Game").set(&"time_of_day", hour)
	sky.call(&"_apply", hour)
	var who: Array = v["who"]
	var row := Node3D.new()
	root.add_child(row)
	var said: String = ""
	for i: int in who.size():
		var look: Dictionary = who[i] if who[i] is Dictionary else look_of(str(who[i]))
		var name: String = str(look.get("id", i)) if who[i] is Dictionary else str(who[i])
		var model: Node3D = CastLook.build(look, "crowd_" + name, EnemyTable.gear())
		if model == null:
			continue
		row.add_child(model)
		model.scale = Vector3.ONE * float(look.get("scale", 1.0))
		model.position.x = (float(i) - (who.size() - 1) * 0.5) * float(v.get("gap", 1.1))
		model.rotation.y = deg_to_rad(float(look.get("turn", v.get("turn", 0.0))))
		var anim: CastAnim = CastAnim.of(model, str(look["model"]))
		var clip: String = str(look.get("clip", v.get("clip", "Stand")))
		if anim != null and anim.play(clip, 1.0, 0.0):
			anim.advance(anim.length_of(clip) * float(look.get("t", v.get("t", 0.3))))
		var triangles: int = 0
		var parts: Array[GeometryInstance3D] = []
		CastLook.parts_of(model, parts)
		for part: GeometryInstance3D in parts:
			if part is MeshInstance3D:
				triangles += (part as MeshInstance3D).mesh.get_faces().size() / 3
		said += " %s=%d/%d" % [name, triangles, parts.size()]
	if bool(v.get("fire", false)):
		var fire := OmniLight3D.new()
		fire.light_color = Color(1.0, 0.62, 0.30)
		fire.light_energy = 3.2
		fire.omni_range = 9.0
		fire.shadow_enabled = true
		row.add_child(fire)
		fire.position = _vec(v.get("fire_at", [1.2, 0.9, 1.7]))
	cam.fov = float(v.get("fov", 40.0))
	cam.global_position = _vec(v["eye"])
	cam.look_at(_vec(v["target"]), Vector3.UP)
	cam.make_current()
	await _frames(24)
	var picture: Image = root.get_texture().get_image()
	if v.has("size"):
		var size := Vector2i(int(v["size"][0]), int(v["size"][1]))
		picture = picture.get_region(Rect2i((picture.get_size() - size) / 2, size))
	picture.save_jpg("%s/%s.jpg" % [out_dir, v["name"]], 0.92)
	print("LOOK %s vram=%.0f MB triangles/draws%s" % [v["name"], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, said])
	row.queue_free()


static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame
