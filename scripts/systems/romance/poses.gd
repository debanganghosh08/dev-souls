extends SkeletonModifier3D
## W24-R. One figure's half of a pose for two: a hand taken, a warm hug, a short kiss. Laid over whatever the
## animation does, as a skeleton modifier (the same way the torch arm is), and solved toward where the other really
## is: the arms are two-bone reaches to points read from the other's bones, so ten figures of different height and
## build all meet. Both stay dressed and upright; nothing here is more than arms round a back and heads tilted.
## Works in the world's frame. `lead` is whoever stepped up (the player).

const Arm := preload("res://scripts/systems/offhand_arm.gd")
const Lids := preload("res://scripts/systems/men_lids.gd")
const Cheek := preload("res://scripts/systems/romance/cheek.gd")
## Seconds a pose takes to come and to go.
const EASE := 0.45
## gap: metres between where the two stand; hold: seconds held; side: metres the lead stands to their own right.
const SPECS: Dictionary = {
	"hand": {"gap": 0.68, "hold": 1.3, "side": 0.0},
	"hug": {"gap": 0.37, "hold": 1.2, "side": 0.07},
	"kiss": {"gap": 0.5, "hold": 1.1, "side": 0.0},
	"cheek": {"gap": 0.47, "hold": 0.9, "side": 0.05}, # W33: she kisses his cheek (cheek.gd)
}
## Free ground asked for round each of the two, by pose.
const ROOM: Dictionary = {"hand": 0.45, "hug": 0.5, "kiss": 0.5, "cheek": 0.5}
## W30. The other's trunk as an oval round the spine, metres to a palm laid on the cloth: how deep the back lies behind the bones at
## the chest of narrow shoulders and at the waist, how wide it is as a share of half the shoulders, and what broad ones add.
const NARROW := 0.16
const BACK_CHEST := 0.095
const BACK_WAIST := 0.09
const WIDE := Vector2(1.10, 1.0)
## The front of the lead's coat ahead of the chest bone, to a wrist whose palm lies on it.
const COAT_FRONT := 0.215
## No arm is ever quite straight; from the wrist to the middle of the fingers.
const STRAIGHT := 0.95
const HAND := 0.13
## Whose shoulders are higher by this lays both arms over the other's; else each has the right arm high.
const TALLER := 0.05
const SIDES: Array[String] = ["L", "R"]
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Pinky", "Thumb"]
## Metres left between two heads of full size (bone to bone) in a kiss: the lips touch, the noses lie side by side.
const FACES := 0.232
## How far each tilts the head to its own side: the noses pass each other.
const TILT := 0.42
## How far above the waist, where the bow is made, the head sits; less what the neck takes back.
const BOW := 0.40
## The shorter one goes up on tiptoe, this far at most; metres from the ankle forward to the toes, and down to the sole.
const TIPTOE := 0.06
## What tiptoe and SLOPE leave of a difference in height the taller one takes off by bending the knees, this far at most.
const DIP := 0.13
const SLOPE := 0.05
const SOLE := 0.15
const ANKLE := 0.088

var kind: String = "hug"
var lead: bool = false
var other: Skeleton3D
var weight: float = 0.0
var wanted: float = 0.0
## Where this one's bones were when the pose was last laid on, in the world: the other's hands go there. (Asked from outside, a
## skeleton tells of the animation only, without the bow and the tiptoe.)
var shown: Dictionary = {}
var _b: Dictionary = {}
var _o: Dictionary = {}
var _half: float = 0.0
var _with: SkeletonModifier3D


static func room_needed(what: String) -> float:
	return float(ROOM.get(what, 0.5))


static func on(skeleton: Skeleton3D, with: Skeleton3D, what: String, leads: bool) -> SkeletonModifier3D:
	var made: SkeletonModifier3D = new()
	made.name = "HeartPose"
	made.kind = what
	made.lead = leads
	made.other = with
	made._b = _bones(skeleton)
	made._o = _bones(with)
	skeleton.add_child(made)
	return made


static func _bones(skeleton: Skeleton3D) -> Dictionary:
	var out: Dictionary = {}
	for name: String in ["Hips", "Abdomen", "Torso", "Chest", "Neck", "Head"]:
		out[name] = skeleton.find_bone(name)
	for side: String in SIDES:
		for name: String in ["UpperArm", "LowerArm", "Wrist", "Index2", "Middle2", "Pinky2"]:
			out[name + side] = Arm.find_bone(skeleton, name, side)
	return out


