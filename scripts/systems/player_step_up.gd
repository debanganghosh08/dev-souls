extends RefCounted
class_name PlayerStepUp
## CharacterBody3D cannot climb steps: a 0.25 m stair tread reads as a wall, so the player sticks. When the
## way ahead is blocked at foot level but clear one step higher, lift the body onto the step and settle it.
## Teleporting is safe here only because test_move proved the raised volume is free.
##
## W22-D: the same move hauls a swimmer out of the water. A swimmer hangs 1.4 m under the surface and a
## shore lip can stand another metre above it, so `try_climb_out` probes the lifts of `climb_heights` --
## one step at a time up to the climb height -- and takes the lowest free one. It wants no floor (there is
## none under a swimmer) but it does want a wall and a push against it, so drifting past a bank never
## lifts anyone.


# Returns true when the body was lifted onto a step this frame.
static func try_step_up(body: CharacterBody3D, wish_dir: Vector3, max_step_height: float, probe_distance: float) -> bool:
	if not body.is_on_floor() or not body.is_on_wall():
		return false
	return _lift(body, wish_dir, max_step_height, probe_distance)


# Returns true when a swimmer was hauled onto the lowest free lip within `climb_height`. `step` is the
# probe spacing (the ordinary step height); a lip between two probes is reached by the probe above it.
static func try_climb_out(body: CharacterBody3D, wish_dir: Vector3, climb_height: float, step: float, probe_distance: float) -> bool:
	if not body.is_on_wall():
		return false
	for lift: float in climb_heights(step, climb_height):
		if _lift(body, wish_dir, lift, probe_distance):
			return true
	return false


# The lifts to probe, lowest first: every `step` up to and including `climb_height` (the last one is the
# climb height itself, so a lip exactly that high is still reached). Nothing when either is not positive.
static func climb_heights(step: float, climb_height: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if step <= 0.0 or climb_height <= 0.0:
		return out
	var lift: float = step
	while lift < climb_height - 0.0001:
		out.append(lift)
		lift += step
	out.append(climb_height)
	return out


static func _lift(body: CharacterBody3D, wish_dir: Vector3, height: float, probe_distance: float) -> bool:
	var flat: Vector3 = Vector3(wish_dir.x, 0.0, wish_dir.z)
	if flat.length_squared() < 0.0001 or height <= 0.0:
		return false
	var ahead: Vector3 = flat.normalized() * probe_distance
	if not body.test_move(body.global_transform, ahead):
		return false
	var lifted: Transform3D = body.global_transform.translated(Vector3.UP * height)
	if body.test_move(lifted, ahead):
		return false
	body.global_transform = lifted.translated(ahead)
	body.move_and_collide(Vector3.DOWN * (height + 0.05))
	return true
