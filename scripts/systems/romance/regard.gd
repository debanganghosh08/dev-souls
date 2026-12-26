extends SkeletonModifier3D
## W33. A woman notices the player: her head comes round after him as he goes by, as far as a neck turns and no
## further, and now and then a free hand puts her hair straight, waves, or nudges the friend beside her. Laid over
## whatever her animation does and gone again when she has looked enough. Works in the world's frame.

const Arm := preload("res://scripts/systems/offhand_arm.gd")
const Poses := preload("res://scripts/systems/romance/poses.gd")
const NAME := "Regard"
const EASE := 0.7
## How far head and neck go round and up between them, radians, and how fast at most.
const ROUND := 1.15
const UP := 0.35
const TURN := 2.6
const GESTURE := 2.4
const STRAIGHT := 0.97

var wanted: float = 0.0
var weight: float = 0.0
## Whom she looks at: the player's own node, eyes at `eyes` over it.
var at: Node3D
var eyes: float = 1.55
var friend: Node3D
var _gesture: String = ""
var _clock: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _b: Dictionary = {}


static func on(figure: Node3D, target: Node3D) -> SkeletonModifier3D:
	var found: Array[Node] = figure.find_children("*", "Skeleton3D", true, false) if figure != null else []
	if found.is_empty():
		return null
	var bones: Skeleton3D = found[0] as Skeleton3D
	var made: SkeletonModifier3D = bones.get_node_or_null(NAME) as SkeletonModifier3D
	if made == null:
		made = new()
		made.name = NAME
		made._b = Poses._bones(bones)
		bones.add_child(made)
		bones.move_child(made, 0) # before what keeps hands off skirts
	made.at = target
	made.wanted = 1.0
	return made


## hair, wave or nudge, with whichever hand is free; false when neither is, or one is still going on.
func gesture(what: String) -> bool:
	if _gesture != "" or _hand_full():
		return false
	_gesture = what
	_clock = 0.0
	return true


func busy() -> bool:
	return _gesture != ""


# A lantern, a broom or a basket in her right hand: she only looks.
func _hand_full() -> bool:
	for child: Node in get_skeleton().get_children() if get_skeleton() != null else []:
		var seat: BoneAttachment3D = child as BoneAttachment3D
		if seat == null or not seat.visible or not seat.bone_name.begins_with("Middle1") or not seat.bone_name.ends_with("R"):
			continue
		for part: Node in seat.find_children("*", "MeshInstance3D", true, false): # a lantern put away by day is still there, unseen
			if (part as MeshInstance3D).is_visible_in_tree():
				return true
	return false


func _process_modification_with_delta(delta: float) -> void:
	var bones: Skeleton3D = get_skeleton()
	weight = move_toward(weight, wanted, delta / EASE)
	if weight <= 0.0 and wanted <= 0.0:
		queue_free()
		return
	if bones == null or at == null or not is_instance_valid(at) or not at.is_inside_tree() or _b.values().has(-1):
		return
	var mine: Transform3D = bones.global_transform
	var fwd: Vector3 = _ahead(bones, mine)
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var head: Vector3 = Arm._at(bones, mine, int(_b["Head"]))
	var to: Vector3 = at.global_position + Vector3.UP * eyes - head
	var yaw: float = atan2(-to.dot(right), to.dot(fwd)) # left is positive, as Vector3.UP turns
	# somebody behind her is looked for over the shoulder, and let go of altogether straight behind
	var reach: float = 1.0 - smoothstep(2.0, 2.8, absf(yaw))
	_yaw = move_toward(_yaw, clampf(yaw, -ROUND, ROUND) * reach, TURN * delta)
	_pitch = move_toward(_pitch, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -UP, UP) * reach, TURN * delta)
	var w: float = smoothstep(0.0, 1.0, weight)
	for part: Array in [["Neck", 0.4], ["Head", 0.6]]:
		Arm._rotate(bones, mine, int(_b[part[0]]), Basis(Vector3.UP, _yaw * float(part[1]) * w) * Basis(right, _pitch * float(part[1]) * w))
	if _gesture == "":
		return
	_clock += delta
	var g: float = smoothstep(0.0, 0.5, _clock) * (1.0 - smoothstep(GESTURE - 0.6, GESTURE, _clock)) * w
	if _clock >= GESTURE:
		_gesture = ""
	elif g > 0.001:
		_play(bones, mine, fwd, right, g)


# Which way her body looks: from the line of her shoulders, whatever the clip does with them.
func _ahead(bones: Skeleton3D, mine: Transform3D) -> Vector3:
	var across: Vector3 = Arm._at(bones, mine, int(_b["UpperArmR"])) - Arm._at(bones, mine, int(_b["UpperArmL"]))
	across.y = 0.0
	return Vector3.UP.cross(across.normalized()).normalized()


