extends "res://tests/test_case.gd"
## The finer near cliffs (terrain_cliff.gd) and the flatter-diagonal cut of every cell (terrain_mesh.gd).

const Cliff := preload("res://scripts/systems/terrain_cliff.gd")
const CELLS := 16
const SPACING := 2.0


# Flat ground on the left, a cliff rising to the right
func _grid(rise: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for j: int in CELLS + 3:
		for i: int in CELLS + 3:
			out.append(maxf(0.0, float(i - 9)) * rise + sin(float(j)) * 0.1)
	return out


func _none() -> Array[Rect2]:
	return [] as Array[Rect2]


func test_a_meadow_is_left_alone() -> void:
	assert_false(Cliff.has_cliff(Cliff.steepness(_grid(0.4), CELLS, SPACING)), "a gentle bank is no cliff")
	assert_true(Cliff.has_cliff(Cliff.steepness(_grid(4.0), CELLS, SPACING)), "a sixty degree face is")


func test_fine_cells_meet_plain_ones_without_a_crack() -> void:
	var grid: PackedFloat32Array = _grid(4.0)
	var steep: PackedFloat32Array = Cliff.steepness(grid, CELLS, SPACING)
	var made: Array = Cliff.arrays(grid, CELLS, SPACING, 0.0, Vector2.ZERO, 1.0, Vector2.ZERO, _none(), steep)
	var verts: PackedVector3Array = made[Mesh.ARRAY_VERTEX]
	var moves: PackedVector2Array = made[Mesh.ARRAY_TEX_UV2]
	var plain: int = (CELLS + 1) * (CELLS + 1)
	assert_true(verts.size() > plain * 2, "the cliff is cut finer")
	assert_eq(moves.size(), verts.size(), "every point knows how far it may move")
	for k: int in verts.size():
		var i: int = roundi(verts[k].x / SPACING)
		var j: int = roundi(verts[k].z / SPACING)
		if k < plain or not is_equal_approx(verts[k].x, i * SPACING):
			continue
		if steep[j * (CELLS + 1) + i] > 0.0 or steep[mini(CELLS, j + 1) * (CELLS + 1) + i] > 0.0 or steep[maxi(0, j - 1) * (CELLS + 1) + i] > 0.0:
			continue
		assert_true(is_zero_approx(moves[k].x), "the rim of the cliff stays put")
		if is_equal_approx(verts[k].z, j * SPACING):
			assert_true(absf(verts[k].y - TerrainMesh.grid_height(grid, CELLS, i, j)) < 0.001, "and lies on the plain ground")
	var area: float = 0.0
	var index: PackedInt32Array = made[Mesh.ARRAY_INDEX]
	for t: int in range(0, index.size(), 3):
		var across: Vector3 = (verts[index[t + 2]] - verts[index[t]]).cross(verts[index[t + 1]] - verts[index[t]])
		assert_true(across.y > 0.0, "every face looks up")
		area += across.y * 0.5
	assert_true(absf(area - pow(CELLS * SPACING, 2.0)) < 0.05, "no cell is missing and none lies twice (%.2f)" % area)


func test_a_ridge_is_cut_along_itself() -> void:
	assert_true(TerrainMesh.falls_along(5.0, 0.0, 0.0, 5.0), "a ridge from a to d is an edge")
	assert_false(TerrainMesh.falls_along(0.0, 5.0, 5.0, 0.0), "one from b to c too")
	assert_false(TerrainMesh.falls_along(0.0, 1.0, 1.0, 2.0), "a slope falling from d to a is cut across its fall")
	var grid: PackedFloat32Array = _grid(4.0)
	var mesh: PackedVector3Array = TerrainMesh.build_lod(grid, CELLS, 1, SPACING, 0.0, Vector2.ZERO, 1.0).get_faces()
	var walked: PackedVector3Array = TerrainMesh.collision_faces(grid, CELLS, SPACING)
	assert_eq(walked.size(), mesh.size(), "what one stands on has as many faces as what one sees")
	var off: float = 0.0
	for k: int in walked.size():
		off = maxf(off, walked[k].distance_to(mesh[k]))
	assert_true(off < 0.01, "and they are the same faces (%.3f)" % off)
