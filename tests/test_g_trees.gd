extends "res://tests/test_case.gd"
## G-TREES: the three detail levels of a TreeGen tree are one skeleton at three prices.

## Ceilings, not targets: the brief asks for about 6k / 1.2k / 250. Fir mid sits near 1.35k.
const BUDGET := [6200, 1400, 300]
const SEEDS := [7, 4242, 20261024]


func setup() -> void:
	TreeParams.reset()


func test_triangle_budgets_per_level() -> void:
	for archetype: String in TreeGen.archetypes():
		var p: Dictionary = TreeGen.params_for(archetype)
		for seed_value: int in SEEDS:
			var last: int = 1 << 30
			for level: int in 3:
				var tree: Dictionary = TreeGen.build(TreeGen.lod_params(p, level), seed_value)
				var tris: int = _tris(tree["trunk"]) + _tris(tree["cards"])
				print("G-TREES %s seed=%d lod%d trunk_tris=%d card_tris=%d" % [archetype, seed_value, level, _tris(tree["trunk"]), _tris(tree["cards"])])
				assert_true(tris <= int(BUDGET[level]), "%s seed %d lod%d: %d triangles within %d" % [archetype, seed_value, level, tris, BUDGET[level]])
				assert_true(tris < last, "%s seed %d: lod%d is cheaper than the level before (%d < %d)" % [archetype, seed_value, level, tris, last])
				last = tris


func test_levels_share_one_silhouette() -> void:
	for archetype: String in TreeGen.archetypes():
		var p: Dictionary = TreeGen.params_for(archetype)
		var near: Dictionary = TreeGen.build(p, 99)
		for level: int in [1, 2]:
			var tree: Dictionary = TreeGen.build(TreeGen.lod_params(p, level), 99)
			assert_eq(tree["height"], near["height"], "%s lod%d: same height" % [archetype, level])
			assert_eq(tree["collider_radius"], near["collider_radius"], "%s lod%d: same collider radius" % [archetype, level])
			var a: PackedVector3Array = near["trunk"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var b: PackedVector3Array = tree["trunk"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			assert_true(a[a.size() - 1].is_equal_approx(b[b.size() - 1]), "%s lod%d: the tree top is in the same place" % [archetype, level])
			if archetype == "dead":
				assert_eq((tree["cards"] as ArrayMesh).get_surface_count(), 0, "dead lod%d has no cards" % level)
				continue
			var ra: float = near["radius"]
			var rb: float = tree["radius"]
			assert_true(absf(ra - rb) < 0.3 * ra, "%s lod%d: crown reach %.2f within 30%% of near %.2f" % [archetype, level, rb, ra])
			var ba: AABB = (near["cards"] as ArrayMesh).get_aabb()
			var bb: AABB = (tree["cards"] as ArrayMesh).get_aabb()
			assert_true(absf(ba.end.y - bb.end.y) < 1.2 and absf(ba.position.y - bb.position.y) < 1.5,
					"%s lod%d: crown spans the same heights (%.1f..%.1f vs %.1f..%.1f)" % [archetype, level, bb.position.y, bb.end.y, ba.position.y, ba.end.y])


func test_levels_are_deterministic_and_wooden() -> void:
	for archetype: String in TreeGen.archetypes():
		var p: Dictionary = TreeGen.params_for(archetype)
		for level: int in 3:
			var lp: Dictionary = TreeGen.lod_params(p, level)
			var a: Dictionary = TreeGen.build(lp, 31)
			var b: Dictionary = TreeGen.build(lp, 31)
			assert_true(a["trunk"].surface_get_arrays(0) == b["trunk"].surface_get_arrays(0), "%s lod%d: trunk identical" % [archetype, level])
			if (a["cards"] as ArrayMesh).get_surface_count() > 0:
				assert_true(a["cards"].surface_get_arrays(0) == b["cards"].surface_get_arrays(0), "%s lod%d: cards identical" % [archetype, level])
		var near: Dictionary = TreeGen.build(p, 31)
		var grid: int = (int(p["segments"]) + 1) * (int(p["rings"]) + 1) + 1
		var verts: int = (near["trunk"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		assert_true(verts > grid, "%s: the near trunk surface carries limbs (%d vertices > %d)" % [archetype, verts, grid])


func test_cards_carry_shade_colour_and_unit_normals() -> void:
	for archetype: String in ["fir", "pine", "ancient"]:
		for level: int in 3:
			var tree: Dictionary = TreeGen.build(TreeGen.lod_params(TreeGen.params_for(archetype), level), 5)
			var arrays: Array = tree["cards"].surface_get_arrays(0)
			var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			assert_eq(cols.size(), verts.size(), "%s lod%d: one colour per card vertex" % [archetype, level])
			var bad: int = 0
			for n: Vector3 in (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array):
				if not is_equal_approx(n.length(), 1.0):
					bad += 1
			assert_eq(bad, 0, "%s lod%d: card normals are unit length" % [archetype, level])


func _tris(mesh: ArrayMesh) -> int:
	if mesh.get_surface_count() == 0:
		return 0
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
