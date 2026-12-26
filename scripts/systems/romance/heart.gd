extends RefCounted
## W24-R. How fond one of the women of the Vale is of the player, above trust: stranger, friend, fond, close, beloved,
## partner. Kept as flags so that the save holds it without a new field: `heart/<id>/<n>` (one at a time), `wooed/<id>`,
## `partner/<id>` (one at most), `family/wanted`, `heart/warm/<id>/<n>` (warmth gathered toward the next step),
## `heart/beat/<id>/<n>` (her own story, told so far), `heart/missed/<id>/<n>` (days she was not seen), and
## `hday/<what>/<id>` for what may happen once a day (wiped at dawn by HeartLife: People wipes only `today/`).
## Only adults have a heart here: every id is asked of Women first. Pure: no nodes but the Flags handed in.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const Drawn := preload("res://scripts/systems/romance/drawn_book.gd")
const DATA := "res://data/romance.json"
const LORE := "res://data/lore_hearth.json"
const STRANGER := 0
const FRIEND := 1
const FOND := 2
const CLOSE := 3
const BELOVED := 4
const PARTNER := 5
## Warmth that makes a step, and the days unseen that undo one.
const NEED := 3
const MISSED := 4
## Beats of her story that must be told before she can be: friend, fond, close, beloved.
const BEATS_FOR: Array[int] = [1, 2, 3, 5]
## The least fondness at which each beat is told: meeting, walk, confidence, gift, turning point.
const BEAT_AT: Array[int] = [0, 1, 2, 3, 3]
## The least fondness for each thing asked of her.
const ASK: Dictionary = {"compliment": 0, "flirt": 1, "tease": 1, "walk": 1, "hand": 2, "hug": 3, "kiss": 4, "evening": 4, "home": 4}
const TEMPERS: Array[String] = ["shy", "bold", "wry", "warm"]

static var _data: Dictionary = {}
static var _lore: Dictionary = {}
## A child is within earshot (HeartLife looks, twice a second): nothing of courtship is offered or said.
static var child_near: bool = false


static func data() -> Dictionary:
	if _data.is_empty():
		_data = EnemyTable.read(DATA)
	return _data


static func lore() -> Dictionary:
	if _lore.is_empty():
		_lore = EnemyTable.read(LORE)
	return _lore


## Courtship is for the women of data/women only: nobody else, of any age, has these options.
static func courtable(id: String) -> bool:
	return Women.all().has(id)


static func level(flags: Node, id: String) -> int:
	if flags == null:
		return 0
	for n: int in range(PARTNER, 0, -1):
		if flags.has(StringName("heart/%s/%d" % [id, n])):
			return n
	return 0


static func set_level(flags: Node, id: String, to: int) -> void:
	if flags == null or not courtable(id):
		return
	var was: int = level(flags, id)
	var now: int = clampi(to, 0, PARTNER)
	if was == now:
		return
	if was > 0:
		flags.clear_flag(StringName("heart/%s/%d" % [id, was]))
	if now > 0:
		flags.set_flag(StringName("heart/%s/%d" % [id, now]))


static func level_name(n: int) -> String:
	var names: Array = data().get("levels", [])
	return str(names[n]) if n >= 0 and n < names.size() else ""


static func _count(flags: Node, stem: String, top: int) -> int:
	for n: int in range(top, 0, -1):
		if flags.has(StringName("%s/%d" % [stem, n])):
			return n
	return 0


static func _set_count(flags: Node, stem: String, top: int, to: int) -> void:
	var was: int = _count(flags, stem, top)
	var now: int = clampi(to, 0, top)
	if was == now:
		return
	if was > 0:
		flags.clear_flag(StringName("%s/%d" % [stem, was]))
	if now > 0:
		flags.set_flag(StringName("%s/%d" % [stem, now]))


static func warmth(flags: Node, id: String) -> int:
	return _count(flags, "heart/warm/" + id, NEED) if flags != null else 0


static func beats(flags: Node, id: String) -> int:
	var at: int = 0
	while flags != null and flags.has(StringName("heart/beat/%s/%d" % [id, at + 1])):
		at += 1
	return at


