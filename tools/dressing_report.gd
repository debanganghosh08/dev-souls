extends SceneTree
## Headless report on a dressing file (G-SCATTER): plans it over its own area heightfield, with no level,
## and prints one line per set (instances), the totals and the plan time. With `--png <path>` it also
## writes a top-down map, one dot per instance, so a set's distribution can be read without a GPU.
##   godot --headless --script tools/dressing_report.gd -- [--data res://data/dressing/vale.json] [--png out.png]

func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var path: String = "res://data/dressing/vale.json"
	var png: String = ""
	for i: int in args.size() - 1:
		if args[i] == "--data":
			path = args[i + 1]
		elif args[i] == "--png":
			png = args[i + 1]
	var data: Dictionary = LevelDressing.load_data(path)
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(str(data.get("area", "res://data/areas/vale.json")))))
	var d := LevelDressing.new()
	d.auto_build = false
	d.chunk_size = 24.0
	d.height_sampler = hf.height_at
	d.normal_sampler = hf.normal_at
	d.stream_build_radius = 100.0
	d.stream_free_radius = 150.0
	var started: int = Time.get_ticks_msec()
	d.build(data)
	var took: int = Time.get_ticks_msec() - started
	var stats: Dictionary = d.stats()
	var spawn3: Vector3 = hf.spawn_point()
	var spawn := Vector2(spawn3.x, spawn3.z)
	for set_name: String in d.set_names():
		var near := Vector3(INF, 0.0, INF)
		for t: Transform3D in d.set_transforms(set_name):
			if Vector2(t.origin.x - spawn.x, t.origin.z - spawn.y).length_squared() < Vector2(near.x - spawn.x, near.z - spawn.y).length_squared():
				near = t.origin
		print("REPORT set %s instances=%d plan_ms=%.0f nearest_spawn=(%.0f, %.0f, %.0f)" % [set_name, d.set_transforms(set_name).size(), float(d.set_plan_usec(set_name)) / 1000.0, near.x, near.y, near.z])
	var t0: int = Time.get_ticks_usec()
	for i: int in 20000:
		hf.height_at(float(i % 200) * 9.7 - 900.0, float(i / 200) * 17.3 - 900.0)
	print("REPORT height_at_us=%.2f sites=%s" % [float(Time.get_ticks_usec() - t0) / 20000.0, d.rules().call(&"near_site", -200.0, 140.0, 14.0)])
	print("REPORT total sets=%d instances=%d lod0_triangles=%d cells=%d far_multimeshes=%d plan_ms=%.0f mesh_ms=%.0f wall_ms=%d" % [
		stats["sets"], stats["instances"], stats["triangles"], stats["planned_chunks"], stats["far_multimeshes"], stats["plan_ms"], stats["mesh_ms"], took])
	for set: Variant in data.get("sets", []):
		for placed: Variant in (set as Dictionary).get("place", []):
			var at: Array = (placed as Dictionary)["at"]
			var x: float = float(at[0])
			var z: float = float(at[1])
			print("REPORT place %s (%.1f, %.1f) h=%.1f slope=%.0f over_water=%.1f blocked=%s" % [(set as Dictionary).get("name", "?"), x, z,
				hf.height_at(x, z), hf.slope_at(x, z), hf.height_at(x, z) - float(d.rules().call(&"water_at", x, z)), d.rules().call(&"blocked", x, z, 2.0)])
	if png != "":
		_map(d, hf, png)
	d.free()
	quit()


func _map(d: LevelDressing, hf: Heightfield, png: String) -> void:
	var px: int = 1024
	var size: float = hf.size()
	var image := Image.create(px, px, false, Image.FORMAT_RGB8)
	for j: int in px:
		for i: int in px:
			var x: float = (float(i) + 0.5) / float(px) * size - size * 0.5
			var z: float = (float(j) + 0.5) / float(px) * size - size * 0.5
			var h: float = hf.height_at(x, z)
			var v: float = clampf(0.25 + h / 160.0, 0.12, 0.8)
			image.set_pixel(i, j, Color(0.1, 0.16, 0.3) if hf.is_underwater(x, z) else Color(v, v, v))
	var index: int = 0
	for set_name: String in d.set_names():
		var colour := Color.from_hsv(fmod(float(index) * 0.137, 1.0), 0.85, 1.0)
		index += 1
		for t: Transform3D in d.set_transforms(set_name):
			var i: int = int((t.origin.x + size * 0.5) / size * float(px))
			var j: int = int((t.origin.z + size * 0.5) / size * float(px))
			if i >= 0 and j >= 0 and i < px and j < px:
				image.set_pixel(i, j, colour)
	image.save_png(png)
