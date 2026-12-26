extends Node
## W27-A. Love out in the open, for HeartLife (it is a child of it). A beloved who sees the player where people are
## about may leave her work, walk up, say something of her own and offer a hand, a hug or a short kiss: K (X on a pad)
## takes it, N (LB) is a kind no, and no answer sends her smiling on her way. Beside a beloved, K kisses and K held
## holds her, without the talk panel. The rules are open_rules.gd's and the rewards are those of a conversation, once a day
## between the two of them. A place of data/heart_places.json where they first stand together becomes theirs.

const Heart := preload("res://scripts/systems/romance/heart.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const Places := preload("res://scripts/systems/romance/heart_places.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Pad := preload("res://scripts/ui/pad.gd")
enum Mode { REST, COMING, ASKING, HELD }
const TAKE := &"heart_kiss"
const KIND_NO := &"heart_no"
const EVERY := 0.4
## Metres: from where she comes, where she gives it up, where K reaches, where she has arrived, where she stands.
const SEES := 14.0
const LEAST := 4.0
const LOSES := 17.0
const BESIDE := 1.9
const ARRIVED := 1.65
const STANDS := 1.2
const LEAVES := 4.5
const WALK_SEC := 24.0
const ASK_SEC := 9.0
const HOLD_SEC := 0.4
const REST_AFTER := 3.0
## How likely she sets out, each time she is looked at.
const CHANCE := 0.3
const SPOT_WITH := 8.0

var _flags: Node
var _game: Node
var _life: Node
var _world: World
var _mode: Mode = Mode.REST
var _her: Node3D
var _kind: String = ""
## Play since the last of them walked up; a journey taken up again does not wait the whole time.
var _since: float = 240.0
var _tick: float = 0.0
var _left: float = 0.0
var _held: float = -1.0
var _turn: int = 0


## What a moment gives, the same as in a conversation and shared with it: once a day for each kind, and never twice.
static func reward(flags: Node, id: String, kind: String, life: Node) -> int:
	for other: String in Heart.rivals_of(flags, id):
		flags.set_flag(StringName("heart/rival/%s/%s" % [other, id]))
	if not Heart.once_today(flags, kind, id):
		return 0
	if life != null and kind == "hug":
		life.call(&"warmth")
	elif life != null and kind == "kiss":
		life.call(&"favour", id)
	return Heart.warm(flags, id, 1)


func _ready() -> void:
	name = "HeartOpen"
	_flags = get_node_or_null(^"/root/Flags")
	_game = get_node_or_null(^"/root/Game")
	_life = get_parent()
	_turn = randi() % 16
	_world = World.new()
	add_child(_world)


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _playing() -> bool:
	return _game != null and _game.state == _game.State.PLAYING


func _process(delta: float) -> void:
	if _flags == null or _mode == Mode.HELD:
		return
	if not _playing():
		_held = -1.0
		_let_go()
		return
	_since += delta
	_tick -= delta
	_left -= delta
	var player: Node3D = _player()
	if player == null:
		return
	if _mode != Mode.REST and not is_instance_valid(_her):
		_let_go()
		return
	match _mode:
		Mode.REST:
			if _held >= 0.0:
				_held += delta
				if _held >= HOLD_SEC:
					_held = -1.0
					_ask_her("hug")
			elif _tick <= 0.0:
				_tick = EVERY
				_look(player)
		Mode.COMING:
			_come(player)
		Mode.ASKING:
			if _left <= 0.0 or World.far(player, _her) > LEAVES:
				_say("unanswered")
				_let_go()
			elif _tick <= 0.0:
				_tick = EVERY
				if _still_may(player):
					_prompt_offer()


func _input(event: InputEvent) -> void:
	Pad.note(event)


func _unhandled_input(event: InputEvent) -> void:
	var yes: bool = event.is_action(TAKE)
	if event.is_echo() or not _playing() or not (yes or event.is_action(KIND_NO)):
		return
	if _mode == Mode.ASKING and event.is_pressed():
		get_viewport().set_input_as_handled()
		if yes:
			_embrace(_kind, "yes")
		else: # a kind no: nothing is lost by it, and nothing is written down
			_say("no")
			_let_go()
	elif _mode == Mode.REST and yes:
		if event.is_pressed() and _world.prompted():
			_held = 0.0
			get_viewport().set_input_as_handled()
		elif not event.is_pressed() and _held >= 0.0:
			_held = -1.0
			_ask_her("kiss")


func _facts(player: Node3D) -> Dictionary:
	return _world.facts(player, _her, _flags, _game, _since, bool(_life.call(&"allows", str(_her.get(&"id")), "kiss")))


## The nearest of those who love the player, here in the flesh.
func _beloved(player: Node3D) -> Node3D:
	var best: Node3D = null
	var least: float = LOSES
	for who: Node3D in _world.people():
		var id: String = str(who.get(&"id"))
		var away: float = World.far(player, who)
		if who.visible and away < least and Heart.courtable(id) and Heart.level(_flags, id) >= Heart.BELOVED:
			least = away
			best = who
	return best


func _look(player: Node3D) -> void:
	_her = _beloved(player)
	if _her == null:
		_world.prompt("")
		return
	var away: float = World.far(player, _her)
	if away <= SPOT_WITH:
		_world.make_ours(player, _her, _life, _turn)
	if away <= BESIDE:
		_world.prompt(World.said("prompts", "near") % [Pad.label(TAKE), Pad.label(TAKE)] if _left <= 0.0 and Rules.why_not(_facts(player)) == "" else "")
		return
	_world.prompt("")
	if _since < Rules.OFFER_GAP or away < LEAST or away > SEES or not _her is CastNpc or randf() > CHANCE:
		return
	if Rules.why_no_offer(_facts(player)) != "" or not _world.sees(_her, player):
		return
	var id: String = str(_her.get(&"id"))
	_since = 0.0
	_turn += 1
	Heart.once_today(_flags, "offer", id)
	_kind = Rules.offer_of(Heart.temper(id), _world.crowd(player.global_position, _her), _turn)
	(_her as CastNpc).coming = true
	_mode = Mode.COMING
	_left = WALK_SEC
	_tick = 0.0
	_say("come")


## Whether the moment may still be; if not she says why, where there is something to say, and lets it go.
func _still_may(player: Node3D) -> bool:
	var no: String = Rules.why_not(_facts(player))
	if no == "":
		return true
	if ["child", "foe", "hurt"].has(no):
		_say(no)
	_let_go()
	return false


func _come(player: Node3D) -> void:
	var away: float = World.far(player, _her)
	if _left <= 0.0 or away > LOSES:
		_let_go()
		return
	if _tick > 0.0:
		return
	_tick = EVERY
	if not _still_may(player):
		return
	if away <= ARRIVED:
		_mode = Mode.ASKING
		_left = ASK_SEC
		(_her as CastNpc).coming = false
		_her.call(&"attend", true)
		_say("offer_" + _kind)
		_prompt_offer()
		return
	var at: Vector3 = player.global_position
	var from: Vector3 = _her.global_position - at
	from.y = 0.0
	var to: Vector3 = at + from.normalized() * STANDS
	(_her as CastNpc).take_round([[to.x, to.z, "Stand", 20.0, at.x, at.z]], false)


func _prompt_offer() -> void:
	_world.prompt(World.said("prompts", "offer") % [Pad.label(TAKE), World.said("prompts", _kind), Pad.label(KIND_NO), World.said("prompts", "no")])


## She goes back to her own day, whatever it was that ended it.
func _let_go() -> void:
	_world.prompt("")
	if _mode == Mode.REST:
		return
	if is_instance_valid(_her) and _her is CastNpc:
		var her: CastNpc = _her as CastNpc
		if _mode != Mode.HELD or _kind != "":
			her.take_round(Rules.from_nearest(her.stops_now(), her.global_position), false)
		her.coming = false
		her.attend(false)
	_kind = ""
	_mode = Mode.REST
	_left = REST_AFTER


## The player asks. She may say "not yet" as kindly as she is asked: then nothing is lost either.
func _ask_her(want: String) -> void:
	var player: Node3D = _player()
	if player == null or not is_instance_valid(_her) or World.far(player, _her) > BESIDE or Rules.why_not(_facts(player)) != "":
		return
	var id: String = str(_her.get(&"id"))
	var other: String = World.rival_of(_flags, id)
	_turn += 1
	if other != "":
		_left = REST_AFTER
		_world.prompt("")
		_life.call(&"_say", _name(id), World.line(id, "later", _turn) % str(Women.of(other).get("name", "somebody")))
		return
	var kind: String = Rules.granted(want, Heart.temper(id), _world.crowd(player.global_position, _her))
	_embrace(kind, "asked_yes" if kind == want else "instead")


func _embrace(kind: String, key: String) -> void:
	var id: String = str(_her.get(&"id"))
	_world.prompt("")
	var held: Node3D = _life.call(&"embrace", _her, kind, World.line(id, key, _turn)) as Node3D
	if held == null:
		_let_go()
		_left = REST_AFTER
		return
	Heart.once_today(_flags, "seen", id)
	_mode = Mode.HELD
	held.connect(&"ended", _after.bind(id, kind))


func _after(id: String, kind: String) -> void:
	if not is_inside_tree() or _flags == null:
		return
	var change: int = reward(_flags, id, kind, _life)
	if change > 0:
		_life.call(&"_say", "", str((Heart.data().get("notes", {}) as Dictionary).get("heart_up", "%s")) % Heart.level_name(Heart.level(_flags, id)))
	var player: Node3D = _player()
	if player != null and is_instance_valid(_her) and Places.is_public(Vector2(player.global_position.x, player.global_position.z)):
		_world.remark(kind, _her, player, _flags, _turn)
	_let_go()


func _name(id: String) -> String:
	return str(Women.of(id).get("name", ""))


func _say(key: String) -> void:
	_her.call(&"speak")
	_life.call(&"_say", _name(str(_her.get(&"id"))), World.line(str(_her.get(&"id")), key, _turn))