func whole() -> bool:
	for key: String in _b:
		if int(_b[key]) < 0 or int(_o.get(key, -1)) < 0:
			return false
	return not _b.is_empty()


func _process_modification_with_delta(delta: float) -> void:
	weight = move_toward(weight, wanted, delta / EASE)
	var bones: Skeleton3D = get_skeleton()
	if bones == null or weight <= 0.001 or other == null or not is_instance_valid(other) or not other.is_inside_tree() or not whole():
		shown.clear()
		Lids.close(bones, 0.0)
		return
	var w: float = smoothstep(0.0, 1.0, weight)
	var mine: Transform3D = bones.global_transform
	var theirs: Transform3D = other.global_transform
	if _half <= 0.0: # half the breadth of the other's shoulders
		_half = clampf((theirs.basis * (other.get_bone_global_rest(int(_o["UpperArmL"])).origin - other.get_bone_global_rest(int(_o["UpperArmR"])).origin)).length() * 0.5, 0.13, 0.22)
	var to: Vector3 = _their(theirs, "Hips") - _my(bones, mine, "Hips")
	to.y = 0.0
	if to.length_squared() < 0.0004:
		return
	var fwd: Vector3 = to.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	match kind:
		"hand":
			_hand(bones, mine, theirs, fwd, right, w)
		"hug":
			_hug(bones, mine, theirs, fwd, right, w)
		"kiss":
			_kiss(bones, mine, theirs, fwd, right, w)
		"cheek":
			Cheek.play(self, bones, mine, theirs, fwd, right, w)
	Lids.close(bones, w if kind != "hand" else 0.0)
	for name: String in _b:
		shown[name] = _my(bones, mine, name)


func _exit_tree() -> void:
	Lids.close(get_skeleton(), 0.0)


# The lead's right hand and her left meet between the two, low, a little to that side.
func _hand(bones: Skeleton3D, mine: Transform3D, theirs: Transform3D, fwd: Vector3, right: Vector3, w: float) -> void:
	var side: String = "R" if lead else "L"
	var out: Vector3 = right if lead else -right
	var my_hip: Vector3 = _my(bones, mine, "Hips")
	var their_hip: Vector3 = _their(theirs, "Hips")
	var meet: Vector3 = (my_hip + their_hip) * 0.5 + out * 0.2
	meet.y = (my_hip.y + their_hip.y) * 0.5 + 0.1
	_reach(bones, mine, side, meet - fwd * 0.035, out * 0.8 + Vector3.DOWN - fwd * 0.3, w)
	_turn(bones, mine, "Head", Basis(Vector3.UP, (-0.12 if lead else 0.12) * w))


# The taller one's arms lie over the other's shoulders, the other's go round the ribs beneath them; two of a height have each the
# right arm high and the left low. The head beside the other's.
func _hug(bones: Skeleton3D, mine: Transform3D, theirs: Transform3D, fwd: Vector3, right: Vector3, w: float) -> void:
	_tiptoe(bones, mine, right, clampf(_their(theirs, "Head").y - _my(bones, mine, "Head").y, 0.0, TIPTOE) * w)
	_turn(bones, mine, "Torso", Basis(right, -0.07 * w))
	var taller: float = _my(bones, mine, "UpperArmR").y - _seen(theirs, "UpperArmL").y
	var chest: Vector3 = _seen(theirs, "Chest")
	var waist: Vector3 = _seen(theirs, "Abdomen")
	var top: float = (_seen(theirs, "UpperArmL").y + _seen(theirs, "UpperArmR").y) * 0.5
	for side: String in SIDES:
		var over: bool = taller > TALLER or (taller > -TALLER and side == "R")
		var high: float = lerpf(chest.y, top, 0.85 if side == "R" else -0.55) if over else lerpf(waist.y, chest.y, 0.62 if side == "R" else 0.35)
		_embrace(bones, mine, side, chest, waist, high, fwd, right, Vector3.UP * 0.7 if over else Vector3.DOWN * 0.6, 25.0 if over else 55.0, w)
	_turn(bones, mine, "Neck", Basis(fwd, 0.16 * w))
	_turn(bones, mine, "Head", Basis(Vector3.UP, 0.3 * w) * Basis(right, -0.1 * w))


