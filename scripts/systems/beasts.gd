extends Node3D
## The living creatures of an area that are not the cast's: herds that graze and flee, birds that take wing, and the
## few beasts of the wild that fight (bear, boar: rows of data/enemies.json). Reads data/beasts.json (what each kind
## is) and data/spawns/<area>_beasts.json (where they are, written by tools/place_beasts.gd). Posts are data; bodies
## exist only near the player, one made a frame, never more than MAX_BODIES and MAX_FOES. A child named "Beasts" of
## the level root finds what it needs by itself and does nothing where there is no Terrain beside it.

const Herd := preload("res://scripts/systems/beast_herd.gd")
const Body := preload("res://scripts/systems/beast_body.gd")
const Turn := preload("res://scripts/systems/frame_turn.gd")
const KINDS := "res://data/beasts.json"
const NEAR := 90.0
const FAR := 110.0
const MAX_BODIES := 30
const MAX_FOES := 6
const SCAN_SEC := 0.3
## A galloping horse frightens like a man on foot; one that walks does not.
const GALLOP := 5.0
## A herd looks round no oftener than this.
const THINK_SEC := 0.12
## Metres a beast goes on one question to the ground: the slope between is a straight line.
const RUN := 0.6

class Foe:
	extends RefCounted
	var id: String = ""
	var kind: String = ""
	var at := Vector3.ZERO
	var yaw: float = 0.0
	var patrol: float = 8.0
	var node: Enemy = null
	var down: bool = false

@export var area: String = "vale"

var _herds: Array[Herd] = []
var _foes: Array[Foe] = []
var _kinds: Dictionary = {}
var _terrain: Node
var _ground: Heightfield
var _player: Node3D
var _game: Node
var _scan: float = 0.0
var _turn: int = 0
var _live: Array[Herd] = []
var _wanting: bool = false
var _next_herd: Herd = null
var _next_foe: Foe = null
var _bodies: int = 0
var _riders := PackedVector2Array()
var _hours: float = -1.0
var _usec: int = 0
var _usec_peak: int = 0
var _frames: int = 0


static func spawns_path(area_name: String) -> String:
	return "res://data/spawns/%s_beasts.json" % area_name


## The herds and foes of a spawn file; what names an unknown kind is left out with a warning.
static func read_herds(data: Dictionary, kinds: Dictionary) -> Array[Herd]:
	var out: Array[Herd] = []
	for entry: Dictionary in data.get("herds", []):
		var herd: Herd = Herd.from_dict(entry, kinds) as Herd
		if herd == null:
			push_warning("Beasts: '%s' is of no known kind" % str(entry.get("id", "")))
			continue
		out.append(herd)
	return out


static func read_foes(data: Dictionary) -> Array[Foe]:
	var out: Array[Foe] = []
	for entry: Dictionary in data.get("foes", []):
		var foe := Foe.new()
		foe.kind = str(entry.get("kind", ""))
		foe.id = str(entry.get("id", foe.kind))
		if not EnemyTable.has_kind(foe.kind):
			push_warning("Beasts: '%s' has no kind '%s' in enemies.json" % [foe.id, foe.kind])
			continue
		foe.at = Vector3(float(entry.get("x", 0.0)), 0.0, float(entry.get("z", 0.0)))
		foe.yaw = float(entry.get("yaw", 0.0))
		foe.patrol = float(entry.get("patrol", 8.0))
		out.append(foe)
	return out


## Every kind's model taken through its first, slow dressing (fur meshes, materials) and thrown away: for the loading
## screen. `spawns` narrows it to what one area holds. Safe where the assets are missing.
static func warm(area_name: String = "vale") -> void:
	var kinds: Dictionary = EnemyTable.read(KINDS).get("kinds", {})
	var data: Dictionary = EnemyTable.read(spawns_path(area_name))
	var done: Dictionary = {}
	for entry: Dictionary in data.get("herds", []):
		var id: String = str(entry.get("kind", ""))
		if done.has(id) or not kinds.has(id):
			continue
		done[id] = true
		var body := Body.new()
		for pick: int in maxi((kinds[id].get("looks", []) as Array).size(), 1):
			body.setup(id, kinds[id], pick)
		body.free()
	for entry: Dictionary in data.get("foes", []):
		var id: String = str(entry.get("kind", ""))
		if done.has(id) or not EnemyTable.has_kind(id):
			continue
		done[id] = true
		var look: Dictionary = EnemyTable.kind(id).get("look", {})
		var model: Node3D = CastLook.build(look, id, EnemyTable.gear())
		if model != null:
			CastAnim.of(model, str(look.get("model", "")))
			model.free()


