extends Camera3D
## W23-B. The camera of a conversation: eases from wherever the player's camera is to a place over the player's
## shoulder with the speaker's face in the picture, and back again when it is over. It is its own camera, so the rig
## of the player is left exactly as it was.

const IN_SEC := 0.85
const OUT_SEC := 0.5
const FOV := 40.0
const BACK := 1.35
const SIDE := 0.85
const CROWD := 0.8

var _from: Camera3D
var _start: Transform3D
var _start_fov: float = 70.0
var _goal: Transform3D
var _t: float = 0.0
var _dir: float = 0.0
var _who: Node3D
var _player: Node3D
var _height: float = 1.5
var _side: float = 1.0
var _tight: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	top_level = true
	set_process(false)


func begin(player: Node3D, who: Node3D, face_height: float) -> void:
	var now: Camera3D = get_viewport().get_camera_3d()
	if now == null or now == self or player == null or who == null:
		return
	_from = now
	_player = player
	_who = who
	_height = face_height
	_start = now.global_transform
	_start_fov = now.fov
	near = now.near
	far = now.far
	global_transform = _start
	fov = _start_fov
	# over whichever shoulder is free; in a crowd, close in over the player's own head
	_side = 1.0
	_tight = false
	if _blocked(_frame(1.0).origin):
		_side = -1.0
		if _blocked(_frame(-1.0).origin):
			_side = 1.0
			_tight = true
	_goal = _frame(_side)
	_t = 0.0
	_dir = 1.0
	make_current()
	set_process(true)


func end() -> void:
	if _dir == 0.0 and not current:
		return
	_dir = -1.0
	_start = global_transform
	_start_fov = fov
	_t = 0.0
	set_process(true)


func _process(delta: float) -> void:
	if _from == null or not is_instance_valid(_from):
		set_process(false)
		return
	if _dir > 0.0:
		_t = minf(_t + delta / IN_SEC, 1.0)
		# she may still be turning, or taking a step: the face is followed, gently
		var want: Transform3D = _frame(_side) if is_instance_valid(_who) else _goal
		_goal = _goal.interpolate_with(want, minf(delta * 2.0, 1.0))
		var k: float = smoothstep(0.0, 1.0, _t)
		global_transform = _start.interpolate_with(_goal, k)
		fov = lerpf(_start_fov, FOV, k)
		return
	_t = minf(_t + delta / OUT_SEC, 1.0)
	var back: float = smoothstep(0.0, 1.0, _t)
	global_transform = _start.interpolate_with(_from.global_transform, back)
	fov = lerpf(_start_fov, _from.fov, back)
	if _t >= 1.0:
		_from.make_current()
		_dir = 0.0
		set_process(false)


func _frame(side: float) -> Transform3D:
	var head: Vector3 = _player.global_position + Vector3.UP * 1.6
	var face: Vector3 = _who.global_position + Vector3.UP * _height
	var to: Vector3 = face - head
	to.y = 0.0
	var apart: float = maxf(to.length(), 0.6)
	var along: Vector3 = to / apart
	var right: Vector3 = along.cross(Vector3.UP).normalized()
	var eye: Vector3 = head - along * (BACK + maxf(1.5 - apart, 0.0)) + right * SIDE * side + Vector3.UP * 0.14
	if _tight:
		eye = head - along * 0.55 + right * 0.3 * side + Vector3.UP * 0.5
	var aim: Vector3 = face - right * 0.3 * side - Vector3.UP * 0.36
	return Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)


## A wall between the player's head and the eye, or somebody standing where the eye would be.
func _blocked(eye: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.6, eye, 1)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return true
	var face: Vector3 = _who.global_position
	for other: Node in _who.get_parent().get_children():
		var body: Node3D = other as Node3D
		if body == null or body == _who or body == _player or not body.visible:
			continue
		var at: Vector3 = body.global_position
		# in the eye's place, or between the eye and her
		if Vector2(at.x - eye.x, at.z - eye.z).length() < CROWD:
			return true
		var line := Vector2(face.x - eye.x, face.z - eye.z)
		var t: float = clampf(Vector2(at.x - eye.x, at.z - eye.z).dot(line) / maxf(line.length_squared(), 0.01), 0.0, 0.85)
		if (Vector2(eye.x, eye.z) + line * t).distance_to(Vector2(at.x, at.z)) < CROWD * 0.6:
			return true
	return false
