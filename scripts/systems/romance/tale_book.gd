extends RefCounted
## W27-B. The long love stories (data/hearts/<id>.json), read and asked about: who has one, which scene comes next
## and whether it may be told now, how it ended, and what her own tale allows today. Flags only, no new field in the
## save: `heart/tale/<id>/<n>` told, `heart/tale/<id>/c/<key>` a choice made, `heart/tale/<id>/g/<n>` a place reached,
## `heart/tale/<id>/end/<together|parted>`, and `hday/told|chosen|tale/<id>` for the day. A new woman is a new file
## and her id in IDS; the women themselves are in the roster (tools/people/09_hearts.txt). Pure.

const DIR := "res://data/hearts/"
const IDS: Array[String] = ["aurora", "diya", "riya", "sophie", "maya", "elara"]
const BELOVED := 4
## What may pass between the player and a woman under a curse of forgetting on a day she has not chosen it: words, and
## once she has been told who they are to her a hand held and a walk. Never more, whatever other days have held.
const UNTOLD: Array[String] = ["compliment", "story"]
const TOLD: Array[String] = ["compliment", "story", "flirt", "tease", "walk", "hand"]
## Never while the curse holds: she would wake beside somebody she does not know.
const NEVER: Array[String] = ["evening", "home"]
## What is left between two who parted kindly.
const FRIENDS: Array[String] = ["compliment", "story", "tease"]

static var _books: Dictionary = {}


static func book(id: String) -> Dictionary:
	if not IDS.has(id):
		return {}
	if not _books.has(id):
		_books[id] = EnemyTable.read(DIR + id + ".json") if FileAccess.file_exists(DIR + id + ".json") else {}
	return _books[id]


static func has(id: String) -> bool:
	return not book(id).is_empty()


static func scenes(id: String) -> Array:
	return book(id).get("scenes", [])


static func _is(flags: Node, key: String) -> bool:
	return flags != null and flags.has(StringName(key))


static func told(flags: Node, id: String) -> int:
	var at: int = 0
	while _is(flags, "heart/tale/%s/%d" % [id, at + 1]):
		at += 1
	return at


static func chose(flags: Node, id: String, key: String) -> bool:
	return _is(flags, "heart/tale/%s/c/%s" % [id, key])


## "" while it goes on, then "together" or "parted".
static func ending(flags: Node, id: String) -> String:
	for end: String in ["together", "parted"]:
		if _is(flags, "heart/tale/%s/end/%s" % [id, end]):
			return end
	return ""


## The scene that comes next, whether or not it may be told yet; {} when all is told.
static func coming(flags: Node, id: String) -> Dictionary:
	var at: int = told(flags, id)
	return scenes(id)[at] if at < scenes(id).size() and ending(flags, id) == "" else {}


static func running(flags: Node, id: String) -> bool:
	return not coming(flags, id).is_empty()


static func in_hours(scene: Dictionary, hour: float) -> bool:
	var span: Array = scene.get("hours", [])
	if span.size() != 2:
		return true
	var from: float = float(span[0])
	var to: float = float(span[1])
	return hour >= from and hour < to if from < to else hour >= from or hour < to


## The next scene when it may be told now: one a day, at its hour, when she is fond enough and the errand is done.
static func ready(flags: Node, id: String, level: int, hour: float) -> Dictionary:
	var scene: Dictionary = coming(flags, id)
	if scene.is_empty() or _is(flags, "hday/tale/" + id) or level < int(scene.get("level", 0)) or not in_hours(scene, hour):
		return {}
	if has_sign(flags, id) and cursed(flags, id) and not _is(flags, "hday/chosen/" + id):
		return {} # a day she has not chosen is not one to go on with it
	if scene.has("goal") and not _is(flags, "heart/tale/%s/g/%d" % [id, int(scene["n"])]):
		return {}
	if scene.has("needs") and not _is(flags, str(scene["needs"])):
		return {} # her short story of the roster comes first (W29)
	return scene


# --- W29: errands in several places, and words that remember

