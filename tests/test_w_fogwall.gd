extends "res://tests/test_case.gd"
## W-WEATHER, boss fog. The rule is a pure function and is asked as one; the walls are then driven through
## the real signals of a real boss body, a Game and a Flags, none of them in a tree. The last test throws two
## thousand random events at it and holds it to the one promise that matters: fog stands only round a fight
## that is happening, with the player in it.

const SPAWNS := "res://data/spawns/vale.json"
const WALLS := "res://data/spawns/vale_fogwalls.json"
const AREA := "res://data/areas/vale.json"
const GAME_SCRIPT := "res://scripts/autoloads/game.gd"
const FLAGS_SCRIPT := "res://scripts/autoloads/flags.gd"

var _nodes: Array[Node] = []
var _game: Node
var _flags: Node
var _player: Node3D
var _boss: Enemy
var _fog: FogWalls
var _closure: FogWalls.Closure


## Stands in for the Terrain node: the real ground of the area, asked the way FogWalls asks it.
class Ground:
	extends Node
	var field: Heightfield
	func height_at(x: float, z: float) -> float:
		return field.height_at(x, z)


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _posts() -> Array[CastDirector.Post]:
	return CastDirector.read_posts(EnemyTable.read(SPAWNS), EnemyTable.read(CastDirector.PEOPLE).get("people", {}))


func _closures() -> Array[FogWalls.Closure]:
	return FogWalls.read_closures(EnemyTable.read(WALLS), _posts())


## A FogWalls with the Keel's closure, its boss's body, a player, a Game and a Flags, wired as in the level.
func _stage() -> void:
	teardown()
	_game = (load(GAME_SCRIPT) as GDScript).new()
	_game.state = _game.State.PLAYING
	_flags = (load(FLAGS_SCRIPT) as GDScript).new()
	_player = Node3D.new()
	_boss = Enemy.new()
	_boss.setup("boss_keel", 7)
	_boss.forget_loot()
	_fog = FogWalls.new()
	_nodes.assign([_game, _flags, _player, _boss, _fog])
	_fog._game = _game
	_fog._flags = _flags
	_fog._player = _player
	_fog._closures = _closures()
	_fog.listen()
	_closure = _fog.closures()[0]
	_fog.watch(_closure, _boss)
	_player.position = _closure.centre + Vector3(3.0, 0.0, 2.0)


func _nearest_and_farthest(closure: FogWalls.Closure) -> Vector2:
	var near: float = INF
	var far: float = 0.0
	for run: PackedVector3Array in closure.runs:
		var closed: bool = run.size() > 2
		for i: int in (run.size() if closed else run.size() - 1):
			var a := Vector2(run[i].x, run[i].z)
			var b := Vector2(run[(i + 1) % run.size()].x, run[(i + 1) % run.size()].z)
			var centre := Vector2(closure.centre.x, closure.centre.z)
			near = minf(near, Geometry2D.get_closest_point_to_segment(centre, a, b).distance_to(centre))
			far = maxf(far, maxf(a.distance_to(centre), b.distance_to(centre)))
	return Vector2(near, far)


# --- data

