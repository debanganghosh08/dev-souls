extends RefCounted
## Generic look study. env LOOK_VIEWS = path of a JSON list of
## {"name", "at":[x,z] (where the player stands and streams settle), "eye":[x,h,z], "target":[x,h,z], "hour":10.0, "abs":false, "player":true}
## h is metres above the ground (or -12 sea) at that x,z unless "abs" is true. Hour is pinned per view.
func _p(hf: Heightfield, a: Array, absolute: bool) -> Vector3:
	var y: float = float(a[1])
	if not absolute:
		y += maxf(hf.height_at(float(a[0]), float(a[2])), -12.0)
	return Vector3(float(a[0]), y, float(a[2]))

func run(tree: SceneTree, level: Node, cam: Camera3D, out_dir: String) -> void:
	tree.root.get_node(^"SaveGame").call(&"use_slot_path", "user://shot_slot.json")
	var game: Node = tree.root.get_node(^"Game")
	var player: Node3D = level.get(&"_player")
	var terrain: Node3D = level.find_child("Terrain", true, false) as Node3D
	var sky: Node = (level.find_children("*", "WorldEnvironment", true, false)[0] as Node).get_parent()
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	sky.set(&"paused", true)
	player.set_physics_process(false)
	var rid: RID = tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var last := Vector2(INF, INF)
	for v: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("LOOK_VIEWS"))):
		var hour: float = float(v.get("hour", 10.0))
		game.set(&"time_of_day", hour)
		sky.call(&"_apply", hour)
		var at := Vector2(float(v["at"][0]), float(v["at"][1]))
		player.visible = bool(v.get("player", true))
		player.global_position = Vector3(at.x, maxf(hf.height_at(at.x, at.y), -12.0) + 0.05, at.y)
		if at.distance_to(last) > 1.0:
			terrain.call(&"update_streaming", player.global_position)
			var guard: int = 0
			while (terrain.call(&"queued_keys") as Array).size() > 0 and guard < 400:
				terrain.call(&"step_build")
				guard += 1
			level.call(&"_settle_streams", player.global_position)
		cam.global_position = _p(hf, v["eye"], bool(v.get("abs", false)))
		cam.look_at(_p(hf, v["target"], bool(v.get("abs", false))), Vector3.UP)
		cam.fov = float(v.get("fov", 70.0))
		cam.make_current()
		for _i: int in (60 if at.distance_to(last) > 1.0 else 30):
			await tree.process_frame
		last = at
		tree.root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out_dir, v["name"]], 0.88)
		print("LOOK %s h=%.1f gpu=%.1f ms draws=%d prims=%d" % [v["name"], hour, RenderingServer.viewport_get_measured_render_time_gpu(rid),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
