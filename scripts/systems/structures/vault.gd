extends Node3D
## A roofed room above the ground, as a box: `size` metres round this node's middle, turned with it. Weather asks
## holds() so that no rain falls indoors and the light of the open sky stays outside. A room under the ground needs
## none: Weather knows by the terrain over it.

@export var size: Vector3 = Vector3(4.0, 3.0, 4.0)

static var _standing: Array[Node3D] = []


func _enter_tree() -> void:
	_standing.append(self)


func _exit_tree() -> void:
	_standing.erase(self)


func covers(at: Vector3) -> bool:
	var p: Vector3 = ((global_transform if is_inside_tree() else transform).affine_inverse() * at).abs()
	return p.x <= size.x * 0.5 and p.y <= size.y * 0.5 and p.z <= size.z * 0.5


static func holds(at: Vector3) -> bool:
	for vault: Node3D in _standing:
		if vault.call(&"covers", at):
			return true
	return false
