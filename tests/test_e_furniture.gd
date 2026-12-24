extends TestCase
## E-FURNITURE: the benches, crates, stalls, washing and bones that are drawn over plain boxes. Collision must stay the
## box; the drawing must fill it, face outward and not weigh much.

const Dress := preload("res://scripts/systems/structures/kit_dress.gd")
const Furniture := preload("res://scripts/systems/structures/kit_furniture.gd")
const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
## Entry name -> [kind, params, most triangles].
const THINGS: Dictionary = {
	"benches": ["block", {"w": 1.5, "h": 0.45, "d": 0.45, "mat": "timber"}, 1000],
	"hall_benches": ["block", {"w": 4.0, "h": 0.45, "d": 0.6, "mat": "planks"}, 1600],
	"chapel_pews": ["block", {"w": 1.8, "h": 0.45, "d": 0.4, "mat": "planks"}, 1000],
	"cell_beds": ["block", {"w": 2.0, "h": 0.4, "d": 0.9, "mat": "planks"}, 2200],
	"cargo_crates": ["block", {"w": 0.75, "h": 0.65, "d": 0.75, "mat": "timber"}, 1800],
	"counters": ["block", {"w": 1.8, "h": 0.85, "d": 0.6, "mat": "planks"}, 5500],
	"workbench": ["block", {"w": 1.4, "h": 0.85, "d": 0.6, "mat": "timber"}, 1000],
	"embalm_bench": ["block", {"w": 1.4, "h": 0.5, "d": 2.0, "mat": "planks"}, 1300],
	"log_pile": ["block", {"w": 1.8, "h": 0.3, "d": 0.5, "mat": "timber"}, 1000],
	"sitting_logs": ["block", {"w": 1.4, "h": 0.45, "d": 0.45, "mat": "timber"}, 400],
	"washing_cloth": ["block", {"w": 1.1, "h": 0.8, "d": 0.06, "mat": "cloth"}, 1500],
	"anvil": ["block", {"w": 0.55, "h": 0.85, "d": 0.55, "mat": "iron"}, 700],
	"ribs_north": ["pillar", {"radius": 0.22, "h": 4.2, "sides": 6, "mat": "bone"}, 600],
	"spine": ["block", {"w": 1.3, "h": 1.1, "d": 1.6, "mat": "bone"}, 700],
	"skull": ["block", {"w": 2.6, "h": 1.5, "d": 3.4, "mat": "bone"}, 3000],
}


func _triangles(mesh: ArrayMesh) -> int:
	var n: int = 0
	for s: int in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func test_each_thing_has_its_own_form_and_keeps_its_box_to_bump_into() -> void:
	for name: String in THINGS:
		var spec: Array = THINGS[name]
		var piece: Dictionary = StructureBuilder.make_piece(spec[0], spec[1], name)
		assert_eq((piece["shapes"] as Array).size(), 1, "%s: one collider, as before" % name)
		var massing: AABB = (piece["mesh"] as ArrayMesh).get_aabb()
		var drawn: ArrayMesh = Dress.mesh_of(piece)
		assert_true(drawn != piece["mesh"] and drawn.get_surface_count() > 0, "%s is drawn" % name)
		var form: AABB = drawn.get_aabb()
		if not name.begins_with("ribs") and name != "spine" and name != "washing_cloth":
			assert_true(form.size.x < massing.size.x + 0.45 and form.size.z < massing.size.z + 0.3, "%s stays by its box (%s in %s)" % [name, form.size, massing.size])
			assert_true(form.size.x > massing.size.x * 0.75 and form.size.y > massing.size.y * 0.75, "%s fills its box (%s in %s)" % [name, form.size, massing.size])
		assert_true(form.position.y > -0.5, "%s does not hang under its foot (%.2f)" % [name, form.position.y])
		var n: int = _triangles(drawn)
		assert_true(n <= int(spec[2]), "%s: %d triangles of %d" % [name, n, spec[2]])
		for s: int in drawn.get_surface_count():
			assert_not_null(drawn.surface_get_material(s), "%s: surface %d has a material" % [name, s])


func test_a_free_shape_faces_outward() -> void:
	var t := Tube.new()
	t.ball(Vector3.ZERO, Vector3(1.0, 0.7, 1.0), 12, 8, Color.WHITE)
	t.rod(Vector3(4, 0, 0), Vector3(4, 2, 0), 0.3, 0.2, 9, Color.WHITE)
	var mesh := ArrayMesh.new()
	t.commit(Furniture.material("flesh"), mesh)
	var arrays: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var wrong: int = 0
	for k: int in range(0, idx.size(), 3):
		var a: Vector3 = v[idx[k]]
		var face: Vector3 = (v[idx[k + 1]] - a).cross(v[idx[k + 2]] - a)
		var mid: Vector3 = (a + v[idx[k + 1]] + v[idx[k + 2]]) / 3.0
		var from: Vector3 = Vector3.ZERO if mid.x < 2.0 else Vector3(4, 1, 0)
		# Godot's front face is the clockwise one: its cross product points inward.
		if face.length() > 0.00001 and face.dot(mid - from) > 0.0:
			wrong += 1
	assert_eq(wrong, 0, "no triangle is inside out")


func test_a_stall_wears_canvas_and_a_roof_wears_slates() -> void:
	var p: Dictionary = {"w": 2.5, "d": 3.4, "rise": 0.8, "t": 0.08, "overhang": 0.2, "mat": "cloth"}
	var stall: ArrayMesh = Dress.mesh_of(StructureBuilder.make_piece("pitched_roof", p, "roofs"))
	var last: Material = stall.surface_get_material(stall.get_surface_count() - 1)
	assert_true(last is ShaderMaterial and (last as ShaderMaterial).shader.resource_path.ends_with("cloth.gdshader"), "the awning is cloth")
	p["mat"] = "roof"
	assert_eq(Dress.mesh_of(StructureBuilder.make_piece("pitched_roof", p, "roofs")).surface_get_material(0), StructureMaterials.surface_material("roof"), "slates stay slates")


func test_nothing_else_changed_its_look() -> void:
	for spec: Array in [["block", "stone", "foundation"], ["block", "planks", "loft_beam"], ["block", "iron", "stays"], ["pillar", "stone", "column"]]:
		var piece: Dictionary = StructureBuilder.make_piece(spec[0], {"w": 1.0, "h": 1.0, "d": 1.0, "radius": 0.4, "mat": spec[1]}, spec[2])
		assert_null(Furniture.mesh_of(piece["dress"]), "%s keeps the look it had" % spec[2])


func test_the_fire_bowl_is_open_and_its_coals_lie_inside_it() -> void:
	var piece: Dictionary = StructureBuilder.make_piece("brazier", {"h": 1.0, "radius": 0.4, "sink": 0.0}, "brazier")
	var coals: PackedVector3Array = (piece["mesh"] as ArrayMesh).surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	assert_true(coals.size() > 100, "a heap of them")
	for v: Vector3 in coals:
		assert_true(Vector2(v.x, v.z).length() < 0.4 * 0.92, "a coal lies in the bowl")
		assert_true(v.y > 1.1 and v.y < 1.42, "neither under the bowl nor over the flame (%.2f)" % v.y)