## One arm round the other at the height `high`: the wrist as far round toward the spine as the arm reaches (`least`: degrees from
## it), the palm on the back, the fingers across it.
func _embrace(bones: Skeleton3D, mine: Transform3D, side: String, chest: Vector3, waist: Vector3, high: float, fwd: Vector3, right: Vector3, elbow: Vector3, least: float, w: float) -> void:
	var out: Vector3 = right if side == "R" else -right
	var up: float = clampf(inverse_lerp(waist.y, chest.y, high), 0.0, 1.0)
	var middle: Vector3 = waist.lerp(chest, up)
	middle.y = high
	var deep: float = lerpf(BACK_WAIST + (_half - NARROW) * 0.8, BACK_CHEST + (_half - NARROW) * 1.25, up)
	var wide: float = _half * lerpf(WIDE.y, WIDE.x, up)
	var shoulder: Vector3 = _my(bones, mine, "UpperArm" + side)
	var reach: float = STRAIGHT * (shoulder.distance_to(_my(bones, mine, "LowerArm" + side)) + _my(bones, mine, "LowerArm" + side).distance_to(_my(bones, mine, "Wrist" + side)))
	var on_him := func(at: float) -> Vector3: return middle + out * wide * sin(at) + fwd * deep * cos(at)
	var turn: float = deg_to_rad(least)
	while turn < 1.75 and shoulder.distance_to(on_him.call(turn)) > reach:
		turn += 0.05
	var wrist: Vector3 = on_him.call(turn)
	var further: float = turn
	while further > turn - 2.0 and wrist.distance_to(on_him.call(further)) < HAND:
		further -= 0.05
	var along: Vector3 = (on_him.call(further) as Vector3) - wrist
	_reach(bones, mine, side, wrist, out + elbow, w)
	_lay(bones, mine, side, along, -(out * sin((turn + further) * 0.5) / wide + fwd * cos((turn + further) * 0.5) / deep), w)


# Leaning in a little, heads tilted opposite ways, the lead's hands at her sides and hers on the lead's shoulders.
func _kiss(bones: Skeleton3D, mine: Transform3D, theirs: Transform3D, fwd: Vector3, right: Vector3, w: float) -> void:
	var my_head: Vector3 = _my(bones, mine, "Head")
	var their_head: Vector3 = _their(theirs, "Head")
	# each closes half of what is left between the faces, by bending at the waist: never more than a bow
	var apart: float = Vector2(their_head.x - my_head.x, their_head.z - my_head.z).length()
	var higher: float = their_head.y - my_head.y
	var dip: float = clampf(absf(higher) - TIPTOE - SLOPE, 0.0, DIP)
	var between: float = maxf(absf(higher) - TIPTOE - dip, 0.0) # what is left of it: the faces meet along the slope
	var faces: float = FACES * clampf((mine.basis.get_scale().x + theirs.basis.get_scale().x) * 0.005, 0.8, 1.2) # armatures of a hundred
	var near: float = sqrt(maxf(faces * faces - between * between, 0.03))
	var lean: float = clampf(asin(clampf((apart - near) * 0.5 / BOW, -0.4, 0.4)), 0.0, 0.4)
	_turn(bones, mine, "Torso", Basis(right, -lean * w))
	_tiptoe(bones, mine, right, clampf(higher, 0.0, TIPTOE) * w)
	if higher < 0.0:
		_dip(bones, mine, fwd, dip * w)
	var rise: float = clampf(atan2(signf(higher) * between, 0.28), -0.3, 0.3)
	_turn(bones, mine, "Neck", Basis(right, (rise * 0.6 + lean * 0.5) * w))
	# what the neck took back: the head ends half of `near` from the middle of the two
	var short: float = ((my_head + their_head) * 0.5 - _my(bones, mine, "Head")).dot(fwd) - near * 0.5
	_turn(bones, mine, "Torso", Basis(right, -clampf(short / BOW, -0.25, 0.25) * w))
	var bowed: float = asin(clampf(_face(bones, mine).y, -1.0, 1.0)) # as the animation under this holds the head
	_turn(bones, mine, "Head", Basis(fwd, TILT * w) * Basis(right, clampf(rise - bowed, -0.6, 0.6) * w))
	var chest: Vector3 = _seen(theirs, "Chest")
	if lead:
		var waist: Vector3 = _seen(theirs, "Abdomen")
		for side: String in SIDES:
			_embrace(bones, mine, side, chest, waist, lerpf(waist.y, chest.y, 0.3), fwd, right, Vector3.DOWN * 0.8, 40.0, w)
		return
	# her right is the lead's left: each hand lies on the breast of the coat before it, the fingers toward the shoulder
	for side: String in SIDES:
		var out: Vector3 = right if side == "R" else -right
		var shoulder: Vector3 = _seen(theirs, "UpperArmL" if side == "R" else "UpperArmR")
		var on_coat: Vector3 = Vector3(chest.x, shoulder.y - 0.09, chest.z) - fwd * (COAT_FRONT + (_half - 0.2) * 0.5) + out * _half * 0.62
		_reach(bones, mine, side, on_coat, out * 0.7 + Vector3.DOWN, w)
		_lay(bones, mine, side, Vector3.UP + out * 0.35 + fwd * 0.35, fwd, w)


