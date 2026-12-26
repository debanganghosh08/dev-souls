extends "res://tests/test_case.gd"
## W23 beasts: posts stream with a memory, a herd takes fright and calms with one, flight leads away from the threat
## and along the edge of the herd's ground, and every row of data/spawns/vale_beasts.json stands dry on a known kind.

const Beasts := preload("res://scripts/systems/beasts.gd")
const Herd := preload("res://scripts/systems/beast_herd.gd")
const Body := preload("res://scripts/systems/beast_body.gd")
const SPAWNS := "res://data/spawns/vale_beasts.json"

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _near(got: float, want: float, slack: float, msg: String) -> void:
	assert_true(absf(got - want) <= slack, "%s (expected %.3f, got %.3f)" % [msg, want, got])


func _kinds() -> Dictionary:
	return EnemyTable.read(Beasts.KINDS).get("kinds", {})


func _herd(kind: String, open: Array = []) -> Herd:
	return Herd.from_dict({"id": "t", "kind": kind, "x": 10.0, "z": 20.0, "n": 4, "spread": 5.0, "open": open}, _kinds()) as Herd


func _body(herd: Herd, at: Vector2) -> Body:
	var body := Body.new()
	body.kind = herd.kind
	body.position = Vector3(at.x, 0.0, at.y)
	_nodes.append(body)
	herd.add(body)
	return body


func test_a_post_is_built_near_and_kept_a_little_longer() -> void:
	assert_true(Herd.wanted(false, 80.0, Beasts.NEAR, Beasts.FAR), "built inside the near ring")
	assert_false(Herd.wanted(false, 100.0, Beasts.NEAR, Beasts.FAR), "not built between the rings")
	assert_true(Herd.wanted(true, 100.0, Beasts.NEAR, Beasts.FAR), "kept between the rings")
	assert_false(Herd.wanted(true, 111.0, Beasts.NEAR, Beasts.FAR), "let go beyond the far ring")
	assert_true(Beasts.FAR - Beasts.NEAR >= 15.0, "the rings are far enough apart not to flicker")
	assert_true(Beasts.MAX_FOES <= 6 and Beasts.MAX_BODIES <= 32, "the caps are hard and small")


func test_fear_has_a_memory() -> void:
	assert_false(Herd.afraid(false, 12.0, 8.0, 17.0), "calm at twelve metres")
	assert_true(Herd.afraid(false, 7.0, 8.0, 17.0), "afraid at seven")
	assert_true(Herd.afraid(true, 12.0, 8.0, 17.0), "still afraid at twelve once it ran")
	assert_false(Herd.afraid(true, 18.0, 8.0, 17.0), "calm again beyond seventeen")


func test_flight_leads_away_and_keeps_the_herd_apart() -> void:
	var way: Vector2 = Herd.flight(Vector2.ZERO, Vector2(0.0, 5.0), Vector2.ZERO, Vector2(1000.0, 0.0), 1.5, INF)
	assert_true(way.dot(Vector2(0.0, 1.0)) > 0.99, "straight away from the threat")
	way = Herd.flight(Vector2.ZERO, Vector2(0.0, 5.0), Vector2.ZERO, Vector2(0.5, 0.0), 1.5, INF)
	assert_true(way.x > 0.2 and way.y > 0.5, "and a step aside from a neighbour that crowds it")
	way = Herd.flight(Vector2.ZERO, Vector2(0.0, 5.0), Vector2(-20.0, 0.0), Vector2(1000.0, 0.0), 1.5, INF)
	assert_true(way.x < -0.1 and way.y > 0.5, "leaning toward a herd it has lost")
	_near(way.length(), 1.0, 0.001, "a direction, not a speed")


func test_flight_turns_along_the_edge_of_its_ground() -> void:
	# the beast stands 19 m east of its post on ground that ends at 20 m, the threat is west of it
	var way: Vector2 = Herd.flight(Vector2(19.0, 0.0), Vector2(6.0, 1.0), Vector2.ZERO, Vector2(1000.0, 0.0), 1.5, 20.0)
	assert_true(way.x < 0.05, "it does not run on over the edge (x %.2f)" % way.x)
	assert_true(absf(way.y) > 0.5, "it runs along it")
	way = Herd.flight(Vector2(5.0, 0.0), Vector2(6.0, 1.0), Vector2.ZERO, Vector2(1000.0, 0.0), 1.5, 20.0)
	assert_true(way.x > 0.9, "in the middle of its ground it simply runs")


