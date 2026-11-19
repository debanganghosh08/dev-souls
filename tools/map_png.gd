extends SceneTree
## Save the map's land picture as a PNG, headless: no window, no renderer, no GPU.
##
## The full-screen map is a MapRelief (an Image sampled from the Heightfield on the CPU) with the roads,
## the river and pond shapes, the building dots and the names drawn over it by MapView. This tool builds
## that MapRelief exactly as MapPanel does -- same area, same pixel count, same span -- and writes its
## Image out, so the ground, the coast, the sea and the islands can be looked at without running the game.
##
## **It is the relief only.** Roads, the smooth river ribbon and pond disc, building dots, names, the
## compass and the player arrow are canvas drawing and need a renderer; they are not in this picture. The
## river and the pond do appear, as the pixels the relief itself found wet. For the map as the player
## sees it, with everything on it, use tools/shot.gd's approach with a real renderer instead.
##
## North is up, as on the map. One pixel is `span / px` metres (4.27 m at the shipped 480 px over
## 2,048 m); `--scale` enlarges the saved file without smoothing, so pixels stay honest squares.
##
##   GODOT --headless --path . --script tools/map_png.gd -- --out <file.png> [--scale N] [--area vale]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = _arg(args, "--out", "user://map.png")
	var scale: int = clampi(int(_arg(args, "--scale", "1")), 1, 8)
	var area_name: String = _arg(args, "--area", "vale")
	var world: Dictionary = MapPanel.gather(area_name)
	if (world["area"] as Dictionary).is_empty():
		push_error("map_png: no area file for '%s'" % area_name)
		quit(1)
		return
	# The span is read off a MapPanel rather than repeated here, so this cannot drift from the game.
	var panel := MapPanel.new()
	var span: float = panel.full_span
	panel.free()
	var relief: MapRelief = MapRelief.create(world["area"], area_name, MapRelief.DEFAULT_PX, span)
	var started: int = Time.get_ticks_msec()
	relief.build_all()
	var built_ms: int = Time.get_ticks_msec() - started
	var image: Image = relief.image.duplicate()
	if scale > 1:
		image.resize(relief.px * scale, relief.px * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = image.save_png(out)
	if err != OK:
		push_error("map_png: could not write %s (error %d)" % [out, err])
		quit(1)
		return
	print("map_png: %s  %d x %d px, %.0f m across, %.2f m per relief pixel, built in %d ms"
			% [ProjectSettings.globalize_path(out), image.get_width(), image.get_height(), span,
			relief.metres_per_pixel(), built_ms])
	quit(0)


func _arg(args: PackedStringArray, name: String, fallback: String) -> String:
	var at: int = args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