## Which way the face looks, in the world. The bodies are modelled facing +z; under an armature that stands them up (bones with
## z for height, all of ours) that is -y.
func _face(bones: Skeleton3D, mine: Transform3D) -> Vector3:
	var head: int = int(_b["Head"])
	var rest: Transform3D = bones.get_bone_global_rest(head)
	var ahead: Vector3 = Vector3.DOWN if absf(rest.origin.z) > absf(rest.origin.y) else Vector3.BACK
	return (mine.basis * bones.get_bone_global_pose(head).basis * rest.basis.inverse() * ahead).normalized()


# The whole figure up by `high`, the feet tipped so that the toes stay on the ground.
func _tiptoe(bones: Skeleton3D, mine: Transform3D, right: Vector3, high: float) -> void:
	var root: int = bones.find_bone("Root")
	if high < 0.002 or root < 0:
		return
	bones.set_bone_pose_position(root, bones.get_bone_pose_position(root) + mine.basis.inverse() * (Vector3.UP * high))
	for side: String in SIDES:
		var foot: int = Arm.find_bone(bones, "Foot", side)
		if foot >= 0:
			# the ankle stands ANKLE above the sole and SOLE behind the toes: turned so that these come down by `high`
			var turn: float = asin(clampf((ANKLE + high) / Vector2(ANKLE, SOLE).length(), 0.0, 1.0)) - atan2(ANKLE, SOLE)
			Arm._rotate(bones, mine, foot, Basis(right, -turn))


# The trunk down by `low`, the knees bent for it. The feet hang on the root, not on the shins, so they stay where they stand.
func _dip(bones: Skeleton3D, mine: Transform3D, fwd: Vector3, low: float) -> void:
	var trunk: int = bones.find_bone("Body")
	if low < 0.002 or trunk < 0:
		return
	var stood: Array[Array] = []
	for side: String in SIDES:
		var thigh: int = Arm.find_bone(bones, "UpperLeg", side)
		var shin: int = Arm.find_bone(bones, "LowerLeg", side)
		var foot: int = Arm.find_bone(bones, "Foot", side)
		if mini(thigh, mini(shin, foot)) < 0:
			return
		var ankle: Vector3 = Arm._at(bones, mine, foot)
		var knee: Transform3D = mine * bones.get_bone_global_pose(shin)
		stood.append([thigh, shin, ankle, Arm._at(bones, mine, thigh).distance_to(knee.origin), ankle - knee.origin, knee.basis.orthonormalized()])
	var above: Transform3D = mine * bones.get_bone_global_pose(bones.get_bone_parent(trunk))
	bones.set_bone_pose_position(trunk, bones.get_bone_pose_position(trunk) - above.basis.inverse() * (Vector3.UP * low))
	for leg: Array in stood:
		var ankle: Vector3 = leg[2]
		var was: Vector3 = leg[4]
		_swing(bones, mine, leg[0], leg[1], Arm.solve_elbow(Arm._at(bones, mine, leg[0]), ankle, leg[3], was.length(), fwd))
		var knee: Transform3D = mine * bones.get_bone_global_pose(leg[1])
		var want: Basis = Basis(Quaternion(was.normalized(), (ankle - knee.origin).normalized())) * (leg[5] as Basis)
		Arm._rotate(bones, mine, leg[1], want * knee.basis.orthonormalized().inverse())