func _ready() -> void:
	_terrain = get_parent().get_node_or_null(^"Terrain") if get_parent() != null else null
	if _terrain == null:
		set_process(false)
		return
	_ground = _terrain.get(&"heightfield") as Heightfield
	_kinds = EnemyTable.read(KINDS).get("kinds", {})
	var data: Dictionary = EnemyTable.read(spawns_path(area))
	_herds = read_herds(data, _kinds)
	_foes = read_foes(data)
	_game = get_node_or_null(^"/root/Game")
	if _game != null:
		_game.respawned.connect(everyone_back)
		_game.time_changed.connect(_on_time_changed)


func herds() -> Array[Herd]:
	return _herds


func foes() -> Array[Foe]:
	return _foes


## bodies, foes alive, and what this script cost a frame (microseconds: mean and worst since the last call).
func stats() -> Dictionary:
	var alive: int = 0
	for foe: Foe in _foes:
		alive += 1 if foe.node != null and is_instance_valid(foe.node) else 0
	var out: Dictionary = {"bodies": _bodies, "foes": alive, "usec": float(_usec) / float(maxi(_frames, 1)), "peak": _usec_peak}
	_usec = 0
	_usec_peak = 0
	_frames = 0
	return out


func _process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		return
	if _game != null and _game.state != _game.State.PLAYING and _game.state != _game.State.DEAD:
		return
	var centre: Vector3 = _player.global_position
	_scan -= delta
	if _scan <= 0.0:
		_scan = SCAN_SEC
		_look_round(centre)
	elif _wanting and Turn.take():
		_make_one(centre)
		_wanting = _pick(centre)
	if not _live.is_empty():
		# all of them move; one herd a frame looks round, in turn
		var i: int = _live.size() - 1
		while i >= 0:
			var herd: Herd = _live[i]
			herd.waited += delta
			_move(herd, delta)
			if herd.bodies.is_empty():
				_live.remove_at(i)
			i -= 1
	if not _live.is_empty():
		_turn = (_turn + 1) % _live.size()
		var thinker: Herd = _live[_turn]
		if thinker.waited >= THINK_SEC:
			thinker.think(thinker.waited, Vector2(centre.x, centre.z), _riders)
			thinker.waited = 0.0
	var spent: int = Time.get_ticks_usec() - t0
	_usec += spent
	_usec_peak = maxi(_usec_peak, spent)
	_frames += 1


func _move(herd: Herd, delta: float) -> void:
	var i: int = herd.bodies.size() - 1
	while i >= 0:
		var body: Body = herd.bodies[i]
		if body.state == Body.DEAD:
			if body.is_moving():
				body.advance(delta, body.position.y - body.air)
			if body.fade_away(delta):
				body.queue_free()
				herd.bodies.remove_at(i)
				herd.fallen += 1
				_bodies -= 1
		elif body.is_moving():
			body.run_left -= body.speed * delta
			if body.run_left <= 0.0 or body.heading != body.run_way:
				body.run_way = body.heading
				body.run_left = RUN
				body.ground_from = body.position.y - body.air
				body.ground_to = _height(body.position.x + body.heading.x * RUN, body.position.z + body.heading.y * RUN, body.ground_from)
			body.advance(delta, lerpf(body.ground_to, body.ground_from, body.run_left / RUN))
		i -= 1


func _height(x: float, z: float, otherwise: float) -> float:
	return _ground.height_at(x, z) if _ground != null else otherwise


## Everything that should be about at `centre`, made now: for a loading screen, not for play.
func settle(centre: Vector3) -> void:
	_look_round(centre)
	while _pick(centre):
		_make_one(centre)


