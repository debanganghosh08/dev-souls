extends SceneTree
## The reviewer's stage (W26-Q): films one woman in the game's own renderer and grading (sky.tscn's environment), before a
## pale backdrop in soft light from the front, or under the real sky. T/w26q/turn.ps1 writes the job and makes the video.
##   run.ps1 -Gpu -Extra --script tools/look/turn.gd --fixed-fps 30 -- --job <job.json> --out <dir>
## job = {"id": "aurora" (names her clothes in women_modern.json, `named` first), "outfit": n or an outfit's id, "dye", "accent",
##   "look": {...} (else that of data/women/*.json), "size": [1080, 1350], "sky": false, "hide": ["H_Hair"] (parts left out, by how their names begin), "segments": [{"name", "frames" (1: a
##   still), "clip": "Stand", "t": 0.1, "turn": [from, to], "eye", "eye_to", "target", "fov", "hour", "seat": height, "hold": bool, "unseen": bool, "act": [names]}]}
## Every frame is exactly 1/30 s of clip, turn and shader time. `act`: "blink", "smile", ... are driven where a blend shape or a
## shader number of that name exists; where none does it is printed as missing and nothing is put in its place.

const Wear := preload("res://scripts/systems/modern_wear.gd")
const STEP := 1.0 / 30.0
const SETTLE := 24
const REST_MS := 30 # a rest per frame keeps the laptop cool; the clip still moves by STEP
var _stage: SubViewport
var _cam: Camera3D
var _sky: Node
var _woman: Node3D
var _seat: MeshInstance3D


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = args[args.find("--out") + 1]
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--job") + 1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.get_node(^"SaveGame").call(&"use_slot_path", "user://turn_slot.json")
	var size: Array = job.get("size", [1080, 1350])
	root.disable_3d = true # only the stage below is drawn
	_stage = SubViewport.new()
	_stage.size = Vector2i(int(size[0]), int(size[1]))
	GraphicsQuality.apply(GraphicsQuality.Tier.HIGH, _stage) # as the player sees her: FSR2, no MSAA, no TAA
	_stage.use_debanding = root.use_debanding
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_stage)
	_cam = Camera3D.new()
	_stage.add_child(_cam)
	_set_stage(bool(job.get("sky", false)))
	var look: Dictionary = _look(job)
	_woman = Wear.build(look, str(job.get("id", "turn")), {})
	_woman.scale = Vector3.ONE * float(look.get("scale", 1.0))
	_stage.add_child(_woman)
	for start: String in job.get("hide", []):
		for node: Node in _woman.find_children(start + "*", "MeshInstance3D", true, false):
			(node as MeshInstance3D).layers = 0 # not `visible`: that belongs to the hero's own levels
			(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tell(look)
	var anim: CastAnim = CastAnim.of(_woman, str(look["model"]))
	await _frames(20)
	for segment: Dictionary in job["segments"]:
		await _film(segment, anim, out_dir)
	print("shot done")
	quit(0)


## Her look: said outright, or the one of the cast; over it the outfit she is asked in.
func _look(job: Dictionary) -> Dictionary:
	var id: String = str(job.get("id", ""))
	var look: Dictionary = (job.get("look", {}) as Dictionary).duplicate(true)
	if look.is_empty():
		for file: String in DirAccess.get_files_at("res://data/women"):
			var said: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/women/" + file))
			if said is Dictionary and (said.get("women", {}) as Dictionary).has(id):
				look = (said["women"][id]["look"] as Dictionary).duplicate(true)
	var asked: String = str(job.get("outfit", "0"))
	var sets: Array = (Wear.who().get("named", {}) as Dictionary).get(id, [(Wear.who().get("women", {}) as Dictionary).get(id, {})])
	var worn: Dictionary = {"outfit": asked}
	if asked.is_valid_int():
		worn = (sets[clampi(int(asked), 0, sets.size() - 1)] as Dictionary).duplicate()
	worn.merge(job.get("worn", {}), true)
	look["modern"] = str(worn.get("outfit", "")) # one the book does not know ("old") leaves her in her dress
	for key: String in ["dye", "accent"]:
		look.erase(key)
		if worn.has(key):
			look[key] = worn[key]
	return look


func _film(v: Dictionary, anim: CastAnim, out_dir: String) -> void:
	var count: int = int(v.get("frames", 1)) # 1: a still
	var clip: String = str(v.get("clip", "Stand"))
	if _sky != null and v.has("hour"):
		root.get_node(^"Game").set(&"time_of_day", float(v["hour"]))
		_sky.call(&"_apply", float(v["hour"]))
	if anim == null or anim.resolve(clip) == &"":
		print("LOOK %s MISSING clip %s" % [v["name"], clip])
	else:
		anim.restart(clip, 1.0, 0.0)
		anim._loops = true
		anim.advance(anim.length_of(clip) * float(v.get("t", 0.1)))
	_seat.visible = v.has("seat")
	if _seat.visible:
		(_seat.mesh as BoxMesh).size = Vector3(0.44, float(v["seat"]), 0.36)
		_seat.position = Vector3(0.0, float(v["seat"]) * 0.5, float(v.get("seat_z", -0.12)))
	var turn: Array = v.get("turn", [0.0, 0.0])
	_cam.fov = float(v.get("fov", 20.0))
	_cam.global_position = Vector3(v["eye"][0], v["eye"][1], v["eye"][2])
	_cam.look_at(Vector3(v["target"][0], v["target"][1], v["target"][2]), Vector3.UP)
	_cam.make_current()
	_pose(turn, 0.0)
	await _frames(SETTLE)
	var acts: Array = v.get("act", [])
	var able: Array = acts.filter(func(act: String) -> bool: return _drive(act, 0.0) > 0)
	if not acts.is_empty():
		print("LOOK %s can %s of %s" % [v["name"], able, acts]) # one still is enough of a face that can do nothing
		count = count if not able.is_empty() else 1
	for i: int in count:
		if i > 0:
			_pose(turn, float(i) / count) # a full turn closes on itself
			if v.has("eye_to"): # the camera walks
				_cam.global_position = Vector3(v["eye"][0], v["eye"][1], v["eye"][2]).lerp(Vector3(v["eye_to"][0], v["eye_to"][1], v["eye_to"][2]), float(i) / count)
			if anim != null and not bool(v.get("hold", false)): # hold: nothing moves, to see flicker
				anim.advance(STEP)
		for k: int in acts.size(): # one after the other, each up and down again
			var u: float = float(i) / count * acts.size() - k
			_drive(str(acts[k]), sin(PI * u) if u > 0.0 and u < 1.0 else 0.0)
		await RenderingServer.frame_post_draw
		OS.delay_msec(REST_MS)
		var picture: Image = _stage.get_texture().get_image()
		if not v.get("unseen", false): picture.save_jpg("%s/%s.jpg" % [out_dir, str(v["name"]) if count == 1 else "%s_%04d" % [v["name"], i]], 0.94)
	print("LOOK %s %d frames at %s, drawn: %d triangles, %d draws, %d MB of textures" % [v["name"], count, _stage.size,
			_stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
			_stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576])


func _pose(turn: Array, share: float) -> void:
	_woman.rotation.y = deg_to_rad(lerpf(float(turn[0]), float(turn[1]), share))
	_seat.get_parent().rotation = _woman.rotation


## Sets every blend shape and shader number whose name holds `act`; -> how many there are.
func _drive(act: String, much: float) -> int:
	var found: int = 0
	for node: Node in _woman.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		for k: int in part.get_blend_shape_count():
			if String((part.mesh as ArrayMesh).get_blend_shape_name(k)).to_lower().contains(act):
				part.set_blend_shape_value(k, much)
				found += 1
		for s: int in part.mesh.get_surface_count():
			var made: ShaderMaterial = part.get_surface_override_material(s) as ShaderMaterial
			for number: Dictionary in (made.shader.get_shader_uniform_list() if made != null else []):
				if String(number["name"]).to_lower().contains(act):
					made.set_shader_parameter(StringName(str(number["name"])), much)
					found += 1
	return found


func _tell(look: Dictionary) -> void:
	var triangles: int = 0
	var draws: int = 0
	var names: PackedStringArray = []
	for node: Node in _woman.find_children("*", "MeshInstance3D", true, false):
		if not (node as MeshInstance3D).is_visible_in_tree(): # a heroine's plain parts, out of sight
			continue
		triangles += (node as MeshInstance3D).mesh.get_faces().size() / 3
		draws += (node as MeshInstance3D).mesh.get_surface_count()
		names.append(String(node.name))
	print("LOOK wears %s (asked %s): %d triangles, %d draws: %s" % [_woman.get_meta(&"modern", "her old dress"), look.get("modern", ""), triangles, draws, ", ".join(names)])


## The game's own environment. For the studio only its backdrop is pale and its fog off; grading, SSAO, SSIL and glow stay.
func _set_stage(outdoors: bool) -> void:
	var sky: Node = (load("res://scenes/environment/sky.tscn") as PackedScene).instantiate()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.24, 0.23, 0.19) if outdoors else Color(0.62, 0.62, 0.63)
	paint.roughness = 1.0
	var chair := Node3D.new()
	_stage.add_child(chair)
	_seat = MeshInstance3D.new()
	_seat.mesh = BoxMesh.new()
	_seat.material_override = paint
	chair.add_child(_seat)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(120, 120)
	ground.material_override = paint
	_stage.add_child(ground)
	if outdoors:
		_sky = sky
		_stage.add_child(sky)
		sky.set(&"paused", true)
		return
	var env := (sky.get_node(^"WorldEnvironment") as WorldEnvironment).environment.duplicate() as Environment
	sky.free()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.86, 0.87)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.94, 0.95, 1.0)
	env.ambient_light_energy = 0.40
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	_cam.environment = env
	# a big soft lamp before her and a little to one side, a weak one from the other, a faint rim from behind
	for spot: Array in [[Vector3(-24.0, 24.0, 0.0), 0.85, true], [Vector3(-8.0, -48.0, 0.0), 0.30, false], [Vector3(-35.0, 165.0, 0.0), 0.35, false]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = spot[0]
		lamp.light_energy = spot[1]
		lamp.shadow_enabled = spot[2]
		lamp.directional_shadow_max_distance = 14.0
		lamp.light_color = Color(1.0, 0.975, 0.95)
		_stage.add_child(lamp)


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame
		OS.delay_msec(REST_MS)
