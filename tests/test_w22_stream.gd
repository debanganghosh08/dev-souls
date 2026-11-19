extends "res://tests/test_case.gd"
## Content streaming (W22-B): sites, trees and dressing are built within a build radius of the player and
## freed beyond a free radius, with the gap between the two as hysteresis. Pure checks run the real systems
## out of a tree against the real Vale data and the real heightfield; the live timing line and the full-map
## sweep run in a child headless vale.tscn --probe (the rig tests/test_terrain.gd uses). Every assertion
## names, in a comment or its message, the broken input it would catch.

const VALE_SCENE := "res://scenes/levels/vale.tscn"
const VALE_DRESSING := "res://data/dressing/vale.json"
const PROBE_FRAME_CAP := "1800"
## The load line's fields, as scenes/levels/vale.gd prints them (LOAD_KEYS). A field renamed or dropped in
## the level without this list following it is a timing line that no longer says what it claims.
const LOAD_KEYS: Array[String] = ["startup", "terrain_begin", "water", "pond", "keepout", "wet", "settlements",
		"forest", "forest_plan", "forest_mesh", "forest_ground", "forest_build", "dressing", "dressing_mesh",
		"dressing_plan", "dressing_build", "grass_bind", "grass_rebuild", "total"]
const FOREST_CHUNK := 40.0
const DRESSING_CHUNK := 24.0

var _hf: Heightfield
var _nodes: Array[Node] = []


func setup() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json"))
	_hf = Heightfield.from_dict(data as Dictionary)


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	StructureBuilder.clear_shared()


# --- sites ----------------------------------------------------------------------------------------------

func test_sites_stand_inside_the_build_radius_and_are_gone_beyond_the_free_radius() -> void:
	var s: Settlements = _settlements(120.0, 180.0)
	var centre := Vector3(70.0, 0.0, 130.0)
	s.settle(centre)
	var inside: int = 0
	var outside: int = 0
	for i: int in s.registered().size():
		var site: Dictionary = s.registered()[i]
		var id: String = Settlements.id_of(site, i)
		var d: float = SiteRegistry.at_of(site).distance_to(Vector2(centre.x, centre.z))
		if d <= 120.0:
			inside += 1
			# A stream that forgot a site (or built by registry order) leaves a near one missing.
			assert_true(s.is_resident(id), "%s, %.0f m away, is inside the build radius and stands" % [id, d])
		elif d > 180.0:
			outside += 1
			# A stream that never frees, or built everything up front, leaves a far one standing.
			assert_false(s.is_resident(id), "%s, %.0f m away, is beyond the free radius and is gone" % [id, d])
	assert_true(inside >= 5 and outside >= 5, "the centre splits the Vale's sites both ways (%d in, %d out)" % [inside, outside])
	assert_eq(int(s.stats()["sites"]), s.get_child_count(), "the resident count is the number of roots standing")
	# Negative control: the pre-W22 path (radius 0, build()) builds every non-fixed site of the area at once,
	# which is what test_terrain's spawned-count guarantee rests on. A registry that dropped a file fails it.
	var all: Settlements = _settlements(0.0, 0.0)
	all.build(_hf)
	assert_true(all.registered().size() > 200, "the Vale registers its non-fixed sites (%d)" % all.registered().size())
	assert_eq(int(all.stats()["sites"]), all.registered().size(), "radius 0 builds every registered site")
	assert_eq(int(all.stats()["ever_props"]), _prop_count(all.registered()), "and instances every listed prop")


func test_hysteresis_keeps_a_site_in_the_gap_and_a_gapless_stream_thrashes() -> void:
	var at: Vector2 = SiteRegistry.at_of(_site("maren_cottage"))
	var steady: Settlements = _settlements(100.0, 160.0)
	var gapless: Settlements = _settlements(100.0, 100.0)
	# Out, in, into the gap, back inside, out past the free radius, back into the gap.
	var walk: Array[float] = [101.0, 99.0, 130.0, 99.0, 161.0, 130.0]
	var expect: Array[bool] = [false, true, true, true, false, false]
	for k: int in walk.size():
		var c: Vector2 = at + Vector2.RIGHT * walk[k]
		steady.settle(Vector3(c.x, 0.0, c.y))
		gapless.settle(Vector3(c.x, 0.0, c.y))
		# Step 3 catches a stream that frees at the build radius; step 6 one that builds at the free radius.
		assert_eq(steady.is_resident("maren_cottage"), expect[k], "step %d, %.0f m out: the cottage %s" % [k + 1, walk[k], "stands" if expect[k] else "is gone"])
	assert_eq(steady.build_count("maren_cottage"), 1, "the steady stream built the cottage once on that walk")
	assert_eq(int(steady.stats()["frees"]) > 0, true, "and freed it once past the free radius")
	# Negative control: no gap, and the same walk rebuilds the cottage -- the thrash the gap is there to stop.
	assert_true(gapless.build_count("maren_cottage") >= 2, "a stream with no gap rebuilt it (%d builds)" % gapless.build_count("maren_cottage"))


