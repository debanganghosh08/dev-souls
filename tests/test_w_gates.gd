extends "res://tests/test_case.gd"
## W-GATES: the waygate network, the three islands it reaches and the hub between them, measured on the real
## data. No scene tree and no autoloads: the real Flags, Inventory, Game and SaveGame scripts are instanced
## and injected, the level and the traveller are stubs that write down the order they were called in.
##   - a gate is ONE site row; the hub raises an arch for each
##   - waking a gate is a flag, it survives a save and a load, and a woken gate leads to the hub
##   - a journey builds the ground, settles the streams and only then moves the body
##   - every arrival (the hub's too) is on a slab, on land, with nothing through the body
##   - the islands are clear of each other, of the older islands, of the Vale's coast and of the map's edge
##   - the catacomb is under ground, above the sea, reachable by its stair and walkable end to end
##   - each new island has a berth a hull floats at and a wader can leave

const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const InventoryScript := preload("res://scripts/autoloads/inventory.gd")
const SaveScript := preload("res://scripts/autoloads/save_game.gd")
const GameScript := preload("res://scripts/autoloads/game.gd")
const MooringsScript := preload("res://scripts/systems/moorings.gd")
const AREA := "res://data/areas/vale.json"
const TEST_SLOT := "user://test_w_gates_slot.json"
const GATE_LAYOUT := "res://data/structures/gates/waygate.json"
const GATE_SCENE := "res://scenes/props/waygate.tscn"
const NEW_ISLANDS: Array[String] = ["cinder", "sallow", "hoar"]
const ALL_GATES: Array[String] = ["vale", "farrow", "keel", "spine", "cinder", "sallow", "hoar"]
const BODY_RADIUS := 0.4
const BODY_HEIGHT := 1.7


class LevelStub extends Node3D:
	var log: Array[String] = []

	func _settle_streams(centre: Vector3) -> void:
		log.append("settle %s" % str(centre.snapped(Vector3.ONE * 0.01)))


class TerrainStub extends Node3D:
	var level: LevelStub

	func update_streaming(at: Vector3) -> void:
		level.log.append("terrain %s" % str(at.snapped(Vector3.ONE * 0.01)))


class TravellerStub extends Node3D:
	var level: LevelStub
	var yaw: float = 0.0

	func warp(to: Vector3, to_yaw: float) -> void:
		position = to
		yaw = to_yaw
		level.log.append("warp %s" % str(to.snapped(Vector3.ONE * 0.01)))


var _hf: Heightfield
var _flags: Node
var _inv: Node
var _game: Node
var _save: Node
var _nodes: Array[Node] = []


func setup() -> void:
	Waygates.clear_cache()
	_hf = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(AREA)))
	_flags = FlagsScript.new()
	_inv = InventoryScript.new()
	_inv._load_definitions()
	_game = GameScript.new()
	_save = SaveScript.new()
	_save._inject(_flags, _inv, _game)
	_game._inject(_save)
	_save.use_slot_path(TEST_SLOT)


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	_save.delete()
	_save.free()
	_game.free()
	_inv.free()
	_flags.free()


func _gate(id: String) -> Waygate:
	var gate := Waygate.new()
	gate.gate_id = StringName(id)
	gate._inject(_flags, _inv, _save)
	gate.prepare()
	gate.build()
	_nodes.append(gate)
	return gate


func _layout(site: Dictionary) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(str(site["layout"])))


func _xf(site: Dictionary) -> Transform3D:
	return SiteRegistry.site_transform(site, Settlements.ground_height(site, _hf))


func _site(id: String) -> Dictionary:
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("id", "")) == id:
			return site
	return {}


## Flat distance from the layout-space point to a piece standing at `t`, w along its x and d along its z.
func _gap(t: Transform3D, w: float, d: float, p: Vector3) -> float:
	var l: Vector3 = t.affine_inverse() * p
	return Vector2(maxf(absf(l.x) - w * 0.5, 0.0), maxf(absf(l.z) - d * 0.5, 0.0)).length()


## True when a slab or block top lies at `y` (within `slack` below it) under the whole of the body at p.
func _floored(layout: Dictionary, p: Vector3, slack: float) -> bool:
	for k: int in 9:
		var rim: Vector3 = p if k == 8 else p + Vector3(cos(float(k) * TAU / 8.0), 0.0, sin(float(k) * TAU / 8.0)) * BODY_RADIUS
		var held: bool = false
		for raw: Variant in layout.get("pieces", []):
			var e: Dictionary = raw
			var kind: String = str(e.get("kind", ""))
			if kind != "floor_slab" and kind != "block" and kind != "pillar":
				continue
			var q: Dictionary = e.get("params", {})
			var tall: float = float(q.get("t", 0.3)) if kind == "floor_slab" else float(q.get("h", 1.0))
			for t: Transform3D in StructureBuilder.placements_of(e):
				var top: float = t.origin.y + tall
				if top > p.y + 0.01 or top < p.y - slack:
					continue
				# A pillar is a disc: the Between's floor is one, 26 m across.
				if kind == "pillar":
					held = held or Vector2(rim.x - t.origin.x, rim.z - t.origin.z).length() <= float(q.get("radius", 0.0)) * cos(PI / float(q.get("sides", 8)))
				elif _gap(t, float(q.get("w", 0.0)), float(q.get("d", 0.0)), rim) <= 0.0:
					held = true
		if not held:
			return false
	return true