func test_reach_reads_the_sixteen_directions() -> void:
	var open := PackedFloat32Array()
	for k: int in 16:
		open.append(10.0 + float(k))
	_near(Herd.reach(open, Vector2(3.0, 0.0)), 10.0, 0.01, "+x is the first")
	_near(Herd.reach(open, Vector2(0.0, 3.0)), 14.0, 0.01, "+z is a quarter turn on")
	_near(Herd.reach(open, Vector2.from_angle(TAU / 32.0)), 10.5, 0.01, "between two it is between them")
	assert_eq(Herd.reach(PackedFloat32Array(), Vector2(1.0, 0.0)), INF, "nothing measured: no edge")


func test_stride_keeps_step_with_the_ground() -> void:
	_near(Herd.stride_rate(3.1, 1.55, 2.2), 2.0, 0.001, "twice the clip's ground at twice its pace")
	_near(Herd.stride_rate(9.0, 1.55, 2.2), 2.2, 0.001, "but never faster than the cap")


func test_a_herd_runs_when_the_player_is_near_and_grazes_again() -> void:
	var herd: Herd = _herd("sheep")
	assert_not_null(herd, "sheep are a kind")
	var a: Body = _body(herd, Vector2(10.0, 20.0))
	var b: Body = _body(herd, Vector2(13.0, 20.0))
	herd.think(0.2, Vector2(200.0, 0.0), PackedVector2Array())
	assert_false(herd.alarmed, "nobody near: no fear")
	herd.think(0.2, Vector2(10.0, 15.0), PackedVector2Array())
	assert_true(herd.alarmed, "the player five metres off frightens them")
	for i: int in 6:
		herd.think(0.2, Vector2(10.0, 15.0), PackedVector2Array())
	assert_eq(a.state, Body.FLEE, "the near one runs")
	assert_eq(b.state, Body.FLEE, "and the one that saw nothing runs with it")
	assert_true(a.heading.y > 0.5, "away from the player")
	assert_true(a.speed > 2.0, "at a run")
	for i: int in 12:
		herd.think(0.2, Vector2(200.0, 0.0), PackedVector2Array())
	assert_false(herd.alarmed, "the player gone, they calm")
	assert_ne(a.state, Body.FLEE, "and stand again")


func test_a_galloping_horse_frightens_from_further_off() -> void:
	var herd: Herd = _herd("sheep")
	_body(herd, Vector2(10.0, 20.0))
	herd.think(0.2, Vector2(200.0, 0.0), PackedVector2Array([Vector2(10.0, 8.0)]))
	assert_true(herd.alarmed, "hooves twelve metres off are heard")


func test_a_dog_does_not_run() -> void:
	var herd: Herd = _herd("dog")
	var dog: Body = _body(herd, Vector2(10.0, 20.0))
	for i: int in 4:
		herd.think(0.2, Vector2(10.0, 18.0), PackedVector2Array())
	assert_false(herd.alarmed, "a yard dog stands its ground")
	assert_ne(dog.state, Body.FLEE, "and watches")


func test_ravens_take_wing() -> void:
	var herd: Herd = _herd("raven")
	var bird: Body = _body(herd, Vector2(10.0, 20.0))
	for i: int in 6:
		herd.think(0.2, Vector2(10.0, 15.0), PackedVector2Array())
	assert_eq(bird.state, Body.FLY, "it flies")
	assert_true(bird.climb > 0.0, "upward")


func test_a_bare_node_does_nothing_and_says_nothing() -> void:
	var beasts := Node3D.new()
	beasts.set_script(Beasts)
	_nodes.append(beasts)
	var holder := Node3D.new()
	_nodes.append(holder)
	holder.add_child(beasts)
	beasts._ready()
	assert_eq((beasts.herds() as Array).size(), 0, "no Terrain beside it: no posts are read")
	assert_eq(int(beasts.stats()["bodies"]), 0, "and nothing is made")