func _play(bones: Skeleton3D, mine: Transform3D, fwd: Vector3, right: Vector3, g: float) -> void:
	var head: Vector3 = Arm._at(bones, mine, int(_b["Head"]))
	var shoulder: Vector3 = Arm._at(bones, mine, int(_b["UpperArmR"]))
	match _gesture:
		"wave":
			var side: float = sin(_clock * 9.0) * 0.06
			var hand: Vector3 = shoulder + right * (0.2 + side) + Vector3.UP * 0.22 + fwd * 0.2
			_reach(bones, mine, hand, right + Vector3.DOWN, Vector3.UP + right * side * 5.0, fwd, g)
		"hair":
			# from the temple back behind the ear, slowly
			var along: float = smoothstep(0.6, GESTURE - 0.7, _clock)
			var by: Vector3 = _face(bones, mine)
			var out: Vector3 = by.cross(Vector3.UP).normalized()
			var spot: Vector3 = head + out * (0.17 - 0.01 * along) + Vector3.UP * lerpf(0.07, -0.05, along) + by * lerpf(0.05, -0.02, along)
			_reach(bones, mine, spot, right + Vector3.DOWN * 0.4, Vector3.UP * 0.8 - out * 0.5 - by * 0.4, -out, g)
		"nudge":
			var knock: float = maxf(sin(_clock * 6.0), 0.0) * 0.05
			_reach(bones, mine, shoulder + right * (0.13 + knock) + Vector3.DOWN * 0.3 + fwd * 0.2, right * 1.6 + Vector3.DOWN * 0.2, fwd - right * 0.4, Vector3.DOWN, g)


func _face(bones: Skeleton3D, mine: Transform3D) -> Vector3:
	var head: int = int(_b["Head"])
	var turned: Basis = mine.basis.orthonormalized() * bones.get_bone_global_pose(head).basis.orthonormalized() * bones.get_bone_global_rest(head).basis.orthonormalized().inverse()
	var look: Vector3 = turned * Vector3.DOWN # bones have z for height: ahead is -y
	look.y = 0.0
	return look.normalized()


func _reach(bones: Skeleton3D, mine: Transform3D, target: Vector3, pole: Vector3, fingers: Vector3, palm: Vector3, g: float) -> void:
	arm(bones, mine, _b, "R", target, pole, g)
	hand(bones, mine, _b, "R", fingers, palm, g)


## A two-bone reach of one arm, the elbow toward `pole`, no straighter than an arm is; shared with the dances.
static func arm(bones: Skeleton3D, mine: Transform3D, b: Dictionary, side: String, target: Vector3, pole: Vector3, g: float) -> void:
	var upper: int = int(b["UpperArm" + side])
	var lower: int = int(b["LowerArm" + side])
	var wrist: int = int(b["Wrist" + side])
	var shoulder: Vector3 = Arm._at(bones, mine, upper)
	var one: float = shoulder.distance_to(Arm._at(bones, mine, lower))
	var two: float = Arm._at(bones, mine, lower).distance_to(Arm._at(bones, mine, wrist))
	var goal: Vector3 = Arm._at(bones, mine, wrist).lerp(target, g)
	var from: Vector3 = goal - shoulder
	goal = shoulder + from.limit_length((one + two) * STRAIGHT)
	swing(bones, mine, upper, lower, Arm.solve_elbow(shoulder, goal, one, two, pole))
	swing(bones, mine, lower, wrist, goal)


## Turns `bone` by the least rotation that brings `child` onto the line through `to`.
static func swing(bones: Skeleton3D, mine: Transform3D, bone: int, child: int, to: Vector3) -> void:
	var origin: Vector3 = Arm._at(bones, mine, bone)
	var now: Vector3 = (Arm._at(bones, mine, child) - origin).normalized()
	var want: Vector3 = (to - origin).normalized()
	if now.length_squared() > 0.5 and want.length_squared() > 0.5 and now.dot(want) > -0.9999:
		Arm._rotate(bones, mine, bone, Basis(Quaternion(now, want)))


## The hand open: fingers along `along`, palm toward `palm`.
static func hand(bones: Skeleton3D, mine: Transform3D, b: Dictionary, side: String, along: Vector3, palm: Vector3, g: float) -> void:
	var wrist: int = int(b["Wrist" + side])
	var knuckles: Vector3 = (Arm._at(bones, mine, int(b["Index2" + side])) - Arm._at(bones, mine, int(b["Pinky2" + side]))).normalized()
	var ahead: Vector3 = Arm._at(bones, mine, int(b["Middle2" + side])) - Arm._at(bones, mine, wrist)
	ahead = (ahead - knuckles * ahead.dot(knuckles)).normalized()
	var fingers: Vector3 = along.normalized()
	var flat: Vector3 = (palm - fingers * palm.dot(fingers)).normalized()
	if knuckles.length_squared() < 0.5 or ahead.length_squared() < 0.5 or flat.length_squared() < 0.5:
		return
	var thumb: Vector3 = fingers.cross(flat) if side == "R" else flat.cross(fingers)
	var turn := Quaternion((Basis(thumb, fingers, thumb.cross(fingers)) * Basis(knuckles, ahead, knuckles.cross(ahead)).transposed()).orthonormalized())
	Arm._rotate(bones, mine, wrist, Basis(Quaternion.IDENTITY.slerp(turn, g)))