func test_every_boss_has_its_fog_and_every_wall_its_place() -> void:
	var closures: Array[FogWalls.Closure] = _closures()
	var bosses: Array[String] = []
	for post: CastDirector.Post in _posts():
		if post.boss != &"":
			bosses.append(post.id)
	assert_eq(bosses.size(), 3, "three bosses stand in the Vale")
	assert_eq(closures.size(), bosses.size(), "and each has its fog")
	for closure: FogWalls.Closure in closures:
		assert_true(closure.id in bosses, "%s is a boss's post" % closure.id)
		assert_true(str(closure.flag).begins_with("boss_") and str(closure.flag).ends_with("_down"), "%s knows its boss's flag" % closure.id)
		assert_true(not closure.runs.is_empty() and closure.runs.size() == closure.heights.size(), "%s has fog to raise" % closure.id)
		var reach: Vector2 = _nearest_and_farthest(closure)
		assert_true(reach.x >= closure.arena + FogWalls.CLEAR,
				"%s: the fog is a body's width outside the ring the boss wakes in, so it never rises on the player (%.2f m against %.2f)" % [closure.id, reach.x, closure.arena + FogWalls.CLEAR])
		assert_true(reach.y <= closure.arena * FogWalls.LET_GO,
				"%s: and no further out than where the boss lets go (%.2f m against %.2f)" % [closure.id, reach.y, closure.arena * FogWalls.LET_GO])
		for height: float in closure.heights:
			assert_true(height >= 2.8, "%s: taller than a jump" % closure.id)
		assert_true(FogWalls.depth_inside(closure, closure.centre) >= closure.arena, "%s: the boss's own post is well inside" % closure.id)


func test_nobody_arrives_inside_the_fog() -> void:
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(AREA)))
	var arrivals: Dictionary = {"the spawn": hf.spawn_point()}
	for row: Dictionary in Waygates.rows():
		arrivals["gate " + str(row["id"])] = Waygates.arrival(row, hf).origin
	assert_true(arrivals.size() >= 4, "the spawn and the waygates are known (%d places)" % arrivals.size())
	for closure: FogWalls.Closure in _closures():
		for place: String in arrivals:
			var at: Vector3 = arrivals[place]
			var away: float = Vector2(at.x - closure.centre.x, at.z - closure.centre.z).length()
			assert_true(away > closure.arena * FogWalls.LET_GO + 5.0, "%s is %.0f m from %s: a death, a load or a gate never lands in its fog" % [place, away, closure.id])


# --- the rule

func test_the_rule() -> void:
	assert_true(FogWalls.should_shut(true, false, false, 5.0, 0.0, false), "boss awake, player alive and inside: shut")
	assert_false(FogWalls.should_shut(false, false, false, 5.0, 0.0, true), "the boss let go: open")
	assert_false(FogWalls.should_shut(true, true, false, 5.0, 0.0, true), "its flag is set: open, always")
	assert_false(FogWalls.should_shut(true, false, true, 5.0, 0.0, true), "the player is dead: open")
	assert_false(FogWalls.should_shut(true, false, false, -3.0, 0.0, true), "the player is outside: open, never locked out")
	assert_false(FogWalls.should_shut(true, false, false, 0.5, 0.0, false), "it does not rise on top of somebody standing in it")
	assert_true(FogWalls.should_shut(true, false, false, 0.5, 0.0, true), "but leaning on it from inside does not open it")
	assert_false(FogWalls.should_shut(true, false, false, 5.0, 20.0, true), "a floor above or below is not inside")


func test_inside_is_measured_from_the_fog() -> void:
	for closure: FogWalls.Closure in _closures():
		var a: Vector3 = closure.runs[0][0]
		var b: Vector3 = closure.runs[0][1]
		var mid: Vector3 = (a + b) * 0.5
		var normal := Vector3(b.z - a.z, 0.0, -(b.x - a.x)).normalized()
		if normal.dot(mid - closure.centre) < 0.0:
			normal = -normal
		var beyond: Vector3 = mid + normal * 2.0
		assert_true(FogWalls.depth_inside(closure, beyond) < -1.0, "%s: two metres past the fog is outside (%.2f)" % [closure.id, FogWalls.depth_inside(closure, beyond)])
		assert_true(FogWalls.depth_inside(closure, closure.centre + Vector3(closure.arena, 0.0, 0.0) * 0.5) > FogWalls.INSIDE, "%s: half way to the ring is inside" % closure.id)
		# A wall with ends has an inside that goes on for ever along it: far from the post is still not the fight.
		for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			assert_true(FogWalls.depth_inside(closure, closure.centre + way * 60.0) < 0.0, "%s: sixty metres from the post is outside" % closure.id)


