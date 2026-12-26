extends Node3D
## Ashen Vale: the first real area. Composes Terrain, Sky, Forest, LevelDressing, the Mirror Pond's water
## plane and the player on a Heightfield-driven landscape. Everything that touches the ground samples
## the terrain, nothing invents a height. Debug readout behind `debug_toggle` (F3). With the user arg
## `--probe` (tests/test_terrain.gd) it prints machine-readable PROBE lines once the terrain is built and
## the player has settled, then quits -- only when it is the root scene, so main.tscn can load it.
##
## Load (W22-B): every step of _ready is timed into `_load_ms` and printed once as `LOAD vale ...` and, in a
## probe, as `PROBE load ...` -- the same keys in the same order (LOAD_KEYS), so the suite can hold the line
## to what it claims. Sites, trees and dressing STREAM: each system is given the player and builds what is
## within its build radius, freeing what is beyond its free radius (the gap is the hysteresis). The radii
## are derived from each system's own draw range so nothing that used to be visible goes missing; a probe
## sweeps a grid of centres across the whole map (PROBE stream) so every site and chunk is built at least
## once and the content counts the older tests pin are still measured, not assumed.

## Places built into the scene, and the metres from which the largest piece of each is still drawn.
const LANDMARKS: Dictionary[NodePath, float] = {^"CastleMorrow": 900.0, ^"Village": 420.0, ^"HearthChamber": 70.0}
const PROBE_SETTLE_FRAMES := 240
const PROBE_MAX_FRAMES := 1500
## `--probe-sprint` (W8-G): once the lattice has settled, the player runs at sprint speed along a straight
## line for SPRINT_FRAMES simulated 60 fps frames, Grass is stepped once per frame by hand (its own _process
## is off, so headless frame pacing cannot flatter it), and every frame the lattice cells still unfilled
## within SPRINT_NEAR metres are counted. The line leaves the spawn for the castle hill: meadow, the east
## road and the densest zone in the Vale, all dry and gentle (checked against the heightfield, W8-G report).
const SPRINT_FRAMES := 1500
const SPRINT_FPS := 60.0
const SPRINT_NEAR := 30.0
## The far band too (W8-G2): the grass layer's shader fade starts at 52 m and the far ring is thinned to a
## quarter, so a cell still unfilled inside 50 m is the first that could ever be seen.
const SPRINT_FAR := 50.0
const SPRINT_FROM := Vector2(60.0, 80.0)
const SPRINT_TOWARD := Vector2(300.0, -120.0)
const SPAWN_LIFT := 0.6
const SETTLE_TOLERANCE := 0.5
const TREE_MAX_SLOPE := 38.0
const TREE_SHORE_CLEARANCE := 0.8
const PROP_MAX_SLOPE := 34.0
const RIDGE_MARGIN := 15.0
## The Rim Woods (data/forest/vale_groves.json, `rings`) climb the inside of the ridge and cover its flat top, to the cliff edge.
const RIM_WOODS_END := 578.0
## Pines hold on to a hillside no field tree would: only the faces the shader paints as bare cliff stay empty.
const RIM_MAX_SLOPE := 50.0
const ForestFar := preload("res://scripts/systems/forest_far.gd")
const Footpaths := preload("res://scripts/systems/footpaths.gd")
const WATER_COLOUR := Color(0.33, 0.37, 0.39, 0.62)
## Fitting the Sluice Wheel in the castle sets this; the pond then empties and the basin can be walked into,
## which is the only way down to the Hearth (docs/GAME_DESIGN.md). The wheel itself is found in the Barrens,
## so until that area exists the socket refuses and this never fires in play -- `--probe-drained` sets it.
const DRAINED_FLAG := &"pond_drained"
const WATER_FALL_SEC := 7.0
## Grass stops this far inside the ridge's inner radius; the ridge slopes would kill it anyway.
const GRASS_RIDGE_MARGIN := 30.0
## Edge of the squares the riverbank mask is built on. Grass asks it once per blade and there are
## tens of thousands of blades a second while the lattice fills, so the question has to be a
## dictionary lookup rather than a walk down the river's twelve segments -- which is what it was for
## one afternoon, and it cost the fill half a millisecond a frame.
const WET_CELL := 3.0
## Built ground, from data/sites/ (D-022). Grass stops this far outside a wall or floor; trees and scattered
## props need more room than a point, so they keep a clearance.
const SITE_KEEP_OUT_MARGIN := 0.3
const TREE_SITE_CLEARANCE := 3.0
const PROP_SITE_CLEARANCE := 1.5
## Streaming radii (W22-B). Build = the system's own draw range plus a margin for a thing's own extent, so
## a house or a chunk is standing before its distance fade would show it; free = build plus a gap wide
## enough that walking a boundary cannot build and free the same thing each step.
const SITE_STREAM_MARGIN := 20.0
const SITE_STREAM_GAP := 80.0
const TREE_STREAM_MARGIN := 20.0
const TREE_STREAM_GAP := 60.0
const DRESSING_STREAM_MARGIN := 20.0
const DRESSING_STREAM_GAP := 50.0
## The load line's fields, in print order. `startup` is engine start to this _ready (autoloads, the scene
## and the fixed sites' own builds); the rest are the steps of _ready; `total` is _ready wall-clock.
const LOAD_KEYS: Array[String] = ["startup", "terrain_begin", "water", "pond", "keepout", "wet", "settlements",
		"forest", "forest_plan", "forest_mesh", "forest_ground", "forest_build", "dressing", "dressing_mesh",
		"dressing_plan", "dressing_build", "grass_bind", "grass_rebuild", "total"]
