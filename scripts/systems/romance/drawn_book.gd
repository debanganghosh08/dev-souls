extends RefCounted
## W33. Who is drawn to the player and how she is won, read from data/drawn.json, as plain rules over the flags, so that
## a test can ask them without a world. Every woman has an `ease`: smitten makes the first move, playful wants a dare
## or a dance first, hard says no, says why, and means it: `way` is what changes it. Everything remembered is a flag:
## drawn/cheek|dared|told|gave|walked|kissed|danced/<id>, and hday/drawn_<kind>/<id> for once a day. A no writes nothing.

const Trust := preload("res://scripts/systems/people/trust.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const DATA := "res://data/drawn.json"
const SMITTEN := "smitten"
const PLAYFUL := "playful"
const HARD := "hard"
## How well she must know the player when the way to her is "days".
const DAYS := 3
const GROWN := 25
const BELOVED := 4
const GREAT_ONES: Array[StringName] = [&"boss_unlaid_down", &"boss_keel_down", &"boss_weaver_down"]
## Seconds of play between two women walking up of their own accord.
const GAP := 75.0
## Lines said lately, by anybody: none of them comes again so soon.
const REMEMBERS := 14

static var _data: Dictionary = {}
static var _lately: Array[String] = []


static func data() -> Dictionary:
	if _data.is_empty():
		_data = EnemyTable.read(DATA)
	return _data


static func _of(part: String, id: String) -> String:
	return str((data().get(part, {}) as Dictionary).get(id, ""))


## "" for whoever has no age written down, or one under GROWN: she is drawn to nobody.
static func ease_of(id: String) -> String:
	return _of("ease", id) if int((data().get("age", {}) as Dictionary).get(id, 0)) >= GROWN else ""


## What changes a hard woman's mind: gift, favour, walk, days, deed, or tale (one of the six: her own long story).
static func way_of(id: String) -> String:
	return _of("way", id)


static func dare_of(id: String) -> String:
	return _of("dare", id)


## The gift she asks for by name: one of those the talk offers first when it is carried.
static func gift_of(id: String) -> String:
	return _of("gift", id)


static func dancer(id: String) -> Dictionary:
	return (data().get("dancers", {}) as Dictionary).get(id, {})


static func has(flags: Node, what: String, id: String) -> bool:
	return flags != null and flags.has(StringName("drawn/%s/%s" % [what, id]))


static func mark(flags: Node, what: String, id: String) -> void:
	if flags != null:
		flags.set_flag(StringName("drawn/%s/%s" % [what, id]))


static func kissed(flags: Node, id: String) -> bool:
	return has(flags, "kissed", id)


## Whether what a hard woman asked for has been done.
static func won(flags: Node, id: String) -> bool:
	match way_of(id):
		"gift":
			return has(flags, "gave", id)
		"favour":
			return flags.has(StringName("favour/%s/done" % id))
		"walk":
			return has(flags, "walked", id)
		"days":
			return Trust.level(flags, id) >= DAYS
		"deed":
			return GREAT_ONES.any(func(flag: StringName) -> bool: return flags.has(flag))
	return false # a tale is ended by its own book, and a beloved asks for herself (HeartOpen)


## Whether she would kiss the player now, however short a time it has been.
static func willing(flags: Node, id: String) -> bool:
	if flags == null or way_of(id) == "tale":
		return false
	if kissed(flags, id):
		return true
	if not Trust.met(flags, id): # a dance with a stranger is a dance
		return false
	match ease_of(id):
		SMITTEN:
			return has(flags, "cheek", id)
		PLAYFUL:
			return has(flags, "dared", id)
		HARD:
			return has(flags, "told", id) and won(flags, id)
	return false


## Whether the talk may let `what` happen although the heart has not come so far yet.
static func lets(flags: Node, id: String, what: String) -> bool:
	return ["hand", "hug", "kiss"].has(what) and willing(flags, id)


## What a hard woman answers when she is asked too soon: no, and what would change it. "" when it is not hers to say.
static func refusal(flags: Node, id: String, what: String, name_of: Callable) -> String:
	if flags == null or not ["hand", "hug", "kiss"].has(what) or ease_of(id) != HARD or way_of(id) == "tale" or willing(flags, id):
		return ""
	mark(flags, "told", id)
	return terms(id, name_of)


static func terms(id: String, name_of: Callable) -> String:
	var line: String = pick(data().get("terms", {}).get(way_of(id), []))
	return line % str(name_of.call(gift_of(id))) if line.contains("%s") else line


## Something was put in her hand (talk.gd): what a hard woman asked for, or anything of the kind she likes.
static func gave(flags: Node, id: String, item: String) -> void:
	if way_of(id) != "gift":
		return
	var liked: Array = (Women.common().get("likes", {}) as Dictionary).get(str(Women.of(id).get("trade", "")), [])
	if item == gift_of(id) or liked.has(item):
		mark(flags, "gave", id)


## What she walks up for next: talk, cheek, kiss, dare or terms. `level` is how far her heart is; a beloved is
## HeartOpen's. "" when there is nothing more today.
static func next(flags: Node, id: String, level: int) -> String:
	if flags == null or ease_of(id) == "" or level >= BELOVED:
		return ""
	var want: String = "talk"
	if Trust.met(flags, id):
		if willing(flags, id):
			want = "kiss"
		elif ease_of(id) == SMITTEN and Trust.level(flags, id) >= 1:
			want = "cheek"
		elif ease_of(id) == PLAYFUL:
			want = "dare"
		elif ease_of(id) == HARD and not has(flags, "told", id):
			want = "terms"
	return "" if today(flags, want, id) else want


static func today(flags: Node, kind: String, id: String) -> bool:
	return flags.has(StringName("hday/drawn_%s/%s" % [kind, id]))


static func did(flags: Node, kind: String, id: String) -> void:
	flags.set_flag(StringName("hday/drawn_%s/%s" % [kind, id]))


## The kiss of a hard woman leaves the better favour: the same blessing, and more of it.
static func better(id: String, gift: Dictionary) -> Dictionary:
	var more: Dictionary = (data().get("better", {}) as Dictionary).get(str(gift.get("id", "")), {})
	if ease_of(id) == HARD:
		gift.merge(more, true)
	return gift


## W27's limits hold for every moment here (a child near, a foe, a horse, a wound, sleep, swimwear, her own tale): only
## how far her heart has come is not asked, `next` has seen to that.
static func why_not(f: Dictionary) -> String:
	var g: Dictionary = f.duplicate()
	g["level"] = Rules.BELOVED
	return Rules.why_not(g)


## "" when she may walk up to him now.
static func why_no_visit(f: Dictionary) -> String:
	var no: String = why_not(f)
	if no != "":
		return no
	if float(f.get("since", 0.0)) < GAP:
		return "soon"
	if bool(f.get("hurt_by", false)):
		return "rival"
	return "rain" if float(f.get("rain", 0.0)) > Rules.WET else ""


# --- words

## How fond she is, as her lines know it.
static func band(flags: Node, id: String, level: int) -> String:
	if level >= BELOVED or kissed(flags, id):
		return "loved"
	if level >= 1 or has(flags, "cheek", id):
		return "fond"
	return "known" if Trust.met(flags, id) else "stranger"


static func bark(flags: Node, id: String, temper: String, level: int) -> String:
	return pick(data()["barks"][temper][band(flags, id, level)])


## A line of hers about something the player has done, from the flags that are already kept; "" when there is none.
static func deed(flags: Node) -> String:
	var all: Array = []
	for row: Dictionary in data().get("deeds", []):
		if known(flags, str(row["flag"])):
			all.append_array(row["say"])
	return pick(all)


## `flag` whole, or any that begins with it when it ends in a stroke (an errand of anybody's counts once it is done).
static func known(flags: Node, flag: String) -> bool:
	if flag == "" or not flag.ends_with("/"):
		return flag == "" or flags.has(StringName(flag))
	return flags.all_flags().any(func(f: StringName) -> bool: return String(f).begins_with(flag) and (flag != "favour/" or String(f).ends_with("/done")))


## What two of them say to one another about him.
static func gossip(flags: Node) -> Array:
	var plain: Array = []
	var told: Array = []
	for row: Dictionary in data().get("gossip", []):
		if _lately.has(str(row["two"][0])):
			continue
		if not row.has("flag"):
			plain.append(row["two"])
		elif known(flags, str(row["flag"])):
			told.append(row["two"])
	var from: Array = told if not told.is_empty() and (plain.is_empty() or randf() < 0.6) else plain
	if from.is_empty():
		return []
	var two: Array = from[randi() % from.size()]
	remember(str(two[0]))
	return two


## Her words when she walks up: by temper, and a hard woman's own.
static func ask(id: String, temper: String, key: String) -> String:
	var hard: Dictionary = data().get("hard", {})
	if ease_of(id) == HARD and hard.has(key):
		return pick(hard[key])
	return pick(data()["ask"][temper].get(key, []))


## How she asks for a kiss: the first of all by the way he came to it, and after that as herself.
static func ask_kiss(flags: Node, id: String, temper: String) -> String:
	if kissed(flags, id):
		return pick(data()["ask"][temper]["kiss"])
	match ease_of(id):
		HARD:
			return pick(data()["hard"]["won"])
		PLAYFUL:
			return pick(data()["playful"]["debt"])
	return pick(data()["ask"][temper]["first"])


static func dance(key: String) -> String:
	return pick(data()["dance"].get(key, []))


static func said(key: String) -> String:
	return str((data().get("prompt", {}) as Dictionary).get(key, ""))


## One of `lines`, and none that was heard lately while there is another.
static func pick(lines: Array) -> String:
	if lines.is_empty():
		return ""
	var fresh: Array = lines.filter(func(line: String) -> bool: return not _lately.has(line))
	var last: Array = lines if lines.size() == 1 or _lately.is_empty() else lines.filter(func(line: String) -> bool: return line != _lately[-1])
	var from: Array = fresh if not fresh.is_empty() else last
	var line: String = str(from[randi() % from.size()])
	remember(line)
	return line


static func remember(line: String) -> void:
	_lately.append(line)
	if _lately.size() > REMEMBERS:
		_lately.pop_front()