## Which place of the coming errand is next, counted from 0; -1 when all of them were found, or it has none.
static func stop(flags: Node, id: String) -> int:
	var scene: Dictionary = coming(flags, id)
	var stops: Array = (scene.get("goal", {}) as Dictionary).get("stops", [])
	for i: int in stops.size():
		if not _is(flags, stop_flag(id, int(scene["n"]), i)):
			return i
	return -1


static func stop_flag(id: String, n: int, at: int) -> String:
	return "heart/tale/%s/s/%d/%d" % [id, n, at + 1]


## How she begins `scene`: coloured by what was chosen before (`hail_or`: [a remembered thing or a flag, the words]).
static func hail_of(flags: Node, id: String, scene: Dictionary) -> String:
	for way: Array in scene.get("hail_or", []):
		if chose(flags, id, str(way[0])) or _is(flags, str(way[0])):
			return str(way[1])
	return str(scene.get("hail", ""))


## The step a scene goes on from once its bout has been fought (`bout`: BoutLife writes how it went), else "".
static func fought(flags: Node, id: String, scene: Dictionary) -> String:
	for how: String in ["won", "lost", "drawn"]:
		if scene.has("bout") and chose(flags, id, "bout_" + how):
			return str((scene["bout"] as Dictionary)["to"])
	return ""


## What she says while the next scene is not yet: where the errand goes on, or, once it is done, `back`.
static func waiting(flags: Node, id: String) -> String:
	var scene: Dictionary = coming(flags, id)
	var goal: Dictionary = scene.get("goal", {})
	var at: int = stop(flags, id)
	if at > 0:
		return str((goal["stops"] as Array)[at].get("wait", scene.get("wait", "")))
	var done: bool = _is(flags, "heart/tale/%s/g/%d" % [id, int(scene.get("n", 0))])
	if goal.has("stops") and at < 0 and not done:
		return str(goal.get("wait", scene.get("wait", "")))
	return str(scene["back"]) if done and scene.has("back") else str(scene.get("wait", ""))


# --- she who forgets

## A curse takes each day from her at first light, and it has not been ended.
static func cursed(flags: Node, id: String) -> bool:
	return bool(book(id).get("forgets", false)) and not chose(flags, id, "cured") and ending(flags, id) != "parted"


## She does not know the player this morning, and nobody has told her yet.
static func forgets(flags: Node, id: String) -> bool:
	return cursed(flags, id) and told(flags, id) >= 2 and not _is(flags, "hday/told/" + id) and not _is(flags, "hday/tale/" + id)


## Whether she has left herself a sign to find, so that a day can be chosen at all.
static func has_sign(flags: Node, id: String) -> bool:
	return chose(flags, id, "sign")


## Whether her own tale lets `what` happen today. Whoever has no tale, or has ended it together, is asked nothing.
static func allows(flags: Node, id: String, what: String) -> bool:
	if not has(id):
		return true
	if ending(flags, id) == "parted":
		return FRIENDS.has(what)
	if not cursed(flags, id):
		return true
	if NEVER.has(what):
		return false
	if _is(flags, "hday/chosen/" + id):
		return true
	return (TOLD if _is(flags, "hday/told/" + id) or (told(flags, id) < 2 and _is(flags, "hday/tale/" + id)) else UNTOLD).has(what)


## Before the day turns: one who cannot know that she was left alone does not cool for it, nor keep a jealousy.
static func before_dawn(flags: Node) -> void:
	if flags == null:
		return
	for id: String in IDS:
		if not cursed(flags, id):
			continue
		flags.set_flag(StringName("hday/seen/" + id))
		for flag: StringName in flags.all_flags():
			if String(flag).begins_with("heart/rival/%s/" % id):
				flags.clear_flag(flag)


## The words of her file for `part`/`key`, in turn; "" when she has none.
static func words(id: String, part: String, key: String, turn: int) -> String:
	var lines: Array = (book(id).get(part, {}) as Dictionary).get(key, [])
	return str(lines[posmod(turn, lines.size())]) if not lines.is_empty() else ""