const READOUT := "pos  (%.1f, %.1f, %.1f)\nterrain h  %.2f   slope  %.1f deg   %s\nchunks  %d / %d built   collision  %d   build  %d ms\ntrees  %d resident   dressing  %d   sites  %d resident\ngrass  %d cells   %d instances   %d pending\nfps  %d\n\nWASD move   Shift sprint   Space dodge   mouse look   F3 hide this readout"

@onready var _terrain: Terrain = %Terrain
@onready var _forest: Forest = %Forest
@onready var _dressing: LevelDressing = %Dressing
@onready var _grass: Grass = %Grass
@onready var _rivers: Water = get_node_or_null(^"%Rivers") as Water
@onready var _player: PlayerController = %Player
@onready var _label: Label = %DebugLabel
@onready var _water: MeshInstance3D = %Water
@onready var _settlements: Settlements = get_node_or_null(^"%Settlements") as Settlements

var _game: Node
var _flags: Node
var _keep_out: KeepOutMask
var _paths: Footpaths
# Squares of the map that a river reaches into, built once from the heightfield. See WET_CELL.
var _wet: Dictionary = {}
var _water_material: StandardMaterial3D
var _drained: bool = false
var _spawn: Vector3 = Vector3.ZERO
var _load_ms: Dictionary = {}
var _grass_bound: bool = false
var _biomes_read: bool = false
var _grass_biomes: Array[Plane] = []
var _grass_feathers: Array[float] = []
var _probe: bool = false
var _probe_frames: int = 0
var _probe_done: bool = false
var _sprint: bool = false
var _sprint_running: bool = false
## `--probe-phases` (W8-G2): profile every grass layer's fill phases through the sprint and print them.
## Its clock reads inflate the cost figures, so it is a separate run from a timing one.
var _phases: bool = false
## The probe frame on which the grass lattice first settled (every cell filled), -1 until it has: a sprint
## waits for it, so the sprint measures running into new grass, not the tail of the spawn fill.
var _settle_frame: int = -1
var _sprint_max_unfilled_far: int = 0
var _sprint_frame: int = 0
var _sprint_max_unfilled: int = 0
var _sprint_unfilled_frames: int = 0
var _sprint_settled: bool = false


func _ready() -> void:
	var ready_at: int = Time.get_ticks_usec()
	_load_ms["startup"] = float(Time.get_ticks_msec())
	_game = get_node_or_null(^"/root/Game")
	_label.visible = false
	var hf: Heightfield = _terrain.heightfield
	_spawn = hf.spawn_point() + Vector3.UP * SPAWN_LIFT
	var t: int = Time.get_ticks_usec()
	_terrain.begin_build(_spawn)
	t = _lap("terrain_begin", t)
	_place_water(hf)
	t = _lap("water", t)
	_bind_pond(hf)
	t = _lap("pond", t)
	# Before anything scatters: every placement filter below asks this mask what is built where.
	_keep_out = SiteRegistry.keep_out("vale", SITE_KEEP_OUT_MARGIN)
	_paths = Footpaths.of("vale")
	TerrainMaterial.set_paths(TerrainMaterial.get_material({}, hf.water_level()), _paths)
	t = _lap("keepout", t)
	_build_wet_mask(hf)
	t = _lap("wet", t)
	if _settlements != null:
		_settlements.stream_build_radius = _settlements.draw_distance + _settlements.draw_fade + SITE_STREAM_MARGIN
		_settlements.stream_free_radius = _settlements.stream_build_radius + SITE_STREAM_GAP
		_settlements.prepare(hf)
		_settlements.settle(_spawn)
		_settlements.track(_player)
	# The three places that are part of this scene: a buttress of the castle is a landmark, its door hinges are not.
	for place: NodePath in LANDMARKS:
		if has_node(place):
			Settlements.limit_draw(get_node(place), LANDMARKS[place], LANDMARKS[place] * 0.1)
	# What lies about to be picked up (I-ITEMS): data/pickups/vale.json, stood up near the player.
	var pickups: Node = get_node_or_null(^"%Pickups")
	if pickups != null:
		pickups.call(&"prepare", hf)
		pickups.call(&"track", _player)
	t = _lap("settlements", t)
	_forest.height_sampler = _terrain.height_at
	_forest.placement_filter = _tree_allowed
	_forest.stream_build_radius = _forest.cull_distance + TREE_STREAM_MARGIN
	_forest.stream_free_radius = _forest.stream_build_radius + TREE_STREAM_GAP
	_forest.rebuild()
	_forest.settle(_spawn)
	_forest.track(_player)
	var far_woods: Node3D = ForestFar.new()
	far_woods.name = "FarWoods"
	add_child(far_woods)
	far_woods.call(&"begin", _forest, _spawn)
	t = _lap("forest", t)
	var forest_stats: Dictionary = _forest.stats()
	for key: String in ["plan", "mesh", "ground", "build"]:
		_load_ms["forest_" + key] = float(forest_stats[key + "_ms"])
	_dressing.height_sampler = _terrain.height_at
	_dressing.placement_filter = _prop_allowed
	_dressing.normal_sampler = hf.normal_at
	var dressing_data: Dictionary = LevelDressing.load_data(_dressing.data_path)
	_dressing.stream_build_radius = LevelDressing.max_range_end(dressing_data) * 1.1 + DRESSING_STREAM_MARGIN
	_dressing.stream_free_radius = _dressing.stream_build_radius + DRESSING_STREAM_GAP
	_dressing.build(dressing_data)
	_dressing.settle(_spawn)
	_dressing.track(_player)
	t = _lap("dressing", t)
	var dressing_stats: Dictionary = _dressing.stats()
	for key: String in ["mesh", "plan", "build"]:
		_load_ms["dressing_" + key] = float(dressing_stats[key + "_ms"])
	_grass.bind(_terrain, _grass_density, _forest.positions())
	_grass_bound = true
	# The grass clusters round trunks, and the trunks now come and go with the player: re-feed it whenever
	# the forest's resident set changes. bind() re-indexes the points and leaves the filled lattice alone.
	_forest.residency_changed.connect(_on_forest_changed)
	t = _lap("grass_bind", t)
	_grass.rebuild()
	t = _lap("grass_rebuild", t)
	# The respawn point starts at the origin, which in this valley is a hole in the ground over the Hearth
	# chamber. Claim it for the spawn before anything can die.
	if _game != null and _game.respawn_point.is_equal_approx(Vector3.ZERO):
		_game.set_respawn(&"vale", _spawn)
	_player.global_position = _spawn
	_player.velocity = Vector3.ZERO
	if _game != null:
		_game.state = _game.State.PLAYING
		_game.set_respawn(&"vale", _spawn)
		if not _game.respawned.is_connected(_on_respawned):
			_game.respawned.connect(_on_respawned)
	_sprint = OS.get_cmdline_user_args().has("--probe-sprint") and get_tree().current_scene == self
	_phases = _sprint and OS.get_cmdline_user_args().has("--probe-phases")
	_probe = (OS.get_cmdline_user_args().has("--probe") and get_tree().current_scene == self) or _sprint
	_load_ms["total"] = float(Time.get_ticks_usec() - ready_at) / 1000.0
	print("LOAD vale " + _load_fields())


