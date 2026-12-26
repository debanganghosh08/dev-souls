extends SkeletonModifier3D
## W33. Lays a dance of dance_book.gd on whoever dances it, over a figure that only stands: the hips swing over the foot
## that bears her, the trunk goes the other way, the head stays with whom she looks at, the arms are two-bone reaches, and
## the feet stand where dance_feet.gd set them down while the knees take up the rest. It runs before a skirt's own modifier, and
## works in the world's frame, so every body of the Vale dances the same steps in her own size. For a dance of
## two each has one of these and reads the other's.

const Book := preload("res://scripts/systems/romance/dance_book.gd")
const Regard := preload("res://scripts/systems/romance/regard.gd")
const Poses := preload("res://scripts/systems/romance/poses.gd")
const Arm := preload("res://scripts/systems/offhand_arm.gd")
const EASE := 0.7
const NAME := "Dance"
const SIDES: Array[String] = ["L", "R"]
## A leg is never quite straight, and the trunk never sinks more than this for a wide step.
const LEG := 0.992
const SINK := 0.06
## The hands of a bow: one on the heart, one held out.
const BOW_RIGHT := Vector3(-0.30, -0.24, 0.42)
const BOW_LEFT := Vector3(0.72, -0.34, 0.16)

var dance: String = "candle"
var beat: float = 0.0
var who: Node3D
var feet: Array[Transform3D] = []
## Where he is, radians to her left of where she faces; and 0..1 of a bow.
var away: float = 0.0
var bow: float = 0.0
var wanted: float = 1.0
var weight: float = 0.0
## For a dance of two.
var other: SkeletonModifier3D
var lead: bool = false
var shown: Dictionary = {}
var _b: Dictionary = {}


static func on(bones: Skeleton3D, whose: Node3D, what: String) -> SkeletonModifier3D:
	if bones == null:
		return null
	var made: SkeletonModifier3D = new()
	made.name = NAME
	made.dance = what
	made.who = whose
	made._b = Poses._bones(bones)
	for name: String in ["Body", "Root"]:
		made._b[name] = bones.find_bone(name)
	for side: String in SIDES:
		for name: String in ["UpperLeg", "LowerLeg", "Foot"]:
			made._b[name + side] = Arm.find_bone(bones, name, side)
	if made._b.values().has(-1):
		made.free()
		return null
	bones.add_child(made)
	bones.move_child(made, 0)
	return made


func _process_modification_with_delta(delta: float) -> void:
	weight = move_toward(weight, wanted, delta / EASE)
	var bones: Skeleton3D = get_skeleton()
	if weight <= 0.0 or bones == null or who == null or not is_instance_valid(who) or not who.is_inside_tree():
		if wanted <= 0.0:
			queue_free()
		return
	var w: float = smoothstep(0.0, 1.0, weight)
	var mine: Transform3D = bones.global_transform
	var frame: Basis = who.global_basis.orthonormalized()
	var right: Vector3 = frame.x
	var fwd: Vector3 = -frame.z
	var p: Dictionary = Book.pose(dance, beat)
	var size: float = mine.basis.get_scale().x * 0.01 # armatures of a hundred
	var legs: Array[Array] = _stood(bones, mine)
	var still: float = 1.0 - bow
	var tip: float = float(p["tip"]) * w * still
	var twist: float = float(p["twist"]) * w * still
	var hips: Vector3 = p["hips"]
	_shift(bones, mine, (right * hips.x * still + Vector3.UP * hips.y + fwd * hips.z * still) * size * w)
	_turn(bones, mine, "Body", Basis(fwd, -tip) * Basis(Vector3.UP, twist))
	var chest_tip: float = float(p["chest_tip"]) * w * still
	var chest_twist: float = float(p["chest_twist"]) * w * still
	for name: String in ["Abdomen", "Torso"]:
		_turn(bones, mine, name, Basis(fwd, -(chest_tip - tip) * 0.5) * Basis(Vector3.UP, (chest_twist - twist) * 0.5) * Basis(right, -(float(p["lean"]) * still + 0.2 * bow) * 0.5 * w))
	var look: float = Book.look(away) * w
	for part: Array in [["Neck", 0.4], ["Head", 0.6]]:
		var share: float = float(part[1])
		_turn(bones, mine, str(part[0]), Basis(Vector3.UP, (look - chest_twist) * share) * Basis(fwd, (chest_tip - tip * 0.35) * share) * Basis(right, float(p["lean"]) * share * w))
	_legs(bones, mine, legs, fwd, right, w)
	if other != null and is_instance_valid(other):
		_hold(bones, mine, fwd, right, w)
	else:
		_arms(bones, mine, p, fwd, right, w)
	for name: String in _b:
		shown[name] = _at(bones, mine, name)