## The first piece that stands through the body at layout-space p (feet at p.y), or "". A wall's opening is
## a way through it when the body fits under the lintel and between the jambs.
func _struck(layout: Dictionary, p: Vector3) -> String:
	for raw: Variant in layout.get("pieces", []):
		var e: Dictionary = raw
		var kind: String = str(e.get("kind", ""))
		if not kind in ["wall", "broken_wall", "block", "pillar", "arch", "buttress", "floor_slab", "headstone"]:
			continue
		var q: Dictionary = e.get("params", {})
		var w: float = float(q.get("w", 0.0))
		var d: float = float(q.get("d", q.get("t", q.get("depth", 0.5))))
		var tall: float = float(q.get("t", 0.3)) if kind == "floor_slab" else float(q.get("h", 1.0))
		if kind == "pillar":
			w = float(q.get("radius", 0.4)) * 2.0
			d = w
		for t: Transform3D in StructureBuilder.placements_of(e):
			if t.origin.y >= p.y + BODY_HEIGHT or t.origin.y + tall <= p.y + 0.05:
				continue
			if _gap(t, w, d, p) >= BODY_RADIUS:
				continue
			var l: Vector3 = t.affine_inverse() * p
			var raw_open: Variant = q.get("opening", null)
			if raw_open is Dictionary:
				var o: Dictionary = raw_open
				if absf(l.x - float(o.get("offset", 0.0))) <= float(o.get("width", 0.0)) * 0.5 - BODY_RADIUS and float(o.get("height", 0.0)) >= BODY_HEIGHT:
					continue
			if kind == "arch" and absf(l.x) <= float(q.get("ow", 0.0)) * 0.5 - BODY_RADIUS and float(q.get("oh", 0.0)) >= BODY_HEIGHT:
				continue
			return "%s (%s)" % [e.get("name", "?"), kind]
	return ""


