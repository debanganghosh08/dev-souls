extends SkeletonModifier3D
## Keeps a horse's hooves on the ground they come down on. The clips plant their hooves slower than the horse goes
## (and the walk its hind ones twice as fast as its fore), so every step is made longer or shorter about its middle
## until the hoof on the ground goes back exactly as fast as the horse goes on; the leg is then swung and bent to
## reach it. The hooves of this skeleton hang from its root and not from the shins, so they are simply moved.

const Arm := preload("res://scripts/systems/offhand_arm.gd")

## Per clip, fore legs then hind: metres a second the planted hoof makes at the clip's own rate, the middle of its
## time on the ground (metres behind the horse's middle), and half the length of it. Measured on the horse at its size.
const STEPS := {
	&"Walk": [[0.97, -0.65, 0.22], [1.9, 0.57, 0.36]],
	&"Gallop": [[3.4, -0.58, 0.17], [4.7, 0.42, 0.43]],
}
const LONGEST := 2.0
const SHORTEST := 0.45
const EASE := 5.0
const FORE: Array[String] = ["FrontUpperLeg", "FrontLowerLeg", "IKFrontLeg"]
const HIND: Array[String] = ["BackLeg", "BackUpperLeg", "BackLowerLeg", "IKBackLeg"]

## The frame the legs go in: metres, -Z ahead. Set by the horse, with what it does now.
var frame: Node3D = null
var _legs: Array[PackedInt32Array] = []
var _now: Array = [Vector3(1.0, 0.0, 0.2), Vector3(1.0, 0.0, 0.2)]
var _share: float = 0.0
var _wanted: float = 0.0


## False when the rig has not these legs; the modifier then does nothing.
func bind(skeleton: Skeleton3D, body: Node3D) -> bool:
	frame = body
	for names: Array[String] in [FORE, HIND]:
		for side: String in ["L", "R"]:
			var leg := PackedInt32Array()
			for name: String in names:
				leg.append(Arm.find_bone(skeleton, name, side))
			if leg.has(-1):
				_legs.clear()
				return false
			_legs.append(leg)
	active = false
	return true


## How much longer a step has to be: [fore, hind], for a clip played at `rate` under a horse going `speed`. Pure.
static func lengthen(clip: StringName, speed: float, rate: float) -> Vector2:
	if not STEPS.has(clip) or rate <= 0.0 or speed <= 0.0:
		return Vector2.ONE
	var rows: Array = STEPS[clip]
	return Vector2(clampf(speed / (rate * float(rows[0][0])), SHORTEST, LONGEST), clampf(speed / (rate * float(rows[1][0])), SHORTEST, LONGEST))


## Where a hoof at `z` goes, for a step `by` times as long about `middle`, planted within `half` of it. What it does
## in the air beyond that is drawn in by as much, or the legs would fly out in front. Pure.
static func place(z: float, by: float, middle: float, half: float) -> float:
	var off: float = z - middle
	var planted: float = clampf(off, -half, half)
	return middle + planted * by + (off - planted) / maxf(by, 1.0)


## Once a tick from the horse.
func go(clip: StringName, speed: float, rate: float, delta: float) -> void:
	if _legs.is_empty():
		return
	_wanted = 1.0 if STEPS.has(clip) else 0.0
	_share = move_toward(_share, _wanted, delta * EASE)
	active = _share > 0.0
	if _wanted > 0.0:
		var by: Vector2 = lengthen(clip, speed, rate)
		for i: int in 2:
			var row: Array = STEPS[clip][i]
			_now[i] = (_now[i] as Vector3).lerp(Vector3(by[i], float(row[1]), float(row[2])), minf(delta * EASE * 2.0, 1.0))


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or frame == null or not frame.is_inside_tree():
		return
	var to_frame: Transform3D = frame.global_transform.affine_inverse() * skeleton.global_transform
	for i: int in _legs.size():
		var step: Vector3 = _now[i / 2]
		_reach(skeleton, to_frame, _legs[i], step)


func _reach(skeleton: Skeleton3D, to_frame: Transform3D, leg: PackedInt32Array, step: Vector3) -> void:
	var last: int = leg[leg.size() - 1]
	var ankle: Vector3 = Arm._at(skeleton, to_frame, last)
	var to: Vector3 = ankle
	to.z = lerpf(ankle.z, place(ankle.z, step.x, step.y, step.z), _share)
	if absf(to.z - ankle.z) < 0.002:
		return
	# the whole leg swings from the hip, then its last two bones make up the length
	_aim(skeleton, to_frame, leg[0], ankle, to)
	var turned: Vector3 = Arm._at(skeleton, to_frame, leg[0])
	turned += (to - turned).normalized() * turned.distance_to(ankle)
	var upper: int = leg[leg.size() - 3]
	var lower: int = leg[leg.size() - 2]
	var top: Vector3 = Arm._at(skeleton, to_frame, upper)
	var knee: Vector3 = Arm._at(skeleton, to_frame, lower)
	var line: Vector3 = (turned - top).normalized()
	var pole: Vector3 = (knee - top) - line * (knee - top).dot(line)
	var bend: Vector3 = Arm.solve_elbow(top, to, top.distance_to(knee), knee.distance_to(turned), pole)
	_aim(skeleton, to_frame, upper, knee, bend)
	_aim(skeleton, to_frame, lower, Arm._at(skeleton, to_frame, lower) + (turned - knee), to)
	var pose: Transform3D = skeleton.get_bone_global_pose(last)
	pose.origin = to_frame.affine_inverse() * to
	skeleton.set_bone_global_pose(last, pose)


# Turns `bone` so that what it holds at `tip` lies on the line through `to`.
func _aim(skeleton: Skeleton3D, to_frame: Transform3D, bone: int, tip: Vector3, to: Vector3) -> void:
	var origin: Vector3 = Arm._at(skeleton, to_frame, bone)
	var now: Vector3 = (tip - origin).normalized()
	var want: Vector3 = (to - origin).normalized()
	if now.length_squared() > 0.5 and want.length_squared() > 0.5 and now.dot(want) > -0.9999:
		Arm._rotate(skeleton, to_frame, bone, Basis(Quaternion(now, want)))
