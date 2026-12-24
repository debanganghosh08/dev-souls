extends SkeletonModifier3D
## Hand over hand up a ladder. No clip in the library climbs, and one that did would slide on the rungs, so the four
## limbs are placed here: a hand and the foot across from it stay on their rungs while the other two reach for the
## next, driven by how far up the ladder the body is and not by the clock. Everything is worked in the player's own
## frame: metres, feet at the origin, -Z toward the ladder.

const Arm := preload("res://scripts/systems/offhand_arm.gd")
## Metres between rungs (StructureKitLadder.DEFAULTS), and the rungs one hand passes in a whole turn.
const RUNG := 0.3
const TURN := 2.0
## Which rung above the feet each limb starts from and how far round the turn it is: left hand, right hand, left
## foot, right foot. Opposite corners move together.
const LIMBS: Array[Vector2] = [Vector2(6.0, 0.0), Vector2(5.0, 0.5), Vector2(0.0, 0.5), Vector2(1.0, 0.0)]
## How far the figure leans in toward the rungs from where the body stands.
const LEAN_IN := 0.13
const HAND_WIDE := 0.17
const FOOT_WIDE := 0.13
## The bar stands this far out from the ladder's own line (between the wooden kind's 0.06 and the iron's 0.12).
const BAR := 0.09
const EASE := 7.0
const CURL_DEG: Array[float] = [58.0, 70.0, 44.0]
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Pinky"]

var body: PlayerController = null
var weight: float = 0.0

var _arms: Array[PackedInt32Array] = []
var _legs: Array[PackedInt32Array] = []
var _curl: Array[PackedInt32Array] = []
var _shin: float = 0.4
## The rung each limb is on now, in rungs from the foot of the ladder; between two it is reaching.
var _on: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _was_t: float = 0.0
var _still: float = 0.0


## Hangs one on `skeleton` behind the other modifiers. Null when the figure has not the bones.
static func on(skeleton: Skeleton3D, who: PlayerController) -> SkeletonModifier3D:
	if skeleton == null or who == null:
		return null
	var made: SkeletonModifier3D = new()
	made.name = "ClimbPose"
	if not made.bind(skeleton, who):
		made.free()
		return null
	skeleton.add_child(made)
	return made


func bind(skeleton: Skeleton3D, who: PlayerController) -> bool:
	body = who
	for side: String in ["L", "R"]:
		var arm := PackedInt32Array()
		for bone: String in ["UpperArm", "LowerArm", "Wrist", "Middle2", "Index2", "Pinky2"]:
			arm.append(Arm.find_bone(skeleton, bone, side))
		var leg := PackedInt32Array()
		for bone: String in ["UpperLeg", "LowerLeg", "Foot"]:
			leg.append(Arm.find_bone(skeleton, bone, side))
		if arm.has(-1) or leg.has(-1):
			return false
		_arms.append(arm)
		_legs.append(leg)
		var curl := PackedInt32Array()
		for finger: String in FINGERS:
			for joint: int in [2, 3, 4]:
				curl.append(Arm.find_bone(skeleton, "%s%d" % [finger, joint], side))
		_curl.append(curl)
	return true


## The rung a limb is on when the feet are `t` metres up: whole while it holds, between two while it reaches.
static func rung_of(limb: int, t: float) -> float:
	var turn: float = t / (RUNG * TURN) + LIMBS[limb].y
	var whole: float = floorf(turn)
	return LIMBS[limb].x + TURN * (whole + smoothstep(0.5, 1.0, turn - whole))


## How far a limb between two holds stands off the ladder, 0 on a rung and 1 half way.
static func off_rung(rung: float, limb: int) -> float:
	var part: float = fposmod((rung - LIMBS[limb].x) / TURN, 1.0)
	return sin(part * PI)


## Moves the limbs on. Called once a frame by the animator; `figure_z` is what it should lean the figure by.
func follow(climb: PlayerClimb, delta: float) -> void:
	weight = move_toward(weight, 1.0 if climb.active else 0.0, delta * EASE)
	if not climb.active:
		return
	_still = _still + delta if absf(climb.t - _was_t) < 0.0005 else 0.0
	_was_t = climb.t
	for limb: int in 4:
		var want: float = rung_of(limb, climb.t)
		if _still > 0.08:
			# nobody hangs with a hand in the air: it finishes what it began
			want = LIMBS[limb].x + TURN * roundf((want - LIMBS[limb].x) / TURN)
		if weight < 0.2:
			_on[limb] = want
		_on[limb] = move_toward(_on[limb], want, delta * 14.0)


