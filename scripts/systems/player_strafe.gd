class_name PlayerStrafe
extends SkeletonModifier3D
## Lets the legs go one way while the chest faces another: the whole figure is turned toward the way it is walking
## and the spine turned back by as much, so one forward gait serves for stepping sideways round an enemy. Stepping
## back plays that gait backward.

const SPINE: Array[String] = ["Abdomen", "Torso", "Chest"]
## The most the hips turn from the chest; past it the feet slide a little instead.
const MOST_DEG := 58.0
const EASE := 9.0

## Radians the hips are turned at the moment.
var twist: float = 0.0
var _bones: PackedInt32Array = PackedInt32Array()
var _figure: Node3D


## Hangs one on `skeleton` ahead of every other modifier; `figure` is the node that is turned.
static func on(skeleton: Skeleton3D, figure: Node3D) -> PlayerStrafe:
	if skeleton == null or figure == null:
		return null
	var made := PlayerStrafe.new()
	for bone: String in SPINE:
		var at: int = skeleton.find_bone(bone)
		if at < 0:
			made.free()
			return null
		made._bones.append(at)
	made.name = "Strafe"
	made._figure = figure
	skeleton.add_child(made)
	skeleton.move_child(made, 0)
	return made


## For a body facing `facing` and moving at `velocity`: [radians the hips turn, 1 or -1 for the gait's direction].
static func stance(facing: Vector3, velocity: Vector3) -> Array:
	var way := Vector3(velocity.x, 0.0, velocity.z)
	var ahead := Vector3(facing.x, 0.0, facing.z)
	if way.length() < 0.3 or ahead.length() < 0.01:
		return [0.0, 1.0]
	var angle: float = ahead.signed_angle_to(way, Vector3.UP)
	var gait: float = 1.0
	if absf(angle) > deg_to_rad(110.0):
		angle -= signf(angle) * PI
		gait = -1.0
	var most: float = deg_to_rad(MOST_DEG)
	return [clampf(angle, -most, most), gait]


func aim(wanted: float, delta: float) -> void:
	twist = lerpf(twist, wanted, minf(EASE * delta, 1.0))
	if absf(twist) < 0.002 and wanted == 0.0:
		twist = 0.0
	_figure.rotation.y = twist


func _process_modification_with_delta(_delta: float) -> void:
	if twist == 0.0:
		return
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	var up: Vector3 = (skeleton.global_basis.inverse() * Vector3.UP).normalized()
	var turn := Basis(up, -twist / float(_bones.size()))
	for bone: int in _bones:
		var pose: Transform3D = skeleton.get_bone_global_pose(bone)
		skeleton.set_bone_global_pose(bone, Transform3D(turn * pose.basis, pose.origin))