func test_a_freed_site_rebuilds_identically() -> void:
	var s: Settlements = _settlements(60.0, 90.0)
	var a: Vector2 = SiteRegistry.at_of(_site("maren_cottage"))
	var b: Vector2 = SiteRegistry.at_of(_site("fisher_shack"))
	s.settle(Vector3(a.x, 0.0, a.y))
	assert_true(s.is_resident("maren_cottage"), "the cottage stands when the centre is on it")
	var first: int = Settlements.fingerprint(s.site_node("maren_cottage"))
	s.settle(Vector3(b.x, 0.0, b.y))
	assert_false(s.is_resident("maren_cottage"), "and is gone once the centre is on the fisher's shack")
	assert_true(s.is_resident("fisher_shack"), "which stands in its place")
	# Negative control for the digest: a different site at a different place does not match it.
	assert_ne(Settlements.fingerprint(s.site_node("fisher_shack")), first, "another site has another fingerprint")
	s.settle(Vector3(a.x, 0.0, a.y))
	assert_true(s.is_resident("maren_cottage"), "the cottage is rebuilt when the centre returns")
	# A floor height, a yaw or a piece order that depended on build order would change this.
	assert_eq(Settlements.fingerprint(s.site_node("maren_cottage")), first, "the rebuilt cottage is the cottage that was freed")
	assert_eq(int(s.stats()["mismatches"]), 0, "the stream saw no rebuild differ from its first build")
	# And the digest notices a centimetre: without this the equality above could be trivially true.
	var root: Node3D = s.site_node("maren_cottage")
	root.position += Vector3(0.0, 0.01, 0.0)
	assert_ne(Settlements.fingerprint(root), first, "a site moved a centimetre has another fingerprint")


func test_shared_pieces_survive_a_neighbour_being_freed() -> void:
	# A layout with no `reach: ground` flight: those are built per placement and never shared, by design
	# (StructureBuilder._spawn_flight), so two bridges on two banks carry different treads. The flights
	# get their own check below; this one is about the pieces share_pieces hands out.
	var pair: Array[Dictionary] = _same_layout_pair(40.0, false)
	assert_eq(pair.size(), 2, "the Vale places one flight-free layout at least twice, 40 m or more apart")
	if pair.size() < 2:
		return
	var a: Vector2 = SiteRegistry.at_of(pair[0])
	var b: Vector2 = SiteRegistry.at_of(pair[1])
	var a_id: String = str(pair[0]["id"])
	var b_id: String = str(pair[1]["id"])
	var ab: float = a.distance_to(b)
	var mid: Vector2 = (a + b) * 0.5
	var s: Settlements = _settlements(ab * 0.5 + 5.0, ab + 5.0)
	s.settle(Vector3(mid.x, 0.0, mid.y))
	assert_true(s.is_resident(a_id) and s.is_resident(b_id), "%s and %s both stand from the midpoint" % [a_id, b_id])
	var b_resources: Array[int] = _resource_ids(s.site_node(b_id))
	assert_true(b_resources.size() > 0, "%s draws meshes and carries shapes" % b_id)
	assert_eq(_resource_ids(s.site_node(a_id)), b_resources, "two placements of one layout use the same mesh and shape resources")
	# Free A alone: the centre goes just past B, the build radius shrinks to reach only B.
	s.stream_build_radius = 15.0
	var c: Vector2 = b + (b - a).normalized() * 10.0
	s.settle(Vector3(c.x, 0.0, c.y))
	assert_false(s.is_resident(a_id), "%s is freed" % a_id)
	assert_true(s.is_resident(b_id), "%s is kept" % b_id)
	var alive: int = 0
	for node: Node in _mesh_nodes(s.site_node(b_id)):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh != null and is_instance_valid(mesh) and mesh.get_surface_count() > 0:
			alive += 1
	# A free that took the shared geometry with it leaves B drawing nothing.
	assert_eq(alive, _mesh_nodes(s.site_node(b_id)).size(), "every mesh %s draws is still a valid mesh after %s was freed" % [b_id, a_id])
	assert_eq(_resource_ids(s.site_node(b_id)), b_resources, "and they are the very same resources")
	s.stream_build_radius = ab * 0.5 + 5.0
	s.settle(Vector3(mid.x, 0.0, mid.y))
	assert_true(s.is_resident(a_id), "%s is rebuilt" % a_id)
	assert_eq(_resource_ids(s.site_node(a_id)), b_resources, "and shares the same resources again, not copies")
	# Negative control for the leak this guards against: if freeing A had dropped the shared table, the
	# rebuild would make fresh copies. Dropping the table by hand between a free and a rebuild shows the
	# comparison above sees exactly that: same count, different resources.
	s.stream_build_radius = 15.0
	s.settle(Vector3(c.x, 0.0, c.y))
	StructureBuilder.clear_shared()
	s.stream_build_radius = ab * 0.5 + 5.0
	s.settle(Vector3(mid.x, 0.0, mid.y))
	var leaked: Array[int] = _resource_ids(s.site_node(a_id))
	assert_eq(leaked.size(), b_resources.size(), "a rebuilt site has the same number of meshes and shapes either way")
	assert_ne(leaked, b_resources, "but with the shared table gone it holds new copies, which the check above would have caught")
	# Negative control two: a builder with share_pieces off makes its own geometry for the same layout.
	var own := StructureBuilder.new()
	_nodes.append(own)
	own.layout_path = str(pair[0]["layout"])
	own.share_pieces = false
	own.build()
	assert_ne(_resource_ids(own), _resource_ids(s.site_node(b_id)), "an unshared builder of the same layout holds its own copies")


