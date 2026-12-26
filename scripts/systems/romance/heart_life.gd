extends Node
## W24-R. What courtship asks of the world, for People (it is a child of it): the day turning over for the heart
## (what may happen once a day, and who was not seen), her favour kept on the player until dawn and given back after
## a load, the warmth of a hug, a partner's day moved into the player's house, a walk and an evening behind the dark,
## and whether a child is within earshot (then nothing of courtship is offered: W24-F puts children in the group
## "children"). Everything it remembers is a flag.

const Heart := preload("res://scripts/systems/romance/heart.gd")
const Home := preload("res://scripts/systems/romance/home.gd")
const Embrace := preload("res://scripts/systems/romance/embrace.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const HeartOpen := preload("res://scripts/systems/romance/heart_open.gd")
const HeartWalk := preload("res://scripts/systems/romance/heart_walk.gd")
const Couples := preload("res://scripts/systems/romance/couples.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const TaleLife := preload("res://scripts/systems/romance/tale_life.gd")
const BoutLife := preload("res://scripts/systems/romance/bout_life.gd")
const DrawnLife := preload("res://scripts/systems/romance/drawn_life.gd")
const GROUP := &"heart_life"
const CHILDREN := &"children"
const EARSHOT := 14.0
const HAIL := 5.0
const MORNING: Array[float] = [6.5]
## Hours a walk takes: less than a rest, so the world is not set back as it is at a fire.
const WALK_HOURS := 0.3
const UNTIL_DAWN := 86400.0

var _flags: Node
var _game: Node
var _save: Node
var _hours: float = -1.0
var _check: float = 0.5
var _busy: bool = false
var _bout: BoutLife
var _drawn: DrawnLife


func _ready() -> void:
	add_to_group(GROUP)
	_flags = get_node_or_null(^"/root/Flags")
	_game = get_node_or_null(^"/root/Game")
	_save = get_node_or_null(^"/root/SaveGame")
	Heart.ensure_items(get_node_or_null(^"/root/Inventory"))
	Home.apply(_flags)
	# W27-A: love in the open, and the couples of the Vale
	add_child(HeartOpen.new())
	add_child(Couples.new())
	# W27-B: what the long stories ask of the world
	add_child(TaleLife.new())
	_bout = BoutLife.new()
	add_child(_bout)
	# W33: who notices him, walks up and dances
	_drawn = DrawnLife.new()
	add_child(_drawn)
	if _game != null:
		_hours = float(_game.time_of_day)
		_game.time_changed.connect(_on_time_changed)
	if _save != null:
		_save.loaded.connect(_on_loaded)
	if _flags != null:
		_flags.flag_set.connect(_on_flag_set)


func _exit_tree() -> void:
	Home.restore()
	Heart.child_near = false


func _on_time_changed(hours: float) -> void:
	if Trust.crossed_dawn(_hours, hours):
		Tale.before_dawn(_flags)
		for id: String in Heart.new_day(_flags):
			_flags.set_flag(StringName("heart/cooled/" + id))
	_hours = hours


func _on_loaded() -> void:
	Home.apply(_flags)
	_check = 0.0


func _on_flag_set(flag: StringName) -> void:
	var text: String = String(flag)
	if text.begins_with("saved/"):
		Heart.warm(_flags, text.trim_prefix("saved/"), 2)
	elif text.begins_with("favour/") and text.ends_with("/done"):
		Heart.warm(_flags, text.get_slice("/", 1), 1)


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.5
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	var near: bool = false
	for child: Node in get_tree().get_nodes_in_group(CHILDREN):
		var body: Node3D = child as Node3D
		if body != null and body.is_inside_tree() and body.global_position.distance_to(player.global_position) < EARSHOT:
			near = true
	Heart.child_near = near
	if near:
		get_tree().call_group(Embrace.GROUP, &"part")
	_keep_favour(player)
	_hail(player)
	_drawn.tick(player)


# --- her favour, and the warmth of a hug

func _gear(player: Node) -> Node:
	return player.call(&"get_gear") as Node if player != null and player.has_method(&"get_gear") else null


func _favour_of_today() -> String:
	for flag: StringName in _flags.all_flags() if _flags != null else []:
		if String(flag).begins_with("hday/favour/"):
			return String(flag).trim_prefix("hday/favour/")
	return ""


## Her kiss leaves a blessing that lasts until dawn. One at a time: the last kiss is the one carried.
func favour(id: String) -> String:
	var gift: Dictionary = Heart.favour(id)
	if _flags == null or gift.is_empty():
		return ""
	var was: String = _favour_of_today()
	if was != "" and was != id:
		_flags.clear_flag(StringName("hday/favour/" + was))
	_flags.set_flag(StringName("hday/favour/" + id))
	var gear: Node = _gear(get_tree().get_first_node_in_group(&"player"))
	if gear != null and gear.has_method(&"_run"):
		gear.call(&"_run", StringName("favour_" + str(gift["id"])), &"favour", UNTIL_DAWN, gift.get("effects", {}))
	return str(gift.get("name", ""))


# After a load the flag is there and the blessing is not; after dawn it is the other way about.
func _keep_favour(player: Node3D) -> void:
	var gear: Node = _gear(player)
	if gear == null or not gear.has_method(&"_run") or not gear.has_method(&"running"):
		return
	var id: String = _favour_of_today()
	var left: float = float(gear.call(&"running", &"favour"))
	if id != "" and left <= 0.0:
		var gift: Dictionary = Heart.favour(id)
		gear.call(&"_run", StringName("favour_" + str(gift.get("id", ""))), &"favour", UNTIL_DAWN, gift.get("effects", {}))
	elif id == "" and left > 1.0:
		gear.call(&"_run", &"heart_warmth", &"favour", 0.05, {})


## A hug: strength back at once, and what heals does a little more for a minute.
func warmth() -> void:
	var player: Node = get_tree().get_first_node_in_group(&"player")
	var spec: Dictionary = Heart.data().get("warmth", {})
	if player == null:
		return
	if player.has_method(&"heal"):
		player.call(&"heal", float(spec.get("heal", 15.0)))
	if player.has_method(&"get_stamina") and player.call(&"get_stamina") != null:
		player.call(&"get_stamina").call(&"reset")
	var gear: Node = _gear(player)
	if gear != null and gear.has_method(&"_run"):
		gear.call(&"_run", &"heart_warmth", &"warmth", float(spec.get("seconds", 60.0)), spec.get("effects", {}))


# --- what a conversation asks for once the panel has closed

## Whether her own tale lets `what` happen today: a woman who has forgotten the player is asked for nothing.
func allows(id: String, what: String) -> bool:
	return Tale.allows(_flags, id, what)


## The moment itself, or null where it may not be.
func embrace(who: Node3D, kind: String, line: String) -> Node3D:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if Heart.child_near or who == null or not is_instance_valid(who) or not Heart.courtable(str(who.get(&"id"))):
		return null
	if not allows(str(who.get(&"id")), kind) or Rules.in_swimwear((who.get(&"person") as Dictionary).get("look", {})):
		return null
	var held: Node3D = Embrace.begin(player, who, kind, line)
	if held == null:
		_say(_name(str(who.get(&"id"))), _plain("no_room"))
	return held


## W29. A scene that is fought and not told: a bout to a yield.
func bout(who: Node3D, id: String) -> void:
	_bout.begin(who, id)


func walk(id: String, line: String, after: String) -> void:
	_say(_name(id), line)
	_behind_dark(_walked.bind(id), id, after)


## An evening with a beloved: the screen goes dark, it is morning, and she has a word. Nothing between is shown or told.
func evening(id: String, line: String, after: String) -> void:
	if Heart.child_near or Heart.level(_flags, id) < int(Heart.ASK["evening"]) or not allows(id, "evening"):
		return
	_say(_name(id), line)
	_behind_dark(_slept, id, after)


## The walk ends in one of the places of the heart, when there is one near: then she has a line of that place.
func _walked(id: String) -> String:
	if _game != null:
		_game.advance_time(WALK_HOURS)
	return HeartWalk.arrive(self, _flags, _game, get_tree().get_first_node_in_group(&"player") as Node3D, id)


func _slept() -> void:
	if _game != null:
		_game.advance_time(RestFire.next_stop(float(_game.time_of_day), MORNING, 0.5))
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player != null and player.has_method(&"heal"):
		player.call(&"heal", 9999.0)
	if _save != null:
		_save.request_autosave()


func _behind_dark(work: Callable, id: String, after: String) -> void:
	if _busy:
		return
	var huds: Array[Node] = get_tree().get_nodes_in_group(&"hud")
	if huds.is_empty():
		work.call()
		return
	_busy = true
	huds[0].call(&"through_dark", _in_the_dark.bind(work, id, after))


func _in_the_dark(work: Callable, id: String, after: String) -> void:
	var said: Variant = work.call()
	after = str(said) if said is String and said != "" else after
	_busy = false
	# said once the light is back
	get_tree().create_timer(1.9).timeout.connect(_say.bind(_name(id), after))


## The flags have changed who lives in the player's house: her day is moved there, or given back.
func home_changed() -> void:
	Home.apply(_flags)
	if _save != null:
		_save.request_autosave()


# A partner at home has a word for the player coming in, once a day, without being asked.
func _hail(player: Node3D) -> void:
	var id: String = Heart.partner(_flags)
	if id == "" or _game == null or _game.state != _game.State.PLAYING or Heart.did_today(_flags, "greet", id):
		return
	var cast: Node = get_parent().get_parent() if get_parent() != null else null
	var her: Node3D = cast.get_node_or_null("Npc_" + id) as Node3D if cast != null else null
	if her == null or her.global_position.distance_to(player.global_position) > HAIL:
		return
	Heart.once_today(_flags, "greet", id)
	Heart.once_today(_flags, "seen", id)
	var lines: Array = ((Heart.data().get("lines", {}) as Dictionary).get(Heart.temper(id), {}) as Dictionary).get("greet_home", [])
	if not lines.is_empty():
		_say(_name(id), str(lines[randi() % lines.size()]))


func _plain(key: String) -> String:
	var lines: Array = (Heart.data().get("plain", {}) as Dictionary).get(key, [])
	return str(lines[0]) if not lines.is_empty() else ""


func _name(id: String) -> String:
	return str(Women.of(id).get("name", ""))


func _say(speaker: String, line: String) -> void:
	if line == "":
		return
	for hud: Node in get_tree().get_nodes_in_group(&"hud"):
		hud.call(&"say", speaker, line)