func test_every_post_is_dry_known_and_out_of_harms_way() -> void:
	var data: Dictionary = EnemyTable.read(SPAWNS)
	var kinds: Dictionary = _kinds()
	var hf: Heightfield = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	var spawn: Vector3 = hf.spawn_point()
	var herds: Array = data.get("herds", [])
	var foes: Array = data.get("foes", [])
	assert_true(herds.size() >= 30, "the Vale has its herds (%d)" % herds.size())
	var seen: Dictionary = {}
	for row: Dictionary in herds:
		var id: String = str(row["id"])
		assert_false(seen.has(id), "%s is named once" % id)
		seen[id] = true
		assert_true(kinds.has(str(row["kind"])), "%s is of a known kind" % id)
		var x: float = float(row["x"])
		var z: float = float(row["z"])
		assert_false(hf.is_underwater(x, z) or hf.in_river(x, z, 1.0), "%s stands dry" % id)
		assert_true(hf.slope_at(x, z) <= 38.0, "%s stands on ground it can stand on" % id)
		assert_eq((row["open"] as Array).size(), Herd.SECTORS, "%s knows its ground" % id)
		assert_true(int(row["n"]) >= 1 and int(row["n"]) <= 8, "%s is a herd, not a host" % id)
	assert_true(foes.size() >= 4 and foes.size() <= 12, "a few beasts fight (%d)" % foes.size())
	for row: Dictionary in foes:
		var id: String = str(row["id"])
		assert_true(EnemyTable.has_kind(str(row["kind"])), "%s is a row of enemies.json" % id)
		var x: float = float(row["x"])
		var z: float = float(row["z"])
		assert_false(hf.is_underwater(x, z) or hf.in_river(x, z, 1.0), "%s stands dry" % id)
		assert_true(Vector2(x - spawn.x, z - spawn.z).length() >= 150.0, "%s is far from where a journey begins" % id)
	assert_eq(Beasts.read_herds(data, kinds).size(), herds.size(), "the director reads every herd")
	assert_eq(Beasts.read_foes(data).size(), foes.size(), "and every foe")


func test_every_kind_has_what_a_body_needs() -> void:
	var kinds: Dictionary = _kinds()
	for id: String in kinds:
		var kind: Dictionary = kinds[id]
		assert_true(float(kind.get("run", 0.0)) < 8.0, "%s can be caught up with on a horse" % id)
		assert_true(float(kind.get("calm", 0.0)) >= float(kind.get("fear", 0.0)), "%s calms further off than it takes fright" % id)
		assert_eq((kind.get("stride", []) as Array).size(), 2, "%s has a walking and a running stride" % id)
		var look: Dictionary = kind.get("look", (kind.get("looks", [{}]) as Array)[0])
		if not ResourceLoader.exists(CastLook.MODELS + str(look.get("model", ""))):
			continue
		var body := Body.new()
		_nodes.append(body)
		assert_true(body.setup(id, kind), "%s has a body" % id)
		for role: String in ["rest", "walk", "run", "death"]:
			assert_true(body.has_clip(role), "%s has a clip to %s" % [id, role])
		if bool(kind.get("flies", false)):
			assert_true(body.has_clip("fly"), "%s has a clip to fly" % id)


func test_the_beasts_that_fight_have_every_blow_they_are_given() -> void:
	for id: String in ["bear", "boar"]:
		assert_true(EnemyTable.has_kind(id), "%s is a row of enemies.json" % id)
		var row: Dictionary = EnemyTable.kind(id)
		assert_false(row.has("boss"), "%s is a beast of the wild, not a boss" % id)
		var moves: Array[EnemyMove] = EnemyTable.moves(id)
		assert_true(moves.size() >= 2, "%s has more than one thing to do" % id)
		for move: EnemyMove in moves:
			assert_true(move.windup >= 0.55, "%s %s can be seen coming (%.2f s)" % [id, move.id, move.windup])
			assert_true(move.hold >= 0.0 and move.hold < move.hit and move.hit <= 1.0, "%s %s holds before it hits" % [id, move.id])
			assert_true(move.damage <= 40.0, "%s %s does not kill in one blow" % [id, move.id])
		var look: Dictionary = row.get("look", {})
		if not ResourceLoader.exists(CastLook.MODELS + str(look.get("model", ""))):
			continue
		var model: Node3D = CastLook.build(look, id, EnemyTable.gear())
		assert_not_null(model, "%s has a body" % id)
		if model == null:
			continue
		_nodes.append(model)
		var anim: CastAnim = CastAnim.of(model, str(look.get("model", "")))
		for move: EnemyMove in moves:
			assert_true(anim.has_clip(move.clip), "%s %s has its clip %s" % [id, move.id, move.clip])
			assert_true(anim.length_of(move.clip) >= 0.4, "%s %s is long enough to read" % [id, move.id])
		for clip: String in (row.get("clips", {}) as Dictionary).values():
			assert_true(anim.resolve(clip) != &"", "%s can %s" % [id, clip])