func lean() -> float:
	return -LEAN_IN * smoothstep(0.0, 1.0, weight)


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if weight <= 0.001 or skeleton == null or body == null or not body.is_inside_tree():
		return
	var climb: PlayerClimb = body.get_climb()
	var to_body: Transform3D = body.global_transform.affine_inverse() * skeleton.global_transform
	var turn: Basis = body.global_basis.orthonormalized().inverse()
	var up: Vector3 = turn * climb.direction
	var out: Vector3 = turn * climb.normal
	var share: float = smoothstep(0.0, 1.0, weight)
	for side: int in 2:
		var x: float = -1.0 if side == 0 else 1.0
		var hold: Vector3 = _spot(climb, side, up, out) + Vector3(x * HAND_WIDE, 0.0, 0.0)
		_arm(skeleton, to_body, side, hold + out * 0.05 - up * 0.07, up, out, x, share)
		var step: Vector3 = _spot(climb, side + 2, up, out) + Vector3(x * FOOT_WIDE, 0.0, 0.0)
		_leg(skeleton, to_body, side, step + out * 0.1 + up * 0.1, x, share)


func _spot(climb: PlayerClimb, limb: int, up: Vector3, out: Vector3) -> Vector3:
	var off: float = off_rung(_on[limb], limb) * (0.07 if limb < 2 else 0.12)
	return up * (_on[limb] * RUNG - climb.t) - out * (climb.standoff - BAR - off)


func _arm(skeleton: Skeleton3D, to_body: Transform3D, side: int, target: Vector3, up: Vector3, out: Vector3, x: float, share: float) -> void:
	var arm: PackedInt32Array = _arms[side]
	var shoulder: Vector3 = Arm._at(skeleton, to_body, arm[0])
	var elbow: Vector3 = Arm._at(skeleton, to_body, arm[1])
	var wrist: Vector3 = Arm._at(skeleton, to_body, arm[2])
	var to: Vector3 = wrist.lerp(target, share)
	var bend: Vector3 = Arm.solve_elbow(shoulder, to, shoulder.distance_to(elbow), elbow.distance_to(wrist), Vector3(x * 0.8, -1.0, 0.25))
	_aim(skeleton, to_body, arm[0], elbow, bend)
	_aim(skeleton, to_body, arm[1], Arm._at(skeleton, to_body, arm[2]), to)
	# the palm on the bar: knuckles across, fingers up and over it
	var at: Vector3 = Arm._at(skeleton, to_body, arm[2])
	var across: Vector3 = (Arm._at(skeleton, to_body, arm[4]) - Arm._at(skeleton, to_body, arm[5])).normalized()
	var ahead: Vector3 = Arm._at(skeleton, to_body, arm[3]) - at
	ahead = (ahead - across * ahead.dot(across)).normalized()
	var fingers: Vector3 = (up - out * 0.45).normalized()
	var thumb_side: Vector3 = Vector3(-x, 0.0, 0.0)
	var now := Basis(across, ahead, across.cross(ahead))
	var want := Basis(thumb_side, fingers, thumb_side.cross(fingers))
	Arm._rotate(skeleton, to_body, arm[2], Basis(Quaternion.IDENTITY.slerp(Quaternion((want * now.inverse()).orthonormalized()), share)))
	var axis: Vector3 = fingers.cross(-out).normalized()
	for i: int in _curl[side].size():
		if _curl[side][i] >= 0:
			Arm._rotate(skeleton, to_body, _curl[side][i], Basis(axis, deg_to_rad(CURL_DEG[i % 3]) * share))


# The feet of this skeleton hang from its root and not from the shins, so the foot is put where the shin ends.
func _leg(skeleton: Skeleton3D, to_body: Transform3D, side: int, target: Vector3, x: float, share: float) -> void:
	var leg: PackedInt32Array = _legs[side]
	var hip: Vector3 = Arm._at(skeleton, to_body, leg[0])
	var knee: Vector3 = Arm._at(skeleton, to_body, leg[1])
	var foot: Vector3 = Arm._at(skeleton, to_body, leg[2])
	var rest: Vector3 = to_body.basis * (skeleton.get_bone_global_rest(leg[2]).origin - skeleton.get_bone_global_rest(leg[1]).origin)
	_shin = rest.length()
	var thigh: float = hip.distance_to(knee)
	var to: Vector3 = foot.lerp(target, share)
	var bend: Vector3 = Arm.solve_elbow(hip, to, thigh, _shin, Vector3(x, 0.25, -0.5))
	_aim(skeleton, to_body, leg[0], knee, bend)
	var at: Vector3 = bend + (to - bend).normalized() * _shin
	_aim(skeleton, to_body, leg[1], Arm._at(skeleton, to_body, leg[1]) + (foot - knee), at)
	var pose: Transform3D = skeleton.get_bone_global_pose(leg[2])
	pose.origin = to_body.affine_inverse() * at
	skeleton.set_bone_global_pose(leg[2], pose)


# Turns `bone` by the least that brings what is now at `tip` onto the line through `to`.
func _aim(skeleton: Skeleton3D, to_body: Transform3D, bone: int, tip: Vector3, to: Vector3) -> void:
	var origin: Vector3 = Arm._at(skeleton, to_body, bone)
	var now: Vector3 = (tip - origin).normalized()
	var want: Vector3 = (to - origin).normalized()
	if now.length_squared() > 0.5 and want.length_squared() > 0.5 and now.dot(want) > -0.9999:
		Arm._rotate(skeleton, to_body, bone, Basis(Quaternion(now, want)))
