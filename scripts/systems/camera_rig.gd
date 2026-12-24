extends Node3D
class_name CameraRig
## Third-person orbit camera. The rig is top_level so it follows the target's position but never its rotation.
## Yaw lives on the rig, pitch on the spring arm; the arm pulls the camera in when world geometry is behind.

@export var mouse_sensitivity: float = 0.0025
@export var pitch_min_deg: float = -70.0
@export var pitch_max_deg: float = 25.0
@export var distance: float = 4.2
@export var height: float = 1.6
@export var follow_lag: float = 12.0
@export var invert_y: bool = false
@export var start_pitch_deg: float = -12.0
@export var target_path: NodePath = ^".."
## Metres the camera stands to the right of the player, so that whoever is in front is not hidden behind their back.
@export var shoulder: float = 0.42
@export_group("Holding an enemy")
@export var held_shoulder: float = 0.78
@export var held_distance: float = 3.9
@export var held_pitch_deg: float = -10.0
@export var held_turn: float = 7.5
## A runtime cap under pitch_max_deg, set by the player while swimming (PlayerSwim.swim_pitch_max_deg): a
## pitch above zero puts the camera below its pivot, and the pivot sits a hand over the water then, so the
## camera would look up from under the surface. INF means no cap. Re-applied every frame with the tuning.
var pitch_ceiling_deg: float = INF

@onready var _arm: SpringArm3D = %SpringArm
@onready var _camera: Camera3D = %Camera

var _target: Node3D
var _game: Node
var _pitch: float = 0.0
var _held: Node3D
var _held_height: float = 1.1
var _hold: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.0
var _shake_time_left: float = 0.0


func _ready() -> void:
	top_level = true
	_target = get_node_or_null(target_path) as Node3D
	_pitch = deg_to_rad(start_pitch_deg)
	_arm.rotation.x = _pitch
	_apply_tuning()
	snap_to_target()
	_game = get_node_or_null(^"/root/Game")
	if _game != null:
		_game.connect(&"state_changed", _on_game_state_changed)
	_update_mouse_mode()


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion == null or _held != null:
		return
	rotation.y = wrapf(rotation.y - motion.relative.x * mouse_sensitivity, -PI, PI)
	var vertical_sign: float = 1.0 if invert_y else -1.0
	_pitch = clampf(
		_pitch + motion.relative.y * mouse_sensitivity * vertical_sign,
		deg_to_rad(pitch_min_deg),
		deg_to_rad(pitch_max_deg)
	)
	_arm.rotation.x = _pitch


func _process(delta: float) -> void:
	_apply_tuning()
	if _target != null:
		global_position = global_position.lerp(_target.global_position, minf(follow_lag * delta, 1.0))
	_follow_held(delta)
	_update_shake(delta)


## Keeps `target` in the picture until told to hold null. `height` is that of its chest over its feet.
func hold(target: Node3D, height: float) -> void:
	_held = target
	_held_height = maxf(height, 0.3)


func held() -> Node3D:
	return _held


func _follow_held(delta: float) -> void:
	if _held != null and not is_instance_valid(_held):
		_held = null
	_hold = move_toward(_hold, 1.0 if _held != null else 0.0, delta * 3.0)
	if _held == null or _target == null:
		return
	var to: Vector3 = _held.global_position - global_position
	var away: float = Vector2(to.x, to.z).length()
	if away < 0.2:
		return
	var ease: float = minf(held_turn * delta, 1.0)
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), ease)
	_pitch = lerpf(_pitch, held_pitch(away, to.y + _held_height - height, held_pitch_deg), ease)
	_arm.rotation.x = _pitch


## Looks down on a fight on level ground and up at whatever stands taller or higher, never past the limits.
static func held_pitch(away: float, rise: float, level_deg: float) -> float:
	return clampf(deg_to_rad(level_deg) + atan2(rise, away + 4.0), deg_to_rad(-38.0), deg_to_rad(14.0))


func get_yaw() -> float:
	return rotation.y


func snap_to_target() -> void:
	if _target != null:
		global_position = _target.global_position


func add_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(duration, 0.001)
	_shake_time_left = _shake_duration


# Re-applied every frame so the owner can tune distance/height live in the remote inspector.
func _apply_tuning() -> void:
	var by: float = smoothstep(0.0, 1.0, _hold)
	_arm.spring_length = lerpf(distance, held_distance, by)
	_arm.position = Vector3(lerpf(shoulder, held_shoulder, by), height, 0.0)
	var capped: float = clamped_pitch(_pitch, pitch_max_deg, pitch_ceiling_deg)
	if capped != _pitch:
		_pitch = capped
		_arm.rotation.x = _pitch


## The pitch (radians) allowed under both the tuning's maximum and the runtime ceiling; pure, for tests.
static func clamped_pitch(pitch: float, max_deg: float, ceiling_deg: float) -> float:
	return minf(pitch, deg_to_rad(minf(max_deg, ceiling_deg)))


func _update_shake(delta: float) -> void:
	if _shake_time_left <= 0.0:
		return
	_shake_time_left = maxf(_shake_time_left - delta, 0.0)
	# Camera offsets are untouched by SpringArm3D, so the shake survives the arm's per-tick repositioning.
	var amplitude: float = _shake_strength * (_shake_time_left / _shake_duration)
	_camera.h_offset = randf_range(-amplitude, amplitude)
	_camera.v_offset = randf_range(-amplitude, amplitude)
	if _shake_time_left == 0.0:
		_shake_strength = 0.0
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0


func _on_game_state_changed(_old: int, _new: int) -> void:
	_update_mouse_mode()


func _update_mouse_mode() -> void:
	# Headless runs (tests, CI) have no window to capture the mouse in; touching the mouse mode there
	# is at best pointless, so bail out before any Input.mouse_mode write.
	if DisplayServer.get_name() == "headless" or not DisplayServer.window_can_draw():
		return
	var playing: bool = _game != null and _game.state == _game.State.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if playing else Input.MOUSE_MODE_VISIBLE
