extends Node
## W33. One woman walks up to the player of her own accord, for DrawnLife: she comes, says why, and puts one thing to him
## (a talk, a kiss on the cheek, a kiss, a dare, or a hard woman's no with what would change it). K takes it, N is a kind
## no, and no answer sends her smiling on her way; neither no nor silence is written down. HeartOpen does the same for
## a beloved and stands down while this goes on, so there is only ever one of them, one prompt and one key.

const Book := preload("res://scripts/systems/romance/drawn_book.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const HeartOpen := preload("res://scripts/systems/romance/heart_open.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Dare := preload("res://scripts/systems/romance/dare.gd")
const Pad := preload("res://scripts/ui/pad.gd")
enum Mode { REST, COMING, ASKING, DARING, HELD, PAUSE }
const EVERY := 0.4
const ASK_SEC := 11.0
const LEAVES := 4.5
## After a dare is won she draws breath, and then she keeps her word.
const BREATH := 2.6

var world: World
var _life: Node
var _drawn: Node
var _flags: Node
var _game: Node
var _mode: Mode = Mode.REST
var _her: Node3D
var _kind: String = ""
var _left: float = 0.0
var _tick: float = 0.0
var _dare: Dare


func setup(drawn: Node, life: Node, flags: Node, game: Node, seen: World) -> void:
	name = "DrawnAsk"
	_drawn = drawn
	_life = life
	_flags = flags
	_game = game
	world = seen
	_listen(false)


func resting() -> bool:
	return _mode == Mode.REST


func with() -> Node3D:
	return _her if _mode != Mode.REST and is_instance_valid(_her) else null


func _listen(on: bool) -> void:
	set_process(on)
	set_process_unhandled_input(on)
	var open: Node = _life.get_node_or_null(^"HeartOpen")
	if open == null:
		return
	open.set_process(not on)
	open.set_process_unhandled_input(not on)
	if on:
		(open.get(&"_world") as World).prompt("")
	else: # a beloved does not come running the moment another has left
		open.set(&"_since", minf(float(open.get(&"_since")), Rules.OFFER_GAP - 60.0))


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _id() -> String:
	return str(_her.get(&"id"))


## She sets out for him.
func visit(her: Node3D, kind: String) -> void:
	_her = her
	_kind = kind
	_mode = Mode.COMING
	_left = HeartOpen.WALK_SEC
	_tick = 0.0
	(her as CastNpc).coming = true
	_listen(true)
	_say(Book.ask(_id(), Heart.temper(_id()), "come"))


## She stands beside him already (a talk has just ended, or a dance) and has something to ask.
func offer(her: Node3D, kind: String, line: String = "") -> void:
	_her = her
	_kind = kind
	_listen(true)
	_ask(line)


func _ask(line: String = "") -> void:
	_mode = Mode.ASKING
	_left = ASK_SEC
	_tick = EVERY
	(_her as CastNpc).coming = false
	_her.call(&"attend", true)
	Book.did(_flags, _kind, _id())
	if line == "":
		match _kind:
			"dare":
				line = Book.pick(Book.data()["dares"][Book.dare_of(_id())]["ask"])
			"terms":
				line = Book.ask(_id(), Heart.temper(_id()), "come")
			"kiss":
				line = Book.ask_kiss(_flags, _id(), Heart.temper(_id()))
			"hug":
				line = Book.dance("after")
			"dance":
				line = Book.dance("ask")
			_:
				line = Book.ask(_id(), Heart.temper(_id()), _kind)
	_say(line)
	_prompt()


func _prompt() -> void:
	world.prompt(Book.said("offer") % [Pad.label(HeartOpen.TAKE), Book.said(_kind), Pad.label(HeartOpen.KIND_NO), Book.said("no")])


func _process(delta: float) -> void:
	if _mode == Mode.HELD:
		return
	var player: Node3D = _player()
	if player == null or not is_instance_valid(_her) or bool(_her.get(&"gone")):
		let_go()
		return
	if _game == null or _game.state != _game.State.PLAYING:
		return
	_left -= delta
	_tick -= delta
	if _tick <= 0.0:
		_tick = EVERY
		if not _still_may(player):
			return
		if _mode == Mode.COMING:
			_come(player)
			return
	match _mode:
		Mode.COMING:
			if _left <= 0.0:
				let_go()
		Mode.ASKING:
			if _left <= 0.0 or World.far(player, _her) > LEAVES:
				_say(Book.ask(_id(), Heart.temper(_id()), "silence"))
				let_go()
		Mode.PAUSE:
			if _left <= 0.0:
				_kind = "kiss"
				_ask()
		Mode.DARING:
			var how: String = _dare.step(delta, player.global_position, _her.global_position, -player.global_basis.z)
			if how != "":
				_dared(how == "won")


func _come(player: Node3D) -> void:
	var away: float = World.far(player, _her)
	if away > HeartOpen.LOSES:
		let_go()
	elif away <= HeartOpen.ARRIVED:
		_ask()
	else:
		var at: Vector3 = player.global_position
		var from: Vector3 = _her.global_position - at
		from.y = 0.0
		var to: Vector3 = at + from.normalized() * HeartOpen.STANDS
		(_her as CastNpc).take_round([[to.x, to.z, "Stand", 20.0, at.x, at.z]], false)


func _still_may(player: Node3D) -> bool:
	if _drawn.call(&"why_not", player, _her, _kind) == "":
		return true
	let_go()
	return false


func _unhandled_input(event: InputEvent) -> void:
	var yes: bool = event.is_action(HeartOpen.TAKE)
	if event.is_echo() or not event.is_pressed() or not (yes or event.is_action(HeartOpen.KIND_NO)) or _game == null or _game.state != _game.State.PLAYING:
		return
	if _mode != Mode.ASKING:
		return
	get_viewport().set_input_as_handled()
	world.prompt("")
	if yes:
		_take()
		return
	_say(Book.dance("no") if _kind == "dance" else Book.ask(_id(), Heart.temper(_id()), "no"))
	let_go()


func _take() -> void:
	var her: Node3D = _her
	match _kind:
		"talk":
			let_go()
			for hud: Node in get_tree().get_nodes_in_group(&"hud"):
				(hud.call(&"talk_panel") as Node).call(&"open", her)
		"terms":
			Book.mark(_flags, "told", _id())
			_say(Book.terms(_id(), _item))
			let_go()
		"dare" when Book.dare_of(_id()) != "dance":
			_mode = Mode.DARING
			_dare = Dare.new(Book.dare_of(_id()), _player().global_position, her.global_position)
			if _dare.kind == "jump" and _player().has_signal(&"jumped"):
				_player().connect(&"jumped", _dare.hop)
			world.prompt(Book.said(Book.dare_of(_id())))
		"dare", "dance":
			let_go()
			_drawn.call(&"dance_with", her)
		_:
			_embrace()


func _item(id: String) -> String:
	var bag: Node = get_node_or_null(^"/root/Inventory")
	return str((bag.call(&"definition", StringName(id)) as Dictionary).get("name", id.capitalize())).to_lower() if bag != null else id


func _dared(won: bool) -> void:
	world.prompt("")
	_dare = null
	_say(Book.pick(Book.data()["dares"][Book.dare_of(_id())]["won" if won else "lost"]))
	if not won: # she may be asked again tomorrow, and thinks no less of him
		let_go()
		return
	Book.mark(_flags, "dared", _id())
	_mode = Mode.PAUSE
	_left = BREATH


func _embrace() -> void:
	var id: String = _id()
	var held: Node3D = _life.call(&"embrace", _her, _kind, "") as Node3D
	if held == null:
		let_go()
		return
	Heart.once_today(_flags, "seen", id)
	_mode = Mode.HELD
	held.connect(&"ended", _after.bind(id, _kind))


## A kiss and a hug are what they are in a talk (W24: once a day, her favour, and who is jealous of it). A cheek is a
## smaller thing: a little warmth, and nobody's jealousy.
func _after(id: String, kind: String) -> void:
	if not is_inside_tree() or _flags == null:
		return
	_flags.set_flag(StringName("wooed/" + id))
	var change: int = 0
	if kind == "cheek":
		change = Heart.warm(_flags, id, 1) if Heart.once_today(_flags, "cheek", id) else 0
		Book.mark(_flags, "cheek", id)
	else:
		change = HeartOpen.reward(_flags, id, kind, _life)
		if kind == "kiss":
			Book.mark(_flags, "kissed", id)
	if change > 0:
		_life.call(&"_say", "", str((Heart.data().get("notes", {}) as Dictionary).get("heart_up", "%s")) % Heart.level_name(Heart.level(_flags, id)))
	elif is_instance_valid(_her) and kind != "hug":
		_say(Book.ask(id, Heart.temper(id), "yes"))
	let_go()


## She goes back to her own day, whatever it was that ended it.
func let_go() -> void:
	world.prompt("")
	if _mode == Mode.REST:
		return
	if is_instance_valid(_her):
		var her: CastNpc = _her as CastNpc
		her.take_round(Rules.from_nearest(her.stops_now(), her.global_position), false)
		her.coming = false
		her.attend(false)
	_mode = Mode.REST
	_kind = ""
	_dare = null
	_listen(false)


func _say(line: String) -> void:
	if line == "" or not is_instance_valid(_her):
		return
	_her.call(&"speak")
	_life.call(&"_say", str(Women.of(_id()).get("name", "")), line)
