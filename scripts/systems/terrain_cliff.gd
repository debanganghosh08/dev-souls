extends RefCounted
## The near ground with its steep cells cut finer, for terrain.gdshader to push out into blocks and ledges. Pure
## arithmetic over a chunk's sampled grid, so terrain.gd runs it on a worker thread. UV2.x is how far a point may move:
## nothing on the rim of a cliff, so the fine cells meet the plain ones without a crack.
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const PARTS := 4
## Rise over run where a cell begins to count as cliff and where it is one.
const EASY := 0.72
const SHEER := 1.15


## How much of a cliff each vertex of the grid is, (cells + 1) squared. All zero: nothing to refine.
static func steepness(grid: PackedFloat32Array, cells: int, spacing: float) -> PackedFloat32Array:
	var wide: int = cells + 2
	var cell := PackedFloat32Array()
	cell.resize(wide * wide)
	for j: int in wide:
		for i: int in wide:
			var a: float = TerrainMesh.grid_height(grid, cells, i - 1, j - 1)
			var b: float = TerrainMesh.grid_height(grid, cells, i, j - 1)
			var c: float = TerrainMesh.grid_height(grid, cells, i - 1, j)
			var d: float = TerrainMesh.grid_height(grid, cells, i, j)
			var rise: float = Vector2(b - a + d - c, c - a + d - b).length() * 0.5 / spacing
			cell[j * wide + i] = smoothstep(EASY, SHEER, rise)
	var out := PackedFloat32Array()
	out.resize((cells + 1) * (cells + 1))
	for j: int in cells + 1:
		for i: int in cells + 1:
			var k: int = j * wide + i
			out[j * (cells + 1) + i] = minf(minf(cell[k], cell[k + 1]), minf(cell[k + wide], cell[k + wide + 1]))
	return out


static func has_cliff(steep: PackedFloat32Array) -> bool:
	for w: float in steep:
		if w > 0.0:
			return true
	return false


## Surface arrays of the whole chunk at its finest: plain cells as TerrainMesh cuts them, cliff cells PARTS times finer.
static func arrays(grid: PackedFloat32Array, cells: int, spacing: float, skirt_depth: float, uv_origin: Vector2, uv_scale: float,
		origin: Vector2, holes: Array[Rect2], steep: PackedFloat32Array) -> Array:
	var side: int = cells + 1
	var fine := PackedByteArray()
	fine.resize(cells * cells)
	for j: int in cells:
		for i: int in cells:
			var k: int = j * side + i
			fine[j * cells + i] = 1 if maxf(maxf(steep[k], steep[k + 1]), maxf(steep[k + side], steep[k + side + 1])) > 0.0 else 0
	var out: Array = TerrainMesh.lod_arrays(grid, cells, 1, spacing, skirt_depth, uv_origin, uv_scale, origin, holes, fine)
	var verts: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = out[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = out[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = out[Mesh.ARRAY_INDEX]
	var moves := PackedVector2Array()
	moves.resize(verts.size())
	# Catmull-Rom weights of the four samples round a cell, for each of its points
	var curve: Array[Vector4] = []
	for n: int in PARTS + 1:
		var t: float = float(n) / PARTS
		curve.append(Vector4(-t + 2.0 * t * t - t * t * t, 2.0 - 5.0 * t * t + 3.0 * t * t * t, t + 4.0 * t * t - 3.0 * t * t * t, t * t * t - t * t) * 0.5)
	var lean: Array[Vector4] = []
	for n: int in PARTS + 1:
		var t: float = float(n) / PARTS
		lean.append(Vector4(-1.0 + 4.0 * t - 3.0 * t * t, -10.0 * t + 9.0 * t * t, 1.0 + 8.0 * t - 9.0 * t * t, 3.0 * t * t - 2.0 * t) * 0.5 / spacing)
	for j: int in cells:
		for i: int in cells:
			if fine[j * cells + i] == 0 or _in_hole(holes, origin, i, j, spacing):
				continue
			var k: int = j * side + i
			var w := Vector4(steep[k], steep[k + 1], steep[k + side], steep[k + side + 1])
			var rows: Array[Vector4] = []
			for q: int in 4:
				rows.append(Vector4(TerrainMesh.grid_height(grid, cells, i - 1, j - 1 + q), TerrainMesh.grid_height(grid, cells, i, j - 1 + q),
						TerrainMesh.grid_height(grid, cells, i + 1, j - 1 + q), TerrainMesh.grid_height(grid, cells, i + 2, j - 1 + q)))
			var n00: Vector3 = normals[k]
			var n10: Vector3 = normals[k + 1]
			var n01: Vector3 = normals[k + side]
			var n11: Vector3 = normals[k + side + 1]
			var first: int = verts.size()
			for u: int in PARTS + 1:
				var fu: float = float(u) / PARTS
				var col := Vector4(rows[0].dot(curve[u]), rows[1].dot(curve[u]), rows[2].dot(curve[u]), rows[3].dot(curve[u]))
				var along := Vector4(rows[0].dot(lean[u]), rows[1].dot(lean[u]), rows[2].dot(lean[u]), rows[3].dot(lean[u]))
				var near: float = lerpf(rows[1].y, rows[1].z, fu)
				var far: float = lerpf(rows[2].y, rows[2].z, fu)
				for v: int in PARTS + 1:
					var fv: float = float(v) / PARTS
					var move: float = lerpf(lerpf(w.x, w.y, fu), lerpf(w.z, w.w, fu), fv)
					var y: float = lerpf(lerpf(near, far, fv), col.dot(curve[v]), move)
					var at := Vector2(float(i) + fu, float(j) + fv) * spacing
					verts.append(Vector3(at.x, y, at.y))
					# the curve's own normal: the grid's is an average over 4 m, and at a brow that calls a wall half flat
					var own := Vector3(-along.dot(curve[v]), 1.0, -col.dot(lean[v])).normalized()
					normals.append(n00.lerp(n10, fu).lerp(n01.lerp(n11, fu), fv).lerp(own, move).normalized())
					uvs.append((uv_origin + at) * uv_scale)
					moves.append(Vector2(move, 0.0))
			for u: int in PARTS:
				for v: int in PARTS:
					var a: int = first + u * (PARTS + 1) + v
					var c: int = a + 1
					var b: int = a + PARTS + 1
					var d: int = b + 1
					if TerrainMesh.falls_along(verts[a].y, verts[b].y, verts[c].y, verts[d].y):
						indices.append_array(PackedInt32Array([a, b, d, a, d, c]))
					else:
						indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_TEX_UV2] = moves
	out[Mesh.ARRAY_INDEX] = indices
	return out


static func _in_hole(holes: Array[Rect2], origin: Vector2, i: int, j: int, spacing: float) -> bool:
	return not holes.is_empty() and Heightfield.point_in_holes(holes, origin.x + (float(i) + 0.5) * spacing, origin.y + (float(j) + 0.5) * spacing)