func test_ground_reaching_flights_are_private_per_placement_and_the_rest_of_the_bridge_is_shared() -> void:
	# The pair the first version of the test above picked by accident: two river bridges. Their approach
	# flights descend to two different banks, so they have different tread counts and their own meshes and
	# shapes (StructureBuilder._spawn_flight; a flight shared between banks would hang or bury one end).
	# What streaming must still hold is that everything ELSE on the two bridges is the same shared geometry.
	var pair: Array[Dictionary] = _same_layout_pair(40.0, true)
	if pair.size() < 2:
		assert_true(true, "no flight-bearing layout is placed twice; nothing to check")
		return
	var a_id: String = str(pair[0]["id"])
	var b_id: String = str(pair[1]["id"])
	var ab: float = SiteRegistry.at_of(pair[0]).distance_to(SiteRegistry.at_of(pair[1]))
	var mid: Vector2 = (SiteRegistry.at_of(pair[0]) + SiteRegistry.at_of(pair[1])) * 0.5
	var s: Settlements = _settlements(ab * 0.5 + 5.0, ab + 5.0)
	s.settle(Vector3(mid.x, 0.0, mid.y))
	assert_true(s.is_resident(a_id) and s.is_resident(b_id), "%s and %s both stand" % [a_id, b_id])
	var a_flights: Array[Node] = _flight_nodes(s.site_node(a_id))
	var b_flights: Array[Node] = _flight_nodes(s.site_node(b_id))
	assert_true(a_flights.size() > 0 and a_flights.size() == b_flights.size(), "both bridges built their flights (%d, %d)" % [a_flights.size(), b_flights.size()])
	# A flight is a mesh plus one box per tread: the bank decides how many, so the lists differ in length
	# and in identity. Equal here would mean the flights were shared and one bank's stair is wrong.
	var a_private: Array[int] = []
	var b_private: Array[int] = []
	for f: Node in a_flights:
		a_private.append_array(_resource_ids_under(f))
	for f: Node in b_flights:
		b_private.append_array(_resource_ids_under(f))
	assert_true(a_private.size() > 0, "a flight carries a mesh and tread shapes (%d)" % a_private.size())
	assert_ne(a_private, b_private, "the two bridges' flights are their own (treads %d vs %d)" % [a_private.size(), b_private.size()])
	assert_eq(_resource_ids(s.site_node(a_id)), _resource_ids(s.site_node(b_id)), "every piece that is not a flight is the same shared resource on both bridges")


func test_resident_sites_stay_bounded_while_the_stream_crosses_the_map() -> void:
	var s: Settlements = _settlements(150.0, 220.0)
	var total: int = s.registered().size()
	var bounds: Rect2 = _site_bounds(s.registered()).grow(50.0)
	var peak: int = 0
	for c: Vector2 in _grid(bounds, 200.0):
		s.settle(Vector3(c.x, 0.0, c.y))
		var resident: int = int(s.stats()["sites"])
		peak = maxi(peak, resident)
		var within_free: int = 0
		var within_build: int = 0
		for site: Dictionary in s.registered():
			var d: float = SiteRegistry.at_of(site).distance_to(c)
			if d <= 220.0:
				within_free += 1
			if d <= 150.0:
				within_build += 1
		# A stream that stopped freeing holds more than the free radius allows; one that stopped building, less.
		assert_true(resident <= within_free, "at %s: %d resident, only %d within the free radius" % [c, resident, within_free])
		assert_true(resident >= within_build, "at %s: %d resident, %d within the build radius" % [c, resident, within_build])
	assert_eq(int(s.stats()["ever_sites"]), total, "every one of the %d sites was built at least once on the crossing" % total)
	assert_eq(int(s.stats()["mismatches"]), 0, "every site rebuilt on the crossing reproduced its first build")
	assert_true(int(s.stats()["frees"]) > 0, "sites were freed on the way (%d)" % int(s.stats()["frees"]))
	assert_true(peak < total, "the stream never held every site at once (peak %d of %d)" % [peak, total])


# --- forest -----------------------------------------------------------------------------------------------

func test_forest_chunks_stand_inside_the_build_radius_and_match_the_whole_forest_together() -> void:
	var streamed: Forest = _forest(100.0, 150.0)
	streamed.settle(Vector3.ZERO)
	var inside: int = 0
	var outside: int = 0
	var resident: Array[Vector2i] = streamed.chunk_keys()
	for key: Vector2i in streamed.planned_chunk_keys():
		var d: float = Forest.chunk_distance(key, FOREST_CHUNK, Vector2.ZERO)
		if d <= 100.0:
			inside += 1
			assert_true(resident.has(key), "chunk %s, %.0f m off, is inside the build radius and is built" % [key, d])
		elif d > 150.0:
			outside += 1
			assert_false(resident.has(key), "chunk %s, %.0f m off, is beyond the free radius and is not" % [key, d])
	assert_true(inside >= 4 and outside >= 4, "the centre splits the chunks both ways (%d in, %d out)" % [inside, outside])
	assert_true(streamed.tree_count() > 0, "trees stand in the resident chunks (%d)" % streamed.tree_count())
	# Negative control: radius 0 is the pre-W22 forest, every chunk built in rebuild().
	var whole: Forest = _forest(0.0, 0.0)
	assert_eq(whole.chunk_keys(), whole.planned_chunk_keys(), "radius 0 builds every planned chunk")
	assert_true(whole.tree_count() > streamed.tree_count(), "the partial forest holds fewer trees (%d < %d)" % [streamed.tree_count(), whole.tree_count()])
	assert_true(whole.tree_count() < whole.planned_count(), "the filter dropped some candidates (%d of %d)" % [whole.tree_count(), whole.planned_count()])
	# The chunks, once all built, are the whole forest: same trees, same places, same order. A chunk that
	# grounded against a different origin or dropped the filter would differ here.
	streamed.stream_build_radius = 10000.0
	streamed.stream_free_radius = 20000.0
	streamed.settle(Vector3.ZERO)
	assert_eq(streamed.tree_count(), whole.tree_count(), "all chunks resident hold every tree")
	assert_true(streamed.positions() == whole.positions(), "in the same places")
	assert_eq(streamed.layout_hash(), whole.layout_hash(), "with the same archetypes, yaws and scales")


func test_a_freed_forest_chunk_rebuilds_identically() -> void:
	var f: Forest = _forest(100.0, 150.0)
	f.settle(Vector3.ZERO)
	var key: Vector2i = _busiest_chunk(f)
	assert_true(f.chunk_tree_count(key) > 0, "a resident chunk holds trees (%s: %d)" % [key, f.chunk_tree_count(key)])
	var first: int = f.chunk_fingerprint(key)
	var other: Vector2i = key
	for k: Vector2i in f.chunk_keys():
		if k != key and f.chunk_tree_count(k) > 0:
			other = k
			break
	# Negative control for the digest: another chunk's trees give another number.
	assert_ne(f.chunk_fingerprint(other), first, "another chunk has another fingerprint")
	f.settle(Vector3(0.0, 0.0, 2000.0))
	assert_false(f.chunk_keys().has(key), "the chunk is freed once the centre is 2 km away")
	assert_eq(f.chunk_fingerprint(key), 0, "a freed chunk has no fingerprint")
	f.settle(Vector3.ZERO)
	assert_true(f.chunk_keys().has(key), "and is rebuilt when the centre returns")
	# A running RNG consumed by the build, or grounding that depended on which chunks were built before,
	# would change the rows here.
	assert_eq(f.chunk_fingerprint(key), first, "the rebuilt chunk holds the same trees in the same places")
	assert_eq(int(f.stats()["mismatches"]), 0, "the stream saw no rebuild differ from its first build")
	# And a different seed at the same chunk is a different chunk, so the digest reads the trees.
	var reseeded: Forest = _forest(100.0, 150.0, 8)
	reseeded.settle(Vector3.ZERO)
	if reseeded.planned_chunk_keys().has(key):
		assert_ne(reseeded.chunk_fingerprint(key), first, "another seed gives the chunk other trees")


func test_the_collider_pool_follows_the_resident_trees() -> void:
	var f: Forest = _forest(100.0, 150.0)
	f.settle(Vector3.ZERO)
	var tree: Vector3 = f.positions()[0]
	assert_true(f.near_trees(tree, 5.0).size() > 0, "the index finds the tree at its own position")
	assert_true(f.deal(tree) > 0, "the pool is dealt onto the trees round it")
	var bodies: int = int(f.stats()["colliders"])
	assert_eq(bodies, mini(f.collider_count, f.tree_count()), "the pool is capped by collider_count or the trees in reach (%d)" % bodies)
	f.settle(Vector3(0.0, 0.0, 2000.0))
	assert_eq(f.tree_count(), 0, "no tree is resident 2 km from the wood")
	# An index that kept freed rows would still answer here, and the pool would stand on trees that are gone.
	assert_eq(f.near_trees(tree, 5.0).size(), 0, "the index no longer finds the freed tree")
	assert_eq(f.deal(Vector3(0.0, 0.0, 2000.0)), 0, "nothing to deal onto")
	assert_eq(int(f.stats()["colliders"]), bodies, "the bodies are kept, not freed: a pool that is remade hitches")
	var parked: int = 0
	for child: Node in f.get_children():
		if child is StaticBody3D and (child as StaticBody3D).position.y < -1000.0:
			parked += 1
	assert_eq(parked, bodies, "every body is parked under the world")
	# Negative control: the pre-W22 forest never frees, so its trees are still there from anywhere.
	var whole: Forest = _forest(0.0, 0.0)
	var before: int = whole.tree_count()
	whole.settle(Vector3(0.0, 0.0, 2000.0))
	assert_eq(whole.tree_count(), before, "radius 0 keeps every tree wherever the centre goes")


func test_resident_forest_stays_bounded_while_crossing_and_every_chunk_is_built_once() -> void:
	var f: Forest = _forest(100.0, 150.0)
	var whole: Forest = _forest(0.0, 0.0)
	var planned: int = f.planned_chunk_keys().size()
	var peak: int = 0
	for c: Vector2 in _grid(Rect2(-250.0, -250.0, 500.0, 500.0), 100.0):
		f.settle(Vector3(c.x, 0.0, c.y))
		var resident: int = f.resident_chunks()
		peak = maxi(peak, resident)
		var within_free: int = 0
		var within_build: int = 0
		for key: Vector2i in f.planned_chunk_keys():
			var d: float = Forest.chunk_distance(key, FOREST_CHUNK, c)
			if d <= 150.0:
				within_free += 1
			if d <= 100.0:
				within_build += 1
		assert_true(resident <= within_free, "at %s: %d chunks resident, only %d within the free radius" % [c, resident, within_free])
		assert_true(resident >= within_build, "at %s: %d chunks resident, %d within the build radius" % [c, resident, within_build])
	assert_eq(f.total_trees(), whole.tree_count(), "the chunks built across the crossing add up to the whole forest")
	assert_eq(int(f.stats()["mismatches"]), 0, "every chunk rebuilt on the crossing reproduced its first build")
	assert_true(int(f.stats()["frees"]) > 0, "chunks were freed on the way")
	assert_true(peak < planned, "the stream never held every chunk at once (peak %d of %d)" % [peak, planned])


# --- dressing ---------------------------------------------------------------------------------------------

func test_dressing_cells_stand_inside_the_build_radius_and_the_plan_is_the_same_streamed_or_not() -> void:
	var streamed: LevelDressing = _dressing(100.0, 150.0)
	var whole: LevelDressing = _dressing(0.0, 0.0)
	var centre := Vector2(120.0, 30.0)
	streamed.settle(Vector3(centre.x, 0.0, centre.y))
	var inside: int = 0
	var outside: int = 0
	var resident: Array[Vector2i] = streamed.chunk_keys()
	for key: Vector2i in streamed.planned_chunk_keys():
		var d: float = LevelDressing.chunk_distance(key, DRESSING_CHUNK, centre)
		if d <= 100.0:
			inside += 1
			assert_true(resident.has(key), "cell %s, %.0f m off, is inside the build radius and is built" % [key, d])
		elif d > 150.0:
			outside += 1
			assert_false(resident.has(key), "cell %s, %.0f m off, is beyond the free radius and is not" % [key, d])
	assert_true(inside >= 4 and outside >= 4, "the centre splits the cells both ways (%d in, %d out)" % [inside, outside])
	var s: Dictionary = streamed.stats()
	var w: Dictionary = whole.stats()
	# The plan is one seeded pass whatever the radius: a stream that re-rolled per cell would differ here.
	assert_eq(int(s["instances"]), int(w["instances"]), "streamed and whole plan the same number of instances")
	assert_true(streamed.origins() == whole.origins(), "at the same places")
	assert_eq(int(w["resident_instances"]), int(w["instances"]), "radius 0 has every instance standing")
	assert_true(int(s["resident_instances"]) < int(s["instances"]), "the stream has fewer standing (%d of %d)" % [s["resident_instances"], s["instances"]])
	assert_true(int(s["multimeshes"]) > 0 and int(s["multimeshes"]) < int(w["multimeshes"]), "and fewer draws (%d of %d)" % [s["multimeshes"], w["multimeshes"]])