## Whether she may take the next step now: her story is far enough along, and she trusts the player enough.
static func may_rise(flags: Node, id: String) -> bool:
	var at: int = level(flags, id)
	if at >= BELOVED:
		return false
	return beats(flags, id) >= BEATS_FOR[at] and Trust.level(flags, id) >= mini(at + 1, 3)


## Warmth given (or taken, below zero). Returns the change of step: +1, -1 or 0.
static func warm(flags: Node, id: String, by: int) -> int:
	if flags == null or not courtable(id) or by == 0:
		return 0
	var at: int = level(flags, id)
	var have: int = warmth(flags, id) + by
	if have < 0:
		_set_count(flags, "heart/warm/" + id, NEED, 0)
		# a partner or a friend of one day is not lost over a clumsy word
		if at <= FRIEND or at >= PARTNER:
			return 0
		set_level(flags, id, at - 1)
		return -1
	if have >= NEED and may_rise(flags, id):
		_set_count(flags, "heart/warm/" + id, NEED, 0)
		set_level(flags, id, at + 1)
		return 1
	_set_count(flags, "heart/warm/" + id, NEED, mini(have, NEED - 1))
	return 0


static func once_today(flags: Node, what: String, id: String) -> bool:
	if flags == null:
		return true
	var key := StringName("hday/%s/%s" % [what, id])
	if flags.has(key):
		return false
	flags.set_flag(key)
	return true


static func did_today(flags: Node, what: String, id: String) -> bool:
	return flags != null and flags.has(StringName("hday/%s/%s" % [what, id]))


static func _with_prefix(flags: Node, prefix: String) -> Array[String]:
	var out: Array[String] = []
	if flags != null:
		for flag: StringName in flags.all_flags():
			if String(flag).begins_with(prefix):
				out.append(String(flag).trim_prefix(prefix))
	return out


static func partner(flags: Node) -> String:
	var all: Array[String] = _with_prefix(flags, "partner/")
	return all[0] if not all.is_empty() else ""


## One partner at a time: whoever was is a beloved again.
static func set_partner(flags: Node, id: String) -> void:
	if flags == null:
		return
	var was: String = partner(flags)
	if was == id:
		return
	if was != "":
		flags.clear_flag(StringName("partner/" + was))
		set_level(flags, was, BELOVED)
		flags.clear_flag(&"family/wanted")
	if id != "" and courtable(id):
		flags.set_flag(StringName("partner/" + id))
		set_level(flags, id, PARTNER)


static func wooed(flags: Node) -> Array[String]:
	return _with_prefix(flags, "wooed/")


## The others who are beloved (or more) and would mind the player courting `id`.
static func rivals_of(flags: Node, id: String) -> Array[String]:
	var out: Array[String] = []
	for other: String in wooed(flags):
		if other != id and level(flags, other) >= BELOVED:
			out.append(other)
	return out


## The day turns: what may happen once a day may happen again, and whoever is courted and was not seen is missed.
## Returns the ids of those who grew cooler.
static func new_day(flags: Node) -> Array[String]:
	var cooled: Array[String] = []
	if flags == null:
		return cooled
	for id: String in wooed(flags):
		var at: int = level(flags, id)
		if at < FOND or at >= PARTNER:
			continue
		var stem: String = "heart/missed/" + id
		if did_today(flags, "seen", id):
			_set_count(flags, stem, MISSED, 0)
			continue
		var missed: int = _count(flags, stem, MISSED) + 1
		if missed >= MISSED:
			_set_count(flags, stem, MISSED, 0)
			set_level(flags, id, at - 1)
			cooled.append(id)
		else:
			_set_count(flags, stem, MISSED, missed)
	for flag: StringName in flags.all_flags():
		if String(flag).begins_with("hday/"):
			flags.clear_flag(flag)
	return cooled


# --- who she is

static func _draw(id: String, what: String, among: int) -> int:
	# String.hash keeps the parity of its last letters, so two draws for one woman would go the same way: md5 does not
	return int((id + "|" + what).md5_buffer().decode_u32(0) % maxi(among, 1))


## Shy, bold, wry or warm: hers for good, drawn from her id (or named in data/romance.json `temper`).
static func temper(id: String) -> String:
	var named: Dictionary = data().get("temper", {})
	return str(named[id]) if named.has(id) else TEMPERS[_draw(id, "temper", TEMPERS.size())]


