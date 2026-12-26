extends Node
## W33. The women of the Vale notice the player: whoever is near and sees him turns her head after him, some put their
## hair straight or wave or nudge a friend, one at a time has a word for him or for another about him, one at a time walks
## up (drawn_ask.gd), and some dance (drawn_dances.gd). HeartLife calls tick() on its own half-second; nothing here runs every
## frame. No flirting, no visit and no dance with a child within 14 m or an enemy within 30 m: W27's limits.

const Book := preload("res://scripts/systems/romance/drawn_book.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Ask := preload("res://scripts/systems/romance/drawn_ask.gd")
const Regard := preload("res://scripts/systems/romance/regard.gd")
const Dances := preload("res://scripts/systems/romance/drawn_dances.gd")
const TICK := 0.5
## Metres: looks, speaks in passing, sets out from; two friends stand this near one another.
const LOOKS := 12.0
const SPEAKS := 6.0
const COMES := Vector2(3.5, 13.0)
const FRIENDS := 3.2
const MOST_LOOK := 6
## Seconds: between two lines of anybody's, two of one woman's, two pairs talking.
const QUIET := Vector2(9.0, 15.0)
const HER_REST := 50.0
const GOSSIP_REST := 45.0
const ANSWERS := 3.2
const GESTURE_REST := 24.0

var _life: Node
var _flags: Node
var _game: Node
var _world: World
var _ask: Ask
var _panel: Node
var _clock: float = 0.0
var _since: float = 45.0
var _quiet: float = 4.0
var _gossip: float = 12.0
var _looks: Dictionary = {} ## id -> Regard
var _said: Dictionary = {} ## id -> the clock when she may speak again; the same for a gesture
var _moved: Dictionary = {}
var _dances: Dances


func _ready() -> void:
	name = "DrawnLife"
	_life = get_parent()
	_flags = get_node_or_null(^"/root/Flags")
	_game = get_node_or_null(^"/root/Game")
	_world = World.new()
	add_child(_world)
	_ask = Ask.new()
	add_child(_ask)
	_ask.setup(self, _life, _flags, _game, _world)
	_dances = Dances.new()
	add_child(_dances)
	_dances.setup(self, _life, _flags, _game, _world, _ask)
	if _flags != null:
		_flags.flag_set.connect(_on_flag)


## A walk they took together, and a kiss given in a talk, are remembered past the day.
func _on_flag(flag: StringName) -> void:
	var text: String = String(flag)
	if text.begins_with("hday/walk/"):
		Book.mark(_flags, "walked", text.trim_prefix("hday/walk/"))
	elif text.begins_with("hday/kiss/"):
		Book.mark(_flags, "kissed", text.trim_prefix("hday/kiss/"))


func why_not(player: Node3D, her: Node3D, kind: String) -> String:
	return Book.why_not(_facts(player, her, kind))


func _facts(player: Node3D, her: Node3D, kind: String) -> Dictionary:
	var id: String = str(her.get(&"id"))
	var allowed: bool = not Tale.forgets(_flags, id) and (["talk", "terms", "dare"].has(kind) or bool(_life.call(&"allows", id, kind)))
	return _world.facts(player, her, _flags, _game, _since, allowed)


func tick(player: Node3D) -> void:
	if _flags == null or _game == null or _game.state != _game.State.PLAYING:
		return
	_clock += TICK
	_since += TICK
	_quiet -= TICK
	_gossip -= TICK
	_hear_panel()
	var around: Array[Node3D] = _around(player)
	var near: Array[Node3D] = around.slice(0, MOST_LOOK).filter(func(who: Node3D) -> bool: return _world.sees(who, player))
	_look(player, near)
	if _dances.keep(player):
		_since = 0.0
		return
	if bool(_life.get(&"_busy")) or not _ask.resting() or bool((_life.get(&"_bout") as Node).call(&"fighting")) or not get_tree().get_nodes_in_group(&"embraces").is_empty():
		_since = 0.0 # the next one waits her turn from the end of this
		return
	var open: Node = _life.get_node_or_null(^"HeartOpen")
	if open != null and int(open.get(&"_mode")) != 0:
		_since = 0.0
		return
	_dances.start(player, around)
	if near.is_empty() or _limits(player, near[0]) != "":
		return
	if (not _dances.busy() and _visit(player, near)) or _quiet > 0.0: # nobody walks into another's dance
		return
	if not _chat(player, near):
		_bark(player, near)


## The grown women near by who are up and about, the nearest first.
func _around(player: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var hour: float = float(_game.time_of_day)
	for who: Node3D in _world.people():
		if not who is CastNpc or not who.visible or bool(who.get(&"gone")) or World.far(who, player) > LOOKS or absf(who.global_position.y - player.global_position.y) > 4.0:
			continue
		var id: String = str(who.get(&"id"))
		if Book.ease_of(id) != "" and Heart.courtable(id) and not Women.asleep((who as CastNpc).person, hour) and who.call(&"model") != null:
			out.append(who)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return World.far(a, player) < World.far(b, player))
	return out


## "" when nothing stands in the way of a word or a dance: no child about, no enemy, he is not riding, swimming or hurt.
func _limits(player: Node3D, her: Node3D) -> String:
	return Book.why_not(_facts(player, her, "talk")) if not Rules.in_swimwear((her.get(&"person") as Dictionary).get("look", {})) else _calm(player, her)


func _calm(player: Node3D, her: Node3D) -> String:
	if not is_instance_valid(her):
		return "gone"
	var f: Dictionary = _facts(player, her, "talk")
	f["swimwear"] = false
	return Book.why_not(f)


func _look(player: Node3D, near: Array[Node3D]) -> void:
	var now: Dictionary = {}
	for who: Node3D in near:
		var id: String = str(who.get(&"id"))
		if _ask.with() == who or who.get(&"led") != "":
			continue # she looks at him with the whole of her
		var look: SkeletonModifier3D = Regard.on(who.call(&"model") as Node3D, player)
		if look == null:
			continue
		now[id] = look
		_smile(who, true)
		if float(_moved.get(id, 0.0)) <= _clock and not _looks.has(id) and _limits(player, who) == "" and randf() < 0.7:
			_moved[id] = _clock + GESTURE_REST
			_gesture(who, look, near)
	for id: String in _looks:
		if now.has(id):
			continue
		if is_instance_valid(_looks[id]):
			(_looks[id] as SkeletonModifier3D).set(&"wanted", 0.0)
		var cast: Node = (_life.get_parent() as Node).get_parent()
		_smile(cast.get_node_or_null("Npc_" + id) as Node3D if cast != null else null, false)
	_looks = now


# Only the six have a face that smiles (hero_life.gd reads this); the others say it with the head and the hand.
func _smile(who: Node3D, on: bool) -> void:
	var model: Node3D = who.call(&"model") as Node3D if who != null and who.has_method(&"model") else null
	if model != null and not bool(who.get(&"_attending")):
		model.set_meta(&"talking", on)


func _gesture(who: Node3D, look: SkeletonModifier3D, near: Array[Node3D]) -> void:
	for friend: Node3D in near:
		if friend != who and World.far(friend, who) < 1.7:
			look.call(&"gesture", "nudge")
			return
	match Heart.temper(str(who.get(&"id"))):
		"bold", "warm":
			look.call(&"gesture", "wave" if randf() < 0.6 else "hair")
		_:
			look.call(&"gesture", "hair" if randf() < 0.75 else "wave")


# --- words in passing

func speak(who: Node3D, line: String) -> void:
	if line == "" or not is_instance_valid(who):
		return
	who.call(&"speak")
	_life.call(&"_say", str((who as CastNpc).person.get("name", "")), line)
	_said[str(who.get(&"id"))] = _clock + HER_REST
	_quiet = randf_range(QUIET.x, QUIET.y)


func _bark(player: Node3D, near: Array[Node3D]) -> void:
	for who: Node3D in near:
		var id: String = str(who.get(&"id"))
		if World.far(who, player) > SPEAKS or float(_said.get(id, 0.0)) > _clock or who.get(&"led") != "":
			continue
		var line: String = Book.deed(_flags) if Heart.level(_flags, id) < Heart.BELOVED and randf() < 0.3 else ""
		if line == "":
			line = Book.bark(_flags, id, Heart.temper(id), 0 if Tale.forgets(_flags, id) else Heart.level(_flags, id))
		speak(who, line)
		return


## Two who stand together speak of him: the one, and after a moment the other.
func _chat(player: Node3D, near: Array[Node3D]) -> bool:
	if _gossip > 0.0:
		return false
	for one: Node3D in near:
		for two: Node3D in near:
			if one == two or World.far(one, two) > FRIENDS or World.far(one, player) < 2.5 or one.get(&"led") != "" or two.get(&"led") != "":
				continue
			var said: Array = Book.gossip(_flags)
			if said.size() < 2:
				return false
			_gossip = GOSSIP_REST
			speak(one, str(said[0]))
			get_tree().create_timer(ANSWERS).timeout.connect(_answer.bind(weakref(two), str(said[1])))
			return true
	return false


func _answer(two: WeakRef, line: String) -> void:
	var who: Node3D = two.get_ref() as Node3D
	if is_inside_tree() and who != null and _game.state == _game.State.PLAYING and _ask.resting():
		speak(who, line)


## He took her hand (from a dare or from her dance).
func dance_with(her: Node3D) -> void:
	_dances.dance_with(her)


# --- she walks up

func _visit(player: Node3D, near: Array[Node3D]) -> bool:
	if _since < Book.GAP or randf() > 0.4:
		return false
	var her: Node3D = null
	var why: String = ""
	for who: Node3D in near:
		var id: String = str(who.get(&"id"))
		var away: float = World.far(who, player)
		var kind: String = Book.next(_flags, id, Heart.level(_flags, id))
		if kind == "" or away < COMES.x or away > COMES.y or who.get(&"led") != "" or bool(who.get(&"_still")):
			continue
		# whoever knows him already and has something to ask goes before a new face
		if (her == null or why == "talk" and kind != "talk") and Book.why_no_visit(_facts(player, who, kind)) == "":
			her = who
			why = kind
	if her == null:
		return false
	_since = 0.0
	_quiet = QUIET.y
	_ask.visit(her, why)
	return true


# The talk panel is found once; when a talk with one of them ends well she may not want to leave it at that.
func _hear_panel() -> void:
	if is_instance_valid(_panel):
		return
	var hud: Node = get_tree().get_first_node_in_group(&"hud")
	_panel = hud.call(&"talk_panel") as Node if hud != null and hud.has_method(&"talk_panel") else null
	if _panel != null:
		_panel.connect(&"closed", _talk_over)


func _talk_over() -> void:
	var who: Node3D = _panel.call(&"speaker") as Node3D
	if who == null or not who is CastNpc:
		return
	_since = minf(_since, Book.GAP * 0.5)
	get_tree().create_timer(0.7).timeout.connect(_and_then.bind(weakref(who)))


func _and_then(ref: WeakRef) -> void:
	var who: Node3D = ref.get_ref() as Node3D
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D if is_inside_tree() else null
	if who == null or player == null or not _ask.resting() or bool(_life.get(&"_busy")) or not get_tree().get_nodes_in_group(&"embraces").is_empty():
		return
	var id: String = str(who.get(&"id"))
	var kind: String = Book.next(_flags, id, Heart.level(_flags, id))
	if ["cheek", "dare"].has(kind) and World.far(who, player) < Ask.LEAVES and why_not(player, who, kind) == "":
		_ask.offer(who, kind)


func _exit_tree() -> void:
	for id: String in _looks:
		if is_instance_valid(_looks[id]):
			(_looks[id] as SkeletonModifier3D).set(&"wanted", 0.0)
