extends "res://tests/test_case.gd"
## Where the second hand takes hold of a two-handed weapon: under the first, on the shaft, never past its foot
## nor on the blade. How it looks is a matter for the pictures.

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


# A shaft of `length` metres that goes on for `foot` metres under the first hand; the head is along -Y.
func _shaft(length: float, foot: float) -> Node3D:
	var prop := Node3D.new()
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.04, length, 0.04)
	part.mesh = box
	part.position.y = foot - length * 0.5
	prop.add_child(part)
	_nodes.append(prop)
	return prop


func test_the_foot_is_the_end_behind_the_first_hand() -> void:
	for foot: float in [0.1, 0.2, 0.5, 0.9]:
		assert_true(absf(PlayerWeapons._foot_of(_shaft(1.6, foot)) - foot) < 0.001, "%.1f m of it under the hand" % foot)


func test_the_foot_is_found_through_nested_and_scaled_parts() -> void:
	var outer: Node3D = _shaft(1.0, 0.4)
	(outer.get_child(0) as Node3D).scale.y = 0.5
	# centre at -0.1, half of a halved metre on either side
	assert_true(absf(PlayerWeapons._foot_of(outer) - 0.15) < 0.001, "a scaled part counts as large as it is drawn")


func test_a_weapon_without_a_shape_has_no_foot() -> void:
	var bare := Node3D.new()
	_nodes.append(bare)
	assert_eq(PlayerWeapons._foot_of(bare), 0.0, "nothing to hold")