func test_a_freed_dressing_cell_rebuilds_identically() -> void:
	var d: LevelDressing = _dressing(100.0, 150.0)
	var centre := Vector3(120.0, 0.0, 30.0)
	d.settle(centre)
	var key: Vector2i = Vector2i.ZERO
	var best: int = 0
	for k: Vector2i in d.chunk_keys():
		if d.chunk_instance_count(k) > best:
			best = d.chunk_instance_count(k)
			key = k
	assert_true(best > 0, "a resident cell holds instances (%s: %d)" % [key, best])
	var first: int = d.chunk_fingerprint(key)
	for k: Vector2i in d.chunk_keys():
		if k != key and d.chunk_instance_count(k) > 0:
			assert_ne(d.chunk_fingerprint(k), first, "another cell has another fingerprint")
			break
	d.settle(Vector3(0.0, 0.0, 2000.0))
	assert_false(d.chunk_keys().has(key), "the cell is freed 2 km away")
	d.settle(centre)
	assert_true(d.chunk_keys().has(key), "and rebuilt when the centre returns")
	# A collider or multimesh built from a running counter or a re-rolled scatter would differ here.
	assert_eq(d.chunk_fingerprint(key), first, "the rebuilt cell holds the same nodes with the same transforms")
	assert_eq(int(d.stats()["mismatches"]), 0, "the stream saw no rebuild differ from its first build")


func test_resident_dressing_stays_bounded_while_crossing_and_every_cell_is_built_once() -> void:
	var d: LevelDressing = _dressing(100.0, 150.0)
	var planned: int = d.planned_chunk_keys().size()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector3 in d.origins():
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	var peak: int = 0
	for c: Vector2 in _grid(Rect2(lo, hi - lo).grow(30.0), 120.0):
		d.settle(Vector3(c.x, 0.0, c.y))
		var resident: int = d.chunk_keys().size()
		peak = maxi(peak, resident)
		var within_free: int = 0
		for key: Vector2i in d.planned_chunk_keys():
			if LevelDressing.chunk_distance(key, DRESSING_CHUNK, c) <= 150.0:
				within_free += 1
		assert_true(resident <= within_free, "at %s: %d cells resident, only %d within the free radius" % [c, resident, within_free])
	assert_eq(int(d.stats()["ever_instances"]), int(d.stats()["instances"]), "every planned instance stood at least once on the crossing")
	assert_eq(int(d.stats()["mismatches"]), 0, "every cell rebuilt on the crossing reproduced its first build")
	assert_true(peak < planned, "the stream never held every cell at once (peak %d of %d)" % [peak, planned])


# --- the live level -----------------------------------------------------------------------------------------

func test_the_vale_probe_attributes_its_load_and_streams_its_content() -> void:
	var output: Array = []
	var args: PackedStringArray = [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		VALE_SCENE, "--quit-after", PROBE_FRAME_CAP, "--", "--probe",
	]
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	var text: String = "\n".join(PackedStringArray(output))
	assert_eq(code, 0, "the child headless run of the vale exits cleanly")
	assert_false("SCRIPT ERROR" in text, "streaming printed no script errors")
	# The runner never echoes a child's stdout, so the numbers the level measured are copied into the suite
	# log here (W22 ...), the way test_houses prints its COST lines: that is where the lead reads them.
	for prefix: String in ["LOAD vale ", "PROBE load ", "PROBE stream "]:
		var raw: String = _raw_line(text, prefix)
		print("W22 %s" % (raw if raw != "" else prefix + "MISSING"))
	var load: Dictionary = _probe_line(text, "PROBE load ")
	assert_true(not load.is_empty(), "the probe printed its load line")
	assert_true(_raw_line(text, "LOAD vale ") != "", "the level printed its LOAD line at the end of _ready (every run, not only probes)")
	if not load.is_empty():
		var parts: float = 0.0
		for key: String in LOAD_KEYS:
			# A system timed but not printed, or printed under another name, fails here.
			assert_true(load.has(key + "_ms"), "the load line reports %s" % key)
			var v: float = float(load.get(key + "_ms", "-1"))
			assert_true(v >= 0.0, "%s was measured (%s)" % [key, load.get(key + "_ms", "?")])
			if key in ["terrain_begin", "water", "pond", "keepout", "wet", "settlements", "forest", "dressing", "grass_bind", "grass_rebuild"]:
				parts += v
		# The steps fit inside the whole, and the sub-splits inside their step: a clock reset mid-step would not.
		assert_true(parts <= float(load["total_ms"]) + 1.0, "the steps fit inside _ready (%.1f <= %s ms)" % [parts, load["total_ms"]])
		var forest_split: float = float(load["forest_plan_ms"]) + float(load["forest_mesh_ms"]) + float(load["forest_ground_ms"]) + float(load["forest_build_ms"])
		assert_true(forest_split <= float(load["forest_ms"]) + 1.0, "plan, meshes, grounding and build fit inside the forest step (%.1f <= %s)" % [forest_split, load["forest_ms"]])
		var dressing_split: float = float(load["dressing_mesh_ms"]) + float(load["dressing_plan_ms"]) + float(load["dressing_build_ms"])
		assert_true(dressing_split <= float(load["dressing_ms"]) + 1.0, "meshes, plan and build fit inside the dressing step (%.1f <= %s)" % [dressing_split, load["dressing_ms"]])
		assert_true(float(load["startup_ms"]) > 0.0, "the time before _ready was measured (%s ms)" % load["startup_ms"])
	var stream: Dictionary = _probe_line(text, "PROBE stream ")
	assert_true(not stream.is_empty(), "the probe printed its stream line")
	if stream.is_empty():
		return
	var non_fixed: int = 0
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if not bool(site.get("fixed", false)):
			non_fixed += 1
	assert_true(int(stream["centres"]) >= 4, "the sweep visited a grid of centres (%s)" % stream["centres"])
	# A sweep too coarse for the smallest build radius leaves a site unbuilt and this short.
	assert_eq(int(stream["sites_total"]), non_fixed, "the sweep built every non-fixed site")
	assert_true(int(stream["trees_total"]) > 0 and int(stream["dressing_total"]) > 0, "and trees and dressing")
	assert_eq(int(stream["rebuild_mismatches"]), 0, "no site, chunk or cell rebuilt across the map differed from its first build")
	assert_true(int(stream["frees"]) > 0, "the sweep freed things on the way (%s)" % stream["frees"])
	# Thornwood is 390 m from the spawn and the forest frees at 300: back at the player, less than the whole
	# forest stands. A stream that never freed would read equal.
	assert_true(int(stream["trees_resident"]) < int(stream["trees_total"]), "fewer trees stand at the spawn than the Vale holds (%s of %s)" % [stream["trees_resident"], stream["trees_total"]])
	assert_true(int(stream["nodes_resident"]) < int(stream["nodes_total"]), "fewer nodes are resident at the spawn than eager loading held (%s of %s)" % [stream["nodes_resident"], stream["nodes_total"]])
	assert_true(int(stream["sites_resident"]) <= int(stream["sites_total"]) and int(stream["nodes_resident_max"]) <= int(stream["nodes_total"]), "resident counts never exceed the totals")
	var forest: Dictionary = _probe_line(text, "PROBE forest ")
	assert_eq(forest.get("trees", ""), stream["trees_total"], "the forest line reports the swept total")
	assert_eq(forest.get("on_ground", ""), "true", "every resident tree stands on the terrain after the sweep")


