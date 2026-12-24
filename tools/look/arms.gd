extends SceneTree
## A turntable for the arms built by tools/build_arms.py: real sky and hour, a patch of ground, no level. The glb files
## are read straight from disk, so a fresh bake shows without an import. Run through tools/look/arms.ps1.
## env ARMS = names, comma-separated ("all" for every one; an item id
## for one that looks another way; who:castle_guard for somebody and what they carry), ARMS_VIEWS = which of whole, grip, head, back, edge;
## ARMS_HOUR; ARMS_SHADE=1 looks from the side away from the sun; ARMS_IMPORTED=1 takes the imported scenes;
## ARMS_GLOW = how hot the coals are; ARMS_CLIP and ARMS_AT = what somebody is doing, and how far into it.

const Arms := preload("res://scripts/systems/arms_look.gd")
const Models := preload("res://scripts/systems/item_models.gd")
const DIR := "res://assets/models/arms/"
const LIFT := Vector3(0, 1.4, 0)

var _cam := Camera3D.new()
var _spin := Node3D.new()


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = args[args.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sky: Node = (load("res://scenes/environment/sky.tscn") as PackedScene).instantiate()
	root.add_child(sky)
	sky.set(&"paused", true)
	root.add_child(_ground())
	root.add_child(_cam)
	root.add_child(_spin)
	_spin.position = LIFT
	var hour: float = float(_env("ARMS_HOUR", "10"))
	root.get_node(^"Game").set(&"time_of_day", hour)
	await _frames(12)
	sky.call(&"_apply", hour)
	var names: PackedStringArray = _env("ARMS", "sword").split(",")
	if names[0] == "all":
		names = []
		for file: String in DirAccess.get_files_at(DIR):
			if file.ends_with(".glb"):
				names.append(file.get_basename())
	for arm: String in names:
		var model: Node3D = _read(arm)
		_spin.add_child(model)
		for view: String in _env("ARMS_VIEWS", "whole,grip,head").split(","):
			if arm.begins_with("who:"):
				_stand_up(model, view)
			else:
				_frame(model, view)
			await _frames(18)
			root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out_dir, arm.trim_prefix("who:"), view], 0.93)
		model.queue_free()
	print("shot done")
	quit(0)


## Somebody of data/enemies.json, npcs.json or villagers.json with what they carry, as "who:castle_guard".
func _person(who: String) -> Node3D:
	var look: Dictionary = EnemyTable.kind(who).get("look", {})
	var idle: String = str((EnemyTable.kind(who).get("clips", {}) as Dictionary).get("idle", "Stand"))
	for book: String in ["npcs", "villagers"]:
		if look.is_empty():
			var said: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % book))
			var person: Dictionary = (said["people"] as Dictionary).get(who, {})
			look = person.get("look", {})
			idle = str(person.get("idle", "Stand"))
	var model: Node3D = CastLook.build(look, "look_" + who, EnemyTable.gear())
	model.scale = Vector3.ONE * float(look.get("scale", 1.0))
	model.ready.connect(func() -> void:
		var anim: CastAnim = CastAnim.of(model, str(look["model"]))
		if anim != null:
			anim.play(_env("ARMS_CLIP", idle), 1.0, 0.0)
			anim.advance(float(_env("ARMS_AT", "0.3"))))
	return model


func _stand_up(model: Node3D, view: String) -> void:
	model.position = -LIFT
	var tall: float = 1.9 * maxf(model.scale.y, 0.9)
	if model.find_child("Held_right", true, false) != null and model.scale.y < 0.9:
		tall = 2.4 # the bone people are built small and drawn tall
	var turn: float = {"whole": 0.5, "back": PI + 0.5, "edge": -1.3}.get(view, -0.5)
	var at := Vector3(0, tall * (0.5 if view != "grip" and view != "head" else 0.55), 0)
	_cam.fov = 30.0
	_cam.global_position = at + Vector3(sin(turn), 0.12, cos(turn)) * tall * (2.3 if view != "grip" and view != "head" else 1.2)
	_cam.look_at(at, Vector3.UP)
	_cam.make_current()


func _read(arm: String) -> Node3D:
	if arm.begins_with("who:"):
		return _person(arm.trim_prefix("who:"))
	if not FileAccess.file_exists(DIR + arm + ".glb"): # an item that looks another way, a scan for one
		var item: Node3D = Models.build(StringName(arm), root.get_node(^"Inventory").call(&"definition", StringName(arm)))
		if not arm.contains("kite") and not arm.contains("lantern"):
			item.rotation.x = PI
		var stand := Node3D.new()
		stand.add_child(item)
		return stand
	if _env("ARMS_IMPORTED", "") == "1":
		var holder := Node3D.new()
		holder.add_child(Arms.part(StringName(arm)))
		return holder
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	doc.append_from_file(ProjectSettings.globalize_path(DIR + arm + ".glb"), state)
	var scene: Node = doc.generate_scene(state)
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var m: ShaderMaterial = Arms.surface(part.get_active_material(0) as BaseMaterial3D)
		m.set_shader_parameter(&"glow", float(_env("ARMS_GLOW", "0")))
		part.material_override = m
	return scene as Node3D


## Long things lie across the picture, point to the right; shields stand up.
func _frame(model: Node3D, view: String) -> void:
	model.transform = Transform3D.IDENTITY
	var box: AABB = Models.bounds(model)
	var flat: bool = box.size.x > 0.5 * box.size.y
	var middle: Vector3 = box.get_center()
	var span: float = maxf(box.size.y, box.size.x * 1.7) * 1.08
	model.transform = Transform3D(Basis(Vector3.BACK, 0.0 if flat else -PI / 2.0), Vector3.ZERO)
	if flat:
		span = maxf(box.size.y * 1.85, box.size.x * 1.05)
	var turn: float = 0.5
	match view:
		"grip":
			middle = Vector3(0, 0.04, 0) if not flat else middle + Vector3(box.size.x, box.size.y, 0) * 0.22
			span = 0.42 if not flat else box.size.x * 0.8
		"head":
			middle.y = box.end.y - minf(0.16, box.size.y * 0.3)
			span = 0.44 if not flat else box.size.x * 0.7
		"back":
			turn += PI
		"edge":
			turn = 1.25
	if flat and view == "head":
		turn = -0.7
	var at: Vector3 = _spin.global_transform * (model.transform * middle)
	var away: Vector3 = Vector3(sin(turn) * 0.55, 0.42, cos(turn)).normalized() if not flat else Vector3(sin(turn), 0.25, cos(turn)).normalized()
	if view == "back" and not flat:
		away = Vector3(-0.2, 0.42, -1).normalized()
	if _env("ARMS_SHADE", "") == "1":
		_spin.rotation.y = PI
	_cam.fov = 28.0
	_cam.global_position = at + away * (span / 1.78 / 2.0 / tan(deg_to_rad(14.0)))
	_cam.look_at(at, Vector3.UP)
	_cam.make_current()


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


static func _env(key: String, fallback: String) -> String:
	var said: String = OS.get_environment(key)
	return said if said != "" else fallback


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame
