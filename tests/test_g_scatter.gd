extends "res://tests/test_case.gd"
## G-SCATTER: rule-driven dressing (cliffs by slope, boulders with their stones, shore rock, plants in
## clusters, dead wood, hero trees), LOD meshes with visibility ranges, the far layer, and the plant
## cut-outs. Everything runs the real LevelDressing over the real Vale data and heightfield, out of a tree.
## Each assertion says, in its message or a comment, what broken input it would catch.

const DATA := "res://data/dressing/vale.json"
const AREA := "res://data/areas/vale.json"
const Rules := preload("res://scripts/systems/dressing_rules.gd")
const Mats := preload("res://scripts/systems/dressing_materials.gd")
const STREAM_CEILING := 160.0
const LOD0_CEILING := 31000

static var _hf: Heightfield = null
static var _whole: LevelDressing = null
var _nodes: Array[Node] = []


func setup() -> void:
	if _hf == null:
		_hf = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(AREA)) as Dictionary)
	if _whole == null or not is_instance_valid(_whole):
		_whole = _build(LevelDressing.load_data(DATA), 100.0, 150.0)
		_nodes.erase(_whole)


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _build(data: Dictionary, build_radius: float, free_radius: float) -> LevelDressing:
	var d := LevelDressing.new()
	_nodes.append(d)
	d.auto_build = false
	d.chunk_size = 24.0
	d.height_sampler = _hf.height_at
	d.normal_sampler = _hf.normal_at
	d.stream_build_radius = build_radius
	d.stream_free_radius = free_radius
	d.build(data)
	return d


func _sets(rule_driven: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for set: Dictionary in LevelDressing.load_data(DATA).get("sets", []):
		if (set.has("zones") or set.has("around")) == rule_driven:
			out.append(set)
	return out


func test_rule_sets_are_deterministic_and_do_not_move_the_old_scatter() -> void:
	var data: Dictionary = LevelDressing.load_data(DATA)
	var again: LevelDressing = _build(data, 100.0, 150.0)
	assert_true(again.origins() == _whole.origins(), "two builds of the same file place everything identically")
	# The old sets share one RNG; a rule set that drew from it would shift every set planned after it.
	var legacy: Dictionary = data.duplicate()
	legacy["sets"] = _sets(false)
	var old: LevelDressing = _build(legacy, 100.0, 150.0)
	var compared: int = 0
	for set: Dictionary in _sets(false):
		var set_name: String = str(set["name"])
		assert_true(old.set_transforms(set_name) == _whole.set_transforms(set_name), "%s stands where it stood before the rule sets were added" % set_name)
		compared += old.set_transforms(set_name).size()
	assert_true(compared > 100, "the old sets were compared (%d instances)" % compared)
	# A rule set seeds itself from the file seed and its own name: planned alone it is the same set.
	var alone: Dictionary = data.duplicate()
	alone["sets"] = [_find_set("cliff_crags")]
	var solo: LevelDressing = _build(alone, 100.0, 150.0)
	assert_true(solo.set_transforms("cliff_crags").size() > 20, "the crags plan on their own (%d)" % solo.set_transforms("cliff_crags").size())
	assert_true(solo.set_transforms("cliff_crags") == _whole.set_transforms("cliff_crags"), "and exactly as they do in the whole file")


func _find_set(set_name: String) -> Dictionary:
	for set: Dictionary in LevelDressing.load_data(DATA).get("sets", []):
		if str(set.get("name", "")) == set_name:
			return set
	return {}


func test_nothing_rule_placed_stands_on_a_fence_a_site_a_road_or_a_berth() -> void:
	var rules: Rules = _whole.rules() as Rules
	var data: Dictionary = LevelDressing.load_data(DATA)
	var area: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AREA))
	var road: Dictionary = (area["material"] as Dictionary)["road"]
	var points: Array = road["waypoints"]
	var half: float = float(road["half_width"])
	var mask: KeepOutMask = SiteRegistry.keep_out("vale", 0.3)
	var berths: Array[Vector2] = []
	var boats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/boat.json"))
	for key: String in boats:
		if boats[key] is Array:
			for row: Variant in boats[key]:
				if row is Dictionary and (row as Dictionary).has("at"):
					berths.append(Vector2(float(row["at"][0]), float(row["at"][1])))
	assert_true(berths.size() >= 4, "the berths were read from data/boat.json (%d)" % berths.size())
	for berth: Vector2 in berths:
		# A mooring added to boat.json without a keep_clear entry here fails: rock would be scattered on it.
		assert_true(rules.blocked(berth.x, berth.y, 0.0), "the berth at %s is kept clear by the dressing file" % berth)
	var checked: int = 0
	var on_site: int = 0
	var on_road: int = 0
	var on_berth: int = 0
	var fenced: int = 0
	for set: Dictionary in _sets(true):
		var faces: bool = str(set.get("face", "")) == "slope"
		for t: Transform3D in _whole.set_transforms(str(set["name"])):
			var p := Vector2(t.origin.x, t.origin.z)
			checked += 1
			# A pushed-back cliff's origin is behind the point that was tested; its site test still holds.
			if mask.blocks(p.x, p.y):
				on_site += 1
			if not faces:
				for rect: Variant in data.get("keep_out", []):
					if LevelDressing.in_rect(t.origin, rect):
						fenced += 1
				for i: int in range(1, points.size()):
					var a := Vector2(float(points[i - 1][0]), float(points[i - 1][1]))
					var b := Vector2(float(points[i][0]), float(points[i][1]))
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < half:
						on_road += 1
			for berth: Vector2 in berths:
				if p.distance_to(berth) < 10.0:
					on_berth += 1
	assert_true(checked > 2000, "the rule sets placed things (%d)" % checked)
	assert_eq(on_site, 0, "nothing rule-placed stands on a built footprint or over a terrain hole")
	assert_eq(on_road, 0, "nothing rule-placed stands on the road")
	assert_eq(fenced, 0, "nothing rule-placed stands inside a keep_out rectangle")
	assert_eq(on_berth, 0, "nothing rule-placed stands within 10 m of a berth")


func test_cliffs_stand_on_steep_ground_facing_out_of_it() -> void:
	var rules: Rules = _whole.rules() as Rules
	for set_name: String in ["cliff_walls", "cliff_crags", "cliff_outcrops"]:
		var set: Dictionary = _find_set(set_name)
		var all: Array[Transform3D] = _whole.set_transforms(set_name)
		assert_true(all.size() >= 30, "%s breaks up the flanks (%d pieces)" % [set_name, all.size()])
		var facing: int = 0
		var scaled: int = 0
		for t: Transform3D in all:
			var up: Vector3 = rules.normal(t.origin.x, t.origin.z, 3.0)
			var downhill := Vector2(up.x, up.z).normalized()
			var front := Vector2(t.basis.z.x, t.basis.z.z).normalized()
			# face: "slope" turns +Z (the scan's open face, tools/blender/make_lods.py) down the slope.
			if front.dot(downhill) > 0.5:
				facing += 1
			var s: float = t.basis.get_scale().x
			if s >= float(set["scale"][0]) - 0.001 and s <= float(set["scale"][1]) + 0.001 and s >= 0.6 and s <= 3.0:
				scaled += 1
		assert_true(float(facing) >= float(all.size()) * 0.85, "%s faces out of the hill (%d of %d)" % [set_name, facing, all.size()])
		assert_eq(scaled, all.size(), "%s is scaled inside its range and inside 0.6..3" % set_name)


func test_shore_rock_keeps_to_the_waterline_and_stones_keep_to_their_boulders() -> void:
	var rules: Rules = _whole.rules() as Rules
	var shore: Array[Transform3D] = _whole.set_transforms("shore_rocks")
	assert_true(shore.size() >= 40, "there is shore rock (%d)" % shore.size())
	for t: Transform3D in shore:
		var over: float = _hf.height_at(t.origin.x, t.origin.z) - rules.water_at(t.origin.x, t.origin.z)
		assert_true(over >= -0.51 and over <= 1.01, "shore rock at %s is %.2f m over the water (want -0.5..1)" % [t.origin, over])
	var parents: Array[Transform3D] = _whole.set_transforms("field_boulders")
	var stones: Array[Transform3D] = _whole.set_transforms("stones_a")
	assert_true(parents.size() >= 20 and stones.size() >= parents.size(), "boulders have stones round them (%d, %d)" % [parents.size(), stones.size()])
	for t: Transform3D in stones:
		var nearest: float = INF
		for parent: Transform3D in parents:
			nearest = minf(nearest, Vector2(t.origin.x - parent.origin.x, t.origin.z - parent.origin.z).length())
		assert_true(nearest < 8.0, "a stone at %s lies %.1f m from its boulder" % [t.origin, nearest])


func test_every_island_the_area_has_is_dressed() -> void:
	# Data-driven on purpose: an island added to data/areas/vale.json is required here the day it lands.
	for island: Dictionary in _hf.islands():
		var centre: Vector2 = island["centre"]
		var reach: float = float(island["radius"]) + float(island.get("shore", 0.0))
		var rock: int = 0
		var other: int = 0
		for set: Dictionary in _sets(true):
			for t: Transform3D in _whole.set_transforms(str(set["name"])):
				if Vector2(t.origin.x, t.origin.z).distance_to(centre) <= reach:
					if set.has("rock"):
						rock += 1
					else:
						other += 1
		assert_true(rock >= 10, "%s has rock on it (%d pieces)" % [island.get("name", "?"), rock])
		assert_true(rock + other >= 25, "%s is dressed (%d pieces)" % [island.get("name", "?"), rock + other])
	var rules: Rules = _whole.rules() as Rules
	assert_eq(rules.shapes([{"island": "*"}]).size(), _hf.islands().size(), "island '*' is every island of the area")
	assert_eq(rules.shapes([{"island": "no_such_island"}]).size(), 0, "an island the area does not have is skipped, not an error")


func test_lod_meshes_step_down_and_the_stream_radius_did_not_grow() -> void:
	var data: Dictionary = LevelDressing.load_data(DATA)
	# The level streams every cell within max_range_end * 1.1 + 20 m: a far cliff must not widen that.
	assert_true(LevelDressing.max_range_end(data) <= STREAM_CEILING, "no set's near range passes %.0f m (%.0f)" % [STREAM_CEILING, LevelDressing.max_range_end(data)])
	var seen: int = 0
	for set: Dictionary in data.get("sets", []):
		var ends: Array = set.get("lods", [])
		if ends.is_empty():
			continue
		var scene: Node = (load(str(set["model"])) as PackedScene).instantiate()
		var last: int = 1 << 30
		var previous_end: float = 0.0
		for i: int in ends.size() + (1 if set.has("far") else 0):
			var node: MeshInstance3D = scene.find_child("%s_L%d" % [set["mesh"], i], true, false) as MeshInstance3D
			assert_not_null(node, "%s has the mesh %s_L%d" % [set["name"], set["mesh"], i])
			if node == null:
				break
			var tris: int = LevelDressing.triangle_count(node.mesh)
			assert_true(tris <= last and tris <= LOD0_CEILING, "%s L%d has %d triangles (the level before had %d)" % [set["name"], i, tris, last])
			last = tris
			var end: float = float(ends[i]) if i < ends.size() else float(set["far"])
			assert_true(end > previous_end, "%s L%d ends past the level before it" % [set["name"], i])
			previous_end = end
		scene.free()
		seen += 1
	assert_true(seen >= 30, "the LOD sets were checked (%d)" % seen)


func test_the_far_layer_is_not_streamed_and_near_levels_hand_over_without_fading() -> void:
	var d: LevelDressing = _build(LevelDressing.load_data(DATA), 100.0, 150.0)
	d.settle(Vector3(5000.0, 0.0, 5000.0))
	var stats: Dictionary = d.stats()
	assert_eq(d.chunk_keys().size(), 0, "5 km away no streamed cell is resident")
	assert_true(int(stats["far_multimeshes"]) > 20, "but the far cliffs still stand (%d multimeshes)" % stats["far_multimeshes"])
	assert_eq(d.get_child_count(), int(stats["far_multimeshes"]), "and they are the only nodes left")
	assert_eq(int(stats["multimeshes"]), 0, "the streamed count does not include them")
	for child: Node in d.get_children():
		var far: MultiMeshInstance3D = child as MultiMeshInstance3D
		assert_true(far.visibility_range_begin > 100.0 and far.visibility_range_end > far.visibility_range_begin, "%s draws only beyond the near levels" % far.name)
		assert_eq(far.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % far.name)
	# Near a crag: its levels overlap by a few metres, are not faded (opaque rock), and have a hull to touch.
	var crag: Vector3 = d.set_transforms("cliff_crags")[0].origin
	d.settle(crag)
	var levels: Array[MultiMeshInstance3D] = []
	var hulls: int = 0
	for child: Node in d.get_children():
		if child is MultiMeshInstance3D and String(child.name).begins_with("cliff_crags_") and (child as MultiMeshInstance3D).visibility_range_end < 200.0:
			levels.append(child)
		if child is StaticBody3D and String(child.name).begins_with("cliff_crags_collider"):
			var shape: ConvexPolygonShape3D = (child.get_child(0) as CollisionShape3D).shape as ConvexPolygonShape3D
			if shape != null and shape.points.size() >= 4:
				hulls += 1
	assert_true(levels.size() >= 2, "a resident crag cell has its near levels (%d)" % levels.size())
	assert_true(hulls >= 1, "and a convex hull collider (%d)" % hulls)
	for level: MultiMeshInstance3D in levels:
		assert_eq(level.visibility_range_fade_mode, GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED, "%s does not fade itself" % level.name)
	var begins: Array[float] = []
	var ends: Array[float] = []
	for level: MultiMeshInstance3D in levels:
		if String(level.name).contains("_L0_") or String(level.name).contains("_L1_"):
			if String(level.name).contains("_L0_"):
				ends.append(level.visibility_range_end)
			else:
				begins.append(level.visibility_range_begin)
	assert_true(not begins.is_empty() and not ends.is_empty() and begins[0] < ends[0] and ends[0] - begins[0] <= 8.0, "L1 begins a few metres before L0 ends (%s, %s)" % [begins, ends])


