extends Node
## Holds the player's figure in a chair for seat.gd: the captured "Sit" when this machine has it, else thighs and shins
## bent by hand over the standing idle. Lets go of everything it took when told to, or when it is freed.

const CLIP := &"ual/Sit"

var _player: AnimationPlayer = null
var _tree: AnimationTree = null
var _animator: Node = null
var _weapons: Node = null
var _bend: SkeletonModifier3D = null


static func on(who: Node3D, height: float) -> Node:
	var body: Node = who.get_node_or_null(^"Body/Model")
	if body == null:
		return null
	var made: Node = new()
	made.name = "SitPose"
	who.add_child(made)
	made.call(&"_hold", who, body, height)
	return made


func _hold(who: Node3D, body: Node, height: float) -> void:
	var players: Array[Node] = body.find_children("*", "AnimationPlayer", true, false)
	var trees: Array[Node] = body.find_children("*", "AnimationTree", true, false)
	_player = players[0] as AnimationPlayer if not players.is_empty() else null
	_tree = trees[0] as AnimationTree if not trees.is_empty() else null
	_weapons = who.get_node_or_null(^"Weapons")
	if _weapons != null and _weapons.has_method(&"stow"):
		_weapons.call(&"stow", true)
	if _player != null and _player.has_animation(CLIP):
		_animator = who.get_node_or_null(^"Animator")
		if _animator != null:
			_animator.set_physics_process(false)
		if _tree != null:
			_tree.active = false
		_player.get_animation(CLIP).loop_mode = Animation.LOOP_LINEAR
		_player.play(CLIP, 0.25)
		return
	var bones: Array[Node] = body.find_children("*", "Skeleton3D", true, false)
	if not bones.is_empty():
		_bend = Bend.new()
		_bend.name = "SitBend"
		(_bend as Bend).height = height
		(_bend as Bend).body = who
		bones[0].add_child(_bend)


func let_go() -> void:
	_release()
	queue_free()


func _release() -> void:
	if is_instance_valid(_player) and _player.current_animation == CLIP:
		_player.stop(true)
	if is_instance_valid(_tree):
		_tree.active = true
	if is_instance_valid(_animator):
		_animator.set_physics_process(true)
	if is_instance_valid(_weapons) and _weapons.has_method(&"stow"):
		_weapons.call(&"stow", false)
	if is_instance_valid(_bend):
		_bend.queue_free()
	_player = null
	_tree = null
	_animator = null
	_weapons = null
	_bend = null


func _exit_tree() -> void:
	_release()


## Hips down to the seat, thighs out level, shins down to the floor.
class Bend extends SkeletonModifier3D:
	const Arm := preload("res://scripts/systems/offhand_arm.gd")
	var height: float = 0.46
	var body: Node3D = null
	var _weight: float = 0.0

	func _process_modification_with_delta(delta: float) -> void:
		var bones: Skeleton3D = get_skeleton()
		if bones == null or body == null or not body.is_inside_tree():
			return
		_weight = move_toward(_weight, 1.0, delta * 4.0)
		var to_body: Transform3D = body.global_transform.affine_inverse() * bones.global_transform
		var hips: int = bones.get_bone_parent(Arm.find_bone(bones, "UpperLeg", "L"))
		if hips < 0:
			return
		var share: float = smoothstep(0.0, 1.0, _weight)
		var pose: Transform3D = bones.get_bone_global_pose(hips)
		var drop: float = (to_body * bones.get_bone_global_pose(Arm.find_bone(bones, "UpperLeg", "L"))).origin.y - height - 0.09
		pose.origin += to_body.basis.inverse() * Vector3(0.0, -drop * share, 0.0)
		bones.set_bone_global_pose(hips, pose)
		for side: String in ["L", "R"]:
			var x: float = -0.02 if side == "L" else 0.02
			_aim(bones, to_body, Arm.find_bone(bones, "UpperLeg", side), Arm.find_bone(bones, "LowerLeg", side), Vector3(x, -0.06, -1.0), share)
			_aim(bones, to_body, Arm.find_bone(bones, "LowerLeg", side), Arm.find_bone(bones, "Foot", side), Vector3(0.0, -1.0, -0.1), share)

	func _aim(bones: Skeleton3D, to_body: Transform3D, bone: int, tip: int, way: Vector3, share: float) -> void:
		if bone < 0 or tip < 0:
			return
		var now: Vector3 = (Arm._at(bones, to_body, tip) - Arm._at(bones, to_body, bone)).normalized()
		Arm._rotate(bones, to_body, bone, Basis(Quaternion.IDENTITY.slerp(Quaternion(now, way.normalized()), share)))