func _lap(key: String, started: int) -> int:
	var now: int = Time.get_ticks_usec()
	_load_ms[key] = float(now - started) / 1000.0
	return now


func _load_fields() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for key: String in LOAD_KEYS:
		parts.append("%s_ms=%.1f" % [key, float(_load_ms.get(key, -1.0))])
	return " ".join(parts)


func _on_forest_changed() -> void:
	if _grass_bound:
		_grass.follow_clusters(_forest.positions())


func _process(_delta: float) -> void:
	_rescue_if_fallen()
	if _sprint_running and _sprint_frame < SPRINT_FRAMES:
		_sprint_step()
	if not _label.visible:
		return
	var p: Vector3 = _player.global_position
	var stats: Dictionary = _terrain.stats()
	var grass: Dictionary = _grass.stats()
	_label.text = READOUT % [
		p.x, p.y, p.z,
		_terrain.height_at(p.x, p.z), _terrain.heightfield.slope_at(p.x, p.z),
		"underwater" if _terrain.heightfield.is_underwater(p.x, p.z) else "",
		stats["built"], stats["chunks"], stats["collision_chunks"], stats["build_ms"],
		_forest.tree_count(), _dressing.stats()["resident_instances"],
		_settlements.stats()["sites"] if _settlements != null else 0,
		grass["cells"], grass["instances"], grass["pending"],
		Engine.get_frames_per_second(),
	]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_toggle"):
		_label.visible = not _label.visible


# A flat translucent disc at water level over the pond basin; a real water shader is a later task.
func _place_water(hf: Heightfield) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * hf.pond_falloff() * 2.0
	# The same moving water the river wears (W15). It falls back to flat glass if the shader is missing,
	# because a level that will not load is worse than a level that looks plain.
	var shader: Shader = load("res://scripts/systems/water.gdshader") as Shader
	if shader != null:
		var moving := ShaderMaterial.new()
		moving.shader = shader
		plane.material = moving
		_water_material = null
	else:
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = WATER_COLOUR
		material.roughness = 0.08
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		plane.material = material
		_water_material = material
	_water.mesh = plane
	var c: Vector2 = hf.pond_centre()
	_water.global_position = Vector3(c.x, hf.water_level(), c.y)


# The pond is state, not scenery: it is full until the Sluice Wheel is fitted and empty forever after, and
# a loaded save must come back already empty rather than re-draining in front of the player.
func _bind_pond(hf: Heightfield) -> void:
	_flags = get_node_or_null(^"/root/Flags")
	if OS.get_cmdline_user_args().has("--probe-drained") and _flags != null:
		_flags.set_flag(DRAINED_FLAG)
	_drained = _flags != null and _flags.has(DRAINED_FLAG)
	if _drained and _rivers != null:
		_rivers.drain(DRAINED_FLAG)
	_apply_pond_state(hf, true)
	if _flags != null and not _flags.flag_set.is_connected(_on_flag_set):
		_flags.flag_set.connect(_on_flag_set)