# --- the walls, through the real signals

func test_the_fog_rises_when_the_boss_wakes_and_goes_when_it_dies() -> void:
	_stage()
	assert_false(_closure.shut, "open while the boss sleeps")
	assert_true(_closure.walls.is_empty(), "and not even built")
	_boss._engage(true)
	assert_true(_closure.shut, "it wakes with the player inside: shut")
	assert_eq(_closure.walls.size(), 1, "the Keel's is one ring")
	var wall: FogWall = _closure.walls[0]
	assert_true(wall.shapes().size() >= 20, "of many stretches (%d)" % wall.shapes().size())
	var solid: bool = true
	var joined: bool = true
	var body: StaticBody3D = wall.shapes()[0].get_parent() as StaticBody3D
	for i: int in wall.shapes().size():
		var shape: CollisionShape3D = wall.shapes()[i]
		var next: CollisionShape3D = wall.shapes()[(i + 1) % wall.shapes().size()]
		solid = solid and not shape.disabled
		joined = joined and shape.position.distance_to(next.position) < (shape.shape as BoxShape3D).size.x
	assert_true(solid, "every stretch is solid at once")
	assert_true(joined, "and each overlaps the next: no gap to slip through")
	assert_true(body.collision_layer & 1 == 1 and Enemy.MASK & body.collision_layer != 0, "on the world layer, which the player (mask 1) and every enemy (mask %d) walk into" % Enemy.MASK)
	assert_true(wall.presence < 0.05, "the fog itself gathers, it does not pop")
	for i: int in 90:
		wall.settle(1.0 / 60.0)
	assert_eq(wall.presence, 1.0, "and has gathered in a second or so")
	_boss.take_damage(99999.0, null)
	assert_true(_boss.is_dead(), "the boss falls")
	assert_false(_closure.shut, "and the fog lets go")
	var open: bool = true
	for shape: CollisionShape3D in wall.shapes():
		open = open and shape.disabled
	assert_true(open, "nothing solid is left the moment it dies")
	for i: int in 150:
		wall.settle(1.0 / 60.0)
	assert_true(wall.presence == 0.0 and not wall.visible, "the fog thins away after")


## The Keel's post names no height: it stands on a crown forty metres up, and so does the player who fights
## there. The fog has to measure "on the same level" from that ground, not from a zero the file never wrote.
func test_the_fog_rises_on_the_real_ground_of_the_keel() -> void:
	_stage()
	var ground := Ground.new()
	ground.field = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string(AREA)))
	_nodes.append(ground)
	_fog._terrain = ground
	var floor_y: float = ground.height_at(_closure.centre.x, _closure.centre.z)
	assert_true(floor_y > 20.0, "the Keel's crown is high ground (%.1f m)" % floor_y)
	_player.position = Vector3(_closure.centre.x + 3.0, ground.height_at(_closure.centre.x + 3.0, _closure.centre.z + 2.0) + 0.1, _closure.centre.z + 2.0)
	_boss._engage(true)
	assert_true(_closure.shut, "it shuts round a player standing on the crown")
	assert_true(absf(_closure.centre.y - floor_y) < 0.01, "the closure's level is the ground's")
	var foot: float = _closure.walls[0].shapes()[0].position.y - (_closure.walls[0].shapes()[0].shape as BoxShape3D).size.y * 0.5
	assert_true(foot < _player.position.y and foot > _player.position.y - 6.0, "and the wall stands on that ground (foot %.1f, player %.1f)" % [foot, _player.position.y])
	_player.position.y -= 30.0
	_fog.judge_all()
	assert_false(_closure.shut, "a player far under the crown is not in the fight")


