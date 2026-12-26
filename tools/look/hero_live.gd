extends SceneTree
## The women who are seen close, as they are in play (W23-A): some of them stand in a row in a running scene, a camera comes, goes to the
## next pair and leaves. Prints what they cost (milliseconds, megabytes, the longest frame while they are read) and films a talk.
##   run.ps1 -Gpu -Extra --script tools/look/hero_live.gd -- --who aurora,diya --out <dir>

const Wear := preload("res://scripts/systems/modern_wear.gd")
var _stage: SubViewport
var _cam: Camera3D
var _women: Array[Node3D] = []
var _out: String
var _hair: Array[String] = []
var _aim := Vector3.ZERO


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_out = args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(_out)
	root.get_node(^"SaveGame").call(&"use_slot_path", "user://live_slot.json")
	root.disable_3d = true
	Engine.max_fps = 60 # a laptop: no hotter than in play
	_stage = SubViewport.new()
	_stage.size = Vector2i(1920, 1080)
	GraphicsQuality.apply(GraphicsQuality.Tier.HIGH, _stage)
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_stage)
	var scene := Node3D.new()
	_stage.add_child(scene)
	var sky: Node = (load("res://scenes/environment/sky.tscn") as PackedScene).instantiate()
	scene.add_child(sky)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(200, 200)
	scene.add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 55.0 if args.has("--count") else 40.0
	scene.add_child(_cam)
	_cam.make_current()
	var holder := Node3D.new() # whatever stands in for the level: hero.gd asks whether a scene is running
	root.add_child(holder)
	current_scene = holder
	var ids: PackedStringArray = args[args.find("--who") + 1].split(",")
	var plain: bool = args.has("--plain")
	for i: int in ids.size():
		var look: Dictionary = _look(ids[i])
		if not args.has("--modern"):
			look["modern"] = "old"
		if not plain:
			look["hero"] = ids[i]
		_hair.append(str(look.get("hair_piece", "")))
		var woman: Node3D = Wear.build(look, ids[i], {})
		scene.add_child(woman)
		woman.position = Vector3(float(i % 2) * 0.9, 0.0, -float(i / 2) * 40.0)
		var anim: CastAnim = CastAnim.of(woman, str(look["model"]))
		anim.restart("Stand", 1.0, 0.0)
		_women.append(woman)
	if args.has("--count"): # what is drawn of each, dressed, at every distance: shadows not counted
		await _count(ids)
		quit(0)
		return
	RenderingServer.viewport_set_measure_render_time(_stage.get_viewport_rid(), true)
	await _frames(3)
	if args.has("--warm"):
		var hero: GDScript = load("res://scripts/systems/hero.gd")
		var shown: Node3D = hero.call(&"show_all")
		scene.add_child(shown)
		shown.position = Vector3(0.45, 0.0, 86.0)
		_cam.look_at_from_position(Vector3(0.45, 1.5, 90.0), Vector3(0.45, 1.3, 0.0))
		var from: int = Time.get_ticks_msec()
		await _frames(12)
		print("LIVE warmed in %d ms" % (Time.get_ticks_msec() - from))
		hero.call(&"put_away", shown)
		await _frames(3)
	await _tell("nobody near", Vector3(0.45, 1.5, 90.0), Vector3(0.45, 1.3, 0.0), 90)
	for pair: int in (ids.size() + 1) / 2:
		var z: float = -40.0 * pair
		await _tell("pair %d" % pair, Vector3(0.45, 1.55, z + 2.2), Vector3(0.45, 1.45, z), 150)
	for woman: Node3D in _women:
		woman.set_meta(&"talking", true)
	var last: float = -40.0 * ((ids.size() + 1) / 2 - 1)
	_cam.position = Vector3(0.0, 1.58, last + 1.1)
	_cam.look_at(Vector3(0.05, 1.53, last))
	var shut: int = 0
	var asleep: bool = false
	var face: MeshInstance3D = _women[-1].find_child("H_Head", true, false) as MeshInstance3D
	var from: int = Time.get_ticks_msec()
	while face != null and Time.get_ticks_msec() - from < 12000:
		await process_frame
		var lid: float = face.get_blend_shape_value(face.find_blend_shape_by_name(&"blink"))
		if lid > 0.85 and not asleep:
			shut += 1
			asleep = true
			await RenderingServer.frame_post_draw
			_stage.get_texture().get_image().save_jpg("%s/blink.jpg" % _out, 0.9)
		elif lid < 0.1:
			asleep = false
	print("LIVE blinks in 12 s: %d" % shut)
	for i: int in 6:
		await create_timer(0.35).timeout
		await RenderingServer.frame_post_draw
		_stage.get_texture().get_image().save_jpg("%s/talk_%02d.jpg" % [_out, i], 0.9)
	await _tell("gone again", Vector3(0.45, 1.5, 90.0), Vector3(0.45, 1.3, 0.0), 120)
	quit(0)