func _on_flag_set(id: StringName) -> void:
	if id != DRAINED_FLAG or _drained:
		return
	_drained = true
	if _rivers != null:
		_rivers.drain(DRAINED_FLAG)
	_apply_pond_state(_terrain.heightfield, false)


## Drained, the disc sinks to the basin floor and fades out, then stops being drawn at all. `instant` is the
## load path: the water left before this session began, so there is nothing to watch.
func _apply_pond_state(hf: Heightfield, instant: bool) -> void:
	if not _drained:
		_water.visible = true
		return
	if instant or not is_inside_tree():
		_water.visible = false
		return
	var c: Vector2 = hf.pond_centre()
	var floor_y: float = hf.height_at(c.x, c.y)
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(_water, ^"global_position", Vector3(c.x, floor_y, c.y), WATER_FALL_SEC) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _water_material != null:
		tween.tween_property(_water_material, ^"albedo_color:a", 0.0, WATER_FALL_SEC)
	tween.chain().tween_callback(func() -> void: _water.visible = false)


func pond_drained() -> bool:
	return _drained


func _tree_allowed(x: float, z: float) -> bool:
	var hf: Heightfield = _terrain.heightfield
	var from_heart: float = Vector2(x, z).length()
	var steepest: float = RIM_MAX_SLOPE if from_heart > hf.ridge_inner_radius() - RIDGE_MARGIN else TREE_MAX_SLOPE
	if hf.height_at(x, z) < hf.water_level() + TREE_SHORE_CLEARANCE or hf.slope_at(x, z) > steepest:
		return false
	# A river is not the pond and has its own surface, falling from -4.2 m to -7.5 m along its length. The
	# pond's water_level says nothing about it, which is why the owner filmed trees standing in the water.
	if hf.in_river(x, z, TREE_SHORE_CLEARANCE):
		return false
	if from_heart > RIM_WOODS_END:
		return false
	if _paths != null and _paths.at(x, z) > 0.35:
		return false
	if _keep_out != null and _keep_out.blocks_near(x, z, TREE_SITE_CLEARANCE):
		return false
	if _in_clearing(hf, Vector2(x, z)):
		return false
	for site: Dictionary in hf.plateaus():
		if Vector2(x, z).distance_to(site["centre"]) < float(site["radius"]) + float(site["blend"]) * 0.5:
			return false
	return true


## The area's `clearings`: {points, radius} lines no tree may stand on, so a gate or a view stays open.
static func _in_clearing(hf: Heightfield, p: Vector2) -> bool:
	for raw: Variant in hf.config().get("clearings", []):
		var row: Dictionary = raw
		var line: Array = row["points"]
		var radius: float = row["radius"]
		for i: int in line.size():
			var a := Vector2(float(line[i][0]), float(line[i][1]))
			var next: Array = line[mini(i + 1, line.size() - 1)]
			var b := Vector2(float(next[0]), float(next[1]))
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < radius:
				return true
	return false


## Marks every WET_CELL square a river reaches into. A square counts as wet if any of its corners is,
## so the mask errs on the side of a bare strip at the waterline, which is what a bank looks like.
func _build_wet_mask(hf: Heightfield) -> void:
	_wet.clear()
	var box: Rect2 = hf.cuts_box()
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	var x: float = box.position.x
	while x <= box.end.x:
		var z: float = box.position.y
		while z <= box.end.y:
			if hf.in_river(x, z, 0.3):
				for dx: int in [-1, 0]:
					for dz: int in [-1, 0]:
						_wet[Vector2i(floori(x / WET_CELL) + dx, floori(z / WET_CELL) + dz)] = true
			z += WET_CELL
		x += WET_CELL


## Whether a river reaches this square. One lookup; see WET_CELL.
func _is_wet(x: float, z: float) -> bool:
	return not _wet.is_empty() and _wet.has(Vector2i(floori(x / WET_CELL), floori(z / WET_CELL)))


func _prop_allowed(x: float, z: float) -> bool:
	var hf: Heightfield = _terrain.heightfield
	if _keep_out != null and _keep_out.blocks_near(x, z, PROP_SITE_CLEARANCE):
		return false
	if hf.in_river(x, z, TREE_SHORE_CLEARANCE * 0.5):
		return false
	if _paths != null and _paths.at(x, z) > 0.25:
		return false
	return hf.height_at(x, z) >= hf.water_level() + TREE_SHORE_CLEARANCE * 0.5 and hf.slope_at(x, z) <= PROP_MAX_SLOPE


# Density multiplier for Grass: nothing up the ridge, nothing on built ground or over a terrain hole
# (KeepOutMask, D-022). Everything else grows; how much, how tall and what colour is the zones' call
# (data/grass/zones_vale.json, applied inside Grass). The plateau factor that bared the whole castle hill
# (zero within 118 m of the castle, 81 m of the village) is gone: that was the owner's complaint (W8-G).
func _grass_density(x: float, z: float) -> float:
	var hf: Heightfield = _terrain.heightfield
	# Past the ridge the biomes have a say (W-GATES): reeds on the marsh, nothing on ash or snow.
	var outside: bool = Vector2(x, z).length() > hf.ridge_inner_radius() - GRASS_RIDGE_MARGIN
	var share: float = _biome_grass(x, z) if outside else 1.0
	if share <= 0.0:
		return 0.0
	if _keep_out != null and _keep_out.blocks(x, z):
		return 0.0
	# Grass stops at the waterline, and the rivers carry their own waterline (W20).
	if _is_wet(x, z):
		return 0.0
	# Where people walk nothing stands; tufts hold on along the edge.
	if _paths != null:
		share *= 1.0 - minf(1.0, _paths.at(x, z) * 1.35)
	return share


