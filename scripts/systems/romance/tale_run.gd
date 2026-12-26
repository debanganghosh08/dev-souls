extends Node
## W29. An errand of a long love story that is a race: from the place `goal.run.from`, at its hour, back to the
## errand's own place before the seconds are out, with the kind of `goal.run.chase` behind. A child of TaleLife,
## which asks lets() before it calls the errand done. Nothing of it is saved: whoever is late, falls, or takes the
## journey up again has only to go back and begin once more. The pursuers leave no loot and are gone when it is over.

const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const EVERY := 0.4
## After a race that was lost, before standing there begins another.
const BREATH := 12.0
## The pursuers do not mind how far they are from where they rose.
const LEASH := 600.0

var _flags: Node
var _game: Node
var _id: String = ""
var _n: int = 0
var _left: float = 0.0
var _half: bool = false
var _rest: float = 0.0
var _tick: float = 0.0
var _foes: Array[Enemy] = []


func _ready() -> void:
	name = "TaleRun"
	_flags = get_node_or_null(^"/root/Flags")
	_game = get_node_or_null(^"/root/Game")
	if _game != null and _game.has_signal(&"player_died"):
		_game.connect(&"player_died", stop)


func _exit_tree() -> void:
	_send_away()


## The race of the errand that comes next for `id`; {} when it is no race, or has other places first, or is done.
static func race(flags: Node, id: String) -> Dictionary:
	var scene: Dictionary = Tale.coming(flags, id)
	if Tale.stop(flags, id) >= 0 or scene.is_empty() or flags.has(StringName("heart/tale/%s/g/%d" % [id, int(scene["n"])])):
		return {}
	return (scene.get("goal", {}) as Dictionary).get("run", {})


## Whether standing at `at` at `hour` begins it.
static func begins(run: Dictionary, at: Vector2, hour: float) -> bool:
	if run.is_empty():
		return false
	var from: Array = run["from"]
	return at.distance_to(Vector2(float(from[0]), float(from[1]))) <= float(run.get("r", 9.0)) and Tale.in_hours(run, hour)


## Whether the errand of `id` may be called done on arriving: always, but for a race that has not been begun.
func lets(id: String) -> bool:
	return race(_flags, id).is_empty() or (_id == id and _left > 0.0)


func running() -> bool:
	return _id != ""


func left() -> float:
	return _left


func foes() -> Array[Enemy]:
	return _foes


func _process(delta: float) -> void:
	if _flags == null or _game == null or _game.state != _game.State.PLAYING:
		return
	_rest = maxf(_rest - delta, 0.0)
	if _id != "":
		_left -= delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	if _id == "":
		if _rest <= 0.0:
			_look(Vector2(player.global_position.x, player.global_position.z))
		return
	var run: Dictionary = race(_flags, _id)
	if run.is_empty(): # it was brought home
		stop()
	elif _left <= 0.0:
		_say(str(run.get("late", "")))
		stop()
	elif not _half and _left < float(run["seconds"]) * 0.5:
		_half = true
		_say(str(run.get("half", "")))


func _look(at: Vector2) -> void:
	for id: String in Tale.IDS:
		var run: Dictionary = race(_flags, id)
		if begins(run, at, float(_game.time_of_day)):
			_id = id
			_left = float(run["seconds"])
			_half = false
			_say(str(run.get("start", "")))
			_raise(run.get("chase", {}))
			return


## The pursuers rise where the race says, already awake, and are quicker on their feet than at their posts.
func _raise(chase: Dictionary) -> void:
	var life: Node = get_tree().get_first_node_in_group(&"heart_life")
	var cast: CastDirector = life.get_parent().get_parent() as CastDirector if life != null and life.get_parent() != null else null
	if chase.is_empty() or cast == null:
		return
	var id: String = str(chase["kind"])
	var kind: Dictionary = EnemyTable.kind(id).duplicate()
	kind["leash"] = LEASH
	kind["sight"] = float(chase.get("sight", 34.0))
	kind["chase"] = float(chase.get("pace", kind.get("chase", 3.0)))
	for at: Array in chase["at"]:
		var spot := Vector3(float(at[0]), 0.0, float(at[1]))
		spot.y = cast._ground(spot)
		var foe: Enemy = cast._enemy(id, spot, 0.0)
		foe.kind = kind
		foe.fit(EnemyTable.moves(id))
		foe.patrol = 0.0
		foe.forget_loot()
		foe.alarm()
		_foes.append(foe)


## It is over, however it went.
func stop() -> void:
	_id = ""
	_left = 0.0
	_rest = BREATH
	_send_away()


func _send_away() -> void:
	for foe: Variant in _foes:
		if is_instance_valid(foe) and not (foe as Enemy).is_dead():
			if (foe as Enemy).is_inside_tree() and is_inside_tree():
				(foe as Enemy)._rise_motes()
			(foe as Enemy).queue_free()
	_foes.clear()


func _say(line: String) -> void:
	for hud: Node in get_tree().get_nodes_in_group(&"hud"):
		if line != "":
			hud.call(&"say", "", line)
