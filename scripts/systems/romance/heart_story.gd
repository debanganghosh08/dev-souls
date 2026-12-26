extends RefCounted
## W27-B. The runner of a long love story, for TalkHeart: when a scene may be told she begins it herself, the player
## goes along or says another time (which costs nothing), and what is chosen is kept only once the scene is over. Its
## answers are the page `h_tale`. For the one who forgets it also speaks each new morning: she is told or she is
## not, and only she decides, that day, whether it is a day for more than being told.

const Heart := preload("res://scripts/systems/romance/heart.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const PAGE := "h_tale"

## A test may settle what she decides this morning: 0 only to be told, 1 to choose; else it is hers (two in three).
static var decides: int = -1
static var _turns: int = 0

var done: bool = false
var _of: WeakRef
var _scene: Dictionary = {}
var _step: Dictionary = {}
## What has been chosen in this scene and is not yet written down.
var _held: Array[String] = []


func setup(of: RefCounted) -> void:
	_of = weakref(of)


func _page() -> RefCounted: # the TalkHeart
	return _of.get_ref() as RefCounted


func _talk() -> RefCounted:
	return _page().get(&"talk") as RefCounted


func _id() -> String:
	return str(_talk().get(&"id"))


func _flags() -> Node:
	return _talk().get(&"flags") as Node


func _open_page(on: bool) -> void:
	_talk().set(&"_menu", PAGE if on else "root")


func known() -> bool:
	return Tale.has(_id())


func running() -> bool:
	return known() and Tale.running(_flags(), _id())


func forgets() -> bool:
	return known() and Tale.forgets(_flags(), _id())


func _ready_scene() -> Dictionary:
	return Tale.ready(_flags(), _id(), Heart.level(_flags(), _id()), float(_talk().call(&"_hour")))


## Her first words, when she has something to begin; else `line` as it was.
func hail(line: String) -> String:
	if not known():
		return line
	_scene = _ready_scene()
	if _scene.is_empty():
		var turn: int = _next()
		var again: String = Tale.words(_id(), "greet", _stage(), turn / 2)
		return again if again != "" and turn % 2 == 0 else line
	_step = {}
	_held.clear()
	_open_page(true)
	var after: String = Tale.fought(_flags(), _id(), _scene)
	if after != "": # they have crossed blades over it, and go on from there
		return _enter(after)
	return Tale.hail_of(_flags(), _id(), _scene)


func _stage() -> String:
	var end: String = Tale.ending(_flags(), _id())
	if end != "":
		return "kept" if end == "together" and Tale.cursed(_flags(), _id()) else end
	return "told" if Tale.cursed(_flags(), _id()) and Tale.told(_flags(), _id()) >= 2 else ""


## The morning of one who has forgotten: a stranger's good day, and what the player makes of it.
func morning() -> String:
	_scene = {}
	_step = {}
	if not Heart.child_near:
		_open_page(true)
	return Tale.words(_id(), "dawn", "sign" if Tale.has_sign(_flags(), _id()) else "stranger", _next())


## "Tell me something true": the scene that is ready, or what it still waits for.
func from_menu() -> String:
	var line: String = hail("")
	return line if not _scene.is_empty() else Tale.waiting(_flags(), _id())


func choices() -> Array:
	if Heart.child_near:
		return [{"id": "tale_no", "text": _said("later")}]
	if _scene.is_empty():
		return [{"id": "tale_tell", "text": _said("tell")}, {"id": "tale_no", "text": _said("only_morning")}]
	if _step.is_empty():
		return [{"id": "tale", "text": str(_scene["ask"])}, {"id": "tale_no", "text": _said("later")}]
	var out: Array = []
	var ways: Array = _step.get("choices", [])
	for i: int in ways.size():
		var way: Dictionary = {"id": "tale:%d" % i, "text": str(ways[i]["text"])}
		if ways[i].has("bout"):
			out.push_front(way)
		else:
			out.append(way)
	return out


func takes(what: String) -> bool:
	return what.begins_with("tale")


func choose(what: String) -> String:
	done = false
	if what == "tale_no" or Heart.child_near:
		_open_page(false)
		return Tale.words(_id(), "says", "later", _next())
	if what == "tale_tell":
		return _tell()
	if _scene.is_empty():
		_open_page(false)
		return ""
	if what == "tale":
		return _enter("start")
	var ways: Array = _step.get("choices", [])
	var at: int = int(what.trim_prefix("tale:"))
	if at < 0 or at >= ways.size():
		return ""
	if ways[at].has("bout"): # not told but fought (W29): the talk ends here and is taken up again afterwards
		_open_page(false)
		_page().call(&"_does", {"bout": _id()})
		done = true
		return ""
	for key: String in ways[at].get("sets", []):
		_held.append(key)
	return _enter(str(ways[at]["to"]))


func _enter(step: String) -> String:
	var steps: Dictionary = _scene["steps"]
	for way: Array in (steps[step] as Dictionary).get("or", []):
		if _held.has(str(way[0])) or Tale.chose(_flags(), _id(), str(way[0])) or _flags().has(StringName(str(way[0]))):
			return _enter(str(way[1]))
	_step = steps[step]
	return str(_step["say"]) if _step.has("choices") else _finish()


## The scene is over: it is written down with what was chosen, she is a little warmer, and it may end in an embrace.
func _finish() -> String:
	var flags: Node = _flags()
	var id: String = _id()
	var n: int = int(_scene["n"])
	flags.set_flag(StringName("heart/tale/%s/%d" % [id, n]))
	Heart.once_today(flags, "tale", id)
	Heart.once_today(flags, "told", id)
	for key: String in _held:
		flags.set_flag(StringName("heart/tale/%s/c/%s" % [id, key]))
	for key: String in _step.get("sets", []):
		flags.set_flag(StringName("heart/tale/%s/c/%s" % [id, key]))
	if bool(_step.get("chosen", false)):
		Heart.once_today(flags, "chosen", id)
	if Heart.beats(flags, id) < Heart.BEAT_AT.size():
		flags.set_flag(StringName("heart/beat/%s/%d" % [id, Heart.beats(flags, id) + 1]))
	if _step.has("gives"):
		_talk().call(&"_hand_over", str(_step["gives"]))
	if _step.has("mark"):
		_talk().call(&"_mark", str(_step["mark"]))
	_page().call(&"_warm", 1)
	_page().call(&"_does", {"lore": str(_scene["title"])})
	_open_page(false)
	var end: String = str(_step.get("end", ""))
	if end != "":
		_end(end)
	var line: String = str(_step["say"])
	var kind: String = str(_step.get("embrace", ""))
	if kind == "" or Heart.level(flags, id) < int(Heart.ASK[kind]) or not Tale.allows(flags, id, kind):
		return line
	done = true
	_page().call(&"_does", {"embrace": kind, "line": line})
	return ""


func _end(how: String) -> void:
	var flags: Node = _flags()
	var id: String = _id()
	flags.set_flag(StringName("heart/tale/%s/end/%s" % [id, how]))
	if how == "together":
		return
	# parted with love: friends, and nobody's jealousy
	if Heart.partner(flags) == id:
		Heart.set_partner(flags, "")
		_page().call(&"_does", {"home_end": id})
	flags.clear_flag(StringName("wooed/" + id))
	Heart.set_level(flags, id, Heart.FRIEND)


# --- each new day of the one who forgets

func _tell() -> String:
	var flags: Node = _flags()
	Heart.once_today(flags, "told", _id())
	_open_page(false)
	if not Tale.has_sign(flags, _id()):
		return _and_then(Tale.words(_id(), "dawn", "believes", _next()))
	# a letter in her own hand can tell her what was; what today is she says herself, and some days she says no
	var chooses: bool = decides == 1 if decides >= 0 else randi() % 3 != 0
	if chooses:
		Heart.once_today(flags, "chosen", _id())
	return _and_then(Tale.words(_id(), "dawn", "chooses" if chooses else "only_told", _next()))


func _and_then(line: String) -> String:
	return line if _ready_scene().is_empty() else line + "\n" + hail("")


## What she says to something her tale does not let happen today; "" when it does.
func no_to(what: String) -> String:
	if not known() or Tale.allows(_flags(), _id(), what):
		return ""
	var line: String = Tale.words(_id(), "not_today", what, _next())
	if Tale.ending(_flags(), _id()) == "parted":
		line = Tale.words(_id(), "says", "parted", _next())
	return line if line != "" else Tale.words(_id(), "not_today", "any", _next())


func _said(key: String) -> String:
	return str((Tale.book(_id()).get("menu", {}) as Dictionary).get(key, key.capitalize()))


static func _next() -> int:
	_turns += 1
	return _turns