## How much grass grows at (x, z) beyond the ridge: as much as anywhere on open ground (the outer shores, the
## Farrow, the Keel), and inside a biome circle of the area's material block what its `grass` says, fading
## across its feather. Slope and waterline are asked elsewhere, so cliffs and sea stay bare by themselves.
func _biome_grass(x: float, z: float) -> float:
	if not _biomes_read:
		_biomes_read = true
		var material: Variant = _terrain.heightfield.config().get("material", {})
		for row: Dictionary in TerrainMaterial.biomes(material if material is Dictionary else {}):
			var centre: Variant = row.get("centre", null)
			if centre is Array and (centre as Array).size() >= 2:
				_grass_biomes.append(Plane(float(centre[0]), float(centre[1]), float(row.get("radius", 0.0)), clampf(float(row.get("grass", 0.0)), 0.0, 1.0)))
				_grass_feathers.append(maxf(0.01, float(row.get("feather", 20.0))))
	var share: float = 1.0
	for i: int in _grass_biomes.size():
		var b: Plane = _grass_biomes[i]
		var d: float = Vector2(x - b.x, z - b.y).length()
		if d < b.z:
			share = lerpf(share, b.d, clampf((b.z - d) / _grass_feathers[i], 0.0, 1.0))
	return share


# --- headless probe --------------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not _probe or _probe_done:
		return
	_probe_frames += 1
	if _settle_frame < 0:
		var g: Dictionary = _grass.stats()
		if int(g["cells"]) > 0 and int(g["pending"]) == 0:
			_settle_frame = _probe_frames
	# Since W8-G2 the probe also waits (to PROBE_MAX_FRAMES) for the grass lattice to settle, and reports
	# how long that took, instead of printing a snapshot of the spawn fill still in progress.
	var ready: bool = _terrain.is_built() and _probe_frames >= PROBE_SETTLE_FRAMES and _settle_frame >= 0
	if not ready and _probe_frames < PROBE_MAX_FRAMES:
		return
	# The sprint runs in _process, one simulated frame per process frame, and reports when it has run.
	if _sprint:
		if not _sprint_running:
			_begin_sprint()
		if _sprint_frame < SPRINT_FRAMES:
			return
	_probe_done = true
	_print_probe()
	get_tree().quit()


## Anything below this has left the world: the lowest ground in the Vale is the pond floor at about
## -12 m, so -80 m is unreachable by walking. Falling through a terrain hole, a physics tunnel or a bad
## respawn all end here, and all of them end the same way -- put back on solid ground rather than falling
## for ever in the dark, which is what the owner filmed.
const VOID_Y := -80.0


func _rescue_if_fallen() -> void:
	if _player == null or _player.global_position.y > VOID_Y:
		return
	var back: Vector3 = _spawn
	if _game != null and not _game.respawn_point.is_equal_approx(Vector3.ZERO):
		back = _game.respawn_point
	_player.global_position = back + Vector3.UP * 1.0
	_player.velocity = Vector3.ZERO
	push_warning("Vale: the player fell out of the world and was put back at %s" % back)


