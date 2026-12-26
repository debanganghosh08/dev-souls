extends Node
## Tells a cape which way it is carried (W23-D): a hung weight on a spring, dragged by the figure's speed, thrown out
## by its turning and stirred by the wind. A child of the cape's mesh; cape.gdshader does the rest. It never presses
## the cloth against the back: forward is not allowed, and while the figure tumbles, swims or lies the cloth stays put.

const STIFF := 26.0
const DAMP := 5.2
## Slope of the cape for each metre a second, and the most it may have.
const DRAG := 0.105
const MOST := 0.95
const ASIDE := 0.34
const TURNING := 0.055
const JUMP := 3.0

var _mesh: MeshInstance3D = null
var _frame: Node3D = null
var _skeleton: Skeleton3D = null
var _chest: int = -1
var _was := Vector3.ZERO
var _yaw: float = 0.0
var _known: bool = false
var _speed := Vector3.ZERO
var _at := Vector2.ZERO
var _rate := Vector2.ZERO
var _upright: float = 1.0
var _clock: float = 0.0


func _ready() -> void:
	_mesh = get_parent() as MeshInstance3D
	_skeleton = _mesh.get_parent() as Skeleton3D if _mesh != null else null
	_frame = _skeleton
	_chest = _skeleton.find_bone("Chest") if _skeleton != null else -1
	_clock = float(get_instance_id() % 97)


func _process(delta: float) -> void:
	if _mesh == null or _frame == null or delta <= 0.0:
		return
	delta = minf(delta, 0.05)
	_clock += delta
	# the figure faces its armature's -Y or +Z; what is behind it is read from the bones at rest
	var here: Vector3 = _frame.global_position
	var ahead: Vector3 = _forward()
	var yaw: float = atan2(ahead.x, ahead.z)
	if not _known or here.distance_to(_was) > JUMP:
		_was = here
		_yaw = yaw
		_known = true
	var now: Vector3 = (here - _was) / delta
	_speed = _speed.lerp(now, 1.0 - exp(-delta * 12.0))
	var turned: float = wrapf(yaw - _yaw, -PI, PI) / delta
	_was = here
	_yaw = yaw
	var side: Vector3 = Vector3.UP.cross(ahead)
	step(delta, _speed.dot(ahead), _speed.dot(side), turned, _speed.y)
	_send(ahead, side)


## One frame of the swinging. x is back (never forward), y is aside.
func step(delta: float, forward: float, aside: float, turned: float, rising: float = 0.0) -> void:
	var gust: float = 0.030 * sin(_clock * 0.9) + 0.022 * sin(_clock * 2.3 + 1.0)
	var want := Vector2(clampf(forward * DRAG + absf(aside) * 0.03 + maxf(-rising, 0.0) * 0.05, 0.0, MOST) + 0.035 + gust,
			clampf(-aside * DRAG * 0.6 + turned * TURNING, -ASIDE, ASIDE) + gust * 0.7)
	_rate += ((want - _at) * STIFF - _rate * DAMP) * delta
	_at += _rate * delta
	if _at.x < 0.0:
		_at.x = 0.0
		_rate.x = maxf(_rate.x, 0.0)
	_at.x = minf(_at.x, MOST)
	_at.y = clampf(_at.y, -ASIDE, ASIDE)


func slope() -> Vector2:
	return _at


func _send(ahead: Vector3, side: Vector3) -> void:
	_upright = move_toward(_upright, smoothstep(0.35, 0.8, _stands()), 0.12)
	var into: Basis = _mesh.global_basis.inverse()
	var carried: Vector3 = (-ahead * _at.x + side * _at.y) * _upright
	_mesh.set_instance_shader_parameter(&"swing", into * carried)
	_mesh.set_instance_shader_parameter(&"up_metre", into * Vector3.UP)
	_mesh.set_instance_shader_parameter(&"flutter", clampf(0.10 + _speed.length() * 0.085, 0.1, 0.75) * _upright)


# How upright the chest is: 1 standing, 0 lying.
func _stands() -> float:
	if _chest < 0:
		return 1.0
	var pose: Basis = (_skeleton.global_basis * _skeleton.get_bone_global_pose(_chest).basis).orthonormalized()
	var rest: Basis = (_skeleton.global_basis * _skeleton.get_bone_global_rest(_chest).basis).orthonormalized()
	return ((pose * rest.inverse()) * Vector3.UP).y


# The mesh is built facing +Z and up the armature's Z: its own -Y is ahead.
func _forward() -> Vector3:
	var a: Vector3 = _mesh.global_basis * Vector3(0.0, -1.0, 0.0)
	a.y = 0.0
	return a.normalized() if a.length_squared() > 0.000001 else Vector3.FORWARD