func _look(id: String) -> Dictionary:
	for file: String in DirAccess.get_files_at("res://data/women"):
		var said: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/women/" + file))
		if said is Dictionary and (said.get("women", {}) as Dictionary).has(id):
			return (said["women"][id]["look"] as Dictionary).duplicate(true)
	return {}


func _tell(name: String, eye: Vector3, aim: Vector3, count: int) -> void:
	_cam.look_at_from_position(eye, aim)
	var worst: float = 0.0
	var ready_at: int = -1
	var before: int = Time.get_ticks_usec()
	var began: int = before
	for i: int in 100000:
		if (Time.get_ticks_usec() - began) / 1e6 > count / 30.0:
			break
		await process_frame
		var now: int = Time.get_ticks_usec()
		worst = maxf(worst, (now - before) / 1000.0) if i > 1 else 0.0
		before = now
		if ready_at < 0 and _women.any(func(w: Node3D) -> bool: return w.has_meta(&"hero")):
			ready_at = (now - began) / 1000
	var gpu: float = 0.0
	var cpu: float = 0.0
	for _i: int in 40:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(_stage.get_viewport_rid()) / 40.0
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(_stage.get_viewport_rid()) / 40.0
	print("LIVE %s: fine ones %s, first after %d ms, longest frame %.1f ms, gpu %.2f ms, cpu %.2f ms, %d triangles, %d draws, textures %d MB, buffers %d MB" % [name,
			_women.filter(func(w: Node3D) -> bool: return w.has_meta(&"hero")).map(func(w: Node3D) -> String: return str(w.get_meta(&"hero"))), ready_at, worst, gpu, cpu,
			_stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), _stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576])
	await RenderingServer.frame_post_draw
	_stage.get_texture().get_image().save_jpg("%s/%s.jpg" % [_out, name.replace(" ", "_")], 0.9)


func _count(ids: PackedStringArray) -> void:
	for i: int in _women.size():
		var said: PackedStringArray = []
		var foot: Vector3 = _women[i].position
		for other: Node3D in _women:
			other.visible = other == _women[i]
		for far: float in [2.5, 3.8, 5.0, 8.0, 11.0, 14.0, 22.0, 34.0]:
			_cam.look_at_from_position(foot + Vector3(0.0, 1.5, far), foot + Vector3(0.0, 0.9, 0.0))
			await create_timer(2.5 if far < 3.0 else 0.7).timeout
			var with_her: int = _stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			if far in [14.0, 34.0] and not OS.get_cmdline_user_args().has("--modern"): # the pictures are for the colour of far hair
				await RenderingServer.frame_post_draw
				_stage.get_texture().get_image().get_region(Rect2i(960 - int(1600 / far), 540 - int(1600 / far), int(3200 / far), int(3200 / far))).save_png("%s/%s_%d.png" % [_out, ids[i], int(far)])
			_women[i].visible = false
			await _frames(4)
			said.append("%.1f m %d" % [far, with_her - _stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
			_women[i].visible = true
			await _frames(2)
			if far in [3.8, 5.0, 14.0, 34.0]:
				var parts: Array[Node] = _women[i].find_children("*", "MeshInstance3D", true, false)
				var were: Array = parts.map(func(p: Node) -> bool: return (p as Node3D).visible)
				for p: Node in parts:
					var own: bool = String(p.name).begins_with("H_") or String(p.name) in ["Skin", "Face", "Arms", "Legs", "Waist"] or String(p.name) == _hair[i]
					(p as Node3D).visible = (p as Node3D).visible and own
				await _frames(4)
				var bare: int = _stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
				_women[i].visible = false
				await _frames(4)
				said.append("(body, face, hair %d)" % (bare - _stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
				_women[i].visible = true
				for k: int in parts.size():
					(parts[k] as Node3D).visible = were[k]
				await _frames(2)
		print("LIVE %s: %s" % [ids[i], ", ".join(said)])


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame
