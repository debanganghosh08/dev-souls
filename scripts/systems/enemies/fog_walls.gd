class_name FogWalls
extends Node3D
## Boss fog (W-WEATHER). When a boss wakes with the player inside its arena, the ways out close with fog
## (FogWall); they open again the moment the boss dies or lets go, or the player dies, respawns or is
## carried off by a gate, and never rise once the boss's flag is set. data/spawns/<area>_fogwalls.json says
## where: a ring round an arena under the open sky, a wall across each door of a built one.
##
## Nothing is stored and nothing is trusted to stay true: every TICK the rule is asked afresh (should_shut),
## and the fog is shut only while the boss is awake AND unbeaten AND the player is alive AND inside. So a
## wall cannot stand between the player and a fight that is not happening, whatever order things happen in.

const PATH := "res://data/spawns/%s_fogwalls.json"
const TICK := 0.2
## A wall stands at least this far outside the ring in which the boss wakes, so it never rises on a body.
const CLEAR := 1.5
## Where the boss itself lets go (Enemy._look), as a multiple of its arena. No wall stands further out.
const LET_GO := 1.25
## To shut, the player must be this far inside every wall; once shut, leaning on the fog is still inside.
const INSIDE := 1.0
const LEAN := 0.2
const TALL := 9.0
const REACH := 4.0

class Closure:
	extends RefCounted
	var id: String = ""
	var kind: String = ""
	var centre: Vector3 = Vector3.ZERO
	var arena: float = 0.0
	var flag: StringName = &""
	var ring: float = 0.0
	var height: float = 6.0
	## Each run of fog as its foot points; a ring is one closed run.
	var runs: Array[PackedVector3Array] = []
	var heights: Array[float] = []
	## How much of the hour's light reaches each run: 1 under the sky, less in a hall under the ground.
	var lights: Array[float] = []
	var walls: Array[FogWall] = []
	var boss: Enemy = null
	var shut: bool = false
	## False until the centre's height is the ground's: a post with no `y` stands on the terrain.
	var levelled: bool = true

@export var area: String = "vale"
@export var cast_path: NodePath = ^"../Cast"
@export var terrain_path: NodePath = ^"../Terrain"
@export var weather_path: NodePath = ^"../Weather"

var _closures: Array[Closure] = []
var _player: Node3D
var _game: Node
var _flags: Node
var _terrain: Node
var _weather: Weather
var _tick: float = 0.0


## The closures of a file, each tied to its boss's post. A row naming no boss post is dropped with a warning.
static func read_closures(data: Dictionary, posts: Array[CastDirector.Post]) -> Array[Closure]:
	var out: Array[Closure] = []
	for row: Dictionary in data.get("closures", []):
		var post: CastDirector.Post = null
		for candidate: CastDirector.Post in posts:
			if candidate.id == str(row.get("boss", "")) and candidate.boss != &"":
				post = candidate
		if post == null:
			push_warning("FogWalls: no boss post '%s'" % str(row.get("boss", "")))
			continue
		var closure := Closure.new()
		closure.id = post.id
		closure.kind = post.kind
		closure.centre = post.at
		closure.arena = post.arena
		closure.flag = post.boss
		closure.levelled = post.fixed
		if row.has("ring"):
			var ring: Dictionary = row["ring"]
			closure.ring = float(ring.get("radius", post.arena * 1.15))
			closure.runs.append(ring_points(post.at, closure.ring, int(ring.get("sides", 24))))
			closure.heights.append(float(ring.get("height", 6.0)))
			closure.lights.append(float(ring.get("light", 1.0)))
		for wall: Dictionary in row.get("walls", []):
			var mid := Vector3(float(wall.get("x", 0.0)), float(wall.get("y", post.at.y)), float(wall.get("z", 0.0)))
			var half: Vector3 = Vector3(cos(deg_to_rad(float(wall.get("yaw", 0.0)))), 0.0, -sin(deg_to_rad(float(wall.get("yaw", 0.0))))) * float(wall.get("width", 3.0)) * 0.5
			closure.runs.append(PackedVector3Array([mid - half, mid + half]))
			closure.heights.append(float(wall.get("height", 3.0)))
			closure.lights.append(float(wall.get("light", 1.0)))
		out.append(closure)
	return out


static func ring_points(centre: Vector3, radius: float, sides: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in maxi(sides, 6):
		var a: float = TAU * float(i) / float(maxi(sides, 6))
		out.append(centre + Vector3(cos(a), 0.0, sin(a)) * radius)
	return out


## How far inside the fog `at` stands, in metres: the least distance to any stretch, negative outside. A
## ring is asked as its polygon; an open wall as the side of it the boss's post is on, and since that side
## goes on for ever, nowhere further from the post than where the boss lets go (and a little) is inside.
static func depth_inside(closure: Closure, at: Vector3) -> float:
	var depth: float = INF
	if closure.arena > 0.0:
		depth = closure.arena * LET_GO + REACH - Vector2(at.x - closure.centre.x, at.z - closure.centre.z).length()
	for run: PackedVector3Array in closure.runs:
		var closed: bool = run.size() > 2
		for i: int in (run.size() if closed else run.size() - 1):
			var a: Vector3 = run[i]
			var b: Vector3 = run[(i + 1) % run.size()]
			var normal := Vector2(b.z - a.z, -(b.x - a.x)).normalized()
			var side: float = signf(normal.dot(Vector2(closure.centre.x - a.x, closure.centre.z - a.z)))
			depth = minf(depth, normal.dot(Vector2(at.x - a.x, at.z - a.z)) * side)
	return depth


## The whole rule. `depth` is depth_inside(); `was_shut` gives the player room to lean on the fog.
static func should_shut(awake: bool, beaten: bool, player_dead: bool, depth: float, level_apart: float, was_shut: bool) -> bool:
	return awake and not beaten and not player_dead and level_apart < TALL and depth >= (LEAN if was_shut else INSIDE)


func _ready() -> void:
	_game = get_node_or_null(^"/root/Game")
	_flags = get_node_or_null(^"/root/Flags")
	_terrain = get_node_or_null(terrain_path)
	_weather = get_node_or_null(weather_path) as Weather
	var director: CastDirector = get_node_or_null(cast_path) as CastDirector
	if director == null:
		return
	_closures = read_closures(EnemyTable.read(PATH % area), director.posts())
	director.child_entered_tree.connect(_on_cast_child)
	for child: Node in director.get_children():
		_on_cast_child(child)
	listen()


## Hears the player die and come back, and a boss's flag being set. Tests hand in their own Game and Flags.
func listen() -> void:
	if _game != null:
		_game.player_died.connect(judge_all)
		_game.respawned.connect(judge_all)
	if _flags != null:
		_flags.flag_set.connect(judge_all.unbind(1))


func closures() -> Array[Closure]:
	return _closures


func _on_cast_child(node: Node) -> void:
	var enemy: Enemy = node as Enemy
	if enemy == null or not enemy.is_boss():
		return
	for closure: Closure in _closures:
		if closure.kind == enemy.kind_id:
			watch(closure, enemy)


## Ties a closure to the body of its boss: its waking, its letting go and its death are each a reason to ask.
func watch(closure: Closure, boss: Enemy) -> void:
	closure.boss = boss
	boss.engaged.connect(judge_all.unbind(1))
	boss.disengaged.connect(judge_all.unbind(1))
	boss.died.connect(judge_all.unbind(1))


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	judge_all()


func judge_all() -> void:
	var dead: bool = _game != null and _game.state == _game.State.DEAD
	for closure: Closure in _closures:
		var boss: Enemy = closure.boss if closure.boss != null and is_instance_valid(closure.boss) else null
		var awake: bool = boss != null and not boss.is_dead() and boss.is_engaged()
		var beaten: bool = _flags != null and _flags.has(closure.flag)
		if not closure.levelled and _terrain != null:
			closure.centre.y = float(_terrain.call(&"height_at", closure.centre.x, closure.centre.z))
			closure.levelled = true
		judge(closure, awake, beaten, dead, _where())


func _where() -> Vector3:
	if _player == null or not is_instance_valid(_player):
		return Vector3(INF, 0.0, INF)
	return _player.global_position if _player.is_inside_tree() else _player.position


## Shuts or opens one closure for a player at `at`. Returns whether it is shut now.
func judge(closure: Closure, awake: bool, beaten: bool, player_dead: bool, at: Vector3) -> bool:
	var want: bool = should_shut(awake, beaten, player_dead, depth_inside(closure, at), absf(at.y - closure.centre.y), closure.shut)
	if want != closure.shut:
		closure.shut = want
		if want and closure.walls.is_empty():
			_raise(closure)
		for wall: FogWall in closure.walls:
			wall.shut(want)
	if closure.shut and _weather != null:
		var light: Color = _weather.light_now()
		for i: int in closure.walls.size():
			closure.walls[i].set_light(light * closure.lights[i])
	return closure.shut


func _raise(closure: Closure) -> void:
	for i: int in closure.runs.size():
		var run: PackedVector3Array = closure.runs[i].duplicate()
		# A ring follows the ground it stands on; a wall in a built room stands on the floor its row names.
		if run.size() > 2 and _terrain != null:
			for k: int in run.size():
				run[k].y = float(_terrain.call(&"height_at", run[k].x, run[k].z))
		var wall := FogWall.new()
		wall.name = "%s_%d" % [closure.id, i]
		add_child(wall)
		wall.build(run, closure.heights[i], run.size() > 2)
		closure.walls.append(wall)
