class_name HandHold
extends SkeletonModifier3D
## Closes the right hand round whatever it holds, and lets the left hang half shut (C-BODY). The standing and
## walking clips were made for a hand with mittens: their fingers point straight down past the hilt. The fist is
## the one the model's own sword clip makes, so nothing here knows an angle.

const FIST_CLIP := "CharacterArmature|Sword_Slash"
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Pinky", "Thumb"]
const EASE_PER_SEC := 9.0
## How far an idle hand closes by itself.
const SLACK := 0.34

var holding: bool = false
var left_holding: bool = false
var _grip: float = 0.0
## bone index -> its rotation in the fist, one table a hand
var _right: Dictionary = {}
var _left: Dictionary = {}


## Hangs one on the skeleton `hand` (a BoneAttachment3D) belongs to. Null when that is not one of the textured
## figures, which are the only ones with fingers worth closing.
static func on(hand: Node) -> HandHold:
	var skeleton: Skeleton3D = hand.get_parent() as Skeleton3D if hand != null else null
	if skeleton == null or not HumanLook.is_human(skeleton):
		return null
	var made := HandHold.new()
	made.name = "HandHold"
	if not made.learn(skeleton, _player_of(skeleton)):
		made.free()
		return null
	skeleton.add_child(made)
	return made


static func _player_of(skeleton: Node) -> AnimationPlayer:
	var node: Node = skeleton
	while node != null:
		var found: Array[Node] = node.find_children("*", "AnimationPlayer", false, false)
		if not found.is_empty():
			return found[0] as AnimationPlayer
		node = node.get_parent()
	return null


## Reads the fist out of the sword clip. False when there is none.
func learn(skeleton: Skeleton3D, clips: AnimationPlayer) -> bool:
	if clips == null or not clips.has_animation(FIST_CLIP):
		return false
	var clip: Animation = clips.get_animation(FIST_CLIP)
	for track: int in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone: String = clip.track_get_path(track).get_concatenated_subnames()
		if not FINGERS.any(func(f: String) -> bool: return bone.begins_with(f)):
			continue
		var index: int = skeleton.find_bone(bone)
		if index >= 0:
			(_right if bone.ends_with("R") else _left)[index] = clip.rotation_track_interpolate(track, clip.length * 0.5)
	return not _right.is_empty()


func _process_modification_with_delta(delta: float) -> void:
	_grip = move_toward(_grip, 1.0 if holding else SLACK, delta * EASE_PER_SEC)
	var skeleton: Skeleton3D = get_parent() as Skeleton3D
	if skeleton == null:
		return
	_close(skeleton, _right, _grip)
	# the arm that lifts a torch or a shield closes its own fist
	var lifted: float = 0.0
	for other: Node in skeleton.get_children():
		if other != self and other is SkeletonModifier3D and &"wanted" in other:
			lifted = maxf(lifted, float(other.get(&"weight")))
	_close(skeleton, _left, 1.0 if left_holding else SLACK * (1.0 - lifted))


static func _close(skeleton: Skeleton3D, fist: Dictionary, amount: float) -> void:
	if amount <= 0.001:
		return
	for bone: int in fist:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(fist[bone], amount))
