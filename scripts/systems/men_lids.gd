extends RefCounted
## W30. Closes the eyes of a man of tools/build_men.py or the player: the shape SHUT on his skin and lashes. The women have
## hero_life.gd for it, and whoever has no such shape is left alone. No class_name.

const SHUT := &"shut"
const NOW := &"lids_shut"


## `much`: 0 open, 1 closed. Costs nothing while it stays the same.
static func close(figure: Node, much: float) -> void:
	if figure == null or is_equal_approx(float(figure.get_meta(NOW, 0.0)), much):
		return
	figure.set_meta(NOW, much)
	for node: Node in figure.get_children():
		var part: MeshInstance3D = node as MeshInstance3D
		var at: int = part.find_blend_shape_by_name(SHUT) if part != null and part.mesh != null else -1
		if at >= 0:
			part.set_blend_shape_value(at, much)