# Frees what is far, and notes where horses gallop (a few times a second: the only lists made here).
func _look_round(centre: Vector3) -> void:
	_riders.clear()
	for horse: Node in get_tree().get_nodes_in_group(&"horse"):
		var mount: CharacterBody3D = horse as CharacterBody3D
		if mount != null and mount.velocity.length_squared() > GALLOP * GALLOP:
			_riders.append(Vector2(mount.global_position.x, mount.global_position.z))
	for herd: Herd in _herds:
		if herd.is_live() and not Herd.wanted(true, _away(herd.at, centre), NEAR, FAR):
			_free_herd(herd)
	for foe: Foe in _foes:
		if foe.node != null and not is_instance_valid(foe.node):
			foe.node = null
		if foe.node == null or foe.node.is_dead():
			continue
		var away: float = _away(foe.node.position, centre)
		if away > FAR and (not foe.node.is_engaged() or away > FAR * 1.3):
			foe.node.make_whole()
			foe.node.queue_free()
			foe.node = null
	_wanting = _pick(centre)


# The nearest thing still missing, if the caps allow it; false when nothing is to be made.
func _pick(centre: Vector3) -> bool:
	_next_herd = null
	_next_foe = null
	var best: Herd = null
	var best_away: float = NEAR
	if _bodies < MAX_BODIES:
		for herd: Herd in _herds:
			var away: float = _away(herd.at, centre)
			if away < best_away and herd.missing() > 0:
				best = herd
				best_away = away
	var foe: Foe = null
	var alive: int = 0
	for one: Foe in _foes:
		if one.node != null and is_instance_valid(one.node):
			alive += 1
		elif not one.down and _away(one.at, centre) < best_away:
			foe = one
			best_away = _away(one.at, centre)
	if foe != null and alive < MAX_FOES:
		_next_foe = foe
	else:
		_next_herd = best
	return _next_foe != null or _next_herd != null


func _make_one(_centre: Vector3) -> void:
	if _next_foe != null:
		_make_foe(_next_foe)
		return
	var best: Herd = _next_herd
	if best == null:
		return
	var body := Body.new()
	if not body.setup(best.kind_id, best.kind, best.bodies.size() + best.fallen + absi(hash(best.id)) % 97):
		body.free()
		best.fallen = best.count # its model is not on this machine: ask no more
		return
	var spot: Vector2 = best.place(best.bodies.size() + best.fallen)
	body.position = Vector3(spot.x, _height(spot.x, spot.y, best.at.y), spot.y)
	add_child(body)
	body.damaged.connect(_on_hurt.bind(best))
	if not best.is_live():
		_live.append(best)
	best.add(body)
	_bodies += 1


func _make_foe(foe: Foe) -> void:
	var enemy := Enemy.new()
	enemy.setup(foe.kind)
	enemy.position = Vector3(foe.at.x, _height(foe.at.x, foe.at.z, foe.at.y) + 0.1, foe.at.z)
	enemy.rotation.y = deg_to_rad(foe.yaw)
	enemy.patrol = foe.patrol
	add_child(enemy)
	foe.node = enemy
	enemy.died.connect(_on_foe_died.bind(foe))


func _free_herd(herd: Herd) -> void:
	for body: Body in herd.bodies:
		body.queue_free()
	_bodies -= herd.bodies.size()
	herd.bodies.clear()
	herd.alarmed = false
	_live.erase(herd)


func _away(at: Vector3, centre: Vector3) -> float:
	return Vector2(at.x - centre.x, at.z - centre.z).length()


func _on_hurt(_amount: float, from: Node, herd: Herd) -> void:
	var by: Node3D = from as Node3D
	var at: Vector3 = by.global_position if by != null else herd.at
	herd.alarm(Vector2(at.x, at.z))


func _on_foe_died(_from: Node, foe: Foe) -> void:
	foe.down = true


func _on_time_changed(hours: float) -> void:
	var before: float = _hours
	_hours = hours
	if before >= 0.0 and CastDirector.is_rest(before, hours):
		everyone_back()


## The player rested or fell: the fallen are back, and everything stands at its post again.
func everyone_back() -> void:
	for herd: Herd in _herds:
		_free_herd(herd)
		herd.fallen = 0
	for foe: Foe in _foes:
		foe.down = false
		if foe.node != null and is_instance_valid(foe.node) and not foe.node.is_dead():
			foe.node.make_whole()
			foe.node.post(foe.node.home(), deg_to_rad(foe.yaw))
		else:
			foe.node = null