# --- helpers ----------------------------------------------------------------------------------------------

func _settlements(build_radius: float, free_radius: float) -> Settlements:
	var s := Settlements.new()
	_nodes.append(s)
	s.stream_build_radius = build_radius
	s.stream_free_radius = free_radius
	s.prepare(_hf)
	return s


func _site(id: String) -> Dictionary:
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("id", "")) == id:
			return site
	_fail("no site '%s' in the Vale's registry" % id)
	return {"at": [0.0, 0.0]}


func _prop_count(sites: Array[Dictionary]) -> int:
	var n: int = 0
	for site: Dictionary in sites:
		n += (site.get("props", []) as Array).size()
	return n


## Two non-fixed sites sharing a layout, at least `apart` metres from each other, or an empty array. With
## `with_flights` the layout must carry a `reach: ground` piece; without, it must not.
func _same_layout_pair(apart: float, with_flights: bool) -> Array[Dictionary]:
	var by_layout: Dictionary = {}
	var flights: Dictionary = {}
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if bool(site.get("fixed", false)) or not site.has("id"):
			continue
		var layout: String = str(site.get("layout", ""))
		if not flights.has(layout):
			flights[layout] = _has_flight(StructureBuilder.load_layout(layout))
		if bool(flights[layout]) != with_flights:
			continue
		for other: Dictionary in by_layout.get(layout, []) as Array:
			if SiteRegistry.at_of(other).distance_to(SiteRegistry.at_of(site)) >= apart:
				return [other, site]
		if not by_layout.has(layout):
			by_layout[layout] = []
		(by_layout[layout] as Array).append(site)
	return []


static func _has_flight(layout: Dictionary) -> bool:
	for entry: Variant in layout.get("pieces", []):
		if entry is Dictionary and str((entry as Dictionary).get("reach", "")) == "ground":
			return true
	return false


