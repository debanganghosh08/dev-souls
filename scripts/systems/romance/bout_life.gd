extends Node
## W29. A scene of a long love story that is fought and not told (Riya, on her bridge), for HeartLife (a child of it):
## behind a moment's dark the two stand facing at the scene's `bout` place, her own figure put aside and a duellist
## in it; at the end she is herself again, the player is whole, and the talk goes on from there by how it went, kept
## as the choice `bout_won`, `bout_lost` or `bout_drawn`. Nobody dies, and nothing is won or lost by it but a line.
## Whoever walks out of the ring, or is killed by something else, or has a foe come by, has only put it off.

const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Duellist := preload("res://scripts/systems/romance/duellist.gd")
const EVERY := 0.1
## The share of health at which the player yields, and hers at which she says so.
const YIELDS := 0.2
const LOW := 0.4
## Both within this many seconds of one another is a draw.
const GRACE := 0.9
const APART := 3.0
const FOE_FAR := 24.0
## The last word, before the light goes for a moment.
const BOW := 2.4

enum Mode { REST, DARK, FIGHT, BOWING }

var _flags: Node
var _game: Node
var _mode: Mode = Mode.REST
var _id: String = ""
var _spec: Dictionary = {}
var _who: Node3D
var _her: Duellist
var _player: Node3D
var _left: float = 0.0
var _tick: float = 0.0
var _hers: float = -1.0
var _his: float = -1.0
var _said: Dictionary = {}


func _ready() -> void:
	name = "BoutLife"
	_flags = get_node_or_null(^"/root/Flags")
	_game = get_node_or_null(^"/root/Game")


func _exit_tree() -> void:
	_put_back()


func fighting() -> bool:
	return _mode == Mode.FIGHT


func duellist() -> Duellist:
	return _her


## How it stands: "" while neither has had enough, else "won", "lost" or "drawn". `hers`, `his`: seconds since each
## of them yielded, below nought for not yet; `left`: seconds until it is called a draw.
static func verdict(hers: float, his: float, left: float) -> String:
	if hers >= 0.0 and his >= 0.0:
		return "drawn"
	if hers >= GRACE:
		return "won"
	if his >= GRACE:
		return "lost"
	return "drawn" if left <= 0.0 and hers < 0.0 and his < 0.0 else ""


## Why no bout may begin now; "" when it may.
func why_not() -> String:
	if _mode != Mode.REST or _spec.is_empty() or _player == null or _who == null or _flags == null:
		return "busy"
	return "foe" if _foe_near(_centre()) else ""


func begin(who: Node3D, id: String) -> void:
	if _mode != Mode.REST:
		return
	_id = id
	_who = who
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	_spec = Tale.coming(_flags, id).get("bout", {})
	var no: String = why_not()
	if no != "":
		_line(no)
		return
	_mode = Mode.DARK
	_line("begin")
	_through_dark(_set_up)


func _centre() -> Vector3:
	var at: Array = _spec["at"]
	return Vector3(float(at[0]), _who.global_position.y if is_instance_valid(_who) else _player.global_position.y, float(at[1]))


func _through_dark(work: Callable) -> void:
	var huds: Array[Node] = get_tree().get_nodes_in_group(&"hud")
	if huds.is_empty():
		work.call()
	else:
		huds[0].call(&"through_dark", work)


func _set_up() -> void:
	if not is_instance_valid(_who) or not is_instance_valid(_player):
		_mode = Mode.REST
		return
	var centre: Vector3 = _centre()
	var way: Vector3 = _player.global_position - _who.global_position
	way.y = 0.0
	way = way.normalized() if way.length_squared() > 0.01 else Vector3.BACK
	_her = Duellist.new()
	_her.ready_for(_id, _spec["foe"], Women.of(_id).get("look", {}))
	_her.position = _ground(centre - way * APART)
	_who.get_parent().add_child(_her)
	_her.rotation.y = atan2(-way.x, -way.z)
	_her.post(_her.global_position, _her.rotation.y)
	_player.call(&"warp", _ground(centre + way * APART), atan2(way.x, way.z))
	_player.call(&"heal", 9999.0)
	_aside(true)
	_her.alarm()
	_left = float(_spec["seconds"])
	_hers = -1.0
	_his = -1.0
	_said.clear()
	_mode = Mode.FIGHT


