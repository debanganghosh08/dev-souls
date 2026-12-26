extends Node
## W33. Who dances for the player, and with him, for DrawnLife: the women named in data/drawn.json `dancers`, in their
## hours, at most two at a time. One of them may ask him to dance with her; that ends with her arms round him, or with
## a short kiss when she would give one.

const Book := preload("res://scripts/systems/romance/drawn_book.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const HeartOpen := preload("res://scripts/systems/romance/heart_open.gd")
const Dancer := preload("res://scripts/systems/romance/dancer.gd")
const DanceTwo := preload("res://scripts/systems/romance/dance_two.gd")
const Pad := preload("res://scripts/ui/pad.gd")
const TICK := 0.5
## Metres from which she begins, and from which she can ask him.
const DANCES := Vector2(2.6, 9.0)
const ASKS := 3.4
const MOST := 2
## Seconds between two dances of one woman, and into a dance until she asks him.
const REST := 150.0
const ASKS_AFTER := 9.0

var _drawn: Node
var _life: Node
var _flags: Node
var _game: Node
var _world: World
var _ask: Node
var _clock: float = 0.0
var _danced: Dictionary = {} ## id -> the clock when she may dance again
var _asks: Dictionary = {} ## id -> the clock when she asks him
var _dancers: Array[Node] = []
var _two: Node


func setup(drawn: Node, life: Node, flags: Node, game: Node, world: World, ask: Node) -> void:
	name = "DrawnDances"
	_drawn = drawn
	_life = life
	_flags = flags
	_game = game
	_world = world
	_ask = ask
	set_process_unhandled_input(false)


## Somebody is dancing for him, or with him.
func busy() -> bool:
	return not _dancers.is_empty() or is_instance_valid(_two)


func start(player: Node3D, near: Array[Node3D]) -> void:
	if _dancers.size() >= MOST:
		return
	for who: Node3D in near:
		var id: String = str(who.get(&"id"))
		var row: Dictionary = Book.dancer(id)
		if row.is_empty() or World.far(who, player) > DANCES.y or World.far(who, player) < DANCES.x or float(_danced.get(id, 0.0)) > _clock or who.get(&"led") != "" or bool(who.get(&"_still")):
			continue
		if not Women.in_span(float(_game.time_of_day), float(row["hours"][0]), float(row["hours"][1])) or _no(player, who) != "" or not _world.sees(who, player) or WomanDay.rain_now(self) > Rules.WET:
			continue
		var dancer: Node = Dancer.begin(who, player, str(row["dance"]))
		if dancer == null:
			continue
		_danced[id] = _clock + REST
		_asks[id] = _clock + ASKS_AFTER
		_dancers.append(dancer)
		dancer.connect(&"over", _dance_over)
		add_child(dancer)
		_speak(who, Book.dance("start"))
		return


func _no(player: Node3D, her: Node3D) -> String:
	return str(_drawn.call(&"why_not", player, her, "dance"))


func _speak(who: Node3D, line: String) -> void:
	_drawn.call(&"speak", who, line)


## Every half second: ends what may not go on. True while the two of them dance: then nothing else happens.
func keep(player: Node3D) -> bool:
	_clock += TICK
	if is_instance_valid(_two):
		if _no(player, _two.her) != "":
			_two.call(&"part")
		return true
	_dancers = _dancers.filter(func(d: Variant) -> bool: return is_instance_valid(d) and not (d as Node).is_queued_for_deletion())
	for dancer: Node in _dancers:
		var her: Node3D = dancer.her
		if bool(dancer.call(&"is_ending")):
			continue
		if not is_instance_valid(her) or _no(player, her) != "":
			if is_instance_valid(her):
				_speak(her, Book.dance("stop"))
			dancer.call(&"finish")
			continue
		var id: String = str(her.get(&"id"))
		if bool(_ask.call(&"resting")) and float(_asks.get(id, INF)) <= _clock and World.far(her, player) < ASKS:
			_asks.erase(id)
			dancer.waits = true
			_ask.call(&"offer", her, "dance")
		elif _ask.call(&"with") != her:
			dancer.waits = false
	return false


func _dance_over(her: Node3D) -> void:
	if is_instance_valid(her) and is_inside_tree() and not is_instance_valid(_two):
		var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
		_speak(her, Book.dance("bow" if player != null and World.far(her, player) < 8.0 else "late"))
		var her_npc: CastNpc = her as CastNpc
		her_npc.take_round(Rules.from_nearest(her_npc.stops_now(), her.global_position), false)


## He took her hand (from a dare or from her dance): the two of them.
func dance_with(her: Node3D) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var id: String = str(her.get(&"id"))
	_two = DanceTwo.begin(her, player) if player != null and _no(player, her) == "" else null
	if _two == null:
		_life.call(&"_say", str(Women.of(id).get("name", "")), str(_life.call(&"_plain", "no_room")))
		return
	for dancer: Node in _dancers:
		if is_instance_valid(dancer) and dancer.her == her:
			dancer.call(&"hand_over")
	_two.connect(&"over", _two_over.bind(weakref(her)))
	add_child(_two)
	set_process_unhandled_input(true)
	_speak(her, Book.dance("with"))
	_world.prompt(Book.said("part") % Pad.label(HeartOpen.KIND_NO))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(HeartOpen.KIND_NO) and is_instance_valid(_two):
		get_viewport().set_input_as_handled()
		_two.call(&"part")


func _two_over(whole: bool, ref: WeakRef) -> void:
	set_process_unhandled_input(false)
	_two = null
	if not is_inside_tree():
		return
	_world.prompt("")
	var her: Node3D = ref.get_ref() as Node3D
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if her == null or player == null:
		return
	var id: String = str(her.get(&"id"))
	_danced[id] = _clock + REST
	var dare: bool = Book.dare_of(id) == "dance"
	if not whole:
		_speak(her, Book.pick(Book.data()["dares"]["dance"]["lost"]) if dare and not Book.has(_flags, "dared", id) else Book.dance("late"))
		return
	Book.mark(_flags, "danced", id)
	if dare:
		Book.mark(_flags, "dared", id)
	# a kiss if she would give one, else her arms round him
	var kind: String = "kiss" if Book.willing(_flags, id) else "hug"
	if str(_drawn.call(&"why_not", player, her, kind)) == "":
		_ask.call(&"offer", her, kind, Book.dance("after"))