func _mesh_nodes(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		if not _in_flight(child):
			out.append(child)
	return out


## The per-placement flights under a site: the piece nodes StructureBuilder tagged with `flight`.
func _flight_nodes(site: Node) -> Array[Node]:
	var out: Array[Node] = []
	var builder: Node = site.get_node_or_null(^"Builder")
	if builder == null:
		return out
	for child: Node in builder.get_children():
		if child.has_meta(&"flight"):
			out.append(child)
	return out


static func _in_flight(node: Node) -> bool:
	var cursor: Node = node
	while cursor != null:
		if cursor.has_meta(&"flight"):
			return true
		cursor = cursor.get_parent()
	return false


## Instance ids of every SHARED mesh and shape resource the layout's builder holds, in tree order: the
## builder alone (props are not shared pieces) and never a flight (built per placement by design).
func _resource_ids(site_or_builder: Node) -> Array[int]:
	var node: Node = site_or_builder if site_or_builder is StructureBuilder else site_or_builder.get_node_or_null(^"Builder")
	var out: Array[int] = []
	if node == null:
		return out
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		if _in_flight(child):
			continue
		var mesh: Mesh = (child as MeshInstance3D).mesh
		out.append(mesh.get_instance_id() if mesh != null else 0)
	for child: Node in node.find_children("*", "CollisionShape3D", true, false):
		if _in_flight(child):
			continue
		var shape: Shape3D = (child as CollisionShape3D).shape
		out.append(shape.get_instance_id() if shape != null else 0)
	return out


## Every mesh and shape resource under one node, flights included.
func _resource_ids_under(node: Node) -> Array[int]:
	var out: Array[int] = []
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (child as MeshInstance3D).mesh
		out.append(mesh.get_instance_id() if mesh != null else 0)
	for child: Node in node.find_children("*", "CollisionShape3D", true, false):
		var shape: Shape3D = (child as CollisionShape3D).shape
		out.append(shape.get_instance_id() if shape != null else 0)
	return out


func _site_bounds(sites: Array[Dictionary]) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for site: Dictionary in sites:
		var at: Vector2 = SiteRegistry.at_of(site)
		lo = Vector2(minf(lo.x, at.x), minf(lo.y, at.y))
		hi = Vector2(maxf(hi.x, at.x), maxf(hi.y, at.y))
	return Rect2(lo, hi - lo)


## Serpentine grid of centres over `rect`, at most `step` apart and always reaching the far edge, the way
## the level's probe sweep walks: no point of the rect is farther than step / sqrt 2 from a centre.
func _grid(rect: Rect2, step: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var zs: Array[float] = _steps(rect.position.y, rect.end.y, step)
	for row: int in zs.size():
		var xs: Array[float] = _steps(rect.position.x, rect.end.x, step)
		if row % 2 == 1:
			xs.reverse()
		for cx: float in xs:
			out.append(Vector2(cx, zs[row]))
	return out


func _steps(from: float, to: float, step: float) -> Array[float]:
	var out: Array[float] = []
	var v: float = from
	while v < to:
		out.append(v)
		v += step
	out.append(to)
	return out


func _forest(build_radius: float, free_radius: float, seed_v: int = 7) -> Forest:
	var f := Forest.new()
	_nodes.append(f)
	f.auto_build = false
	# A radial wood out to 220 m and a grove at 240 m: wide enough that whole chunks lie beyond a 150 m free
	# radius from the origin, and small enough to plan in a moment. The Vale's own woods are the probe's job.
	f.count = 400
	f.radius = 220.0
	f.clearing_radius = 10.0
	f.grove_centre = Vector2(240.0, -50.0)
	f.grove_radius = 50.0
	f.grove_clearing = 8.0
	f.grove_count = 1500
	f.seed_value = seed_v
	f.chunk_size = FOREST_CHUNK
	f.collider_count = 40
	f.height_sampler = _hf.height_at
	f.placement_filter = _dry
	f.stream_build_radius = build_radius
	f.stream_free_radius = free_radius
	f.rebuild()
	return f


## The Vale's own rule in miniature: no tree in the water, none on a cliff.
func _dry(x: float, z: float) -> bool:
	return not _hf.is_underwater(x, z) and _hf.slope_at(x, z) <= 38.0


func _busiest_chunk(f: Forest) -> Vector2i:
	var best: Vector2i = Vector2i.ZERO
	var most: int = -1
	for key: Vector2i in f.chunk_keys():
		if f.chunk_tree_count(key) > most:
			most = f.chunk_tree_count(key)
			best = key
	return best


func _dressing(build_radius: float, free_radius: float) -> LevelDressing:
	var d := LevelDressing.new()
	_nodes.append(d)
	d.auto_build = false
	d.chunk_size = DRESSING_CHUNK
	d.height_sampler = _hf.height_at
	d.normal_sampler = _hf.normal_at
	d.stream_build_radius = build_radius
	d.stream_free_radius = free_radius
	d.build(LevelDressing.load_data(VALE_DRESSING))
	return d


func _raw_line(text: String, prefix: String) -> String:
	for line: String in text.split("\n"):
		if line.strip_edges().begins_with(prefix):
			return line.strip_edges()
	return ""


func _probe_line(text: String, prefix: String) -> Dictionary:
	var out: Dictionary = {}
	for line: String in text.split("\n"):
		line = line.strip_edges()
		if not line.begins_with(prefix):
			continue
		for token: String in line.substr(prefix.length()).split(" ", false):
			var kv: PackedStringArray = token.split("=", true, 1)
			if kv.size() == 2:
				out[kv[0]] = kv[1]
		return out
	return out
