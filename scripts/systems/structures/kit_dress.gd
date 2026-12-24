extends RefCounted
## Chooses the skin a piece is drawn with (G-KIT). The kit records on the piece WHAT it built (kind, material, its
## numbers and what it stands beside); the mesh itself is made the first time the piece is placed and kept on the
## piece, so shared pieces are dressed once per run and a piece nobody places costs nothing.
##
## piece["mesh"] stays the plain massing: collision's twin, and what every test measures. wear(target, piece) puts
## the skin on a MeshInstance3D or a MultiMesh. A site the stream builds beyond FAR metres from the camera wears its
## massing at first and is dressed over the next frames, BUDGET_MS at a time, so streaming a village in costs a
## frame no more than the plain boxes did; the stream builds past the draw distance, so nobody sees the change.
## Whatever is closer than FAR is dressed on the spot.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Stone := preload("res://scripts/systems/structures/kit_skin_stone.gd")
const Tower := preload("res://scripts/systems/structures/kit_skin_tower.gd")
const Roof := preload("res://scripts/systems/structures/kit_skin_roof.gd")
const Wood := preload("res://scripts/systems/structures/kit_skin_wood.gd")
const Round := preload("res://scripts/systems/structures/kit_skin_round.gd")
const Furniture := preload("res://scripts/systems/structures/kit_furniture.gd")
const Camp := preload("res://scripts/systems/structures/kit_camp.gd")
const MASONRY: Array[String] = ["castle_wall", "blocks", "stone"]

## Set by StructureBuilder around each piece it makes (see kit_context.gd); empty for a piece made on its own.
static var context: Dictionary = {}
const FAR := 200.0
const BUDGET_MS := 2.0
## True while StructureBuilder makes a site that stands far from the camera, and where that site stands.
static var _defer: bool = false
static var _site: Vector3 = Vector3.ZERO
static var _queue: Array[Array] = []


static func note(piece: Dictionary, kind: String, mat: String, name: String, parts: Array, args: Dictionary = {}) -> Dictionary:
	piece["dress"] = {"kind": kind, "mat": mat, "name": name, "parts": parts, "args": args, "ctx": context}
	return piece


## Called around a site's build: `shared` is false for the castle, the tests and anything placed by hand.
static func begin(shared: bool, at: Vector3) -> void:
	_site = at
	var eye: Camera3D = _eye() if shared else null
	_defer = eye != null and eye.global_position.distance_to(at) > FAR


static func end() -> void:
	context = {}
	_defer = false


static func wear(target: Object, piece: Dictionary) -> void:
	if not _defer or piece.has("drawn") or not piece.has("dress"):
		target.set(&"mesh", mesh_of(piece))
		return
	target.set(&"mesh", piece["mesh"])
	if _queue.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.connect(_work)
	_queue.append([piece, weakref(target), _site])


## Skins still to be made.
static func waiting() -> int:
	return _queue.size()


static func _work() -> void:
	var started: int = Time.get_ticks_usec()
	var eye: Camera3D = _eye()
	var left: Array[Array] = []
	for job: Array in _queue:
		var target: Object = (job[1] as WeakRef).get_ref()
		if target == null:
			continue
		var near: bool = eye != null and eye.global_position.distance_to(job[2]) < FAR
		if near or (job[0] as Dictionary).has("drawn") or Time.get_ticks_usec() - started < int(BUDGET_MS * 1000.0):
			target.set(&"mesh", mesh_of(job[0]))
		else:
			left.append(job)
	_queue = left
	if _queue.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_work)


static func _eye() -> Camera3D:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	return tree.root.get_camera_3d() if tree != null and tree.root != null else null


static func mesh_of(piece: Dictionary) -> ArrayMesh:
	if not piece.has("dress"):
		return piece["mesh"]
	if not piece.has("drawn"):
		piece["drawn"] = _make(piece["dress"])
		(piece["dress"] as Dictionary).erase("parts")
	return piece["drawn"]


