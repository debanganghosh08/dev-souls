extends SkeletonModifier3D
## Holds the left arm up in front of the player after the animation has run (I-ITEMS): no clip in the Wick's
## set raises that arm, and the AnimationTree writes every bone every frame, so the pose is laid over the top
## as a skeleton modifier. Two poses, TORCH and GUARD, each a hand position measured from the shoulder in the
## player's own frame (metres, -Z ahead, -X left), solved as a two-bone arm with the elbow out and down, then
## a wrist turn and a closed fist. `weight` 0 leaves the animation alone.
##
## Works in the body's frame, not the skeleton's: the character glTF carries a x100 armature inside a turned
## and shrunk Body, and every number here should read as a person's.

const TORCH := &"torch"
const GUARD := &"guard"
## The second hand on the shaft of a two-handed weapon: no fixed place, it goes where `haft` says the shaft is.
const HAFT := &"haft"
## hand = offset from the shoulder; elbow = where it bends to (behind a shield the forearm crosses the chest); up = which way a stick in the fist points; fingers = where knuckles point.
const POSES := {
	&"torch": {"hand": Vector3(-0.20, -0.02, -0.29), "elbow": Vector3(-0.75, -1.0, 0.15), "up": Vector3(-0.30, 1.0, -0.24), "fingers": Vector3(0.25, 0.05, -1.0)},
	&"haft": {"hand": Vector3(0.2, -0.3, -0.3), "elbow": Vector3(-1.0, -0.7, 0.1), "up": Vector3.UP, "fingers": Vector3(1.0, 0.0, -0.2)},
	&"guard": {"hand": Vector3(0.15, -0.16, -0.28), "elbow": Vector3(-1.0, -0.55, -0.55), "up": Vector3(0.18, 1.0, 0.05), "fingers": Vector3(1.0, 0.0, -0.35)},
}
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Pinky"]
const CURL_DEG: Array[float] = [62.0, 78.0, 50.0]
const BLEND_PER_SEC := 6.0
## From the wrist to the shaft in the closed fist: along the fingers, and into the palm. And how much further than the
## arm is long the shaft may be before the hand gives up on it (shares of the arm's length).
const FIST_ALONG := 0.085
const FIST_IN := 0.03
const LET_GO := Vector2(0.97, 1.16)

## Where the player's own frame is; the modifier's skeleton hangs somewhere under it.
var body: Node3D = null
var pose_name: StringName = TORCH
## For HAFT: where the second hand takes hold, in the frame of the bone the weapon hangs on (Middle1_R), +Y up the shaft to its head.
var haft: Transform3D = Transform3D.IDENTITY
## 0..1, eased toward `wanted` every frame.
var weight: float = 0.0
var wanted: float = 0.0
## The fist in the body's frame after the last solve: where a stick is held and which way it points.
var grip: Transform3D = Transform3D.IDENTITY

## The elbow after the same solve.
var elbow: Vector3 = Vector3.ZERO

var _now: Dictionary = {}
var _upper: int = -1
var _lower: int = -1
var _wrist: int = -1
var _right_hold: int = -1
var _near: float = 1.0
var _knuckle_index: int = -1
var _knuckle_pinky: int = -1
var _middle: int = -1
var _curl: Array[PackedInt32Array] = []


## Bone names as Godot imports them; the importer has spelled the side both ways over the versions.
static func find_bone(skeleton: Skeleton3D, base: String, side: String = "L") -> int:
	for name: String in ["%s_%s" % [base, side], "%s.%s" % [base, side], "%s%s" % [base, side]]:
		var index: int = skeleton.find_bone(name)
		if index >= 0:
			return index
	return -1