func _my(bones: Skeleton3D, mine: Transform3D, name: String) -> Vector3:
	return mine * bones.get_bone_global_pose(int(_b[name])).origin


func _their(theirs: Transform3D, name: String) -> Vector3:
	return theirs * other.get_bone_global_pose(int(_o[name])).origin


func _seen(theirs: Transform3D, name: String) -> Vector3:
	if _with == null or not is_instance_valid(_with) or _with.is_queued_for_deletion():
		_with = null
		for child: Node in other.get_children():
			if child is SkeletonModifier3D and child.get_script() == get_script() and not child.is_queued_for_deletion():
				_with = child as SkeletonModifier3D
	return (_with.shown as Dictionary).get(name, _their(theirs, name)) if _with != null else _their(theirs, name)


func _turn(bones: Skeleton3D, mine: Transform3D, name: String, turn: Basis) -> void:
	Arm._rotate(bones, mine, int(_b[name]), turn)


# A two-bone reach of one arm to `target`, the elbow toward `pole`, both in the world's frame.
func _reach(bones: Skeleton3D, mine: Transform3D, side: String, target: Vector3, pole: Vector3, w: float) -> void:
	var upper: int = int(_b["UpperArm" + side])
	var lower: int = int(_b["LowerArm" + side])
	var wrist: int = int(_b["Wrist" + side])
	var shoulder: Vector3 = Arm._at(bones, mine, upper)
	var elbow: Vector3 = Arm._at(bones, mine, lower)
	var hand: Vector3 = Arm._at(bones, mine, wrist)
	var goal: Vector3 = hand.lerp(target, w)
	var bend: Vector3 = Arm.solve_elbow(shoulder, goal, shoulder.distance_to(elbow), elbow.distance_to(hand), pole)
	_swing(bones, mine, upper, lower, bend)
	_swing(bones, mine, lower, wrist, goal)


## Lays the hand flat, open: the fingers along `along`, the palm toward `palm`, both in the world's frame.
func _lay(bones: Skeleton3D, mine: Transform3D, side: String, along: Vector3, palm: Vector3, w: float) -> void:
	var wrist: int = int(_b["Wrist" + side])
	var knuckles: Vector3 = (Arm._at(bones, mine, int(_b["Index2" + side])) - Arm._at(bones, mine, int(_b["Pinky2" + side]))).normalized()
	var ahead: Vector3 = Arm._at(bones, mine, int(_b["Middle2" + side])) - Arm._at(bones, mine, wrist)
	ahead = (ahead - knuckles * ahead.dot(knuckles)).normalized()
	var fingers: Vector3 = along.normalized()
	var flat: Vector3 = (palm - fingers * palm.dot(fingers)).normalized()
	if knuckles.length_squared() < 0.5 or ahead.length_squared() < 0.5 or flat.length_squared() < 0.5:
		return
	var thumb: Vector3 = fingers.cross(flat) if side == "R" else flat.cross(fingers)
	var turn := Quaternion((Basis(thumb, fingers, thumb.cross(fingers)) * Basis(knuckles, ahead, knuckles.cross(ahead)).transposed()).orthonormalized())
	Arm._rotate(bones, mine, wrist, Basis(Quaternion.IDENTITY.slerp(turn, w)))
	for finger: String in FINGERS:
		for joint: int in [2, 3, 4]:
			var bone: int = Arm.find_bone(bones, "%s%d" % [finger, joint], side)
			if bone >= 0:
				bones.set_bone_pose_rotation(bone, bones.get_bone_pose_rotation(bone).slerp(bones.get_bone_rest(bone).basis.get_rotation_quaternion(), w * 0.85))


func _swing(bones: Skeleton3D, mine: Transform3D, bone: int, child: int, to: Vector3) -> void:
	var origin: Vector3 = Arm._at(bones, mine, bone)
	var now: Vector3 = (Arm._at(bones, mine, child) - origin).normalized()
	var want: Vector3 = (to - origin).normalized()
	if now.length_squared() < 0.5 or want.length_squared() < 0.5 or now.dot(want) < -0.9999:
		return
	Arm._rotate(bones, mine, bone, Basis(Quaternion(now, want)))