func _ground(at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.DOWN * 8.0, 1)
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(ray)
	return (hit["position"] as Vector3) + Vector3.UP * 0.05 if not hit.is_empty() else at


## Her everyday self steps aside for as long as it lasts: unseen, not in the way, and nobody to talk to.
func _aside(on: bool) -> void:
	if not is_instance_valid(_who):
		return
	_who.visible = not on
	_who.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	for node: Node in _who.find_children("*", "CollisionObject3D", true, false):
		var body: CollisionObject3D = node as CollisionObject3D
		if on:
			body.set_meta(&"bout_layer", body.collision_layer)
			body.collision_layer = 0
		elif body.has_meta(&"bout_layer"):
			body.collision_layer = int(body.get_meta(&"bout_layer"))
			body.remove_meta(&"bout_layer")


func _foe_near(at: Vector3) -> bool:
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var foe: Enemy = node as Enemy
		if foe != null and foe != _her and not foe.is_dead() and foe.global_position.distance_to(at) < FOE_FAR:
			return true
	return false


func _process(delta: float) -> void:
	if _mode != Mode.FIGHT or _game == null:
		return
	if _game.state == _game.State.DEAD or _game.state == _game.State.MENU or not is_instance_valid(_player) or not is_instance_valid(_her):
		_call_off("")
		return
	if _game.state != _game.State.PLAYING:
		return
	_left -= delta
	_hers = _hers + delta if _hers >= 0.0 else (0.0 if _her.has_yielded() else -1.0)
	_his = _his + delta if _his >= 0.0 else (0.0 if _health() <= YIELDS else -1.0)
	var how: String = verdict(_hers, _his, _left)
	if how != "":
		_finish(how)
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	var away: float = Vector2(_player.global_position.x - _centre().x, _player.global_position.z - _centre().z).length()
	if away > float(_spec["ring"]) + 4.0:
		_call_off("off")
	elif _foe_near(_her.global_position):
		_call_off("foe")
	elif away > float(_spec["ring"]):
		_once("leave")
	elif _her.health_fraction() < LOW:
		_once("low")
	elif _her.health_fraction() < 1.0:
		_once("first")


func _health() -> float:
	return float(_player.call(&"health_fraction"))


func _finish(how: String) -> void:
	_mode = Mode.BOWING
	_her.stand_down()
	_flags.set_flag(StringName("heart/tale/%s/c/bout_%s" % [_id, how]))
	_line(how)
	get_tree().create_timer(BOW).timeout.connect(_through_dark.bind(_go_on))


## Behind the dark again: she is herself, and has something to say about it.
func _go_on() -> void:
	if _mode != Mode.BOWING:
		return
	_put_back()
	if is_instance_valid(_player):
		_player.call(&"heal", 9999.0)
	get_tree().create_timer(1.6).timeout.connect(_talk_again)


func _talk_again() -> void:
	if _game == null or _game.state != _game.State.PLAYING or not is_instance_valid(_who):
		return
	for hud: Node in get_tree().get_nodes_in_group(&"hud"):
		hud.call(&"talk_panel").call(&"open", _who)
		return


## No winner and no loser, and it may be asked for again.
func _call_off(key: String) -> void:
	_put_back()
	_line(key)


func _put_back() -> void:
	if is_instance_valid(_her):
		_her.queue_free()
	_her = null
	_aside(false)
	_mode = Mode.REST


func _once(key: String) -> void:
	if not _said.has(key):
		_said[key] = true
		_line(key)


func _line(key: String) -> void:
	var line: String = str((_spec.get("lines", {}) as Dictionary).get(key, ""))
	for hud: Node in get_tree().get_nodes_in_group(&"hud") if line != "" and is_inside_tree() else []:
		hud.call(&"say", str(Women.of(_id).get("name", "")), line)