## False when the rig has not the bones this needs; the modifier then does nothing at all.
func bind(skeleton: Skeleton3D, body_frame: Node3D) -> bool:
	body = body_frame
	_upper = find_bone(skeleton, "UpperArm")
	_lower = find_bone(skeleton, "LowerArm")
	_wrist = find_bone(skeleton, "Wrist")
	_right_hold = find_bone(skeleton, "Middle1", "R")
	_knuckle_index = find_bone(skeleton, "Index2")
	_knuckle_pinky = find_bone(skeleton, "Pinky2")
	_middle = find_bone(skeleton, "Middle2")
	_curl.clear()
	for finger: String in FINGERS:
		var chain := PackedInt32Array()
		for joint: int in [2, 3, 4]:
			chain.append(find_bone(skeleton, "%s%d" % [finger, joint]))
		_curl.append(chain)
	return is_bound()


func is_bound() -> bool:
	return body != null and _upper >= 0 and _lower >= 0 and _wrist >= 0 and _knuckle_index >= 0 \
			and _knuckle_pinky >= 0 and _middle >= 0


func ease_weight(delta: float) -> void:
	weight = move_toward(weight, wanted, delta * BLEND_PER_SEC)


# From one pose to the other through the air, not in a frame; a first raise starts in its own pose.
func _ease_pose(spec: Dictionary, delta: float) -> Dictionary:
	if _now.is_empty() or weight < 0.1:
		_now = spec.duplicate()
	for key: String in _now:
		_now[key] = (_now[key] as Vector3).lerp(spec[key], clampf(delta * 11.0, 0.0, 1.0))
	return _now


func _process_modification_with_delta(delta: float) -> void:
	ease_weight(delta)
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or weight <= 0.001 or not is_bound() or not body.is_inside_tree():
		return
	var to_body: Transform3D = body.global_transform.affine_inverse() * skeleton.global_transform
	var spec: Dictionary = _ease_pose(POSES.get(pose_name, POSES[TORCH]), delta)
	var shoulder: Vector3 = _at(skeleton, to_body, _upper)
	elbow = _at(skeleton, to_body, _lower)
	var wrist: Vector3 = _at(skeleton, to_body, _wrist)
	var target: Vector3 = shoulder + (spec["hand"] as Vector3)
	_near = 1.0
	if pose_name == HAFT and _right_hold >= 0:
		spec = _on_haft(to_body * skeleton.get_bone_global_pose(_right_hold), shoulder, spec)
		target = shoulder + (spec["hand"] as Vector3)
		var length: float = shoulder.distance_to(elbow) + elbow.distance_to(wrist)
		_near = 1.0 - smoothstep(LET_GO.x, LET_GO.y, shoulder.distance_to(target) / maxf(length, 0.01))
		if _near <= 0.001:
			return
	target = wrist.lerp(target, smoothstep(0.0, 1.0, weight * _near))
	var bend: Vector3 = solve_elbow(shoulder, target, shoulder.distance_to(elbow), elbow.distance_to(wrist), spec["elbow"])
	_swing(skeleton, to_body, _upper, _lower, bend)
	_swing(skeleton, to_body, _lower, _wrist, target)
	elbow = _at(skeleton, to_body, _lower)
	_turn_fist(skeleton, to_body, spec)


# The pose for a fist round the shaft as the right hand holds it this frame. No easing: a hand on a stick is on it.
func _on_haft(right: Transform3D, shoulder: Vector3, spec: Dictionary) -> Dictionary:
	var held: Transform3D = right * haft
	var up: Vector3 = held.basis.y.normalized()
	var fingers: Vector3 = held.origin - shoulder
	fingers = fingers - up * fingers.dot(up)
	fingers = fingers.normalized() if fingers.length_squared() > 0.0001 else Vector3.FORWARD
	var palm: Vector3 = -up.cross(fingers)
	return {"hand": held.origin - fingers * FIST_ALONG - palm * FIST_IN - shoulder, "elbow": spec["elbow"], "up": up, "fingers": fingers}