func _print_probe() -> void:
	var hf: Heightfield = _terrain.heightfield
	var stats: Dictionary = _terrain.stats()
	print("PROBE load " + _load_fields())
	print("PROBE terrain chunks=%d built=%s build_ms=%d collision_chunks=%d lod_levels=%d chunk_size=%.0f size=%.0f winding_up=%s" % [
		stats["chunks"], stats["finished"], stats["build_ms"], stats["collision_chunks"], stats["lod_levels"],
		stats["chunk_size"], hf.size(), _terrain.first_face_normal().y > 0.0,
	])
	var pond: Vector2 = hf.pond_centre()
	var twin: Heightfield = Heightfield.from_dict(hf.config())
	var deterministic: bool = true
	for p: Vector2 in [pond, Vector2(123.0, -77.0), Vector2(-300.0, 210.0), Vector2(450.0, 450.0)]:
		deterministic = deterministic and is_equal_approx(hf.height_at(p.x, p.y), twin.height_at(p.x, p.y))
	print("PROBE heightfield pond_depth=%.2f ridge_height=%.1f village_flat=%s castle_flat=%s deterministic=%s" % [
		hf.water_level() - hf.height_at(pond.x, pond.y),
		hf.height_at(hf.size() * 0.5, 0.0) - hf.height_at(hf.ridge_inner_radius() * 0.5, 0.0),
		_plateau_flat(hf, 0), _plateau_flat(hf, 1), deterministic,
	])
	# With --probe-drained the flag is set before the first _apply_pond_state, so this reports the LOADED
	# drained state (water gone at once). The seven-second fall animation is not probe-covered: it needs the
	# flag to arrive mid-session, which only the castle socket does.
	# Slope, deliberately not sample_walkable: that also rejects anything under the heightfield's water
	# level, and draining does NOT move that level. The static level still drives where grass and trees may
	# grow, and a basin that has just stopped being a pond must stay bare mud. "Drained" is the flag plus the
	# disc being gone; the ground underneath was always solid and always had collision.
	var pond_floor: float = hf.height_at(pond.x, pond.y)
	var basin_slope: float = hf.slope_at(pond.x, pond.y)
	print("PROBE pond drained=%s water_visible=%s water_y=%.2f basin_floor=%.2f basin_slope=%.1f slope_ok=%s" % [
		_drained, _water.visible, _water.global_position.y, pond_floor, basin_slope,
		basin_slope <= _player.floor_max_angle * 180.0 / PI,
	])
	var p: Vector3 = _player.global_position
	var ground: float = _terrain.height_at(p.x, p.z)
	print("PROBE spawn walkable=%s y=%.3f ground=%.3f settled=%s on_floor=%s" % [
		hf.sample_walkable(_spawn.x, _spawn.z, _player.floor_max_angle * 180.0 / PI), p.y, ground,
		_player.is_on_floor() and absf(p.y - ground) <= SETTLE_TOLERANCE, _player.is_on_floor(),
	])
	# Streaming (W22-B): walk the stream centres over the whole map so every site and chunk is built at least
	# once, then come back to the player. `trees`, `spawned`, `props` and `pieces` below are the totals that
	# sweep built -- the area's content, which is what the older tests pin -- and `resident` what is standing
	# now that the player is back at the spawn.
	var sweep: Dictionary = _sweep_streams()
	var on_ground: bool = true
	for t: Vector3 in _forest.positions():
		var w: Vector3 = _forest.global_position + t
		on_ground = on_ground and absf(w.y - _terrain.height_at(w.x, w.z)) < 0.05
	# The collider pool is the thing a screenshot cannot show: 11,600 trees and only a few hundred of them
	# solid at a time, so what matters is whether the solid ones are the ones the player is standing among.
	# `dealt` is how many bodies landed on a tree and `nearest_solid` how far the nearest of them is.
	var nearest_solid: float = INF
	for body: Node in _forest.get_children():
		if body is StaticBody3D and (body as StaticBody3D).global_position.y > -1000.0:
			nearest_solid = minf(nearest_solid, Vector2(
					(body as StaticBody3D).global_position.x - _player.global_position.x,
					(body as StaticBody3D).global_position.z - _player.global_position.z).length())
	var forest_stats: Dictionary = _forest.stats()
	print("PROBE forest trees=%d resident=%d chunks=%d on_ground=%s pool=%d dealt=%d nearest_solid=%.1f" % [
		_forest.total_trees(), _forest.tree_count(), forest_stats["resident_chunks"], on_ground, _forest.collider_count,
		_forest.colliders_dealt(), nearest_solid if nearest_solid < INF else -1.0,
	])
	var dressing_stats: Dictionary = _dressing.stats()
	print("PROBE dressing instances=%d resident=%d multimeshes=%d colliders=%d" % [
		dressing_stats["instances"], dressing_stats["resident_instances"], dressing_stats["multimeshes"], dressing_stats["colliders"],
	])
	var grass: Dictionary = _grass.stats()
	var audit: Dictionary = _grass.audit(hf)
	var per_layer: Dictionary = grass["per_layer"]
	print("PROBE grass cells=%d instances=%d blade_verts=%d underwater=%d steep=%d floating=%d pending=%d layers=%d pool=%d tall=%d flowers=%d zones=%s settle_frames=%d" % [
		grass["cells"], grass["instances"], grass["blade_verts"], audit["underwater"], audit["steep"], audit["floating"],
		grass["pending"], grass["layers"], grass["pool"], per_layer.get("tall_grass", 0), per_layer.get("wildflowers", 0), grass["zones"], _settle_frame,
	])
	# CPU time only: headless has no renderer, so this says nothing about draw cost. terrain_build_ms is the
	# wall-clock of the budgeted build across frames; the other _ms figures are what the CPU actually spent.
	print("PROBE cost grass_fill_frames=%d grass_fill_cells=%d grass_fill_mean_ms=%.3f grass_fill_p95_ms=%.1f grass_fill_worst_ms=%.3f grass_fill_over_4ms=%d grass_fill_over_8ms=%d grass_fill_over_16ms=%d grass_fill_steps=%d grass_fill_worst_unit_ms=%.3f grass_fill_worst_unit_layer=%s grass_fill_prepare_ms=%.1f grass_thin_count=%d grass_thin_total_ms=%.1f grass_thin_worst_ms=%.3f terrain_build_ms=%d terrain_build_frames=%d terrain_cpu_ms=%.1f terrain_sample_ms=%.1f terrain_mesh_ms=%.1f terrain_collision_ms=%.1f" % [
		grass["fill_frames"], grass["fill_cells"], grass["fill_mean_ms"], grass["fill_p95_ms"], grass["fill_worst_ms"],
		grass["fill_over_4ms"], grass["fill_over_8ms"], grass["fill_over_16ms"], grass["fill_steps"],
		grass["fill_worst_unit_ms"], grass["fill_worst_unit_layer"], grass["fill_prepare_ms"],
		grass["thin_count"], grass["thin_total_ms"], grass["thin_worst_ms"],
		stats["build_ms"], stats["build_frames"], stats["build_cpu_ms"], stats["sample_ms"], stats["mesh_ms"], stats["collision_ms"],
	])
	# Where a fill's time goes, per candidate phase, summed over every layer of the sprint (--probe-phases).
	if _phases and GrassLayer.phase_usec.size() >= GrassLayer.Phase.COUNT:
		var parts: PackedStringArray = PackedStringArray()
		var total: float = float(grass["fill_prepare_ms"])
		for k: int in GrassLayer.Phase.COUNT:
			parts.append("%s_ms=%.1f" % [GrassLayer.PHASE_NAMES[k], float(GrassLayer.phase_usec[k]) / 1000.0])
			total += float(GrassLayer.phase_usec[k]) / 1000.0
		print("PROBE phase prepare_ms=%.1f %s profiled_ms=%.1f" % [grass["fill_prepare_ms"], " ".join(parts), total])
	# In a --probe-sprint run the fill counters were zeroed when the sprint began, so the cost line above and
	# this one both describe the sprint alone, not the first fill around the spawn.
	if _sprint:
		print("PROBE sprint frames=%d speed=%.1f distance=%.0f max_unfilled_30m=%d frames_with_unfilled=%d max_unfilled_50m=%d settled_before=%s settle_frames=%d cells_filled=%d fill_frames=%d fill_mean_ms=%.3f fill_p95_ms=%.1f fill_worst_ms=%.3f fill_over_4ms=%d fill_over_8ms=%d fill_over_16ms=%d" % [
			_sprint_frame, _player.sprint_speed, float(_sprint_frame) * _player.sprint_speed / SPRINT_FPS, _sprint_max_unfilled,
			_sprint_unfilled_frames, _sprint_max_unfilled_far, _sprint_settled, _settle_frame, grass["fill_cells"], grass["fill_frames"], grass["fill_mean_ms"], grass["fill_p95_ms"], grass["fill_worst_ms"],
			grass["fill_over_4ms"], grass["fill_over_8ms"], grass["fill_over_16ms"],
		])
	var fixed: int = 0
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if bool(site.get("fixed", false)):
			fixed += 1
	var built: Dictionary = _settlements.stats() if _settlements != null else {"ever_sites": 0, "ever_props": 0, "ever_pieces": 0, "sites": 0, "ever_nodes": 0}
	print("PROBE sites fixed=%d spawned=%d props=%d pieces=%d resident=%d keepout_cells=%d keepout_obbs=%d" % [
		fixed, built["ever_sites"], built["ever_props"], built["ever_pieces"], built["sites"],
		_keep_out.cell_count() if _keep_out != null else -1, _keep_out.obb_count() if _keep_out != null else -1,
	])
	print("PROBE stream centres=%d sites_total=%d sites_resident=%d sites_resident_max=%d trees_total=%d trees_resident=%d trees_resident_max=%d dressing_total=%d dressing_resident=%d dressing_resident_max=%d nodes_total=%d nodes_resident=%d nodes_resident_max=%d rebuild_mismatches=%d builds=%d frees=%d" % [
		sweep.get("centres", 0), built["ever_sites"], built["sites"], sweep.get("sites_max", 0),
		_forest.total_trees(), _forest.tree_count(), sweep.get("trees_max", 0),
		dressing_stats["ever_instances"], dressing_stats["resident_instances"], sweep.get("dressing_max", 0),
		int(built.get("ever_nodes", 0)) + int(forest_stats["ever_nodes"]) + int(dressing_stats["ever_nodes"]),
		_resident_nodes(), sweep.get("nodes_max", 0),
		int(built.get("mismatches", 0)) + int(forest_stats["mismatches"]) + int(dressing_stats["mismatches"]),
		int(built.get("builds", 0)) + int(forest_stats["builds"]) + int(dressing_stats["builds"]),
		int(built.get("frees", 0)) + int(forest_stats["frees"]) + int(dressing_stats["frees"]),
	])
	_print_fires()


