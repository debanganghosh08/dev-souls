extends RefCounted
## W33. The feet of a dancer: on each beat one of them is lifted and set down where she will be standing, and until its
## next turn it does not move at all, whatever the body above it does. Pure: given the time and where she stands, it
## answers with two places on the ground, so a test can walk it through a dance. Left foot on even beats.

const AIR := 0.72 ## of a beat a foot is in the air
const PIVOT := 0.5 ## radians a standing foot stays behind the body before it turns on the ball of it
const TOO_FAR := 0.42 ## a foot left this far behind is set down again at once (she was put elsewhere)

## Where each foot stands under her when she stands: x to her right, z ahead, metres; and how far it is turned out.
var rest: Array[Vector3] = [Vector3(-0.1, 0.0, 0.0), Vector3(0.1, 0.0, 0.0)]
var lift: float = 0.04
var _down: Array[Transform3D] = []
var _from: Array[Transform3D] = []
var _beat: int = -1


static func flat(at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), at)


func _home(where: Transform3D, foot: int) -> Transform3D:
	return where * Transform3D(Basis.IDENTITY, Vector3(rest[foot].x, 0.0, -rest[foot].z))


func place(where: Transform3D) -> void:
	_down = [_home(where, 0), _home(where, 1)]
	_from = _down.duplicate()
	_beat = -1


## `where`: she herself on the ground, -z ahead. `soon`: the same as it will be when this step is over.
func step(beat: float, where: Transform3D, soon: Transform3D) -> Array[Transform3D]:
	if _down.is_empty():
		place(where)
	for i: int in 2: # down a step or up a bank the feet go with her, not after her in one jump
		_down[i].origin.y = where.origin.y
		_from[i].origin.y = where.origin.y
	var now: int = floori(beat)
	var foot: int = posmod(now, 2)
	if now != _beat:
		if _beat >= 0: # whatever was in the air is down
			_from = _down.duplicate()
		_beat = now
	var out: Array[Transform3D] = _down.duplicate()
	var t: float = (beat - float(now)) / AIR
	if t < 1.0:
		var to: Transform3D = _home(soon, foot)
		var s: float = smoothstep(0.0, 1.0, t)
		var at: Transform3D = _from[foot].interpolate_with(to, s)
		_down[foot] = at
		at.origin += Vector3.UP * lift * sin(PI * t) * sin(PI * t)
		out[foot] = at
	for i: int in 2:
		var behind: float = wrapf(where.basis.get_euler().y - _down[i].basis.get_euler().y, -PI, PI)
		if absf(behind) > PIVOT:
			_down[i].basis = Basis(Vector3.UP, behind - signf(behind) * PIVOT) * _down[i].basis
			out[i].basis = _down[i].basis
		if out[i].origin.distance_to(_home(where, i).origin) > TOO_FAR:
			_down[i] = _home(where, i)
			_from[i] = _down[i]
			out[i] = _down[i]
	return out