static func _make(d: Dictionary) -> ArrayMesh:
	var mat: String = d["mat"]
	var name: String = d["name"]
	var a: Dictionary = d["args"]
	var ctx: Dictionary = d["ctx"]
	KitSkin.floor_y = ctx.get("base", 0.0)
	KitSkin.deep = ctx.get("deep", false)
	var stone: bool = MASONRY.has(mat)
	var wood: bool = mat == "planks" or mat == "timber"
	var made: ArrayMesh = Camp.mesh_of(d)
	if made == null:
		made = Furniture.mesh_of(d)
	if made != null:
		return made
	var skin: KitSkin = null
	var surface: String = mat
	match str(d["kind"]):
		"wall":
			if stone:
				skin = Stone.wall(a["w"], a["h"], a["t"], a["opening"], a["plinth"], a["course"], ctx, name)
			elif wood:
				skin = Wood.board_wall(a["w"], a["h"], a["t"], a["opening"], ctx, name)
			elif mat == "plaster":
				skin = Wood.plaster_wall(a["w"], a["h"], a["t"], a["opening"], ctx, name)
		"broken_wall":
			if wood:
				skin = Wood.board_wall(a["w"], a["h"], a["t"], {}, ctx, name, 0.0, a["tops"])
			elif stone or mat == "plaster":
				skin = Stone.broken_wall(a["w"], a["h"], a["t"], a["tops"], ctx, name)
				surface = "stone" if mat == "plaster" else mat
		"lean_wall":
			if wood:
				skin = Wood.board_wall(a["w"], a["h"], a["t"], a["opening"], ctx, name, a["rise"])
			elif mat == "plaster":
				skin = Wood.plaster_wall(a["w"], a["h"], a["t"], a["opening"], ctx, name, a["rise"])
		"arch":
			if stone:
				skin = Stone.arch(a["w"], a["h"], a["t"], a["ow"], a["oh"], ctx, name)
		"block":
			if stone:
				skin = Tower.block(a["size"], a["plinth"], a["course"], ctx, name)
		"floor_slab":
			if wood:
				skin = Wood.floor_boards(a["size"], name)
			elif stone:
				skin = Stone.slab(a["size"], name)
				surface = "paving" if mat == "stone" else mat
		"stairs":
			if wood:
				skin = Wood.step_boards(a["w"], a["tread"], a["steps"], a["rise"], a["skirt"], name)
			elif stone:
				skin = Stone.stairs(a["w"], a["tread"], a["steps"], a["rise"], a["skirt"], ctx, name)
		"buttress":
			if stone:
				skin = Tower.buttress(a["w"], a["h"], a["depth"], ctx, name)
		"pillar":
			if stone:
				skin = Round.pillar(a["radius"], a["h"], StructureMaterials.surface_tile(mat), ctx, name)
		"timber_frame":
			if wood:
				skin = Wood.frame(a["w"], a["h"], a["d"], a["beam"], name)
		"gable":
			if stone:
				skin = Stone.gable(a["w"], a["rise"], a["t"], name)
			elif wood or mat == "plaster":
				skin = Wood.board_gable(a["w"], a["rise"], a["t"], mat == "plaster", name)
		"pitched_roof":
			if mat == "roof" or wood:
				skin = Roof.pitched_roof(a["w"], a["d"], a["rise"], a["t"], a["overhang"], name)
		"collapsed_roof":
			if mat == "roof" or wood:
				skin = Roof.collapsed_roof(a["w"], a["d"], a["rise"], a["t"], a["sag"], a["fallen"], a["fallen_size"], name)
		"lean_roof":
			if mat == "roof" or wood:
				skin = Roof.lean_roof(a["w"], a["d"], a["drop"], a["t"], a["overhang"], name)
		"rock":
			return Round.rocks((d["parts"][0][0] as StructureMeshBuilder).boxes, a["swell"], name + str(a["seed"]), StructureMaterials.surface_material("burnt_rock" if d["parts"][0][1] == "char" else "rock"))
	if skin != null:
		return skin.commit(StructureMaterials.surface_material(surface))
	var mesh := ArrayMesh.new()
	for part: Array in d["parts"]:
		var kind: String = str(part[1])
		Round.generic(part[0], kind, name).commit(StructureMaterials.surface_material(kind), mesh)
	return mesh