## Nodes every system holds right now: site subtrees, forest multimeshes and pool bodies, dressing
## multimeshes and colliders.
func _resident_nodes() -> int:
	var n: int = int(_forest.stats()["nodes"]) + int(_dressing.stats()["nodes"])
	if _settlements != null:
		n += int(_settlements.stats()["nodes"])
	return n


## Walks the stream centres over a grid covering the whole heightfield, settling every streamed system at
## each, so each site and chunk is built at least once (and most are freed and rebuilt, which is where a
## non-deterministic build would show as a mismatch), then settles everything back at the player. The grid
## step is under the smallest build radius times root two, so no point of the map is out of every centre's
## reach. Returns the peak resident counts seen.
func _sweep_streams() -> Dictionary:
	var out: Dictionary = {"centres": 0, "sites_max": 0, "trees_max": 0, "dressing_max": 0, "nodes_max": 0}
	var reach: float = minf(_forest.stream_build_radius, _dressing.stream_build_radius)
	if _settlements != null:
		reach = minf(reach, _settlements.stream_build_radius)
	if reach <= 0.0:
		return out
	var half: float = _terrain.heightfield.size() * 0.5
	var step: float = reach * 1.2
	var z: float = -half + step * 0.5
	var row: int = 0
	while z < half:
		var xs: Array[float] = []
		var x: float = -half + step * 0.5
		while x < half:
			xs.append(x)
			x += step
		if row % 2 == 1:
			xs.reverse()
		for cx: float in xs:
			_settle_streams(Vector3(cx, 0.0, z))
			out["centres"] += 1
			if _settlements != null:
				out["sites_max"] = maxi(out["sites_max"], int(_settlements.stats()["sites"]))
			out["trees_max"] = maxi(out["trees_max"], _forest.tree_count())
			out["dressing_max"] = maxi(out["dressing_max"], int(_dressing.stats()["resident_instances"]))
			out["nodes_max"] = maxi(out["nodes_max"], _resident_nodes())
		z += step
		row += 1
	_settle_streams(_player.global_position)
	return out


