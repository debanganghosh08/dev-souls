extends SceneTree
## Load a level with a real renderer, point a free camera at a few places and save a PNG of each.
##
## Everything else in tools/ reads the world headless, which is cheap and sees no pixels. Two things
## can only be checked by drawing: whether a shader compiles on a real driver (a GDSL typo prints to
## stderr and nothing else fails -- the whole suite passes, because nothing compiles a shader headless)
## and whether a surface is actually drawn once it has (a discard that takes everything looks exactly
## like a shader that works). S0-W3's sea discard is both of those risks at once, and because the river
## shares that shader, a failure means no water draws anywhere.
##
## Not for looking at the game: it has no sun warm-up and does not move the player. It answers
## "did this draw at all", and it is deliberately small and short so it barely touches the GPU.
##
## **It shows bare ground away from the spawn.** Sites and forest stream around the PLAYER, not around
## this camera, so a view more than the build radius (370 m for sites) from the spawn has nothing built
## in it -- the ground and water are there, the things standing on them are not. Teleporting the player
## to the subject first was tried and hung: a 400 m jump asks the streamer to rebuild everything at a
## 4 ms per frame budget, and it had not finished after 180 s. If you need a far subject in frame, raise
## the level's stream radii for the run instead, or settle for what the headless tools can measure.
##
##   GODOT --path . --script tools/shot.gd --resolution 960x540 --max-fps 20 -- --out <dir> [--frames N]
##
## Add a view by appending to VIEWS: a name, the camera's world position, and what it looks at.
##
## **A one-off study without editing this file (S1-N).** Set the environment variable SHOT_STUDY to the
## path of a script with `func run(tree: SceneTree, level: Node, cam: Camera3D, out_dir: String) -> void`
## and it is awaited after the settle INSTEAD of the views below: the same single capped run, with the
## level loaded and a camera to point. S1-N used it to set the clock to midnight, photograph the old and
## new night palettes side by side and time the carried torch's light with and without shadows.

const LEVEL: String = "res://scenes/levels/vale.tscn"

## Each view is [name, eye, target]. Chosen to put one known-answer question in each frame.
const VIEWS: Array = [
	# The river where the skiff is moored, from the bank. The river is the only water the player can reach
	# in Sprint 0, so "does water draw" is answered here. The hull itself is 435 m from the spawn and so
	# is not streamed in -- see the note above.
	["river", Vector3(112.0, 0.5, -278.0), Vector3(106.4, -4.6, -290.4)],
	# Down at the Mirror Pond from over the basin. Two answers in one frame: the pond's own surface draws,
	# and the sea plane 0.39 m under this ground does not show through it.
	["pond", Vector3(0.0, 26.0, 46.0), Vector3(0.0, -11.5, 0.0)],
	# Outside the ridge, above the coast. The sea is discarded within 526 m of the origin, so this is the
	# one view that says whether it is drawn past that line.
	["coast", Vector3(-430.0, 60.0, -430.0), Vector3(-620.0, -12.0, -620.0)],
]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = _arg(args, "--out", "user://shots")
	var settle: int = int(_arg(args, "--frames", "90"))
	DirAccess.make_dir_recursive_absolute(out_dir)

	var packed: PackedScene = load(LEVEL) as PackedScene
	if packed == null:
		push_error("shot: cannot load %s" % LEVEL)
		quit(1)
		return
	var level: Node = packed.instantiate()
	root.add_child(level)

	var cam := Camera3D.new()
	cam.far = 4000.0
	root.add_child(cam)
	cam.make_current()

	# One settle for the whole run (streaming, lights, the first shader compiles), then one short wait
	# per view so each has its own frames to finish in.
	await _frames(settle)
	var study_path: String = OS.get_environment("SHOT_STUDY")
	if study_path != "":
		var study: GDScript = load(study_path) as GDScript
		if study == null:
			push_error("shot: cannot load study %s" % study_path)
			quit(1)
			return
		await (study.new() as Object).call(&"run", self, level, cam, out_dir)
		print("shot done")
		quit(0)
		return
	for view: Array in VIEWS:
		cam.global_position = view[1] as Vector3
		cam.look_at(view[2] as Vector3, Vector3.UP)
		await _frames(12)
		var img: Image = root.get_texture().get_image()
		if img == null:
			push_error("shot: no frame for %s" % view[0])
			continue
		var path: String = "%s/%s.png" % [out_dir, view[0]]
		var err: int = img.save_png(path)
		print("shot %s -> %s (%s) err=%d" % [view[0], path, img.get_size(), err])
	print("shot done")
	quit(0)


## Wait n drawn frames. `process_frame` fires once per rendered frame, so this is frames and not time.
func _frames(n: int) -> void:
	for _i: int in maxi(n, 1):
		await (self as SceneTree).process_frame


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at: int = args.find(key)
	return str(args[at + 1]) if at >= 0 and at + 1 < args.size() else fallback
