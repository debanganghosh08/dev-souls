extends RefCounted
## A kitchen garden bed: a low mound of turned earth, ridged in rows, with something coming up in them. The
## owner, after playing: "there should be small gardens and all". Not a Footprint ground kind on purpose -- a
## bed beside a house must not grow the footprint the house is floored on, or twenty houses move up and down.
## One low kerb collider the player steps over rather than walks through.
##
## The crops are two of the scanned plants the woods are dressed with, at the lighter of their levels, merged
## into one surface a kind so a bed stays three draws. Without the assets the rows are only soil.

const Leaves := preload("res://scripts/systems/dressing_materials.gd")
const HEIGHT := 0.22
## [model, mesh, scale, metres between plants]: one flat and broad, one standing up.
const CROPS: Array[Array] = [
	["res://assets/models/lod/weed_plant_02/weed_plant_02.gltf", "weed_plant_02_a_L1", 1.5, 0.42],
	["res://assets/models/lod/celandine_01/celandine_01.gltf", "celandine_01_a_L1", 1.25, 0.34],
]


static func bed(w: float, d: float, rows: int, seed: int, mat: String, sink: float, name: String) -> Dictionary:
	var b := StructureKit.builder(mat, name)
	StructureKitProps.box(b, Vector3(0.0, (HEIGHT - sink) * 0.5, 0.0), Vector3(w, HEIGHT + sink, d), false)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var lines: int = maxi(1, rows)
	var pitch: float = w / float(lines)
	var places: Array[Array] = [[], []]
	for r: int in range(lines):
		var x: float = -w * 0.5 + pitch * (float(r) + 0.5)
		_furrow(b, x, pitch * 0.46, d * 0.49, rng)
		var kind: int = rng.randi() % CROPS.size()
		var per: int = maxi(2, int(d / float(CROPS[kind][3])))
		for i: int in range(per):
			if rng.randf() < 0.12:
				continue
			var z: float = -d * 0.5 + d * (float(i) + 0.5) / float(per)
			var size: float = float(CROPS[kind][2]) * rng.randf_range(0.7, 1.2)
			(places[kind] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size),
					Vector3(x + rng.randf_range(-0.04, 0.04), HEIGHT + 0.06, z + rng.randf_range(-0.05, 0.05))))
	StructureKitProps.collide(b, Vector3(0.0, (HEIGHT - sink) * 0.5, 0.0), Vector3(w, HEIGHT + sink, d))
	var piece: Dictionary = StructureKitProps.finish("garden_bed", [[b, mat]])
	# Worn as it is built: a skin redraws boxes and lathes only, and would leave rows and leaves out.
	piece.erase("dress")
	for kind: int in CROPS.size():
		_plant(piece["mesh"], CROPS[kind], places[kind])
	return piece


## One ridge of turned earth along Z: a low roof of short uneven lengths.
static func _furrow(b: StructureMeshBuilder, x: float, half: float, reach: float, rng: RandomNumberGenerator) -> void:
	var steps: int = maxi(3, int(reach * 2.0 / 0.35))
	var foot: float = HEIGHT - 0.02
	var was := Vector3(x, HEIGHT + 0.05, -reach)
	for i: int in range(1, steps + 1):
		var now := Vector3(x + rng.randf_range(-0.04, 0.04), HEIGHT + rng.randf_range(0.06, 0.12), -reach + reach * 2.0 * float(i) / float(steps))
		b.add_quad(Vector3(x - half, foot, was.z), Vector3(x - half, foot, now.z), now, was)
		b.add_quad(was, now, Vector3(x + half, foot, now.z), Vector3(x + half, foot, was.z))
		was = now


## Every plant of one kind as one more surface of `mesh`.
static func _plant(mesh: ArrayMesh, crop: Array, at: Array) -> void:
	if at.is_empty() or not ResourceLoader.exists(str(crop[0])):
		return
	var found: Dictionary = GrassMesh.model_mesh(str(crop[0]), str(crop[1]))
	if found.is_empty():
		return
	var plant: Mesh = found["mesh"]
	var tool := SurfaceTool.new()
	for xf: Transform3D in at:
		tool.append_from(plant, 0, xf * (found["local"] as Transform3D))
	tool.commit(mesh)
	var look: Material = Leaves.prepare(plant)
	mesh.surface_set_material(mesh.get_surface_count() - 1, look if look != null else plant.surface_get_material(0))