func _at(bones: Skeleton3D, mine: Transform3D, name: String) -> Vector3:
	return mine * bones.get_bone_global_pose(int(_b[name])).origin


func _turn(bones: Skeleton3D, mine: Transform3D, name: String, turn: Basis) -> void:
	Arm._rotate(bones, mine, int(_b[name]), turn)


# The trunk moved by `by`, in the world.
func _shift(bones: Skeleton3D, mine: Transform3D, by: Vector3) -> void:
	var trunk: int = int(_b["Body"])
	var above: Transform3D = mine * bones.get_bone_global_pose(bones.get_bone_parent(trunk))
	bones.set_bone_pose_position(trunk, bones.get_bone_pose_position(trunk) + above.basis.inverse() * by)


# The legs as the clip had them: ankle, lengths, and how shin and foot lay.
func _stood(bones: Skeleton3D, mine: Transform3D) -> Array[Array]:
	var out: Array[Array] = []
	for side: String in SIDES:
		var knee: Transform3D = mine * bones.get_bone_global_pose(int(_b["LowerLeg" + side]))
		var foot: Transform3D = mine * bones.get_bone_global_pose(int(_b["Foot" + side]))
		out.append([_at(bones, mine, "UpperLeg" + side).distance_to(knee.origin), foot.origin - knee.origin, knee.basis.orthonormalized(), foot])
	return out


func _legs(bones: Skeleton3D, mine: Transform3D, legs: Array[Array], fwd: Vector3, right: Vector3, w: float) -> void:
	if feet.size() < 2:
		return
	var goals: Array[Transform3D] = []
	var sink: float = 0.0
	for i: int in 2:
		var was: Transform3D = legs[i][3]
		var set_down: Transform3D = feet[i]
		var up: float = set_down.origin.y - who.global_position.y # off the ground, in a step
		var spun: float = wrapf(set_down.basis.get_euler().y - who.global_basis.get_euler().y, -PI, PI) * w
		var at: Vector3 = Vector3(set_down.origin.x, was.origin.y + up, set_down.origin.z)
		var goal := Transform3D(Basis(right, -up * 4.0 * w) * Basis(Vector3.UP, spun) * was.basis, was.origin.lerp(at, w))
		goals.append(goal)
		var hip: Vector3 = _at(bones, mine, "UpperLeg" + SIDES[i])
		var whole: float = (float(legs[i][0]) + (legs[i][1] as Vector3).length()) * LEG
		var flat: float = Vector2(hip.x - goal.origin.x, hip.z - goal.origin.z).length()
		sink = maxf(sink, hip.y - goal.origin.y - sqrt(maxf(whole * whole - flat * flat, 0.0)))
	_shift(bones, mine, Vector3.DOWN * minf(sink, SINK))
	for i: int in 2:
		var side: String = SIDES[i]
		var goal: Transform3D = goals[i]
		var foot: int = int(_b["Foot" + side])
		var above: Transform3D = mine * bones.get_bone_global_pose(bones.get_bone_parent(foot))
		var put: Transform3D = above.affine_inverse() * goal
		bones.set_bone_pose_position(foot, put.origin)
		bones.set_bone_pose_rotation(foot, put.basis.get_rotation_quaternion())
		var shin: Vector3 = legs[i][1]
		var bend: Vector3 = fwd.rotated(Vector3.UP, wrapf(feet[i].basis.get_euler().y - who.global_basis.get_euler().y, -PI, PI) * 0.5)
		var knee_at: Vector3 = Arm.solve_elbow(_at(bones, mine, "UpperLeg" + side), goal.origin, float(legs[i][0]), shin.length(), bend)
		Regard.swing(bones, mine, int(_b["UpperLeg" + side]), int(_b["LowerLeg" + side]), knee_at)
		var knee: Transform3D = mine * bones.get_bone_global_pose(int(_b["LowerLeg" + side]))
		var want: Basis = Basis(Quaternion(shin.normalized(), (goal.origin - knee.origin).normalized())) * (legs[i][2] as Basis)
		Arm._rotate(bones, mine, int(_b["LowerLeg" + side]), want * knee.basis.orthonormalized().inverse())