func test_death_respawn_and_a_gate_all_open_it() -> void:
	_stage()
	_boss._engage(true)
	assert_true(_closure.shut, "shut for the fight")
	_game.kill_player()
	assert_false(_closure.shut, "the player dies: open at once")
	_game.respawn()
	_boss.make_whole()
	_fog.judge_all()
	assert_false(_closure.shut, "and stays open after the respawn: nobody is shut out of the arena they died in")
	_player.position = _closure.centre + Vector3(2.0, 0.0, 0.0)
	_boss._engage(true)
	assert_true(_closure.shut, "walking back in wakes it and shuts it again")
	_player.position = Vector3(40.0, 0.0, 90.0)
	_fog.judge_all()
	assert_false(_closure.shut, "a gate carries the player off: open on the next look, though the boss has not let go yet")
	assert_true(_boss.is_engaged(), "(it has not)")
	_player.position = _closure.centre + Vector3(_closure.ring + 3.0, 0.0, 0.0)
	_fog.judge_all()
	assert_false(_closure.shut, "standing outside an awake boss's ring never shuts it: no lock-out")


func test_a_beaten_boss_never_has_fog_again() -> void:
	_stage()
	_flags.set_flag(_closure.flag)
	_boss._engage(true)
	assert_false(_closure.shut, "its flag is set: the fog never rises")
	assert_true(_closure.walls.is_empty(), "nor is it ever built")
	_stage()
	_boss._engage(true)
	assert_true(_closure.shut, "a fight")
	_flags.set_flag(_closure.flag)
	assert_false(_closure.shut, "the flag alone opens it")


func test_a_load_begins_with_no_fog() -> void:
	_stage()
	_boss._engage(true)
	assert_true(_closure.shut, "shut in the old level")
	var again := FogWalls.new()
	_nodes.append(again)
	again._closures = _closures()
	again._player = _player
	again.judge_all()
	for closure: FogWalls.Closure in again.closures():
		assert_false(closure.shut, "%s: a newly loaded level has no fog up, wherever the save put the player" % closure.id)
		assert_true(closure.walls.is_empty(), "%s: and none built" % closure.id)


func test_whatever_happens_fog_only_stands_round_a_fight_with_the_player_in_it() -> void:
	_stage()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var broken: Array[String] = []
	var shut_seen: int = 0
	var open_seen: int = 0
	for i: int in 2000:
		var what: int = rng.randi_range(0, 11)
		if what <= 2:
			_boss._engage(true)
		elif what == 3:
			_boss._engage(false)
		elif what <= 6:
			_player.position = _closure.centre + Vector3(rng.randf_range(-10.0, 10.0), 0.0, rng.randf_range(-10.0, 10.0))
		elif what == 7:
			_player.position = _closure.centre + Vector3(rng.randf_range(-40.0, 40.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-40.0, 40.0))
		elif what == 8:
			_game.kill_player()
		elif what <= 10:
			_game.respawn()
			_boss.make_whole()
		elif rng.randf() < 0.5:
			_player.position = Vector3(rng.randf_range(-900.0, 900.0), 0.0, rng.randf_range(-900.0, 900.0))
		elif i > 1700:
			_flags.set_flag(_closure.flag)
		_fog.judge_all()
		var inside: float = FogWalls.depth_inside(_closure, _player.position)
		var fight: bool = _boss.is_engaged() and not _flags.has(_closure.flag) and _game.state != _game.State.DEAD
		if _closure.shut:
			shut_seen += 1
			if not fight or inside < FogWalls.LEAN:
				broken.append("step %d: shut with fight=%s and the player %.1f m inside" % [i, fight, inside])
		else:
			open_seen += 1
			if fight and inside >= FogWalls.INSIDE:
				broken.append("step %d: open in a fight with the player %.1f m inside" % [i, inside])
	assert_true(shut_seen > 50 and open_seen > 50, "the walk shut it %d times and found it open %d" % [shut_seen, open_seen])
	assert_eq(broken.size(), 0, "never shut without a fight or with the player outside, never open on a fight inside (%s)" % ", ".join(broken.slice(0, 3)))