## Willing to make a home and raise a child, if it is ever asked: about a third of them.
static func family(id: String) -> bool:
	return (data().get("family", []) as Array).has(id) or Tale.has(id) # a long story may end in one house (W27-B)


## Two things she likes to be given and one she does not, hers alone.
static func likes(id: String) -> Array[String]:
	var pool: Array = data().get("gift_pool", [])
	var out: Array[String] = []
	if pool.size() < 3:
		return out
	var first: int = _draw(id, "like1", pool.size())
	var second: int = (first + 1 + _draw(id, "like2", pool.size() - 1)) % pool.size()
	out.append(str(pool[first]))
	out.append(str(pool[second]))
	return out


static func dislike(id: String) -> String:
	var pool: Array = data().get("gift_pool", [])
	var liked: Array[String] = likes(id)
	if pool.size() < 3:
		return ""
	var at: int = _draw(id, "dislike", pool.size())
	while liked.has(str(pool[at])):
		at = (at + 1) % pool.size()
	return str(pool[at])


## Her own courtship story: five beats (meeting, walk, confidence, gift, turning point), each drawn for her from
## what her trade has to tell, or written for her alone under `own`.
static func story(id: String) -> Array[String]:
	var out: Array[String] = []
	var own: Dictionary = data().get("own", {})
	if own.has(id):
		for line: Variant in own[id]:
			out.append(str(line))
		return out
	var trade: String = str(Women.of(id).get("trade", ""))
	var all: Dictionary = data().get("beats", {})
	var rows: Array = all.get(trade, all.get("any", []))
	for i: int in rows.size():
		var variants: Array = rows[i]
		if not variants.is_empty():
			out.append(str(variants[_draw(id, "beat%d" % i, variants.size())]))
	return out


## The blessing her kiss leaves for the day: {"id", "name", "effect", "effects"}.
static func favour(id: String) -> Dictionary:
	var all: Dictionary = data().get("favours", {})
	if all.is_empty():
		return {}
	var keys: Array = all.keys()
	var key: String = str(keys[_draw(id, "favour", keys.size())])
	var out: Dictionary = (all[key] as Dictionary).duplicate()
	out["id"] = key
	return Drawn.better(id, out) # W33: hers who was hard to win


## The keepsake she gives when she is beloved: a ring or a charm of data/romance.json `items`.
static func keepsake(id: String) -> String:
	var all: Array = data().get("keepsakes", [])
	return str(all[_draw(id, "keepsake", all.size())]) if not all.is_empty() else ""


## The rings, charms and favours of data/romance.json are real items: made known to the Inventory once.
static func ensure_items(inventory: Node) -> void:
	if inventory == null:
		return
	var known: Dictionary = inventory.all_definitions()
	var items: Dictionary = data().get("items", {})
	for key: String in items:
		if not known.has(StringName(key)):
			known[StringName(key)] = items[key]
	var favours: Dictionary = data().get("favours", {})
	for key: String in favours:
		if not known.has(StringName("favour_" + key)):
			known[StringName("favour_" + key)] = {"name": str((favours[key] as Dictionary).get("name", "Her favour")), "kind": "blessing", "slot": "", "listed": false}
	if not known.has(&"heart_warmth"):
		known[&"heart_warmth"] = {"name": str((data().get("notes", {}) as Dictionary).get("warmth_name", "Warmth")), "kind": "blessing", "slot": "", "listed": false}


## A piece of the hearth lore not yet heard, hers to tell first (`tells` names her trade), else any.
static func next_lore(flags: Node, id: String) -> String:
	var pieces: Dictionary = lore().get("pieces", {})
	var keys: Array = pieces.keys()
	if keys.is_empty():
		return ""
	var trade: String = str(Women.of(id).get("trade", ""))
	var start: int = _draw(id, "lore", keys.size())
	var any: String = ""
	for i: int in keys.size():
		var key: String = str(keys[(start + i) % keys.size()])
		if flags != null and flags.has(StringName("lore/hearth/" + key)):
			continue
		if ((pieces[key] as Dictionary).get("tells", []) as Array).has(trade):
			return key
		if any == "":
			any = key
	return any if any != "" else str(keys[start])
