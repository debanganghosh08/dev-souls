class_name Plumb
extends Node
## A thing that hangs from a fist, such as a lantern: whatever the arm does, its parent hangs straight down from
## `pivot` (in the space of the seat it rides on) and only turns with the hand. Put there by CastLook.hold.

var pivot: Vector3
var drop: Vector3
var size: Vector3 = Vector3.ONE


func _process(_delta: float) -> void:
	var item: Node3D = get_parent() as Node3D
	var seat: Node3D = item.get_parent_node_3d()
	if seat == null:
		return
	var hand: Transform3D = seat.global_transform
	var ahead := Vector3(hand.basis.z.x, 0.0, hand.basis.z.z)
	if ahead.length_squared() < 0.000001:
		return
	ahead = ahead.normalized()
	var upright := Basis(Vector3.UP.cross(ahead), Vector3.UP, ahead) * hand.basis.get_scale().x
	item.global_transform = Transform3D(upright.scaled_local(size), hand * pivot + upright * drop)