func test_plant_cards_get_their_cut_out_and_rock_does_not() -> void:
	# fern_02, shrub_02 and shrub_03 shipped MASK materials with no alpha in the base colour: solid cards.
	for path: String in ["res://assets/models/foliage/fern_02/fern_02_1k.gltf", "res://assets/models/foliage/shrub_02/shrub_02_1k.gltf",
			"res://assets/models/foliage/shrub_03/shrub_03_1k.gltf", "res://assets/models/lod/nettle_plant/nettle_plant.gltf"]:
		var scene: Node = (load(path) as PackedScene).instantiate()
		var node: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var material: ShaderMaterial = Mats.prepare(node.mesh) as ShaderMaterial
		assert_not_null(material, "%s draws with the plant-card shader" % path.get_file())
		if material != null:
			var alpha: Texture2D = material.get_shader_parameter(&"alpha_tex") as Texture2D
			assert_true(alpha != null and "_alpha_" in alpha.resource_path, "%s has its alpha map wired (%s)" % [path.get_file(), alpha.resource_path if alpha != null else "none"])
		assert_true(node.mesh.surface_get_material(0) is BaseMaterial3D, "%s: a one-surface mesh is overridden, not edited" % path.get_file())
		scene.free()
	# A tree has bark and leaves: the leaf surface is swapped on the mesh, the bark is left as it was.
	var tree: Node = (load("res://assets/models/lod/fir_sapling_medium/fir_sapling_medium.gltf") as PackedScene).instantiate()
	var fir: MeshInstance3D = tree.find_child("fir_sapling_medium_a_L2", true, false) as MeshInstance3D
	assert_null(Mats.prepare(fir.mesh), "a mesh of several surfaces gets no override")
	var cards: int = 0
	var solid: int = 0
	for surface: int in fir.mesh.get_surface_count():
		if fir.mesh.surface_get_material(surface) is ShaderMaterial:
			cards += 1
		else:
			solid += 1
	assert_true(cards >= 1 and solid >= 1, "the fir has card surfaces and bark (%d, %d)" % [cards, solid])
	tree.free()
	var rock: Node = (load("res://assets/models/lod/rock_face_01/rock_face_01.gltf") as PackedScene).instantiate()
	var face: MeshInstance3D = rock.find_child("rock_face_01_L0", true, false) as MeshInstance3D
	assert_null(Mats.prepare(face.mesh), "opaque rock with no `rock` key is drawn as imported")
	var greyed: ShaderMaterial = Mats.prepare(face.mesh, {"saturation": 0.4, "moss": 0.5}) as ShaderMaterial
	assert_true(greyed != null and greyed.get_shader_parameter(&"albedo_tex") != null and greyed.get_shader_parameter(&"alpha_tex") == null, "with one it draws through the rock shader, with the scan's own textures and no cut-out")
	rock.free()


func test_the_plan_is_affordable() -> void:
	var stats: Dictionary = _whole.stats()
	print("G-SCATTER sets=%d instances=%d cells=%d far_multimeshes=%d plan_ms=%.0f mesh_ms=%.0f" % [stats["sets"], stats["instances"], stats["planned_chunks"], stats["far_multimeshes"], stats["plan_ms"], stats["mesh_ms"]])
	assert_true(int(stats["instances"]) >= 4000 and int(stats["instances"]) <= 60000, "the world holds a sensible number of pieces (%d)" % stats["instances"])
	# Headless and unoptimised this is the slow case; the level allows the whole dressing step 2 s more.
	assert_true(float(stats["plan_ms"]) < 8000.0, "planning every set takes %.0f ms" % stats["plan_ms"])
