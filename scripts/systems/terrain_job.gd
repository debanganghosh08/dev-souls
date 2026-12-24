extends RefCounted
## Everything about one terrain chunk that is arithmetic, so that a worker thread can do it: the sampled grid, the
## surface arrays of every LOD and, where asked, the collision triangles. Reads the Heightfield and nothing else, and
## height_at has no state, so what comes out is the same on any thread. terrain.gd hangs the result on the main thread,
## which is the only part that touches nodes or servers. Preloaded, not a class_name.

var key: Vector2i
var origin: Vector2
var grid: PackedFloat32Array
## One array of surface arrays per LOD, finest first.
var levels: Array[Array] = []
var faces: PackedVector3Array
var task: int = -1
## Microseconds spent sampling and cutting meshes, for Terrain.stats().
var sample_usec: int = 0
var mesh_usec: int = 0

var _hf: Heightfield
var _cells: int
var _spacing: float
var _skirt: float
var _holes: Array[Rect2]
var _count: int
var _solid: bool


func _init(chunk: Vector2i, corner: Vector2, hf: Heightfield, cells: int, spacing: float, skirt: float, holes: Array[Rect2], lods: int, solid: bool) -> void:
	key = chunk
	origin = corner
	_hf = hf
	_cells = cells
	_spacing = spacing
	_skirt = skirt
	_holes = holes
	_count = lods
	_solid = solid


func run() -> void:
	var t0: int = Time.get_ticks_usec()
	grid = TerrainMesh.sample_grid(_hf, origin, _cells, _spacing)
	var t1: int = Time.get_ticks_usec()
	sample_usec = t1 - t0
	var uv_origin: Vector2 = origin + Vector2.ONE * _hf.size() * 0.5
	for level: int in _count:
		if _cells / (1 << level) < 1:
			break
		levels.append(TerrainMesh.lod_arrays(grid, _cells, 1 << level, _spacing, _skirt, uv_origin, 1.0 / maxf(1.0, _hf.size()), origin, _holes))
	mesh_usec = Time.get_ticks_usec() - t1
	if _solid:
		faces = TerrainMesh.collision_faces(grid, _cells, _spacing, origin, _holes)


func start() -> void:
	task = WorkerThreadPool.add_task(run, false, "ground")


func done() -> bool:
	return WorkerThreadPool.is_task_completed(task)


func wait() -> void:
	WorkerThreadPool.wait_for_task_completion(task)
	task = -1
