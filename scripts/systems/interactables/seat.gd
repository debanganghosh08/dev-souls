extends Interactable
## A place to sit: a couch, a chair, a bench by the fire. The node stands on the floor under the sitter, its +Z the way
## they look. Whoever sits is held there (their body's physics rest) with the camera drawn in before them; any key that
## would move them stands them up again where they came from. The player's own script knows nothing of it.

const SitPose := preload("res://scripts/systems/interactables/sit_pose.gd")
const LEAVE: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"dodge", &"attack_light", &"attack_heavy"]
const CLOSE := 2.5

@export var stand_prompt: String = "Stand up"
## How high the seat is, for a figure that has to be bent by hand.
@export var height: float = 0.46

var _sitter: Node3D = null
var _from: Transform3D
var _reach: float = 0.0
var _pose_kept: Node = null


func _ready() -> void:
	super()
	set_process(false)


func is_taken() -> bool:
	return _sitter != null and is_instance_valid(_sitter)


func prompt_text() -> String:
	return stand_prompt if is_taken() else super()


func _on_interact(who: Node) -> void:
	if is_taken():
		stand_up()
	elif who is Node3D and who.has_method(&"warp"):
		_sit(who as Node3D)


func _sit(who: Node3D) -> void:
	_sitter = who
	_from = who.global_transform if who.is_inside_tree() else who.transform
	var here: Transform3D = global_transform if is_inside_tree() else transform
	var yaw: float = here.basis.get_euler().y + PI
	who.call(&"warp", here.origin, yaw)
	who.set_physics_process(false)
	if who.has_signal(&"damaged") and not who.is_connected(&"damaged", _on_hurt):
		who.connect(&"damaged", _on_hurt)
	var rig: Node3D = who.call(&"get_camera_rig") if who.has_method(&"get_camera_rig") else null
	if rig != null and rig.get(&"distance") != null:
		_reach = float(rig.get(&"distance"))
		rig.set(&"distance", minf(_reach, CLOSE))
		rig.rotation.y = yaw + PI * 0.86
		rig.call(&"snap_to_target")
	_pose_kept = SitPose.on(who, height)
	set_process(true)


func stand_up(back: bool = true) -> void:
	var who: Node3D = _sitter
	_sitter = null
	set_process(false)
	if who == null or not is_instance_valid(who):
		return
	if _pose_kept != null and is_instance_valid(_pose_kept):
		_pose_kept.call(&"let_go")
	_pose_kept = null
	if who.has_signal(&"damaged") and who.is_connected(&"damaged", _on_hurt):
		who.disconnect(&"damaged", _on_hurt)
	var rig: Node3D = who.call(&"get_camera_rig") if who.has_method(&"get_camera_rig") else null
	if rig != null and _reach > 0.0:
		rig.set(&"distance", _reach)
	if back:
		var look: float = rig.rotation.y if rig != null else 0.0
		who.call(&"warp", _from.origin, _from.basis.get_euler().y)
		if rig != null: # what they were looking at stays before them
			rig.rotation.y = look
			rig.call(&"snap_to_target")
	who.set_physics_process(true)


func _process(_delta: float) -> void:
	if not is_taken():
		set_process(false)
		return
	if _game != null and _game.state != _game.State.PLAYING:
		if _game.state != _game.State.PAUSED:
			stand_up(false)
		return
	for action: StringName in LEAVE:
		if Input.is_action_just_pressed(action):
			stand_up()
			return


func _on_hurt(_amount: float, _by: Node) -> void:
	stand_up()


func _exit_tree() -> void:
	if is_taken():
		stand_up()
