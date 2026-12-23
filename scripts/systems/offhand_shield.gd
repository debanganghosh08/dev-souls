extends Node3D
## The shield on the left arm (I-ITEMS). It hangs from the forearm, comes up in front of the chest while the
## player guards, and is slung across the back while that hand holds the torch. Drawn only: what a guard stops
## is PlayerGear and GearStats. A child of the unscaled player, placed each frame from the bones' poses in the
## player's own frame, for the same reason the torch is.

const Models := preload("res://scripts/systems/item_models.gd")
const ArmModifier := preload("res://scripts/systems/offhand_arm.gd")
const EASE_PER_SEC := 9.0
## Slung: centre between the shoulder blades, face to the rear, tipped as a strap would tip it.
const SLUNG := Vector3(0.02, 1.13, 0.235)
const SLUNG_TIP_DEG := 24.0

@export var skeleton_path: NodePath = ^"../Body/Model/RootNode/CharacterArmature/Skeleton3D"

var _torch: Node = null
var _player: Node = null
var _skeleton: Skeleton3D = null
var _elbow: int = -1
var _wrist: int = -1
var _shown: StringName = &""
var _model: Node3D = null


func _ready() -> void:
	_player = get_parent()
	_torch = get_node_or_null(^"../OffhandTorch")
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	if _skeleton != null:
		_elbow = ArmModifier.find_bone(_skeleton, "LowerArm")
		_wrist = ArmModifier.find_bone(_skeleton, "Wrist")
	set_process(false)


func shown() -> StringName:
	return _shown


func show_item(id: StringName, definition: Dictionary) -> void:
	if id == _shown:
		return
	_shown = id
	if _model != null:
		_model.queue_free()
		_model = null
	if id != &"":
		_model = Models.build(id, definition)
		add_child(_model)
	set_process(id != &"")


func _process(delta: float) -> void:
	var want: Transform3D = hanging()
	if _player != null and _player.has_method(&"is_guarding") and _player.is_guarding():
		want = guarding()
	elif _torch != null and _torch.is_raised():
		want = slung()
	transform = transform.interpolate_with(want, clampf(delta * EASE_PER_SEC, 0.0, 1.0))


func guarding() -> Transform3D:
	var arm: SkeletonModifier3D = _torch.arm() if _torch != null else null
	var fist: Vector3 = arm.grip.origin if arm != null and arm.weight > 0.05 else Vector3(-0.05, 1.2, -0.42)
	return Transform3D(facing(Vector3(-0.12, 0.05, -1.0), Vector3.UP), fist + Vector3(-0.04, -0.06, -0.075))


static func slung() -> Transform3D:
	return Transform3D(facing(Vector3(0.0, 0.08, 1.0), Vector3(sin(deg_to_rad(SLUNG_TIP_DEG)), cos(deg_to_rad(SLUNG_TIP_DEG)), 0.0)), SLUNG)


func hanging() -> Transform3D:
	if _skeleton == null or _elbow < 0 or _wrist < 0 or not is_inside_tree():
		return Transform3D(facing(Vector3.LEFT, Vector3.UP), Vector3(-0.27, 1.0, -0.03))
	var to_body: Transform3D = (_player as Node3D).global_transform.affine_inverse() * _skeleton.global_transform
	var elbow: Vector3 = to_body * _skeleton.get_bone_global_pose(_elbow).origin
	var wrist: Vector3 = to_body * _skeleton.get_bone_global_pose(_wrist).origin
	var up: Vector3 = (elbow - wrist).normalized()
	return Transform3D(facing(Vector3(-1.0, 0.0, -0.25), up), elbow.lerp(wrist, 0.6) + Vector3(-0.075, 0.0, -0.01))


## A basis whose +Z looks along `ahead` with +Y as near `up` as that allows.
static func facing(ahead: Vector3, up: Vector3) -> Basis:
	var z: Vector3 = ahead.normalized()
	var x: Vector3 = up.cross(z).normalized()
	return Basis(x, z.cross(x), z)