func test_a_gate_is_one_site_row_and_the_hub_reads_the_same_rows() -> void:
	var rows: Array[Dictionary] = Waygates.rows()
	var ids: Array[String] = []
	for row: Dictionary in Waygates.destinations():
		ids.append(str(row["id"]))
	for id: String in ALL_GATES:
		assert_true(ids.has(id), "there is a gate to '%s'" % id)
	assert_eq(rows.size(), Waygates.destinations().size() + 1, "every gate row is a destination but one, the hub")
	var hub: Dictionary = Waygates.hub()
	assert_eq(str(hub.get("id", "")), "between", "the hub is the Between")
	assert_true(Waygates.is_awake(Waygates.row_of("vale"), _flags), "the Vale's gate is awake from the start")
	var lit_new: int = 0
	for id: String in NEW_ISLANDS:
		if Waygates.is_awake(Waygates.row_of(id), _flags):
			lit_new += 1
	assert_true(lit_new >= 1, "at least one new island can be travelled to on a fresh save (%d)" % lit_new)
	assert_true(lit_new < NEW_ISLANDS.size(), "and at least one has to be found (%d lit)" % lit_new)
	var regions: Array[String] = [str((JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")) as Dictionary)["area"])]
	for raw: Variant in (JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")) as Dictionary)["regions"]:
		regions.append(str((raw as Dictionary)["name"]))
	for row: Dictionary in rows:
		var site: Dictionary = row["site"]
		assert_true(regions.has(str(row["name"])), "gate '%s' carries a name from data/places.json (%s)" % [row["id"], row["name"]])
		if bool(row["hub"]):
			continue
		assert_eq(str(site["layout"]), GATE_LAYOUT, "%s stands as the one waygate layout" % site["id"])
		var props: int = 0
		for raw: Variant in site.get("props", []):
			var prop: Dictionary = raw
			if str(prop.get("scene", "")) == GATE_SCENE:
				props += 1
				assert_eq(str((prop.get("set", {}) as Dictionary).get("gate_id", "")), str(row["id"]), "%s: the thing in the arch is the same gate as the row" % site["id"])
		assert_eq(props, 1, "%s has one waygate in its arch" % site["id"])
	# One more row is one more gate and one more arch, with no code.
	var more: Array[Dictionary] = SiteRegistry.load_area("vale")
	more.append({"id": "gate_test", "layout": GATE_LAYOUT, "at": [0.0, 0.0], "gate": {"id": "test", "name": "Nowhere"}})
	more.append({"id": "gate_twice", "layout": GATE_LAYOUT, "at": [9.0, 0.0], "gate": {"id": "test", "name": "Again"}})
	more.append({"id": "gate_blank", "layout": GATE_LAYOUT, "at": [9.0, 9.0], "gate": {"name": "No id"}})
	assert_eq(Waygates.rows_from(more).size(), rows.size() + 1, "a new row with a gate block is a new gate; a second use of its id and a row with no id are dropped")
	var hub_node := WaygateHub.new()
	_nodes.append(hub_node)
	hub_node._inject(_flags, null)
	hub_node.build()
	var arches: Array[Dictionary] = hub_node.arches()
	assert_eq(arches.size(), Waygates.destinations().size(), "the hub raises one arch per destination")
	for arch: Dictionary in arches:
		assert_eq(bool(arch["lit"]), Waygates.is_awake(Waygates.row_of(str(arch["id"])), _flags), "arch '%s' is lit exactly when its gate is awake" % arch["id"])
		assert_true(absf(Vector2((arch["at"] as Vector3).x, (arch["at"] as Vector3).z).length() - hub_node.ring_radius) < 0.01, "and stands on the ring")
	var rim: Node = hub_node.get_node_or_null(^"Rim")
	assert_true(rim != null and rim.get_child_count() >= 16 and hub_node.rim_radius > hub_node.ring_radius + 2.0, "an unseen wall rings the floor outside the arches")


func test_waking_a_gate_is_saved_and_a_woken_gate_leads_to_the_hub() -> void:
	var row: Dictionary = Waygates.row_of("hoar")
	assert_false(Waygates.is_awake(row, _flags), "negative control: the Hoar's gate is dark on a fresh save")
	var gate: Waygate = _gate("hoar")
	assert_false(gate.is_awake(), "the gate itself says so")
	assert_eq(gate.prompt_text(), UiText.text("gate_wake"), "and offers to be woken")
	var hub_node := WaygateHub.new()
	_nodes.append(hub_node)
	hub_node._inject(_flags, _save)
	hub_node.build()
	var traveller := Node3D.new()
	_nodes.append(traveller)
	assert_false(hub_node.enter(traveller, "hoar"), "the hub's dark arch carries nobody")
	assert_false(hub_node.enter(traveller, "no_such_gate"), "nor does an arch that does not exist")
	assert_true(gate.interact(traveller), "touching the gate succeeds")
	assert_true(_flags.has(Waygates.flag_of("hoar")), "and sets gate_awake_hoar")
	assert_false(WaygateTravel.busy(), "waking is not travelling")
	assert_true(gate.is_awake() and gate.prompt_text() == UiText.text("gate_pass"), "awake, it offers passage")
	assert_false(Waygates.is_awake(Waygates.row_of("sallow"), _flags) and not bool(Waygates.row_of("sallow")["awake"]), "waking one gate wakes no other")
	hub_node.refresh()
	var lit: bool = false
	for arch: Dictionary in hub_node.arches():
		if str(arch["id"]) == "hoar":
			lit = bool(arch["lit"])
	assert_true(lit, "the hub's arch to the Hoar is lit now")
	# Round trip through the real save file.
	assert_true(_save.save(), "the game saves")
	_flags.restore([])
	assert_false(gate.is_awake(), "negative control: with the flags wiped the gate is dark again")
	assert_true(_save.load_slot(), "and loads")
	assert_true(gate.is_awake() and Waygates.is_awake(row, _flags), "the gate is awake after the load")
	var face: MeshInstance3D = gate.get_node_or_null(^"Face") as MeshInstance3D
	assert_true(face != null and is_equal_approx(float((face.material_override as ShaderMaterial).get_shader_parameter(&"awake")), 1.0), "and its film is lit by the load (SaveGame.loaded, since Flags.restore says nothing per flag)")
	# A gate with no row at all (a typo in data) is an ordinary flag-keeper, never a crash.
	var stray: Waygate = _gate("no_such_gate")
	assert_true(not stray.is_awake() and stray.interact(traveller) and stray.is_awake(), "a gate whose id is in no row still wakes and stays where it is")


func test_a_journey_builds_the_far_end_before_it_moves_the_body() -> void:
	var level := LevelStub.new()
	_nodes.append(level)
	var terrain := TerrainStub.new()
	terrain.name = "Terrain"
	terrain.level = level
	level.add_child(terrain)
	terrain.owner = level
	terrain.unique_name_in_owner = true
	var traveller := TravellerStub.new()
	traveller.level = level
	level.add_child(traveller)
	var to: Transform3D = Waygates.arrival(Waygates.hub(), _hf)
	WaygateTravel.place(traveller, to)
	assert_eq(level.log.size(), 3, "three steps: %s" % str(level.log))
	if level.log.size() == 3:
		assert_true(level.log[0].begins_with("terrain") and level.log[1].begins_with("settle") and level.log[2].begins_with("warp"),
				"terrain collision, then the streams settled, then the body: %s" % str(level.log))
	assert_true(traveller.position.distance_to(to.origin) < 0.001, "the body is at the arrival")
	assert_true(absf(angle_difference(traveller.yaw, Waygates.yaw_of(to))) < 0.001, "facing the way the arrival faces")
	var away: Vector3 = to.basis * Vector3.FORWARD
	var hub_site: Dictionary = Waygates.hub()["site"]
	var centre: Vector3 = _xf(hub_site).origin
	assert_true(away.dot(to.origin - centre) >= -0.001 or to.origin.distance_to(centre) < 6.0, "the hub's arrival looks into the hall")
	# A traveller with no level over it (a test, a menu) is simply moved.
	var loose := Node3D.new()
	_nodes.append(loose)
	WaygateTravel.place(loose, to)
	assert_true(loose.position.distance_to(to.origin) < 0.001, "with no level to settle the body is still put there")
	assert_false(WaygateTravel.begin(loose, to), "and a fade needs a tree to run in")


func test_every_arrival_is_on_a_slab_on_land_with_nothing_through_the_body() -> void:
	var holes: Array[Rect2] = _hf.holes()
	for row: Dictionary in Waygates.rows():
		var site: Dictionary = row["site"]
		var id: String = str(site["id"])
		var at: Transform3D = Waygates.arrival(row, _hf)
		var p: Vector3 = at.origin
		var xf: Transform3D = _xf(site)
		var local: Vector3 = xf.affine_inverse() * p
		var layout: Dictionary = _layout(site)
		assert_true(_floored(layout, local, 0.6), "%s: a slab lies under the whole body, within 0.6 m of its feet (local %s)" % [id, str(local.snapped(Vector3.ONE * 0.01))])
		assert_eq(_struck(layout, local), "", "%s: nothing stands through the body" % id)
		var ground: float = _hf.height_at(p.x, p.z)
		assert_true(ground <= p.y + 0.05, "%s: the terrain is not over the arrival (ground %.2f, feet %.2f)" % [id, ground, p.y])
		assert_true(p.y - ground <= 3.2, "%s: nor is the slab on stilts (%.2f m over the ground)" % [id, p.y - ground])
		assert_true(ground > _hf.sea_level() + 3.0, "%s: on land, well over the sea (%.2f)" % [id, ground])
		assert_false(Heightfield.point_in_holes(holes, p.x, p.z), "%s: not over a hole in the terrain" % id)
		var span: Vector2 = Settlements.ground_span(site, _hf)
		assert_true(span.y - span.x <= 1.6, "%s: the ground under the site falls %.2f m, no more than 1.6" % [id, span.y - span.x])
		if not bool(row["hub"]):
			var forward: Vector3 = at.basis * Vector3.FORWARD
			assert_true(forward.dot(xf.basis.z) > 0.99, "%s: the traveller steps out of the arch, back to it" % id)
			assert_true(Vector2(local.x, local.z).length() >= 2.0, "%s: and clear of its film, so arriving does not send them back (%.2f m)" % [id, Vector2(local.x, local.z).length()])
	var hub_at: Vector3 = Waygates.arrival(Waygates.hub(), _hf).origin
	assert_true(hub_at.y > _hf.sea_level() + 50.0, "the Between stands high over the sea (%.1f)" % hub_at.y)


func test_the_islands_are_clear_of_each_other_of_the_coast_and_of_the_edge() -> void:
	var islands: Array[Dictionary] = _hf.islands()
	var by_name: Dictionary = {}
	for island: Dictionary in islands:
		by_name[str(island["name"])] = island
	var mine: Array[String] = ["cinder", "sallow", "hoar", "between"]
	for name: String in mine:
		assert_true(by_name.has(name), "the area has an island called '%s'" % name)
		if not by_name.has(name):
			continue
		var a: Dictionary = by_name[name]
		var centre: Vector2 = a["centre"]
		var reach: float = a["reach"]
		if name != "between":
			assert_true(float(a["radius"]) >= 90.0 and float(a["radius"]) <= 170.0, "%s is 90 to 170 m across its top (%.0f)" % [name, a["radius"]])
		assert_true(centre.length() - reach > _hf.coast_reach() + 10.0, "%s is in open water: its foot is %.0f m from the Vale's coast" % [name, centre.length() - reach - _hf.coast_reach()])
		assert_true(maxf(absf(centre.x), absf(centre.y)) + reach <= _hf.size() * 0.5, "%s ends inside the map" % name)
		for other: Dictionary in islands:
			if str(other["name"]) == name:
				continue
			var gap: float = centre.distance_to(other["centre"]) - reach - float(other["reach"])
			assert_true(gap > 0.0, "%s and %s do not touch (%.0f m of sea floor between their feet)" % [name, other["name"], gap])
		# Deep water all the way round: a boat can circle it, and nothing walks to it.
		for k: int in 16:
			var p: Vector2 = centre + Vector2.RIGHT.rotated(float(k) * TAU / 16.0) * (reach + 2.0)
			assert_true(_hf.height_at(p.x, p.y) < _hf.sea_level() - 1.4, "%s: swimming water off its foot at bearing %d (%.1f)" % [name, k, _hf.height_at(p.x, p.y)])
	# The three are different places by the ground itself, and each is painted and grassed as what it is.
	var settings: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(AREA)) as Dictionary).get("material", {})
	var biomes: Array[Dictionary] = TerrainMaterial.biomes(settings)
	assert_true(biomes.size() >= 3 and biomes.size() <= TerrainMaterial.MAX_BIOMES, "three to %d biome circles (%d)" % [TerrainMaterial.MAX_BIOMES, biomes.size()])
	for name: String in NEW_ISLANDS:
		var found: Dictionary = {}
		for b: Dictionary in biomes:
			if str(b.get("name", "")) == name:
				found = b
		assert_false(found.is_empty(), "%s has a biome row" % name)
		if found.is_empty() or not by_name.has(name):
			continue
		var c := Vector2(float((found["centre"] as Array)[0]), float((found["centre"] as Array)[1]))
		assert_true(c.distance_to(by_name[name]["centre"]) < 1.0 and float(found["radius"]) >= float(by_name[name]["radius"]), "%s's biome covers its island" % name)
		for other: Dictionary in islands:
			if not mine.has(str(other["name"])):
				assert_true(c.distance_to(other["centre"]) > float(found["radius"]) + float(found.get("feather", 0.0)) + float(other["reach"]) * 0.5, "%s's biome does not repaint %s" % [name, other["name"]])
		assert_true(c.length() - float(found["radius"]) - float(found.get("feather", 0.0)) > _hf.coast_reach(), "%s's biome does not reach the Vale" % name)
	assert_true(_hf.height_at(856.0, -584.0) < 6.0 and _hf.height_at(856.0 + 30.0, -584.0 - 30.0) > 24.0, "the Cinder has a crater: a floor, and a wall 20 m over it")
	assert_true(_hf.height_at(-846.0, 230.0) - _hf.height_at(-790.0, 230.0) > 25.0, "the Hoar has a crown of cliff over its shelf")
	var wet: int = 0
	for k: int in 40:
		var p: Vector2 = Vector2(480.0, 830.0) + Vector2.RIGHT.rotated(float(k) * 2.4) * (8.0 + float(k) * 2.4)
		if _hf.height_at(p.x, p.y) < -3.9:
			wet += 1
	assert_true(wet >= 20, "the Sallow lies mostly under its standing water (%d of 40 points)" % wet)


func test_the_catacomb_is_under_ground_reached_by_its_stair_and_walkable() -> void:
	var site: Dictionary = _site("sallow_catacomb")
	var chapel: Dictionary = _site("sallow_chapel")
	assert_true(not site.is_empty() and not chapel.is_empty(), "the Sallow has a chapel and a catacomb")
	if site.is_empty() or chapel.is_empty():
		return
	var layout: Dictionary = _layout(site)
	var xf: Transform3D = _xf(site)
	assert_true(xf.origin.distance_to(_xf(chapel).origin) < 0.05, "the catacomb hangs from the chapel's own origin (%s against %s)" % [str(xf.origin), str(_xf(chapel).origin)])
	var floor_y: float = float(layout["floor_y"])
	var rooms: Dictionary = layout["rooms"]
	var corridors: Dictionary = layout["corridors"]
	assert_true(rooms.size() >= 6, "six rooms or more (%d)" % rooms.size())
	assert_true(corridors.size() >= 5, "joined by corridors (%d)" % corridors.size())
	var hall: Array = rooms["deep_hall"]
	assert_true(float(hall[1]) - float(hall[0]) >= 20.0 and float(hall[3]) - float(hall[2]) >= 20.0 and float(hall[4]) >= 6.0, "the end chamber is boss-sized: 20 m square and 6 m high at the least")
	assert_true(xf.origin.y + floor_y > _hf.sea_level() + 1.5, "the floor is over the sea (%.2f)" % (xf.origin.y + floor_y))
	# Buried: the ground is over every ceiling, except where the stair comes down through the hole.
	var holes: Array[Rect2] = _hf.holes()
	var spaces: Dictionary = rooms.duplicate()
	for name: String in corridors:
		spaces[name] = (corridors[name] as Array) + [3.0]
	for name: String in spaces:
		var r: Array = spaces[name]
		var top: float = xf.origin.y + floor_y + float(r[4]) + 0.6
		var worst: float = INF
		var x: float = float(r[0])
		while x <= float(r[1]):
			var z: float = float(r[2])
			while z <= float(r[3]):
				var w: Vector3 = xf * Vector3(x, 0.0, z)
				if not Heightfield.point_in_holes(holes, w.x, w.z):
					worst = minf(worst, _hf.height_at(w.x, w.z) - top)
				z += 1.0
			x += 1.0
		assert_true(worst >= 0.3, "%s: at least 0.3 m of ground over its ceiling (%.2f)" % [name, worst])
	# The way down: one flight in the chapel, from its floor through the hole to the vestibule's door.
	var stair: Dictionary = {}
	for raw: Variant in _layout(chapel).get("pieces", []):
		if str((raw as Dictionary).get("kind", "")) == "stairs" and str((raw as Dictionary).get("name", "")) == "stair":
			stair = raw
	assert_false(stair.is_empty(), "the chapel has the stair")
	if not stair.is_empty():
		var q: Dictionary = stair["params"]
		var foot: Transform3D = StructureBuilder.placements_of(stair)[0]
		var steps: int = ceili(float(q["rise"]) / float(q["riser"]) - 0.001)
		var head: Vector3 = foot * Vector3(0.0, float(q["rise"]), -float(q["tread"]) * float(steps))
		assert_true(absf(foot.origin.y - floor_y) < 0.01, "its foot is on the catacomb's floor")
		var vest: Array = rooms["vestibule"]
		assert_true(absf(foot.origin.x - float(vest[1])) < 0.6 and foot.origin.z > float(vest[2]) and foot.origin.z < float(vest[3]), "at the vestibule's east door (x %.2f)" % foot.origin.x)
		assert_true(_floored(_layout(chapel), head + (foot.basis * Vector3(0.0, 0.0, -0.6)), 0.1), "its head is level with the chapel floor (%s)" % str(head.snapped(Vector3.ONE * 0.01)))
		var world_head: Vector3 = _xf(chapel) * (head + foot.basis * Vector3(0.0, 0.0, 1.0))
		assert_true(Heightfield.point_in_holes(holes, world_head.x, world_head.z), "and the terrain is cut open over its top steps")
		# Where the flight passes under the ground's level it is inside the hole, or already under the lid.
		for i: int in steps:
			var tread: Vector3 = foot * Vector3(0.0, float(q["riser"]) * float(i + 1), -float(q["tread"]) * (float(i) + 0.5))
			var w: Vector3 = _xf(chapel) * tread
			var ground: float = _hf.height_at(w.x, w.z)
			assert_true(Heightfield.point_in_holes(holes, w.x, w.z) or ground - w.y >= 2.6, "tread %d: open sky or 2.6 m of headroom under the ground (%.2f)" % [i, ground - w.y])
	var cut: bool = false
	for hole: Rect2 in SiteRegistry.snapped_holes("vale"):
		if hole.has_point(Vector2(xf.origin.x - 8.0, xf.origin.z)):
			cut = true
	assert_true(cut, "the streamed terrain cuts that hole")
	# The walk: every half-step is on a floor, with no wall, pier or tomb through the body.
	var walk: Array = layout["walk"]
	var seen: Dictionary = {}
	var faults: Array[String] = []
	for i: int in walk.size() - 1:
		var a := Vector2(float(walk[i][0]), float(walk[i][1]))
		var b := Vector2(float(walk[i + 1][0]), float(walk[i + 1][1]))
		var n: int = maxi(1, ceili(a.distance_to(b) / 0.25))
		for k: int in n + 1:
			var at: Vector2 = a.lerp(b, float(k) / float(n))
			var p := Vector3(at.x, floor_y, at.y)
			for name: String in rooms:
				var r: Array = rooms[name]
				if at.x > float(r[0]) and at.x < float(r[1]) and at.y > float(r[2]) and at.y < float(r[3]):
					seen[name] = true
			if not _floored(layout, p, 0.02) and faults.size() < 4:
				faults.append("no floor at %s" % str(at))
			var hit: String = _struck(layout, p)
			if hit != "" and faults.size() < 4:
				faults.append("%s at %s" % [hit, str(at)])
	assert_eq(faults, [] as Array[String], "the way through is walkable")
	assert_eq(seen.size(), rooms.size(), "and passes through every room (%s)" % str(seen.keys()))
	assert_ne(_struck(layout, Vector3(-31.5, floor_y, 3.0)), "", "negative control: the vestibule's west wall beside its door stops a body")
	assert_false(_floored(layout, Vector3(-37.0, floor_y, 12.0), 0.02), "negative control: between the rooms there is no floor")
	# The shortcut: a barred door from the vestibule to the last room before the hall, lifted from inside.
	var door: Dictionary = {}
	var lever: Dictionary = {}
	for raw: Variant in site.get("props", []):
		var prop: Dictionary = raw
		if str(prop["scene"]).ends_with("door.tscn"):
			door = prop
		if str(prop["scene"]).ends_with("lever.tscn"):
			lever = prop
	assert_true(not door.is_empty() and not lever.is_empty(), "a door and a lever")
	if door.is_empty() or lever.is_empty():
		return
	var flag: String = str((door["set"] as Dictionary)["locked_flag"])
	assert_true(flag != "" and str((lever["set"] as Dictionary)["sets_flag"]) == flag, "the lever lifts the door's bar (%s)" % flag)
	var short: Array = corridors["c_short"]
	var emb: Array = rooms["embalmers"]
	var da: Array = door["at"]
	var la: Array = lever["at"]
	assert_true(float(da[0]) > float(short[0]) and float(da[0]) < float(short[1]) and absf(float(da[2]) - float(short[2])) < 0.3, "the door closes the shortcut's vestibule end")
	assert_true(float(la[0]) > float(emb[0]) and float(la[0]) < float(emb[1]) and float(la[2]) > float(emb[2]) and float(la[2]) < float(emb[3]), "the lever is in the embalmers' room, the far side")
	var reached_far_side: bool = false
	for raw: Variant in walk:
		var at := Vector2(float(raw[0]), float(raw[1]))
		if at.x > float(emb[0]) and at.x < float(emb[1]) and at.y > float(emb[2]) and at.y < float(emb[3]):
			reached_far_side = true
			break
		assert_false(at.x > float(short[0]) and at.x < float(short[1]) and at.y > float(short[2]) + 0.5 and at.y < float(short[3]), "the long way round reaches the lever without the shortcut")
	assert_true(reached_far_side, "the walk reaches the embalmers' room")


func test_each_new_island_has_a_berth_a_hull_floats_at_and_a_wader_can_leave() -> void:
	var water := Water.new()
	water.build_area(AREA)
	var depth: Callable = func(x: float, z: float) -> float:
		var s: float = water.surface_level_at(x, z)
		return -INF if s == -INF else s - _hf.height_at(x, z)
	var m: MooringsScript = MooringsScript.new()
	m.auto_bind = false
	m.surface_at = water.surface_level_at
	m.island_key = "island_moorings"
	m.more_keys = PackedStringArray(["farrow_moorings", "gates_moorings"])
	m.prepare()
	assert_true(FileAccess.get_file_as_string("res://scenes/levels/vale.tscn").contains("more_keys = PackedStringArray(\"farrow_moorings\", \"gates_moorings\")"), "the level's Moorings node reads gates_moorings")
	var tuning: Dictionary = Boat.load_tuning()
	var hull := Vector3(float(tuning["hull"][0]), float(tuning["hull"][1]), float(tuning["hull"][2]))
	var islands: Dictionary = {}
	for island: Dictionary in _hf.islands():
		islands[str(island["name"])] = island
	for name: String in NEW_ISLANDS:
		var row: Dictionary = {}
		for b: Dictionary in m.berths():
			if str(b["id"]) == name + "_landing":
				row = b
		assert_false(row.is_empty(), "%s_landing is a berth" % name)
		if row.is_empty():
			continue
		var at: Vector2 = row["at"]
		var yaw: float = float(row["yaw"])
		var dir := Vector2(-sin(yaw), -cos(yaw))
		var side := Vector2(-dir.y, dir.x)
		var keel: float = minf(depth.call(at.x, at.y), depth.call(at.x + dir.x * (hull.z * 0.5 + float(tuning["probe_ahead"])), at.y + dir.y * (hull.z * 0.5 + float(tuning["probe_ahead"]))))
		var corner: float = INF
		for sx: float in [-0.5, 0.5]:
			for sz: float in [-0.5, 0.5]:
				var c: Vector2 = at + side * hull.x * sx + dir * hull.z * sz
				corner = minf(corner, depth.call(c.x, c.y))
		assert_true(keel >= float(tuning["min_depth"]) + 0.1, "%s: min_depth under the keel and the bow probe with 0.1 m to spare (%.2f)" % [name, keel])
		assert_true(corner > float(tuning["draft"]) + 0.3, "%s: no corner of the hull on the bed (shallowest %.2f m)" % [name, corner])
		assert_true(depth.call(at.x, at.y) <= Water.SWIM_DEPTH - 0.1, "%s: wading water at the berth (%.2f m)" % [name, depth.call(at.x, at.y)])
		var abeam := Vector2(cos(yaw), -sin(yaw))
		var shore: float = INF
		for sgn: float in [-1.0, 1.0]:
			var d: float = 0.0
			while d <= 12.0:
				var p: Vector2 = at + abeam * sgn * d
				if depth.call(p.x, p.y) > Water.SWIM_DEPTH:
					break
				if depth.call(p.x, p.y) < Water.WADE_DEPTH:
					shore = minf(shore, d)
					break
				d += 0.25
		assert_true(shore <= 3.0, "%s: walkable ground abeam (%.2f m)" % [name, shore])
		var down := -Vector2(_hf.height_at(at.x + 0.5, at.y) - _hf.height_at(at.x - 0.5, at.y), _hf.height_at(at.x, at.y + 0.5) - _hf.height_at(at.x, at.y - 0.5)).normalized()
		assert_true(dir.dot(down) > 0.0, "%s: the bow points off the bank" % name)
		if islands.has(name):
			var island: Dictionary = islands[name]
			var centre: Vector2 = island["centre"]
			assert_true(at.distance_to(centre) < float(island["reach"]), "%s: the berth is on its own island's shore" % name)
			# From the water's edge to the island's top the bank is a walk, not a climb.
			var gate: Dictionary = Waygates.row_of(name)
			var top: Vector2 = at + (centre - at).normalized() * (at.distance_to(centre) - float(island["radius"]) + 4.0)
			var steepest: float = 0.0
			var n: int = ceili(at.distance_to(top) / 0.5)
			for i: int in n + 1:
				var p: Vector2 = at.lerp(top, float(i) / float(n))
				steepest = maxf(steepest, _hf.slope_at(p.x, p.y))
			assert_true(steepest <= 40.0, "%s: the bank above the berth can be walked up (steepest %.1f deg)" % [name, steepest])
			assert_false(gate.is_empty(), "%s: and the island has a gate as well as a berth" % name)
	m.free()
	water.free()


func test_the_mire_leaves_the_hill_and_the_rooms_under_it_dry() -> void:
	var water := Water.new()
	water.build_area(AREA)
	var site: Dictionary = _site("sallow_catacomb")
	var layout: Dictionary = _layout(site)
	var xf: Transform3D = _xf(site)
	var rooms: Dictionary = layout["rooms"]
	var mire: float = water.surface_level_at(440.0, 860.0)
	assert_true(absf(mire + 3.9) < 0.001, "negative control: out in the marsh the mire stands at -3.9 (%.2f)" % mire)
	# Every room whose ceiling is over the mire's level, and the stair's open shaft, must have no sheet in it.
	var spaces: Dictionary = {"stair": [-22.0, -4.0, -2.0, 2.0, 99.0]}
	for name: String in rooms:
		if xf.origin.y + float(layout["floor_y"]) + float((rooms[name] as Array)[4]) > mire:
			spaces[name] = rooms[name]
	assert_true(spaces.has("deep_hall"), "the deep hall is the room tall enough to matter")
	for name: String in spaces:
		var r: Array = spaces[name]
		var wet: int = 0
		var x: float = float(r[0])
		while x <= float(r[1]):
			var z: float = float(r[2])
			while z <= float(r[3]):
				var w: Vector3 = xf * Vector3(x, 0.0, z)
				if water.surface_level_at(w.x, w.z) != -INF and water.surface_level_at(w.x, w.z) > _hf.sea_level() + 0.01:
					wet += 1
				z += 1.0
			x += 1.0
		assert_eq(wet, 0, "%s: no mire surface anywhere over it" % name)
	# And where the sheet is left out, the ground stands over it, so its inner edge is never seen.
	var entry: Dictionary = {}
	for raw: Variant in (JSON.parse_string(FileAccess.get_file_as_string(AREA)) as Dictionary)["waters"]:
		if str((raw as Dictionary).get("name", "")) == "sallow_mire":
			entry = raw
	var dry: PackedVector3Array = Water.dry_of(entry)
	assert_true(dry.size() >= 1, "the mire names its dry circles")
	for hole: Vector3 in dry:
		for k: int in 24:
			var p: Vector2 = Vector2(hole.x, hole.y) + Vector2.RIGHT.rotated(float(k) * TAU / 24.0) * (hole.z + 7.0)
			var inside_other: bool = false
			for other: Vector3 in dry:
				inside_other = inside_other or Vector2(p.x - other.x, p.y - other.y).length() <= other.z
			assert_true(inside_other or _hf.height_at(p.x, p.y) > mire + 0.3, "7 m outside a dry circle the ground is still over the water (%.2f at %s)" % [_hf.height_at(p.x, p.y), str(p)])
	var plain: ArrayMesh = Water.disc_with_dry(Vector2.ZERO, 10.0, 0.0, PackedVector3Array())
	var holed: ArrayMesh = Water.disc_with_dry(Vector2.ZERO, 10.0, 0.0, PackedVector3Array([Vector3(4.0, 0.0, 3.0)]))
	assert_true((holed.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() < (plain.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), "a dry circle takes quads out of the sheet")
	water.free()
