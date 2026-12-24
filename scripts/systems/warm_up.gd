extends Node
## What a level still owes when its _ready returns, paid behind the loading screen instead of in the player's first
## minute: the ground, the far woods and the grass finish building, every model that may come over a hill is loaded and
## drawn once, and so is a lamp of each shadow kind. The renderer cuts its shadow programs for every surface in the world
## when the first shadowed lamp of a kind is drawn: walking up to the first fire used to stop the game for a quarter
## of a second. main.gd adds it after the level and waits for `finished`. Preloaded, not a class_name.

signal finished()

const Models := preload("res://scripts/systems/item_models.gd")
const Field := preload("res://scripts/systems/pickup_field.gd")
const HitFeel := preload("res://scripts/systems/hit_feel.gd")
const FarWoods := preload("res://scripts/systems/forest_far.gd")
## Frame time spent on models and far trees while the screen is covered, and the longest the cover may stay.
const WORK_MS := 30.0
const LONGEST_SEC := 20.0
## Frames without a new pipeline before the renderer counts as ready.
const QUIET_FRAMES := 10
const REACH := 7.0
## Once everything stands, a look all the way round: this many directions, a few frames each.
const TURNS := 12
const TURN_FRAMES := 3
const ALONE_FRAMES := 8
## Nobody sees these frames: drawn small they cut the same programs and leave the card cool for the first minute.
const SMALL := 0.25
const LAST_FRAMES := 8
const GRASS_MS := 16.0

var _level: Node
var _todo: Array[Callable] = []
var _shelf := Node3D.new()
var _began: int = 0
var _quiet: int = 0
var _pipes: int = -1
var _own: Camera3D
var _eye: Camera3D
var _turned: int = 0
var _faded: float = 0.0
var _alone: int = 0
var _scale: float = 1.0
## Scene files read ahead of the walk that needs them, by path.
var _held: Dictionary = {}
var _grass_ms := Vector2.ZERO


func begin(level: Node) -> void:
	_level = level
	_began = Time.get_ticks_msec()
	_hurry(true)
	_scale = get_viewport().scaling_3d_scale
	get_viewport().scaling_3d_scale = minf(_scale, SMALL)
	_shelf.name = "Shelf"
	_shelf.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_shelf)
	for mode: OmniLight3D.ShadowMode in [OmniLight3D.SHADOW_CUBE, OmniLight3D.SHADOW_DUAL_PARABOLOID]:
		var lamp := OmniLight3D.new()
		lamp.omni_shadow_mode = mode
		lamp.shadow_enabled = true
		lamp.omni_range = REACH * 2.0
		lamp.position.x = float(mode)
		_shelf.add_child(lamp)
	var inventory: Node = get_node_or_null(^"/root/Inventory")
	if inventory != null:
		var seen: Dictionary = {}
		for entry: Dictionary in Field.load_entries("vale"):
			var id := StringName(str(entry.get("item", "")))
			if id != &"" and not seen.has(id):
				seen[id] = true
				_todo.append(_show_item.bind(id, inventory))
	var met: Dictionary = {}
	var cast: CastDirector = _level.get_node_or_null(^"Cast") as CastDirector
	for post: CastDirector.Post in cast.posts() if cast != null else ([] as Array[CastDirector.Post]):
		if not met.has(post.kind):
			met[post.kind] = true
			_todo.append(_show_person.bind(post.kind, cast.look_of(post)) if post.person else _show_enemy.bind(post.kind))
	var people: Dictionary = EnemyTable.read(CastDirector.PEOPLE).get("people", {})
	for who: Variant in people:
		_want(str((people[who] as Dictionary).get("seat", "")))
	var sites: Settlements = _level.get_node_or_null(^"Settlements") as Settlements
	for path: String in sites.prop_scenes() if sites != null else PackedStringArray():
		_want(path)
	_todo.append(_show_boat)
	_todo.append(_show_sparks)
	for shot: String in [EnemyProjectile.ARROW_MODEL, ""]:
		_todo.append(_show_shot.bind(shot))


# Ground and grass grow at a pace that leaves a frame of play alone. Here there is no play yet.
func _hurry(on: bool) -> void:
	var terrain: Terrain = _level.get_node_or_null(^"%Terrain") as Terrain
	if terrain != null:
		terrain.hurry = on
	var grass: Grass = _level.get_node_or_null(^"%Grass") as Grass
	if grass == null:
		return
	if on:
		_grass_ms = Vector2(grass.first_fill_budget_ms, grass.fill_budget_ms)
	grass.first_fill_budget_ms = GRASS_MS if on else _grass_ms.x
	grass.fill_budget_ms = GRASS_MS if on else _grass_ms.y


func _want(path: String) -> void:
	if path != "" and not _held.has(path) and ResourceLoader.exists(path):
		_held[path] = null
		_todo.append(_show_scene.bind(path))


# Only what a scene looks like: its scripts would enter a fire or a gate in the world's books.
func _show_scene(path: String) -> void:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return
	_held[path] = packed
	var whole: Node = packed.instantiate()
	if whole is MarshMist:
		(whole as MarshMist).build()
	for node: Node in whole.find_children("*", "MeshInstance3D", true, false) + [whole]:
		var from: MeshInstance3D = node as MeshInstance3D
		if from == null or from.mesh == null:
			continue
		var bare := MeshInstance3D.new()
		bare.mesh = from.mesh
		bare.material_override = from.material_override
		for i: int in from.get_surface_override_material_count():
			bare.set_surface_override_material(i, from.get_surface_override_material(i))
		_put(bare)
	whole.free()


