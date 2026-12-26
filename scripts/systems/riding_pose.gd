extends SkeletonModifier3D
## The seat of a rider (W23-E). No clip in the library rides, so the limbs are placed here as player_climb_pose.gd
## places them on a ladder: feet in the stirrups with the knees out round the barrel, hands on the reins in front of
## the pommel, and both moving a little with the horse's stride. The sword arm is let go while a blow is under way.
## Worked in the rider's own frame: metres, origin where the feet would stand, -Z ahead.

const Arm := preload("res://scripts/systems/offhand_arm.gd")
const EASE := 6.0

var body: Node3D = null
var weight: float = 0.0
## 0..1: how much of the right arm is the swing's and not the rein's.
var sword: float = 0.0

var _arms: Array[PackedInt32Array] = []
var _legs: Array[PackedInt32Array] = []
var _spine: int = -1
var _stirrup: Vector3 = Vector3(0.3, 0.21, -0.1)
var _hands: Vector3 = Vector3(0.11, 1.03, -0.3)
var _stride: Vector2 = Vector2.ZERO
var _shin: float = 0.4


static func on(skeleton: Skeleton3D, who: Node3D) -> SkeletonModifier3D:
	if skeleton == null or who == null:
		return null
	var made: SkeletonModifier3D = new()
	made.name = "RidingPose"
	if not made.bind(skeleton, who):
		made.free()
		return null
	skeleton.add_child(made)
	return made


func bind(skeleton: Skeleton3D, who: Node3D) -> bool:
	body = who
	for side: String in ["L", "R"]:
		var arm := PackedInt32Array()
		for bone: String in ["UpperArm", "LowerArm", "Wrist"]:
			arm.append(Arm.find_bone(skeleton, bone, side))
		var leg := PackedInt32Array()
		for bone: String in ["UpperLeg", "LowerLeg", "Foot"]:
			leg.append(Arm.find_bone(skeleton, bone, side))
		if arm.has(-1) or leg.has(-1):
			return false
		_arms.append(arm)
		_legs.append(leg)
	return true


## Once a frame from the animator. `mount` is the horse (anything with `saddle` and `stride`) or null on foot.
func follow(mount: Node, swinging: bool, delta: float) -> void:
	var up: bool = mount != null and mount.has_method(&"saddle")
	weight = move_toward(weight, 1.0 if up else 0.0, delta * EASE)
	sword = move_toward(sword, 1.0 if swinging else 0.0, delta * 9.0)
	if not up:
		return
	var how: Dictionary = mount.call(&"saddle")
	_stirrup = how["stirrup"]
	_hands = how["hands"]
	_stride = mount.call(&"stride")


## How far the figure leans into the pace, radians about X; and how much it rises in the stride, metres.
func lean() -> float:
	return -0.2 * _stride.y * weight


func rise() -> float:
	return sin(_stride.x * TAU * 2.0 + 0.6) * 0.025 * minf(_stride.y * 3.0, 1.0) * weight


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if weight <= 0.001 or skeleton == null or body == null or not body.is_inside_tree():
		return
	var to_body: Transform3D = body.global_transform.affine_inverse() * skeleton.global_transform
	var share: float = smoothstep(0.0, 1.0, weight)
	var beat: float = sin(_stride.x * TAU * 2.0) * minf(_stride.y * 3.0, 1.0)
	for side: int in 2:
		var x: float = -1.0 if side == 0 else 1.0
		var foot: Vector3 = Vector3(x * _stirrup.x, _stirrup.y + beat * 0.012, _stirrup.z)
		_leg(skeleton, to_body, side, foot, x, share)
		var hand: Vector3 = Vector3(x * _hands.x, _hands.y + beat * 0.02, _hands.z - beat * 0.03)
		_arm(skeleton, to_body, side, hand, x, share * (1.0 - sword if side == 1 else 1.0))


func _arm(skeleton: Skeleton3D, to_body: Transform3D, side: int, target: Vector3, x: float, share: float) -> void:
	if share <= 0.001:
		return
	var arm: PackedInt32Array = _arms[side]
	var shoulder: Vector3 = Arm._at(skeleton, to_body, arm[0])
	var elbow: Vector3 = Arm._at(skeleton, to_body, arm[1])
	var wrist: Vector3 = Arm._at(skeleton, to_body, arm[2])
	var to: Vector3 = wrist.lerp(target, share)
	var bend: Vector3 = Arm.solve_elbow(shoulder, to, shoulder.distance_to(elbow), elbow.distance_to(wrist), Vector3(x * 0.7, -1.0, 0.5))
	_aim(skeleton, to_body, arm[0], elbow, bend)
	_aim(skeleton, to_body, arm[1], Arm._at(skeleton, to_body, arm[2]), to)


# The feet of this skeleton hang from its root and not from the shins (player_climb_pose.gd): the foot is put where the shin ends.
func _leg(skeleton: Skeleton3D, to_body: Transform3D, side: int, target: Vector3, x: float, share: float) -> void:
	var leg: PackedInt32Array = _legs[side]
	var hip: Vector3 = Arm._at(skeleton, to_body, leg[0])
	var knee: Vector3 = Arm._at(skeleton, to_body, leg[1])
	var foot: Vector3 = Arm._at(skeleton, to_body, leg[2])
	var rest: Vector3 = to_body.basis * (skeleton.get_bone_global_rest(leg[2]).origin - skeleton.get_bone_global_rest(leg[1]).origin)
	_shin = rest.length()
	var thigh: float = hip.distance_to(knee)
	var to: Vector3 = foot.lerp(target, share)
	var bend: Vector3 = Arm.solve_elbow(hip, to, thigh, _shin, Vector3(x * 1.0, 0.1, -0.9))
	_aim(skeleton, to_body, leg[0], knee, bend)
	var at: Vector3 = bend + (to - bend).normalized() * _shin
	_aim(skeleton, to_body, leg[1], Arm._at(skeleton, to_body, leg[1]) + (foot - knee), at)
	var pose: Transform3D = skeleton.get_bone_global_pose(leg[2])
	pose.origin = to_body.affine_inverse() * at
	skeleton.set_bone_global_pose(leg[2], pose)


func _aim(skeleton: Skeleton3D, to_body: Transform3D, bone: int, tip: Vector3, to: Vector3) -> void:
	var origin: Vector3 = Arm._at(skeleton, to_body, bone)
	var now: Vector3 = (tip - origin).normalized()
	var want: Vector3 = (to - origin).normalized()
	if now.length_squared() > 0.5 and want.length_squared() > 0.5 and now.dot(want) > -0.9999:
		Arm._rotate(skeleton, to_body, bone, Basis(Quaternion(now, want)))
