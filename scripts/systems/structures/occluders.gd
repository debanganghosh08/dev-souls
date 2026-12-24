extends OccluderInstance3D
## Tells the renderer what a building hides. Every entry of the layout marked `"hides": true` (a wall or a floor with
## no opening in it, standing upright) becomes a box, and whatever is wholly behind those boxes is not drawn: from
## inside a hall the wood outside, from outside the hall. An entry with a hole in it must not carry the mark. Needs
## rendering/occlusion_culling/use_occlusion_culling in project.godot.

@export_file("*.json") var layout_path: String = ""
## A box is a little thinner than its wall, so that what lies against the wall is never taken for hidden.
const SHY := 0.06


func _ready() -> void:
	occluder = of(StructureBuilder.load_layout(layout_path))


static func of(layout: Dictionary) -> ArrayOccluder3D:
	var points := PackedVector3Array()
	var faces := PackedInt32Array()
	for entry: Dictionary in layout.get("pieces", []):
		if not bool(entry.get("hides", false)):
			continue
		var p: Dictionary = entry.get("params", {})
		var size := Vector3(float(p.get("w", 1.0)), float(p.get("h", p.get("t", 0.3))), float(p.get("d", p.get("t", 0.3))))
		for at: Transform3D in StructureBuilder.placements_of(entry):
			_box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), (size - Vector3.ONE * SHY) * 0.5, points, faces)
	var out := ArrayOccluder3D.new()
	out.set_arrays(points, faces)
	return out


static func _box(at: Transform3D, h: Vector3, points: PackedVector3Array, faces: PackedInt32Array) -> void:
	var first: int = points.size()
	for i: int in 8:
		points.append(at * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	for q: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		for k: int in [0, 1, 2, 0, 2, 3]:
			faces.append(first + int(q[k]))