func _settle_streams(centre: Vector3) -> void:
	if _settlements != null:
		_settlements.settle(centre)
	_forest.settle(centre)
	_dressing.settle(centre)


## The grass round `at`, there before the screen clears. Not part of _settle_streams, which a probe calls for the
## whole map.
func settle_grass(at: Vector3) -> void:
	if _grass_bound:
		_grass.settle(at)


func _on_respawned() -> void:
	WaygateTravel.make_ready(_player, _game.respawn_point)


## The lit kit (W9-F). `drawing` is how many fires passed their distance cull on the last frame, which is
## what the GPU is actually paying for; `worst_crowd` is the most that could ever be lit at once anywhere
## in the valley, which is the number to watch when more fires are added. Under streaming (W22-B) `total`
## is the fires standing in the resident sites plus the fixed scenes', not every fire in the data.
func _print_fires() -> void:
	var fires: Array[Node] = get_tree().get_nodes_in_group(FireLight.GROUP)
	var at: Array[Vector3] = []
	for node: Node in fires:
		if node is Node3D:
			at.append((node as Node3D).global_position)
	var worst: int = 0
	var cull: float = 0.0
	for i: int in range(at.size()):
		var near: int = 1
		for j: int in range(at.size()):
			if i != j and at[i].distance_squared_to(at[j]) < 3600.0:
				near += 1
		worst = maxi(worst, near)
	if not fires.is_empty() and fires[0] is FireLight:
		cull = (fires[0] as FireLight).cull_distance
	var nearest: float = INF
	if _player != null:
		for p: Vector3 in at:
			nearest = minf(nearest, _player.global_position.distance_to(p))
	print("PROBE fires total=%d drawing=%d worst_crowd_60m=%d cull=%.0f nearest_to_spawn=%.1f" % [
		fires.size(), FireLight.lit_count, worst, cull, nearest if nearest < INF else -1.0,
	])


# Grass stops stepping itself so that each simulated frame below is exactly one fill budget, whatever the
# headless frame rate; the counters restart so the cost and sprint lines describe the sprint alone.
func _begin_sprint() -> void:
	_sprint_running = true
	_sprint_settled = int(_grass.stats()["pending"]) == 0
	_grass.set_process(false)
	# The settled lattice round the spawn, before a single sprint frame: the one live-scene snapshot that
	# is the same whatever the schedule, so a scheduling change can show it changed nothing (W8-G2).
	var g: Dictionary = _grass.stats()
	var per_layer: Dictionary = g["per_layer"]
	print("PROBE grass_settled cells=%d instances=%d blade_verts=%d pending=%d tall=%d flowers=%d settle_frames=%d" % [
		g["cells"], g["instances"], g["blade_verts"], g["pending"], per_layer.get("tall_grass", 0), per_layer.get("wildflowers", 0), _settle_frame,
	])
	_grass.reset_cost_counters()
	if _phases:
		GrassLayer.profile = true
		GrassLayer.phase_usec.resize(GrassLayer.Phase.COUNT)
		GrassLayer.phase_usec.fill(0)


# One simulated 60 fps frame of sprinting: place the player on the line, step the lattice once, and count
# the cells within SPRINT_NEAR metres that it has not filled yet -- the ground the player is running into.
func _sprint_step() -> void:
	_sprint_frame += 1
	var dir: Vector2 = (SPRINT_TOWARD - SPRINT_FROM).normalized()
	var at: Vector2 = SPRINT_FROM + dir * float(_sprint_frame) * _player.sprint_speed / SPRINT_FPS
	var p := Vector3(at.x, _terrain.height_at(at.x, at.y) + SPAWN_LIFT, at.y)
	_player.global_position = p
	_player.velocity = Vector3.ZERO
	_grass.step(p)
	var unfilled: int = _grass.unfilled_within(p, SPRINT_NEAR)
	_sprint_max_unfilled = maxi(_sprint_max_unfilled, unfilled)
	_sprint_max_unfilled_far = maxi(_sprint_max_unfilled_far, _grass.unfilled_within(p, SPRINT_FAR))
	if unfilled > 0:
		_sprint_unfilled_frames += 1


func _plateau_flat(hf: Heightfield, index: int) -> bool:
	if index >= hf.plateaus().size():
		return false
	var site: Dictionary = hf.plateaus()[index]
	var c: Vector2 = site["centre"]
	for k: int in 16:
		var p: Vector2 = c + Vector2.from_angle(float(k) * TAU / 16.0) * float(site["radius"]) * 0.95
		if absf(hf.height_at(p.x, p.y) - float(site["height"])) > 0.05:
			return false
	return true