func _show_boat() -> void:
	var boat := Boat.new()
	boat.apply(Boat.load_tuning())
	_put(BoatHull.build(boat.hull, boat.draft))
	boat.free()


func _show_sparks() -> void:
	var sparks: GPUParticles3D = HitFeel.sparks()
	sparks.process_mode = Node.PROCESS_MODE_ALWAYS
	sparks.emitting = true
	_put(sparks)


func _show_shot(model: String) -> void:
	var bolt := EnemyProjectile.new()
	bolt.dress(model)
	_put(bolt)


func _show_item(id: StringName, inventory: Node) -> void:
	var definition: Dictionary = inventory.call(&"definition", id)
	if not definition.is_empty():
		_put(Models.build(id, definition))


func _show_enemy(kind: String) -> void:
	_put(CastLook.build(EnemyTable.kind(kind).get("look", {}), kind, EnemyTable.gear()))


# Skin lets light through, which is a program of its own for everything in sight: the first villager met cost a third of
# a second. And a villager is a face, a garment and a coat of paint to work out, which the looks keep once done.
func _show_person(who: String, look: Dictionary) -> void:
	_put(CastLook.build(look, "npc_" + who, EnemyTable.gear()))


# A loose grid in front of the camera: a thing out of sight is a thing not drawn.
func _put(model: Node3D) -> void:
	if model == null:
		return
	var n: int = _shelf.get_child_count()
	model.position = Vector3(float(n % 12) * 0.6 - 3.3, float(n / 12 % 8) * 0.5 - 1.8, 0.0)
	_shelf.add_child(model)


func _process(_delta: float) -> void:
	if _level == null:
		return
	var started: int = Time.get_ticks_msec()
	# the camera is still finding its place behind the player: what falls out of its sight warms nothing
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		_shelf.global_transform = cam.global_transform.translated_local(Vector3(0.0, 0.0, -REACH))
	while not _todo.is_empty() and Time.get_ticks_msec() - started < WORK_MS:
		(_todo.pop_front() as Callable).call()
	var ready: bool = _todo.is_empty()
	# once among the lamps, once without them: a light more or less is another program
	if ready and _alone < ALONE_FRAMES:
		_shelf.visible = false
		_alone += 1
		ready = false
	_fade_player(0.0 if ready else 0.9)
	var woods: Node = _level.get_node_or_null(^"FarWoods")
	var sites: Settlements = _level.get_node_or_null(^"Settlements") as Settlements
	if sites != null and not sites.prime(maxf(2.0, WORK_MS - float(Time.get_ticks_msec() - started))):
		ready = false
	if woods is FarWoods and not (woods as FarWoods).work(maxf(2.0, WORK_MS - float(Time.get_ticks_msec() - started))):
		ready = false
	var terrain: Terrain = _level.get_node_or_null(^"%Terrain") as Terrain
	if terrain != null and not terrain.is_built():
		ready = false
	var grass: Grass = _level.get_node_or_null(^"%Grass") as Grass
	if grass != null and int(grass.stats()["pending"]) > 0:
		ready = false
	ready = ready and _look_round()
	var pipes: int = pipelines()
	_quiet = _quiet + 1 if pipes == _pipes and ready else 0
	_pipes = pipes
	if _quiet >= QUIET_FRAMES or Time.get_ticks_msec() - _began > LONGEST_SEC * 1000.0:
		_end()


## Programs the renderer has cut so far: when this stops rising, everything in sight can be drawn without a pause.
static func pipelines() -> int:
	var count: int = 0
	for what: RenderingServer.RenderingInfo in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		count += int(RenderingServer.get_rendering_info(what))
	return count


# camera_fade.gd thins the player's body out when a wall pushes the camera into it: programs of their own again.
func _fade_player(share: float) -> void:
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player == null or is_equal_approx(share, _faded):
		return
	_faded = share
	for part: Node in player.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).transparency = share


# One frame of the look round; true when it has been all the way.
func _look_round() -> bool:
	if _turned == 0:
		_eye = get_viewport().get_camera_3d()
		if _eye == null:
			return true
		_own = Camera3D.new()
		add_child(_own)
		_own.fov = _eye.fov
		_own.near = _eye.near
		_own.far = _eye.far
		_own.make_current()
	if _turned >= TURNS * TURN_FRAMES:
		if is_instance_valid(_eye):
			_eye.make_current()
		return true
	_own.global_transform = Transform3D(Basis(Vector3.UP, TAU * float(_turned / TURN_FRAMES) / float(TURNS)), _eye.global_position + Vector3.UP * 0.5)
	_turned += 1
	return false


func _end() -> void:
	set_process(false)
	_hurry(false)
	get_viewport().scaling_3d_scale = _scale
	if _own != null:
		_own.queue_free()
	# kept, unseen: a model file that nobody holds is read from the disk again when the first of its kind is met
	_shelf.visible = false
	var cast: Node = _level.get_node_or_null(^"Cast")
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if cast is CastDirector and player != null:
		(cast as CastDirector).settle(player.global_position)
	# the villagers just made and the picture at its full size are drawn a few times before anyone sees them
	for _i: int in LAST_FRAMES:
		await get_tree().process_frame
	print("WARM ms=%d shelf=%d pipelines=%d" % [Time.get_ticks_msec() - _began, _shelf.get_child_count(), _pipes])
	finished.emit()