## Where the elbow goes for a hand at `hand`: the two-bone triangle, bent toward `pole`. Pure.
static func solve_elbow(shoulder: Vector3, hand: Vector3, upper: float, lower: float, pole: Vector3) -> Vector3:
	var along: Vector3 = hand - shoulder
	var reach: float = clampf(along.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var dir: Vector3 = along.normalized() if along.length_squared() > 0.000001 else Vector3.FORWARD
	var cos_a: float = clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0)
	var side: Vector3 = pole - dir * pole.dot(dir)
	side = side.normalized() if side.length_squared() > 0.000001 else Vector3.DOWN
	return shoulder + dir * (upper * cos_a) + side * (upper * sqrt(1.0 - cos_a * cos_a))


# Turns `bone` by the least rotation that brings its child joint onto the line through `to`.
func _swing(skeleton: Skeleton3D, to_body: Transform3D, bone: int, child: int, to: Vector3) -> void:
	var origin: Vector3 = _at(skeleton, to_body, bone)
	var now: Vector3 = (_at(skeleton, to_body, child) - origin).normalized()
	var want: Vector3 = (to - origin).normalized()
	if now.length_squared() < 0.5 or want.length_squared() < 0.5 or now.dot(want) < -0.9999:
		return
	_rotate(skeleton, to_body, bone, Basis(Quaternion(now, want)))


func _turn_fist(skeleton: Skeleton3D, to_body: Transform3D, spec: Dictionary) -> void:
	var up: Vector3 = (spec["up"] as Vector3).normalized()
	var fingers: Vector3 = spec["fingers"]
	fingers = (fingers - up * fingers.dot(up)).normalized()
	var wrist: Vector3 = _at(skeleton, to_body, _wrist)
	var knuckles: Vector3 = (_at(skeleton, to_body, _knuckle_index) - _at(skeleton, to_body, _knuckle_pinky)).normalized()
	var ahead: Vector3 = _at(skeleton, to_body, _middle) - wrist
	ahead = (ahead - knuckles * ahead.dot(knuckles)).normalized()
	if knuckles.length_squared() < 0.5 or ahead.length_squared() < 0.5:
		return
	var now := Basis(knuckles, ahead, knuckles.cross(ahead))
	var want := Basis(up, fingers, up.cross(fingers))
	var full := Quaternion((want * now.inverse()).orthonormalized())
	_rotate(skeleton, to_body, _wrist, Basis(Quaternion.IDENTITY.slerp(full, weight * _near)))
	# For a left hand with the thumb up and the fingers ahead the palm faces right: up x fingers is left.
	var palm: Vector3 = -up.cross(fingers)
	var axis: Vector3 = fingers.cross(palm).normalized()
	for chain: PackedInt32Array in _curl:
		for joint: int in chain.size():
			if chain[joint] >= 0:
				_rotate(skeleton, to_body, chain[joint], Basis(axis, deg_to_rad(CURL_DEG[joint]) * weight * _near))
	var fist: Vector3 = _at(skeleton, to_body, _middle) + palm * 0.028 - fingers * 0.004
	var x: Vector3 = up.cross(-fingers).normalized()
	grip = Transform3D(Basis(x, up, x.cross(up)), fist)


# Rotation `turn` is about the bone's own joint and is given in the body's frame.
static func _rotate(skeleton: Skeleton3D, to_body: Transform3D, bone: int, turn: Basis) -> void:
	var frame: Basis = to_body.basis.orthonormalized()
	var local_turn: Basis = frame.inverse() * turn * frame
	var global: Transform3D = skeleton.get_bone_global_pose(bone)
	var parent: int = skeleton.get_bone_parent(bone)
	var parent_basis: Basis = skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var turned: Basis = local_turn * global.basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, Quaternion((parent_basis.orthonormalized().inverse() * turned).orthonormalized()))


static func _at(skeleton: Skeleton3D, to_body: Transform3D, bone: int) -> Vector3:
	return to_body * skeleton.get_bone_global_pose(bone).origin