func _arms(bones: Skeleton3D, mine: Transform3D, p: Dictionary, fwd: Vector3, right: Vector3, w: float) -> void:
	for side: String in SIDES:
		var out: Vector3 = right if side == "R" else -right
		var hand: Vector3 = (p["right"] if side == "R" else p["left"]) as Vector3
		hand = hand.lerp(BOW_RIGHT if side == "R" else BOW_LEFT, bow)
		var shoulder: Vector3 = _at(bones, mine, "UpperArm" + side)
		var long: float = shoulder.distance_to(_at(bones, mine, "LowerArm" + side)) + _at(bones, mine, "LowerArm" + side).distance_to(_at(bones, mine, "Wrist" + side))
		var goal: Vector3 = shoulder + (out * hand.x + Vector3.UP * hand.y + fwd * hand.z) * long
		Regard.arm(bones, mine, _b, side, goal, out + Vector3.DOWN * 0.55 - fwd * 0.15, w)
		var fore: Vector3 = (_at(bones, mine, "Wrist" + side) - _at(bones, mine, "LowerArm" + side)).normalized()
		var raised: float = smoothstep(-0.1, 0.6, hand.y)
		var along: Vector3 = fore + out * 0.30 * (1.0 - bow) - Vector3.UP * 0.15 * raised
		var palm: Vector3 = (Vector3.DOWN + fwd * 0.35).lerp(-out * 0.7 + fwd * 0.5, raised)
		if side == "R" and float(p["beckon"]) > 0.0 or bow > 0.5 and side == "R":
			var call: float = float(p["beckon"])
			along = (fore + Vector3.UP * 1.4 * call) if bow <= 0.5 else fore
			palm = palm.lerp(Vector3.UP * (1.0 - call) - fwd * (0.3 + call), smoothstep(0.0, 0.3, call)) if bow <= 0.5 else -fwd
		Regard.hand(bones, mine, _b, side, along, palm, w)


# Two of them: his left hand and her right held out at the side, his right hand on her back, her left on his arm.
func _hold(bones: Skeleton3D, mine: Transform3D, fwd: Vector3, right: Vector3, w: float) -> void:
	var them: Dictionary = other.shown
	if them.is_empty():
		return
	var out: Vector3 = -right if lead else right # the side of the hands that are held
	var held: String = "L" if lead else "R"
	var free: String = "R" if lead else "L"
	var mid: Vector3 = ((them["Chest"] as Vector3) + _at(bones, mine, "Chest")) * 0.5
	var meet: Vector3 = mid + out * 0.44 + Vector3.UP * 0.02
	Regard.arm(bones, mine, _b, held, meet - fwd * 0.05, out * 0.4 + Vector3.DOWN, w)
	Regard.hand(bones, mine, _b, held, out * 0.5 + Vector3.UP + fwd * 0.2, fwd, w)
	if lead:
		var back: Vector3 = (them["Chest"] as Vector3) + right * 0.15 + fwd * 0.07 + Vector3.DOWN * 0.03
		Regard.arm(bones, mine, _b, free, back, right + Vector3.DOWN * 0.4, w)
		Regard.hand(bones, mine, _b, free, fwd * 0.8 - right * 0.6, -right, w)
	else:
		var arm: Vector3 = (them["UpperArmR"] as Vector3).lerp(them["LowerArmR"], 0.12)
		Regard.arm(bones, mine, _b, free, arm + Vector3.UP * 0.115 - fwd * 0.06 - right * 0.02, -right + Vector3.UP * 0.05, w)
		Regard.hand(bones, mine, _b, free, fwd + Vector3.UP * 0.1, Vector3.DOWN, w)
